extends 'res://tools/scenery/casimbu/RapidsBedTrial.gd'
const Shrubs=preload("res://maps/photoreal/CasimbuIslandShrubs.gd")
const Eye:=Vector3(22.2,2.02,22.)
const T:=.70020754
const Aspect:=16./9.
const ROI:=Rect2(550.,430.,800.,65.)
func project(p:Vector3)->Vector2:
	var rot:=Basis.from_euler(Vector3(deg_to_rad(-9.),deg_to_rad(137.),0.))
	var d:=rot.inverse()*(p-Eye)
	if d.z>=-.01:return Vector2(INF,INF)
	return Vector2(960.*(1.+d.x/(-d.z*T*Aspect)),540.*(1.-d.y/(-d.z*T)))
func triangle_count(m:Mesh)->int:
	var sum:=0
	for i in m.get_surface_count():
		var a:=m.surface_get_arrays(i)
		sum+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size())/3
	return sum
func geometry_check(m:Mesh,label:String)->Dictionary:
	var a:=m.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var vol:=0.;var deg:=0;var rev:=0;var edges:={}
	for i in range(0,ix.size(),3):
		var x:=p[ix[i]];var y:=p[ix[i+1]];var z:=p[ix[i+2]]
		var g:Vector3=(z-x).cross(y-x)
		if g.length_squared()<1.e-20:deg+=1
		if g.dot(n[ix[i]]+n[ix[i+1]]+n[ix[i+2]])<-.0000000001:rev+=1
		vol-=x.dot(y.cross(z))/6.
		for e in [[x,y],[y,z],[z,x]]:
			var k0:=str(Vector3i((e[0]*1.e7).round()));var k1:=str(Vector3i((e[1]*1.e7).round()))
			var key:=k0+"|"+k1 if k0<k1 else k1+"|"+k0
			edges[key]=edges.get(key,Vector2i.ZERO)+Vector2i(1,1 if k0<k1 else -1)
	var bad:=0
	for e in edges.values():
		if e!=Vector2i(2,0):bad+=1
	check(vol>0. and deg==0 and rev==0 and bad==0,label+" closed/positive/outward geometry "+str([vol,deg,rev,bad]))
	return {"tri":ix.size()/3,"vol":vol,"degenerate":deg,"reverse":rev,"edge_bad":bad}
func run():
	var args:=OS.get_cmdline_user_args()
	var w=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
	w.scanned=true
	var start:=Time.get_ticks_msec();w.make()
	var snap:=snapshot(w)
	var total:=0;var shrub_tri:=0;var old_groups:=[]
	for node in w.get_children():
		if not node.has_meta("casimbu_forest_layer"):continue
		var count:int=triangle_count(node.multimesh.mesh)*node.multimesh.instance_count if node is MultiMeshInstance3D else triangle_count(node.mesh)
		total+=count
		if str(node.name).begins_with("CasimbuCreviceShrub"):
			shrub_tri+=count
			old_groups.append([str(node.name),count])
		check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"original forest caster policy")
	var roots:Array=w.get_meta("casimbu_crevice_roots",[])
	var source:String=""
	# Diagnostic fixture records exact raw original island arrays; never
	# required by gameplay. When running the dedicated fixture directly,
	# fallback to candidate metadata for shape tests.
	var raw:Array=w.get_meta("_audit_island_source",w.get_meta("casimbu_island_inputs",[]))
	if raw.size()==2:
		source=digest(raw)
		if args.size()>2:
			var raw_file:=FileAccess.open(args[2]+".raw",FileAccess.WRITE);raw_file.store_var(raw);raw_file.close()
	var report:={"snapshot":snap,"source":source,"total":total,"shrubs":shrub_tri,"groups":old_groups,"roots":roots,"build_ms":Time.get_ticks_msec()-start}
	if args.size()>0 and args[0]=="baseline":
		print("ISLAND_BASELINE ",JSON.stringify(report))
		if args.size()>1:
			var f:=FileAccess.open(args[1],FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
		w.free();quit();return
	var metadata:Array=w.get_meta("casimbu_island_shrubs",[])
	check(roots.size()>=12 and roots.size()==metadata.size(),"minimum dry rooted shrubs")
	check(total*2<=900000,"bounded worst-case full-resolution main+mirror triangles")
	if args.size()>1:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for key in old.snapshot:check(old.snapshot[key]==snap[key],"original physics/RNG snapshot "+key)
		if not source.is_empty():check(old.source==source,"identical original rock/shrub inputs")
		check(shrub_tri<=int(old.shrubs)+194688,"bounded added true leaf geometry")
	var plan:={}
	if raw.size()==2:
		plan=Shrubs.placements(w,raw[0],raw[1])
		check(plan.records.size()==metadata.size(),"deterministic real support placement count")
	var max_root_gap:=0.;var min_root_y:=INF;var min_h:=INF;var max_h:=0.
	var count_roots:=0;var count_leaves:=0;var count_roi:=0;var root_roi:=0;var species:={}
	var details:=[];var actual_tri:=0
	for i in metadata.size():
		var rec:Dictionary=metadata[i].recipe
		var origin:Vector3=rec.origin
		if ROI.has_point(project(origin)):root_roi+=1
		var wd:=Shrubs._surface();var lf:=Shrubs._surface()
		var stats:=Shrubs.plant(wd,lf,rec,origin)
		var wood:=Shrubs._finish(wd);var leaf:=Shrubs._finish(lf)
		var vg:=geometry_check(wood,"wood "+str(rec.id));var fg:=geometry_check(leaf,"leaf "+str(rec.id))
		actual_tri+=vg.tri+fg.tri
		var height:=maxf(wood.get_aabb().end.y,leaf.get_aabb().end.y)
		min_h=minf(min_h,height);max_h=maxf(max_h,height)
		check(height>=1. and height<=3.,"actual 1–3m shrub height "+str(height))
		check(stats.roots>=3,"real supporting roots")
		count_leaves+=stats.leaves
		species[stats.species]=int(species.get(stats.species,0))+1
		var box:=Rect2()
		var first:=true
		for p:Vector3 in leaf.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var pixel:=project(origin+p)
			if not pixel.is_finite():continue
			if first:box=Rect2(pixel,Vector2.ZERO);first=false
			else:box=box.expand(pixel)
		if not first and box.intersects(ROI):count_roi+=1
		var grid:Dictionary=plan.grids[rec.island] if not plan.is_empty() else {}
		if not grid.is_empty():
			check(absf(Shrubs._height(grid,origin.x,origin.z)-origin.y)<.0001,"root collar actual stone contact")
			check(plan.records[i].origin==origin,"deterministic exact same root")
		for root in rec.root_paths:
			count_roots+=1
			var path:PackedVector3Array=root.path
			for j in path.size():
				var p:=path[j];min_root_y=minf(min_root_y,p.y)
				check(p.y>.055,"root never in water")
				if not grid.is_empty():
					var gap:=absf(Shrubs._height(grid,p.x,p.z)-p.y)
					max_root_gap=maxf(max_root_gap,gap)
					check(gap<.025,"actual root centreline on stone surface")
					if j+1<path.size():
						var midpoint:=p.lerp(path[j+1],.5)
						var mg:=absf(Shrubs._height(grid,midpoint.x,midpoint.z)-midpoint.y)
						max_root_gap=maxf(max_root_gap,mg)
						check(mg<.032,"root chord continuously contacts stone")
		details.append({"id":rec.id,"island":rec.island,"species":stats.species,"actual_height":height,"leaves":stats.leaves,"root_count":stats.roots,"origin":str(origin),"crown_pixel_bbox":str(box),"wood":vg,"leaf":fg})
	check(species.size()==3,"three documented species")
	check(actual_tri==shrub_tri,"reconstructed individual topology matches actual batch tri count")
	check(metadata.size()==27 and count_leaves==36504,"all 27 shrubs and 3x individual leaf count")
	report.merge({"checks":checks,"failures":failures,"species":species,"root_paths":count_roots,"leaf_count":count_leaves,"max_root_gap_m":max_root_gap,"min_root_y":min_root_y,"min_height":min_h,"max_height":max_h,"roi_count":count_roi,"root_roi_count":root_roi,"details":details})
	print("ISLAND_SHRUB_TRIAL ",JSON.stringify(report))
	if args.size()>2:
		var f:=FileAccess.open(args[2],FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
	w.free();quit(1 if failures else 0)
