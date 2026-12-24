extends SceneTree
## Real scanned map tree pose/AABB test; CPU pre-discard submission bound,
## not GPU timing. Compare exact old geometry at same registered transforms.
const Trees=preload("res://maps/photoreal/CasimbuTrees.gd")
const Roots=preload("res://maps/photoreal/CasimbuRootBase.gd")
var baseline_cache: Dictionary={}
func old_wood(variant:int,tall:bool,lod:int)->ArrayMesh:
	var key:=Vector3i(variant,int(tall),lod)
	if baseline_cache.has(key):return baseline_cache[key]
	var st:=Trees._new_surface()
	var pattern:=Trees._pattern(variant,tall)
	var source:PackedVector3Array=pattern.spine
	var center:=PackedVector3Array([source[0],source[0]+Vector3.UP*.012,source[0]+Vector3.UP*.028,source[0]+Vector3.UP*.058])
	var radii:Array=[.023,.021,.016,.0135] if tall else [.019,.016,.013,.0115]
	for j in range(1,source.size()):
		center.append(source[j]);radii.append(lerpf(.012 if tall else .0105,.0012,pow(float(j)/11.,.85)))
	var sides:int=[16,12,8,6][lod]
	Trees._tube(st,center,radii,sides,variant,true)
	for b in pattern.branches:
		if b.detail==1 and lod>=2:continue
		Trees._tube(st,b.path,b.radii,maxi(4,floori(sides*.5)),variant+b.path.size())
	var m:=Trees._finish(st)
	baseline_cache[key]=m
	return m
func triangles(m:ArrayMesh)->int:
	return int(m.surface_get_array_index_len(0)/3)
func box(poses:Array,origin:Vector3,aabb:AABB)->AABB:
	var r:=AABB()
	for i in poses.size():
		var tr:Transform3D=poses[i]
		var q:=Transform3D(tr.basis,tr.origin+origin)*aabb
		r=q if i==0 else r.merge(q)
	return r
func planes(euler:Array)->Array:
	var pitch:=deg_to_rad(float(euler[0]))
	var yaw:=deg_to_rad(float(euler[1]))
	var fw:=Vector3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
	var side:=Vector3(cos(yaw),0,-sin(yaw))
	var up:=side.cross(fw)
	var h:=tan(deg_to_rad(35.0))
	return [fw,fw*h*16./9.+side,fw*h*16./9.-side,fw*h+up,fw*h-up]
func visible(b:AABB,eye:Vector3,ps:Array)->bool:
	var c:=b.get_center()
	var e:=b.size*.5
	for p:Vector3 in ps:
		if p.dot(c-eye)+p.abs().dot(e)<0.:return false
	return true
func in_range(distance:float,lod:int)->bool:
	var begin:float=Trees.DISTANCES[lod]
	var end:float=Trees.DISTANCES[lod+1]
	return distance>=begin and (end<=0. or distance<end)
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var w=load("res://maps/CasimbuRiffle.gd").new()
	w.set("place_id","casimbu_riffle")
	w.scanned=true
	w.enable_private_construction_rng()
	w.make()
	var actual_terrain=w.get("_outer_ridges")
	var batches:=[]
	var roots_count:=0
	var root_tips:=0
	var floating_tips:=0
	var tip_worst:=-INF
	var seat_error:=0.
	var same_branch_triangles:=0
	var branch_errors:=0
	for child in w.get_children():
		if not child is MultiMeshInstance3D or not str(child.name).begins_with("CasimbuGallery_") or int(child.get_meta("tree_wood_lod",-1))!=0:continue
		var n:=child as MultiMeshInstance3D
		var poses:Array=n.get_meta("tree_poses")
		var variant:int=n.get_meta("tree_variant")
		var tall:bool=n.get_meta("tree_tall")
		roots_count+=poses.size()
		for p:Transform3D in poses:
			var at:=p.origin+n.position
			var support:=float(actual_terrain.support_y(w,at.x,at.z)) if actual_terrain!=null else float(w.height(at.x,at.z))
			seat_error=maxf(seat_error,absf(at.y+.4-support))
		for lod in 4:
			var new:=Trees._wood(variant,tall,lod)
			var old:=old_wood(variant,tall,lod)
			var sides:int=[16,12,8,6][lod]
			var trunk_faces:=sides*30
			var added:=triangles(new)-triangles(old)
			var before:=old.surface_get_arrays(0)
			var after:=new.surface_get_arrays(0)
			for i in range(trunk_faces*3,before[Mesh.ARRAY_INDEX].size()):
				var p0:Vector3=before[Mesh.ARRAY_VERTEX][before[Mesh.ARRAY_INDEX][i]]
				var p1:Vector3=after[Mesh.ARRAY_VERTEX][after[Mesh.ARRAY_INDEX][i+added*3]]
				if p0.distance_to(p1)>1.e-7:branch_errors+=1
				else:same_branch_triangles+=1
			batches.append([box(poses,n.position,old.get_aabb()),box(poses,n.position,new.get_aabb()),n.position,lod,triangles(old)*poses.size(),triangles(new)*poses.size()])
	var rooted_poses:=0
	var checked_contacts:=0
	var floating_contacts:=0
	var worst_contact:=-INF
	for child in w.get_children():
		if not child is MultiMeshInstance3D or not str(child.name).begins_with("CasimbuButtress_") or int(child.get_meta("root_lod",-1))!=0:continue
		var n:=child as MultiMeshInstance3D
		var poses:Array=n.get_meta("root_poses")
		var variant:int=n.get_meta("root_variant")
		var tall:bool=n.get_meta("root_tall")
		rooted_poses+=poses.size()
		var m0:ArrayMesh=n.multimesh.mesh
		var data:=m0.surface_get_arrays(0)
		var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
		var tips:=PackedVector3Array()
		for k in Roots.count(variant,tall):
			var f1:=(k+1)*100
			tips.append(verts[idx[(f1-10)*3]])
		var samples:=Roots.support_samples(variant,tall)
		for p:Transform3D in poses:
			for tip in tips:
				var wp:=p*tip+n.position
				var h:=Roots.support_height(w,wp.x,wp.z)
				var delta:=wp.y-h
				root_tips+=1
				tip_worst=maxf(tip_worst,delta)
				if delta>.01:floating_tips+=1
			for sample in samples:
				var wp:=p*sample+n.position
				var delta:=wp.y-Roots.support_height(w,wp.x,wp.z)
				checked_contacts+=1
				worst_contact=maxf(worst_contact,delta)
				if delta>.0:floating_contacts+=1
		for lod in 4:
			var new:=Roots.mesh(variant,tall,lod)
			var newbox:=box(poses,n.position,new.get_aabb())
			batches.append([newbox,newbox,n.position,lod,0,triangles(new)*poses.size()])
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenery/look/views/casimbu_riffle.json"))
	var result:={}
	var peak_before:=0
	var peak_after:=0
	for name:String in views:
		var v:Array=views[name]
		var eye:=Vector3(v[0][0],v[0][1],v[0][2])
		if v.size()>2:eye.y=w.drawn_height(eye.x,eye.z)+1.62
		var ps:=planes(v[1])
		var a:=0
		var b:=0
		for entry in batches:
			var oldbox:AABB=entry[0]
			var newbox:AABB=entry[1]
			var pivot:Vector3=entry[2]
			var lod:int=entry[3]
			# Conservative union of pivot and actual AABB centre distance.
			if (in_range(pivot.distance_to(eye),lod) or in_range(oldbox.get_center().distance_to(eye),lod)) and visible(oldbox,eye,ps):a+=int(entry[4])
			if (in_range(pivot.distance_to(eye),lod) or in_range(newbox.get_center().distance_to(eye),lod)) and visible(newbox,eye,ps):b+=int(entry[5])
		peak_before=maxi(peak_before,a);peak_after=maxi(peak_after,b)
		result[name]={"old":a,"new":b,"added":b-a,"pct":100.*float(b-a)/maxf(1.,a)}
	var report:={"actual_roots":roots_count,"eligible_rooted_trees":rooted_poses,"lower_ring_contacts":checked_contacts,"floating_contacts":floating_contacts,"max_contact_above_terrain_m":worst_contact,"batches":batches.size(),"tip_checks":root_tips,"floating_tips":floating_tips,"max_tip_above_terrain_m":tip_worst,"max_trunk_seat_error_m":seat_error,"same_branch_indexed_vertices":same_branch_triangles,"branch_errors":branch_errors,"peak_old":peak_before,"peak_new":peak_after,"views":result}
	print("ROOT_STAND_JSON ",JSON.stringify(report))
	print("ROOT_STAND actual_roots=",roots_count," floating_tips=",floating_tips," tip_worst=",tip_worst," branch_errors=",branch_errors," peak ",peak_before," -> ",peak_after)
	w.free()
	quit(1 if floating_tips>0 or floating_contacts>0 or branch_errors>0 else 0)
