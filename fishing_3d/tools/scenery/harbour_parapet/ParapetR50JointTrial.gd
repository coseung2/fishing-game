extends SceneTree
## R50: actual imported geometry and the existing seed-13 placement report.
## Headless ray checks, not a Windows Forward+ scene or gameplay test.
const Model=preload("res://maps/photoreal/harbour/HarbourParapet.gd")
const Harbour=preload("res://maps/photoreal/Harbour.gd")
const Wear=preload("res://maps/photoreal/harbour/HarbourConcreteWear.gd")
const Mesher=preload("res://assets/AquariumMeshes.gd")
const AT:=Vector3(-2.25,1.7,0)
const OLD_TRIS:={"cast_joint":[4496,1138],"spall_rebar":[4784,998],"drain_stain":[3200,1450],"mortar_patch":[2918,1724],"marine_band":[4994,1118],"mixed_weather":[5558,1822]}
var checks:=0
var failures:=0
var rays:=0
var min_crack:=INF
var max_crack:=0.
var crack_count:=0
var min_width:=INF
var max_width:=0.
var min_depth:=INF
var max_depth:=0.
var step_max:=0.
var profile_count:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=25:printerr(msg)
func section(mesh:Mesh, pose:Transform3D,z:float)->PackedVector3Array:
	var raw:=mesh.get_faces();var out:=PackedVector3Array()
	for i in range(0,raw.size(),3):
		var a:=pose*raw[i];var b:=pose*raw[i+1];var c:=pose*raw[i+2]
		if minf(a.z,minf(b.z,c.z))<=z+.165 and maxf(a.z,maxf(b.z,c.z))>=z-.165:out.append_array(PackedVector3Array([a,b,c]))
	return out
func hit(faces:PackedVector3Array,at:Vector3,dir:Vector3)->float:
	rays+=1
	var t:=INF
	for i in range(0,faces.size(),3):
		var h:Variant=Geometry3D.ray_intersects_triangle(at,dir,faces[i],faces[i+1],faces[i+2])
		if h!=null:t=minf(t,at.distance_to(h))
	return t
func local_faces(asset:Dictionary)->PackedVector3Array:
	var a:=PackedVector3Array()
	var part=asset.parts.concrete
	for j:int in part.indices:a.append(part.vertices[j])
	return a
func near_local(a:PackedVector3Array,y:float,z:float)->PackedVector3Array:
	var f:=PackedVector3Array()
	for j in range(0,a.size(),3):
		if minf(a[j].z,minf(a[j+1].z,a[j+2].z))>z+.05 or maxf(a[j].z,maxf(a[j+1].z,a[j+2].z))<z-.05:continue
		if minf(a[j].y,minf(a[j+1].y,a[j+2].y))>y+.001 or maxf(a[j].y,maxf(a[j+1].y,a[j+2].y))<y-.001:continue
		f.append_array(PackedVector3Array([a[j],a[j+1],a[j+2]]))
	return f
func validate_assets()->bool:
	var metrics:Variant=JSON.parse_string(FileAccess.get_file_as_string(Model.ROOT+"asset_metrics.json"))
	if not metrics is Dictionary:return false
	for id:String in Model.IDS:
		for i in 2:
			var lod:="near" if i==0 else "far"
			var a:=Model.geometry(id,lod)
			if a.is_empty():ck(false,id+" import invalid");return false
			var t:int=a.triangles
			ck(t>0 and t<=mini(6000,floori(float(OLD_TRIS[id][i])*1.3)),id+" actual triangle exceeds old*1.3")
			ck(a.parts.size()<=3 and a.parts.has("concrete"),id+" material count/role")
			var parts:=local_faces(a)
			for crack:Dictionary in metrics.variants[id][lod].cracks:
				for p:Dictionary in crack.probes:
					var side:=float(p.side)
					var y:=float(p.y);var z:=float(p.z);var shz:=float(p.shoulder_z)
					var f:=near_local(parts,y,z)
					var dir:=Vector3(-side,0,0)
					var center:=hit(f,Vector3(side*.70,y,z),dir)
					var shoulder:=hit(f,Vector3(side*.70,y,shz),dir)
					var d:=center-shoulder
					crack_count+=1
					ck(is_finite(center) and is_finite(shoulder) and d>.004,id+" actual crack not recessed")
					ck(absf(center-(.70-absf(float(p.center_x))))<.0025,id+" genuine crack centre depth differs from authored geometry")
					min_crack=minf(min_crack,d);max_crack=maxf(max_crack,d)
			print("ASSET ",id,"_",lod," triangles=",t," old=",OLD_TRIS[id][i]," surfaces=",a.parts.size())
	return true
func profile(faces:PackedVector3Array,z:float,axis:int,p:float)->Array:
	var origin:=Vector3(p,3.6,z) if axis==0 else Vector3(-3.1 if axis==1 else -1.4,p,z)
	var dir:=Vector3.DOWN if axis==0 else Vector3.RIGHT if axis==1 else Vector3.LEFT
	var left:=origin;left.z-=.10
	var right:=origin;right.z+=.10
	var l:=hit(faces,left,dir);var r:=hit(faces,right,dir)
	var ref:=maxf(l,r)
	var peak:=hit(faces,origin,dir)-ref
	var low:=INF;var high:=-INF
	for j in range(-45,46):
		var q:=origin;q.z+=j*.001
		var d:=hit(faces,q,dir)
		if d>ref+.012:
			low=minf(low,float(j));high=maxf(high,float(j))
	var width:=high-low+1 if is_finite(low) else 0.
	var delta:=absf(l-r)
	profile_count+=1
	ck(is_finite(peak) and peak>=.042 and peak<=.058,"physical backing depth outside 42–58mm")
	ck(width>=15 and width<=20,"physical groove opening outside 15–20mm")
	if axis==0:
		ck(delta<.002,"central top line discontinuity")
		ck(absf(l-.38)<.002 and absf(r-.38)<.002,"central crest not at existing y=3.22")
		step_max=maxf(step_max,delta)
	min_width=minf(min_width,width);max_width=maxf(max_width,width)
	min_depth=minf(min_depth,peak);max_depth=maxf(max_depth,peak)
	return [delta*1000.,peak*1000.,width]
func verify_mounts(world:Node3D,b:Array)->void:
	var before:Variant=null
	if FileAccess.file_exists("res://legacy_mounts.json"):before=JSON.parse_string(FileAccess.get_file_as_string("res://legacy_mounts.json"))
	for lod in 2:
		var key:="near" if lod==0 else "far"
		var a:=PackedVector3Array()
		for i in b.size():
			var n:=world.get_child(i*2+lod) as MeshInstance3D
			for v in n.mesh.get_faces():a.append(n.transform*v)
		var idx:=0;var max_delta:=0.;var max_nominal:=0.
		for z:float in [24.,8.,-8.,-24.,-40.,-9.]:
			var y:=3.10 if z==-9. else 2.86
			for dz:float in [-.10,0.,.10]:
				for dy:float in [-.045,0.,.045]:
					var p:=Vector3(-1.40,y+dy,z+dz)
					var best:=INF
					for j in range(0,a.size(),3):
						if minf(a[j].z,minf(a[j+1].z,a[j+2].z))>p.z or maxf(a[j].z,maxf(a[j+1].z,a[j+2].z))<p.z:continue
						var q:Variant=Geometry3D.ray_intersects_triangle(p,Vector3.LEFT,a[j],a[j+1],a[j+2])
						if q!=null:best=minf(best,p.distance_to(q))
					ck(is_finite(best) and absf(best-.39)<.018,"lamp/buoy free mounting strip or silhouette changed")
					if before!=null:
						var prev:float=before[key][idx]
						var delta:=absf(best-prev)
						max_delta=maxf(max_delta,delta)
						ck(prev>=0 and delta<.025,"actual pinned GLB mounting support moved >25mm")
					max_nominal=maxf(max_nominal,absf(best-.39))
					idx+=1
		print("MOUNTS ",key," probes=",idx," old_glb_delta_mm=",max_delta*1000.," nominal_delta_mm=",max_nominal*1000.)

func run()->void:
	if not validate_assets():quit(1);return
	var t:=Mesher.surface();var report:Dictionary={"blocks":[],"fillers":[]}
	Harbour.cast(t,AT,.92,1.52,-58.,34.6,7.5,13,.06,true,report)
	var b:Array=report.blocks
	var raw:=b.duplicate(true)
	var world:=Node3D.new();root.add_child(world)
	if not Model.place(world,b,Harbour.cast_concrete(Color("6a6862"),.38)):quit(1);return
	ck(b==raw,"structural source reports mutated")
	ck(world.get_child_count()==26,"exact 13 near/far pairs")
	ck(world.find_children("*","CollisionObject3D",true,false).is_empty(),"added collision object")
	var fills:=Mesher.surface()
	for i in range(1,b.size()):
		var back:=Wear.joint_fill(fills,Vector3(AT.x,AT.y+.76,float(b[i].start)),Model.BACKER_WIDTH,Model.BACKER_HEIGHT,Model.render_pose(b[i-1]),Model.render_pose(b[i]))
		ck(back.ok,"recessed groove backer refused")
	var filler_mesh:=Mesher.finish(fills)
	var stats:Dictionary=world.get_meta("solbaram_parapet_models")
	for i in b.size():
		var old:Transform3D=b[i].pose
		var v:=Model.render_pose(b[i])
		var sz:=Model.render_size(b[i])
		ck(v.origin.z==old.origin.z and v.basis==Basis.IDENTITY,"structural z or axis changed")
		ck(absf(v.origin.x-AT.x)<.001 and absf(v.origin.y-2.46)<.001,"visual alignment moved off old datum")
		ck(absf(sz.z-float(b[i].nominal)+.018)<.00001,"actual nominal opening length")
		ck(stats.blocks[i].pose==old and stats.blocks[i].size==b[i].size and stats.blocks[i].gap==b[i].gap,"raw report changed")
		for lod in 2:
			var n:=world.get_child(i*2+lod) as MeshInstance3D
			ck(n.transform==v*Transform3D(Basis.IDENTITY,Vector3(0,-.76,0)),"node transform incorrect")
			var fb:=Model.NEAR_DISTANCE+Model.LOD_CLEAR
			ck(n.layers&8!=0 and n.visibility_range_begin==(fb if lod==1 else 0.) and n.visibility_range_end==(fb if lod==0 else 0.),"lamp layer or LOD changed")
			ck(n.visibility_range_begin_margin==(Model.LOD_FADE if lod==1 else 0.) and n.visibility_range_end_margin==(Model.LOD_FADE if lod==0 else 0.),"LOD fade changed")
			ck(n.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,"LOD fade mode")
	for i in range(1,b.size()):
		var z:=float(b[i].start)
		for lod in 2:
			var n0:=world.get_child((i-1)*2+lod) as MeshInstance3D
			var n1:=world.get_child(i*2+lod) as MeshInstance3D
			var faces:=section(n0.mesh,n0.transform,z)
			faces.append_array(section(n1.mesh,n1.transform,z))
			faces.append_array(section(filler_mesh,Transform3D.IDENTITY,z))
			var row:=[]
			for x:float in [AT.x-.25,AT.x,AT.x+.25]:row.append(profile(faces,z,0,x))
			for axis in [1,2]:row.append(profile(faces,z,axis,2.46))
			print("JOINT ",i," ", "near" if lod==0 else "far"," [step,depth,width] mm ",row)
	verify_mounts(world,b)
	print("R50_TRIAL profiles=",profile_count," width_mm=",min_width,"..",max_width," backing_depth_mm=",min_depth*1000.,"..",max_depth*1000.," top_step_mm=",step_max*1000.," crack_probes=",crack_count," crack_depth_mm=",min_crack*1000.,"..",max_crack*1000.," rays=",rays," checks=",checks," failures=",failures)
	world.queue_free()
	quit(1 if failures else 0)
