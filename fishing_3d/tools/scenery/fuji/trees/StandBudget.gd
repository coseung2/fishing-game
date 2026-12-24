extends SceneTree
## Count indexed triangles in the actual instantiated tree batches, BEFORE
## per-root shader rejection. No GPU occlusion assumptions; not timing.
## By default, builds the real Forward+ Fuji map with deterministic construction.
## For independent reproduction, --poses=<baseline reviewer's dumped transforms>.
## ++ --json=<output.json> writes the 11-camera report.
const TREES := preload('res://assets/photoreal/fuji/trees/FujiTrees.gd')
const VIEWS := 'res://tools/scenery/look/views/fuji_lake.json'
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

## Diagnostic-only potential terrain occlusion; never feed this sampling
## estimate back into visibility or the 3M gate. At a fixed fraction along
## all rays to the AABB, sample the entire projected horizontal rectangle
## against the actual drawn terrain, with 0.5m height margin. The proof for
## runtime cull would require the exact minimum of every terrain triangle
## over that rectangle, not merely these 2m sample points.
func terrain_potential(w: Node3D,c: Vector3,e: Vector3,eye: Vector3) -> bool:
	if not w.has_method('drawn_height'):return false
	var travel:=Vector2(c.x-eye.x,c.z-eye.z).length()
	if travel<15.0:return false
	for frac: float in [.22,.34,.46,.58,.70,.82]:
		var top: float=eye.y+(c.y+e.y-eye.y)*frac
		if top<.20:continue # never assume water-plane clipping is terrain occlusion
		var lo:=Vector2(eye.x,eye.z).lerp(Vector2(c.x-e.x,c.z-e.z),frac)
		var hi:=Vector2(eye.x,eye.z).lerp(Vector2(c.x+e.x,c.z+e.z),frac)
		var nx:=maxi(1,ceili((hi.x-lo.x)/2.0));var nz:=maxi(1,ceili((hi.y-lo.y)/2.0))
		var clears:=true
		for x in range(nx+1):
			for z in range(nz+1):
				var q:=Vector2(lerpf(lo.x,hi.x,float(x)/nx),lerpf(lo.y,hi.y,float(z)/nz))
				if float(w.call('drawn_height',q.x,q.y))<top+.50:
					clears=false;break
			if not clears:break
		if clears:return true
	return false

func _initialize() -> void:call_deferred('_run')

func _run() -> void:
	var fixture:='';var outfile:='';var occlusion_diagnostic:=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with('--poses='):fixture=arg.trim_prefix('--poses=')
		if arg=='--terrain-diagnostic':occlusion_diagnostic=true
		if arg.begins_with('--json='):outfile=arg.trim_prefix('--json=')
	var w: Node3D
	if fixture.is_empty():
		var script=load('res://maps/FujiLake.gd')
		w=script.new()
		w.set('place_id','fuji_lake');w.set('scanned',true)
		w.call('enable_private_construction_rng');w.call('_learn_look');w.call('make')
	else:
		var j=JSON.parse_string(FileAccess.get_file_as_string(fixture))
		var groups:Array=j.canopy
		var all_pines:=poses(groups[0]);var hero_pine:Transform3D=all_pines.pop_back()
		w=Stand.new()
		TREES.plant(w,all_pines,poses(groups[1]),poses(groups[2]),poses(groups[3]),[hero_pine])
	var batches:=[]
	var count:={'hero_kuromatsu':0,'hero_momiji':0,'grove_kuromatsu':0,'grove_momiji':0}
	var shadow_count:=0
	for child in w.get_children():
		if not child is MultiMeshInstance3D or not str(child.name).begins_with('FujiTree_'):continue
		var n:=child as MultiMeshInstance3D
		var nm:=str(n.name);var hero:=nm.contains('_Hero_')
		var is_shade:=n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var mirror_only:=nm.contains('mirror')
		var layers_:int=n.layers
		var nn:=n.multimesh.instance_count
		if (hero && nm.ends_with('_l0')) or (not hero && nm.ends_with('_l2')):
			var id:=('hero_' if hero else 'grove_')+('momiji' if nm.contains('momiji') else 'kuromatsu')
			count[id]+=nn
		if not hero:expect(not mirror_only and not (nm.ends_with('_l0') or nm.ends_with('_l1')),'No high or mirror-only grove draw')
		if is_shade:shadow_count+=nn
		var tri:=triangle_count(n.multimesh.mesh)*nn
		var box:AABB=Transform3D(Basis(),n.position)*n.custom_aabb
		batches.append([box.get_center(),box.size*.5,tri,n.visibility_range_begin,n.visibility_range_end,layers_,is_shade,mirror_only,hero,n.multimesh.mesh.get_surface_count(),nm,nn])
	expect(count=={'hero_kuromatsu':1,'hero_momiji':5,'grove_kuromatsu':861,'grove_momiji':520},'Actual 1387 trees / 6 specimens')
	expect(shadow_count==1387,'One compact shadow instance per tree')
	var views=JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	expect(views is Dictionary && views.size()==11 && views.has('maple_crown'),'11 walking viewpoints include maple_crown')
	var results:={};var peak:=0
	for name_:String in views:
		var row:Array=views[name_];var start:=point(row[0])
		var report:={'main_candidates':0,'main_hero':0,'main_grove':0,'main_proxy':0,'main_surface_draw_candidates':0,'mirror_candidates':0,'shadow_single_72m_bound':0,'main_grove_distance_bands':{},'main_by_role':{},'terrain_potential_main_triangles':0,'terrain_potential_mirror_triangles':0,'terrain_potential_main_instances':0,'terrain_potential_mirror_instances':0}
		for mir:bool in [false,true]:
			var eye:=start
			if mir:eye.y=-eye.y
			var pp:=planes(row[1],mir)
			for b in batches:
				var c:Vector3=b[0];var e:Vector3=b[1];var tri:int=b[2]
				var dist:=c.distance_to(eye)
				if b[6]:
					if not mir && dist<b[4] && ((eye-c).abs()-e).max(Vector3.ZERO).length()<=72.0:report.shadow_single_72m_bound+=tri
					continue
				if mir && (int(b[5]) & 1) == 0:continue
				if dist<b[3] or (b[4]>0.0 && dist>b[4]):continue
				if not visible(c,e,eye,pp):continue
				if occlusion_diagnostic and not b[8] and terrain_potential(w,c,e,eye):
					if mir:
						report.terrain_potential_mirror_triangles+=tri
						report.terrain_potential_mirror_instances+=int(b[11])
					else:
						report.terrain_potential_main_triangles+=tri
						report.terrain_potential_main_instances+=int(b[11])
				if mir:report.mirror_candidates+=tri
				else:
					report.main_candidates+=tri
					if b[7]:report.main_proxy+=tri
					if b[8]:report.main_hero+=tri
					else:
						report.main_grove+=tri
						var distance_bin := '0-35m' if dist<35.0 else '35-65m' if dist<65.0 else '65-105m' if dist<105.0 else '105-165m' if dist<165.0 else '165m+'
						var dist_record: Dictionary=report.main_grove_distance_bands.get(distance_bin,{'triangles':0,'instances':0,'batches':0})
						dist_record.triangles+=tri
						dist_record.instances+=int(b[11])
						dist_record.batches+=1
						report.main_grove_distance_bands[distance_bin]=dist_record
					var role := ('hero_' if b[8] else 'grove_')+('momiji_' if str(b[10]).contains('momiji') else 'kuromatsu_')+('proxy' if b[7] else str(b[10]).get_slice('_l',1))
					report.main_by_role[role]=int(report.main_by_role.get(role,0))+tri
					report.main_surface_draw_candidates+=int(b[9])
		# Preserve the original test for all views: the single proposed art exception remains red until RTX review.
		var limit:=3000000
		report['main_candidate_limit']=limit;report['over_budget']=report.main_candidates>=limit
		report['main_plus_mirror_plus_single_shadow_bound']=report.main_candidates+report.mirror_candidates+report.shadow_single_72m_bound
		results[name_]=report;peak=maxi(peak,report.main_candidates)
		expect(report.main_candidates<limit,'%s: submitted tree candidates < %d'%[name_,limit])
	print('FUJI_STAND_BUDGET trees=',count,' batches=',batches.size(),' peak=',peak,' 11_views=',views.size(),' failed=',bad)
	var out={'method':'Geometry bounds + configured visibility ranges + 1920x1080 70 degree vertical FOV; counts before shader discard, not RTX, timing or occlusion. Shadow numbers are a single-radius upper bound, not cascade counts.','tree_instances':count,'instanced_batches':batches.size(),'peak_main_candidates':peak,'result':'HOLD – 3M exceeded' if bad else 'within configured geometry limits','viewpoints':results}
	if not outfile.is_empty():
		var f:=FileAccess.open(outfile,FileAccess.WRITE);expect(f!=null,'open report')
		if f:f.store_string(JSON.stringify(out,'\t')+'\n')
	w.free();quit(1 if bad else 0)
