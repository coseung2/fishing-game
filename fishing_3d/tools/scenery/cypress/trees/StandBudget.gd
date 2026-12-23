extends SceneTree
## Count indexed triangles in the actual instantiated tree batches, BEFORE
## per-root shader rejection. No GPU occlusion assumptions; not timing.
## By default, builds the real Forward+ CypressBayou map with deterministic construction.
## For independent reproduction, --poses=<baseline reviewer's dumped transforms>.
## ++ --json=<output.json> writes the fixed-camera report.
const TREES := preload('res://maps/photoreal/CypressTrees.gd')
const VIEWS := 'res://tools/scenery/look/views/cypress_bayou.json'
class Stand extends Node3D:
	func windy(mat: ShaderMaterial):return mat
var bad:=0

func expect(yes: bool, label: String) -> void:
	if not yes:
		bad+=1
		printerr('FAILED: ',label)

func point(a) -> Vector3:
	return Vector3(a[0],a[1],a[2])

func poses(a: Array) -> Array:
	var p:=[]
	for t in a:p.append(Transform3D(Basis(point(t[0]),point(t[1]),point(t[2])),point(t[3])))
	return p

func triangle_count(mesh: ArrayMesh) -> int:
	var tri:=0
	for s in mesh.get_surface_count():tri+=int(mesh.surface_get_array_index_len(s)/3)
	return tri

func planes(degs, mirror: bool) -> Array:
	var pitch:=deg_to_rad(float(degs[0]));var yaw:=deg_to_rad(float(degs[1]))
	var fw:=Vector3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
	if mirror:fw.y=-fw.y
	var right:=Vector3(cos(yaw),0,-sin(yaw));var up:=right.cross(fw)
	var h:=tan(deg_to_rad(35.0));var x:=h*16.0/9.0
	return [fw,fw*x+right,fw*x-right,fw*h+up,fw*h-up]

func visible(c: Vector3,e: Vector3,eye: Vector3,pp: Array) -> bool:
	for p: Vector3 in pp:
		if p.dot(c-eye)+p.abs().dot(e)<0:return false
	return true

func _initialize() -> void:call_deferred('_run')

func _run() -> void:
	var fixture:='';var outfile:=''
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with('--poses='):fixture=arg.trim_prefix('--poses=')
		if arg.begins_with('--json='):outfile=arg.trim_prefix('--json=')
	var w:Node3D
	if fixture.is_empty():
		var script=load('res://maps/CypressBayou.gd')
		w=script.new()
		w.set('place_id','cypress_bayou');w.set('scanned',true)
		w.call('enable_private_construction_rng');w.call('_learn_look');w.call('make')
	else:
		var j=JSON.parse_string(FileAccess.get_file_as_string(fixture))
		w=Stand.new();TREES.wet(w,poses(j.wet),poses(j.get("knees",[])));TREES.inland(w,poses(j.inland))
	var batches:=[]
	var count:={'wet':0,'inland':0,'hero':0,'grove':0,'shade':0,'knees':0}
	for child in w.get_children():
		if not child is MultiMeshInstance3D || not child.has_meta(&'cypress_pass'):continue
		var n:=child as MultiMeshInstance3D
		var tag:=str(n.get_meta(&'cypress_pass'));var hero:=tag.contains('_hero_');var knee:=tag.begins_with('knee')
		var shadow:=n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var proxy:=tag.ends_with('mirror');var nn:=n.multimesh.instance_count
		if knee:
			if tag.ends_with('_l1'):count.knees+=nn
		elif (hero && tag.ends_with('_l0')) or (not hero && tag.ends_with('_l2')):
			count['inland' if tag.begins_with('water_oak') else 'wet']+=nn
			count['hero' if hero else 'grove']+=nn
		if shadow && not knee:count.shade+=nn
		if not hero && not knee:expect(not proxy && not tag.ends_with('_l0') && not tag.ends_with('_l1'),'no premium mirrors/eye in bulk')
		var tri:=triangle_count(n.multimesh.mesh)*nn;var box:=Transform3D(Basis(),n.position)*n.custom_aabb
		batches.append([box.get_center(),box.size*.5,tri,n.visibility_range_begin,n.visibility_range_end,n.layers,shadow,proxy,hero,n.multimesh.mesh.get_surface_count(),knee])
	expect(count.wet==110 && count.inland==994,'Unmodified baseline crown inventory')
	expect(count.hero==9 && count.grove==1095 && count.shade==1104,'one and only one shadow entry per tree')
	if fixture.is_empty():expect(count.knees>0,'integrated shoreline has tracked knees')
	var views=JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	expect(views is Dictionary && views.size()==11 && views.has('west_waterline') && views.has('east_curtain'),'11 locked viewpoints, both foreground cypress included')
	var results:={};var peak:=0
	for name_:String in views:
		var row:Array=views[name_];var start:=point(row[0])
		var report:={'main_candidates':0,'main_hero':0,'main_grove':0,'main_proxy':0,'main_knees':0,'main_surface_draw_candidates':0,'mirror_candidates':0,'shadow_single_72m_bound':0}
		for mir:bool in [false,true]:
			var eye:=start
			if mir:eye.y=-eye.y
			var pp:=planes(row[1],mir)
			for b in batches:
				var c:Vector3=b[0];var e:Vector3=b[1];var tri:int=b[2];var dist:=c.distance_to(eye)
				if b[6]:
					if not mir && dist<b[4] && ((eye-c).abs()-e).max(Vector3.ZERO).length()<=72.0:report.shadow_single_72m_bound+=tri
					continue
				if mir && (int(b[5]) & 1)==0:continue
				if dist<b[3] or (b[4]>0.0 && dist>b[4]):continue
				if not visible(c,e,eye,pp):continue
				if mir:report.mirror_candidates+=tri
				else:
					report.main_candidates+=tri
					if b[7]:report.main_proxy+=tri
					if b[10]:report.main_knees+=tri
					elif b[8]:report.main_hero+=tri
					else:report.main_grove+=tri
					report.main_surface_draw_candidates+=int(b[9])
		results[name_]=report;peak=maxi(peak,report.main_candidates)
		expect(report.main_candidates<3000000,'%s: fewer than 3M submitted tree candidates'%name_)
	print('CYPRESS_STAND_BUDGET roots=',count,' batches=',batches.size(),' peak=',peak,' views=',views.size(),' failed=',bad)
	var out={'method':'Godot imported mesh indices times instances within actual tile range/frustum at 1920x1080 vertical FOV70 (before shader discard/occlusion), shadows single bound, not cascade counts or RTX timing.','counts':count,'with_knees':count.knees>0,'batches':batches.size(),'peak_main_candidates':peak,'viewpoints':results}
	if not outfile.is_empty():
		var f:=FileAccess.open(outfile,FileAccess.WRITE);expect(f!=null,'open report')
		if f:f.store_string(JSON.stringify(out,'\t')+'\n')
	w.free();quit(1 if bad else 0)
