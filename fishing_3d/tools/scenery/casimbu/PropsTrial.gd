extends SceneTree
const Props=preload("res://maps/photoreal/CasimbuProps.gd")

class MockMap extends Node3D:
	var solids:Array=[]
	func height(x:float,z:float)->float:
		return .02*x-.01*z
	func solid(p:Vector3,size:Vector3)->void:
		solids.append([p,size])

func _initialize()->void:
	var map=MockMap.new()
	var canoe=Node3D.new()
	map.add_child(canoe)
	Props.shelf(map,canoe)
	Props.camp(map,canoe,-24.0,.9,6.0)
	var failed:int=0
	var checks:int=0
	checks+=1
	if map.solids.size()!=4: failed+=1
	for i in map.solids.size():
		var s:Array=map.solids[i]
		var p:=Vector3(-26.0 if i%2==0 else -22.0,.9+(2.3 if i%2==0 else 1.8)*.5,4.4 if i<2 else 7.6)
		checks+=2
		if p.distance_to(s[0])>1e-5: failed+=1
		if s[1].distance_to(Vector3(.09,2.3 if i%2==0 else 1.8,.09))>1e-5: failed+=1
	var meshes:int=0
	var triangles:int=0
	var nodes:Array=[map]
	while not nodes.is_empty():
		var n:Node=nodes.pop_back()
		nodes.append_array(n.get_children())
		if not n is MeshInstance3D: continue
		meshes+=1
		checks+=1
		if n.material_override==null: failed+=1
		for j in n.mesh.get_surface_count():
			var ar:Array=n.mesh.surface_get_arrays(j)
			var vs:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
			var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			var count:int=ids.size() if not ids.is_empty() else vs.size()
			for k in range(0,count,3):
				var a:Vector3=vs[ids[k] if not ids.is_empty() else k]
				var b:Vector3=vs[ids[k+1] if not ids.is_empty() else k+1]
				var c:Vector3=vs[ids[k+2] if not ids.is_empty() else k+2]
				triangles+=1
				checks+=1
				if not a.is_finite() or not b.is_finite() or not c.is_finite(): failed+=1
			if n.material_override is StandardMaterial3D:
				var m:StandardMaterial3D=n.material_override
				checks+=3
				if not m.albedo_texture: failed+=1
				if not m.normal_enabled or not m.normal_texture: failed+=1
				if not m.ao_enabled or not m.roughness_texture: failed+=1
	print("CASIMBU_PROPS meshes=",meshes," triangles=",triangles," checks=",checks," failures=",failed)
	map.free()
	quit(1 if failed else 0)
