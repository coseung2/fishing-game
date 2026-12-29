extends "res://tools/CheckedTree.gd"
## CI: (?m)^UpperHelmTrial: [1-9]\d* checks, 0 failures
const Helm=preload("res://maps/photoreal/UpperHelm.gd")
var failures:=0
var checks:=0
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func _initialize():
	var boat:=Node3D.new()
	root.add_child(boat)
	var origin:=Vector3(5,4,-9)
	var helm:=Helm.build(boat,origin,1.2)
	var a:=Helm.get_anchors(origin,1.2)
	check(helm.position.is_equal_approx(origin),"Origin placement")
	check(Helm.ROOT_DEFAULT.is_equal_approx(Vector3(0,3.365,2.62)),"ca1da320 roof origin")
	var platform:=helm.get_node("MouldedNonSlipPlatform") as MeshInstance3D
	var bounds:=platform.position+platform.mesh.get_aabb().position
	var far:=bounds+platform.mesh.get_aabb().size
	check(bounds.x>=-1.53 and far.x<=1.53 and bounds.z>=-2.14 and far.z<=2.14,"Platform inside actual roof")
	check(is_equal_approx(bounds.y,0.0) and is_equal_approx(far.y,Helm.STAND.y),"No gap to roof, foot on top")
	check(Helm.LADDER_FOOT_XZ.x<-.60 and Helm.LADDER_FOOT_XZ.y+Helm.ROOT_DEFAULT.z>4.84,"Aft ladder beyond cabin eave")
	check(is_equal_approx(a.ladder_foot.y,1.2),"Deck anchor")
	check(is_equal_approx(a.eye.y-a.stand.y,1.62),"Eye anchor")
	var paths:=["Wheel","ThrottleLever","SpeedGauge/Needle","RPMGauge/Needle","Compass/Needle"]
	for path in paths:
		check(helm.has_node(path),"Missing "+path)
	var speed:=helm.get_node("SpeedGauge/Needle") as Node3D
	var rpm:=helm.get_node("RPMGauge/Needle") as Node3D
	var old_rpm:=rpm.rotation
	speed.rotation.z+=.6
	check(rpm.rotation.is_equal_approx(old_rpm),"Independent needles")
	check(helm.get_node("Wheel").position.is_equal_approx(Helm.WHEEL_PIVOT),"Wheel axis position")
	check(helm.get_node("ThrottleLever").position.is_equal_approx(Helm.THROTTLE_PIVOT),"Throttle axis position")
	var pending:Array=[helm]
	var meshes:=0
	var tris:=0
	while not pending.is_empty():
		var n:Node=pending.pop_back()
		check(not n is CollisionObject3D,"Visual only")
		pending.append_array(n.get_children())
		if n is MeshInstance3D:
			meshes+=1
			var m:Mesh=n.mesh
			check(m!=null,"Mesh exists")
			var mat:=n.material_override as StandardMaterial3D
			check(mat!=null and mat.normal_enabled and mat.normal_texture!=null and mat.roughness_texture!=null and mat.albedo_texture!=null,"PBR material "+str(n.name))
			for i in m.get_surface_count():
				var arr:=m.surface_get_arrays(i)
				var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
				var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
				tris+=int(idx.size()/3.0) if not idx.is_empty() else int(vs.size()/3.0)
				var finite:=true
				for v in vs: finite=finite and v.is_finite()
				check(finite,"Finite vertices "+str(n.name))
	check(meshes>70 and tris<150000,"Geometry budget")
	print("UpperHelmTrial: ",checks," checks, ",failures," failures; ",meshes," meshes; ",tris," tris")
	boat.queue_free()
	await process_frame
	quit(1 if failures else 0)
