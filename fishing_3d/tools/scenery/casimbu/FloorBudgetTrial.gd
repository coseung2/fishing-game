extends SceneTree
## Exact original deterministic floor pose replay, actual meshes and layers.
## CPU-only: does not claim hardware visibility, shadow quality or FPS.
const Cover=preload('res://maps/photoreal/ScanCover.gd')
const Budget=preload('res://maps/photoreal/CasimbuFloorBudget.gd')
var checks:=0
var bad:=0
func _initialize()->void:call_deferred('run')
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<=20:printerr('FLOOR_FAIL ',what)
func expected(w)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=440213
	var by:={'fern':[],'shrub':[],'herb':[],'branch':[]}
	for i in 5200:
		var x:=rng.randf_range(-70.0,70.0);var z:=rng.randf_range(-70.0,70.0)
		var d:float=w.shore(x,z)
		if d<4.2+w._beach(x,z)*11.0 or d>40.0:continue
		if Vector2(x-w.SHELF.x,z-w.SHELF.z).length()<6.5:continue
		var pick:=rng.randf();var id:='fern' if pick<.34 else ('shrub' if pick<.62 else ('herb' if pick<.84 else 'branch'))
		for k in (1 if id=='branch' else rng.randi_range(2,6)):
			var at:=Vector2(x+rng.randfn(0,.8),z+rng.randfn(0,.8))
			var s:=rng.randf_range(.55,1.5)*float({'fern':1.2,'shrub':1.0,'herb':1.1,'branch':1.0}[id])
			by[id].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s),Vector3(at.x,w.drawn_height(at.x,at.y)-.04,at.y)))
	return by
func key(tf:Transform3D,variant:int)->String:return str(tf)+':'+str(variant)
func run()->void:
	var w=load('res://maps/MapCatalog.gd').create('casimbu_riffle')
	w.scanned=true
	root.add_child(w)
	await process_frame
	var by:=expected(w)
	for id in ['fern','shrub','herb']:
		var source:=Cover.forms(w,id);var expect:={};var seen:={};var mid_seen:={}
		var count:=0;var mirror_count:=0;var far_count:=0;var shade_count:=0
		for i in by[id].size():
			var k:=key(by[id][i],i%source.size());expect[k]=expect.get(k,0)+1
		for node in w.get_children():
			if not node.has_meta('casimbu_floor_budget'):continue
			var row:Dictionary=node.get_meta('casimbu_floor_budget')
			if row.id!=id:continue
			check(node.multimesh.instance_count==row.poses.size(),'actual count')
			if row.level==0:
				check(node.multimesh.mesh==source[row.variant][0],'original near mesh unchanged')
				for tf in row.poses:
					var k:=key(tf,row.variant);seen[k]=seen.get(k,0)+1;count+=1
					if row.reflect:mirror_count+=1
			elif row.level==1:
				check(node.multimesh.mesh==source[row.variant][1],'original mid mesh unchanged')
				for tf in row.poses:
					var k:=key(tf,row.variant);mid_seen[k]=mid_seen.get(k,0)+1
			elif row.level==3:
				far_count+=row.poses.size()
				check(Budget.triangles(node.multimesh.mesh)<Budget.triangles(source[row.variant][1]),'far actual reduced geometry')
			elif row.shadow:shade_count+=row.poses.size()
			check((node.layers==1)==row.reflect and node.layers in [1,4],'exact layer')
			if row.shadow:
				check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,'shadow only')
				check(row.level==2 or (row.level==4 and not row.reflect),'far shadow eye only')
			else:
				check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'visible surface not double shadow')
			for tf:Transform3D in row.poses:
				var size:Vector3=source[row.variant][1].get_aabb().size*tf.basis.get_scale()
				var expected_reflect:bool=float(w.shore(tf.origin.x,tf.origin.z))-maxf(size.x,size.z)*1.25<=Budget.MIRROR_SHORE and row.level!=4
				check(row.reflect==expected_reflect,'conservative shoreline mirror rule')
		var report:Dictionary=w.get_meta('casimbu_floor_'+id,{})
		check(count==by[id].size() and seen==expect,'all exact source poses+variants retained '+id)
		check(mid_seen==expect,'exact mid poses retained '+id)
		check(report.get('poses',0)==count,'report exact count')
		check(report.get('mirrored',0)==mirror_count,'report exact mirrored')
		for v in report.get('lod',[]):
			if v.far>0:
				for ratio in v.ratio:
					check(ratio.span.x>=.90 and ratio.span.y>=.90 and ratio.span.z>=.90,'far extent bound')
					check(ratio.area.x>=.70 and ratio.area.y>=.70 and ratio.area.z>=.70,'far area bound')
		print('FLOOR_ACTUAL ',id,' count=',count,' mirror=',mirror_count,' far=',far_count,' shadow=',shade_count,' ',report)
	print('FLOOR_CHECKS ',checks,' error=',bad)
	quit(1 if bad else 0)
