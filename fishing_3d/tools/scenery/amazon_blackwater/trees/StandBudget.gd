extends SceneTree
## Reproduce with -- --poses=/absolute/complete-poses.json (pristine game probe)
## or omit --poses to audit the integrated game's actual make() result.
const TREES:=preload('res://maps/photoreal/AmazonTrees.gd')
const VIEWS:='res://tools/scenery/look/views/amazon_blackwater.json'
var bad:=0
class Stand extends Node3D:
	var terrain:={}
	func windy(m:ShaderMaterial):return m
	func drawn_height(x:float,z:float)->float:
		var key:='%d:%d'%[roundi(x*1000),roundi(z*1000)]
		assert(terrain.has(key),'Missing original terrain sample '+key)
		return float(terrain.get(key,0.))
func expect(b:bool,msg:String)->void:
	if not b:bad+=1;printerr('FAILED: ',msg)
func v(a)->Vector3:return Vector3(a[0],a[1],a[2])
func poses(arr)->Array:
	var out:=[]
	for t in arr:out.append(Transform3D(Basis(v(t[0]),v(t[1]),v(t[2])),v(t[3])))
	return out
func run_fixture(j,submission_probe:=Callable())->Node3D:
	var w:=Stand.new();w.terrain=j.ground_samples
	if submission_probe.is_valid():w.set_meta(&'amazon_pose_submit_observer',submission_probe)
	TREES.forest(w,poses(j.forest_ordinary),poses(j.forest_emergent));TREES.wet(w,poses(j.igapo_trunk_transforms),poses(j.igapo_crowns))
	TREES.palms(w,poses(j.palm_stems),poses(j.palm_fronds));var rr:=[]
	for r in j.kapok_fin_rows:rr.append(v(r))
	TREES.kapok(w,Vector3(-24,0,44),j.kapok_y,rr,poses(j.kapok_crowns))
	return w
func frustum(vv,mir:bool)->Array:
	var pitch:=deg_to_rad(float(vv[0]));var yaw:=deg_to_rad(float(vv[1]));var cs:=cos(pitch)
	var fw:=Vector3(-sin(yaw)*cs,(-1. if mir else 1.)*sin(pitch),-cos(yaw)*cs)
	var rr:=Vector3(cos(yaw),0,-sin(yaw));var up:=rr.cross(fw);var hh:=tan(deg_to_rad(35.))
	return [fw,fw*hh*16./9.+rr,fw*hh*16./9.-rr,fw*hh+up,fw*hh-up]
func seen(c:Vector3,h:Vector3,eye:Vector3,planes:Array)->bool:
	for p:Vector3 in planes:
		if p.dot(c-eye)+p.abs().dot(h)<0:return false
	return true
func _initialize():_run.call_deferred()
func _run():
	var fixture:='';var outfile:=''
	for a in OS.get_cmdline_user_args():
		if a.begins_with('--poses='):fixture=a.trim_prefix('--poses=')
		if a.begins_with('--json='):outfile=a.trim_prefix('--json=')
	var w:Node3D
	if fixture.is_empty():
		var lib=load('res://maps/MapCatalog.gd');w=lib.create('amazon_blackwater');w.set('scanned',true);w.call('enable_private_construction_rng');w.call('make')
	else:w=run_fixture(JSON.parse_string(FileAccess.get_file_as_string(fixture)))
	var bins:=[];var inventory:={};var raw_tri:={};var fins:={}
	for n in w.get_children():
		if not n is MultiMeshInstance3D or not n.has_meta(&'amazon_tree_pass'):continue
		var mm:MultiMesh=n.multimesh;var mesh:ArrayMesh=mm.mesh;var part:String=n.get_meta(&'amazon_tree_pass');var count:int=mm.instance_count
		var nt:=0
		for i in mesh.get_surface_count():nt+=mesh.surface_get_array_index_len(i)/3
		var distance_start:float=n.visibility_range_begin;var distance_end:float=n.visibility_range_end
		var shade= n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var box:AABB=Transform3D(Basis(),n.position)*n.custom_aabb
		bins.append([box.get_center(),box.size*.5,nt*count,distance_start,distance_end,shade,part,mesh.get_surface_count(),n.layers])
		inventory[part]=int(inventory.get(part,0))+count
		if part.contains('kapok_fins_hero'):fins[part]=nt
		raw_tri[part]=nt
		expect(n.layers==(4 if shade else 1),'one geometry pass, no duplicate reflection proxy')
	for family in ['igapo_stem','acai_stem','mata_stem','mata_crown','acai_frond','kapok_stem','kapok_crown']:
		var expect_nr:int={'igapo_stem':70,'acai_stem':382,'mata_stem':2939,'mata_crown':3100,'acai_frond':3654,'kapok_stem':1,'kapok_crown':8}[family]
		expect(int(inventory.get(family+'_hero_l0',0))+int(inventory.get(family+'_grove_l2',0))==expect_nr,family+' fixture count')
	var views=JSON.parse_string(FileAccess.get_file_as_string(VIEWS));var report:={};var peak:=0
	for name_:String in views:
		var init:Vector3=v(views[name_][0]);var data:={'main':0,'mirror':0,'shadow_one_72m':0,'main_draw_surfaces':0,'main_by_family':{}}
		for mirrored:bool in [false,true]:
			var eye:=init
			if mirrored:eye.y=-eye.y
			var pp:=frustum(views[name_][1],mirrored)
			for b in bins:
				var c:Vector3=b[0];var h:Vector3=b[1];var distance:=eye.distance_to(c)
				if b[5]:
					if not mirrored and (c-eye).abs().distance_to((c-eye).abs().min(h))<=72.0:data.shadow_one_72m+=b[2]
					continue
				if not (b[8]&1) or (b[3]>0. and distance<b[3]) or (b[4]>0. and distance>b[4]) or not seen(c,h,eye,pp):continue
				if mirrored:data.mirror+=b[2]
				else:
					data.main+=b[2];data.main_draw_surfaces+=b[7]
					var id:String=b[6].split('_hero_')[0].split('_grove_')[0]
					data.main_by_family[id]=int(data.main_by_family.get(id,0))+b[2]
		report[name_]=data;peak=maxi(peak,data.main);expect(data.main<=3000000,'%s tree budget %d'%[name_,data.main])
	expect(views.size()==11 and views.has('palm_understory') and views.has('kapok_roots'),'11 fixed views')
	var result:={'source':('fixed original game pose fixture' if fixture else 'actual integrated AmazonBlackwater.make()'),'profile':'1080p vertical FOV70; actual Godot-imported indexed triangles in actual transformed batch AABBs BEFORE per-root shader rejection. No occlusion, no timing. Mirror is y=0 second camera; shadow is a single 72m bound not cascade/GPU time.','inventory':inventory,'triangles_per_instance':raw_tri,'batches':bins.size(),'peak_main':peak,'views':report,'failures':bad}
	if not outfile.is_empty():
		var f:=FileAccess.open(outfile,FileAccess.WRITE);f.store_string(JSON.stringify(result,'\t')+'\n')
	print('AMAZON_TREE_STAND batches=',bins.size(),' peak=',peak,' views=',views.size(),' errors=',bad);w.free();quit(1 if bad else 0)
