extends SceneTree
const M=preload('res://maps/photoreal/MistTreeBudget.gd')
func _initialize():
	var rng:=RandomNumberGenerator.new()
	rng.seed=70421
	var world:=Node3D.new()
	var meshes:=[]
	for i in 4:
		var mesh:=BoxMesh.new()
		mesh.size=Vector3(3.8+i*.12,10.0+i*.08,3.6+i*.10)
		meshes.append(mesh)
	var checks:=0
	var failures:=0
	for tiles in 24:
		var buffer:=PackedFloat32Array()
		for i in (3+tiles):
			var b:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(rng.randf_range(.1,1.7),rng.randf_range(.1,1.9),rng.randf_range(.1,1.7)))
			var o:=Vector3(rng.randf_range(-9.999,9.999),rng.randf_range(-12,12),rng.randf_range(-9.999,9.999))
			buffer.append_array([b.x.x,b.y.x,b.z.x,o.x,b.x.y,b.y.y,b.z.y,o.y,b.x.z,b.y.z,b.z.z,o.z])
		var count:=buffer.size()/12
		checks+=1
		if not M.valid(buffer,count):failures+=1
		var parts:=M.partition(buffer)
		var union:=[]
		for part in parts.values():
			var sub:PackedFloat32Array=part
			for i in sub.size()/12:union.append(sub.slice(12*i,12*(i+1)))
		checks+=1
		if union.size()!=count or parts.size()>4:failures+=1
		for i in count:
			checks+=1
			if union.count(buffer.slice(12*i,12*(i+1)))!=1:failures+=1
		for p in parts.values():
			var box:=M.envelope(meshes,p)
			var near_end:=M.near_end(box,p)
			for i in p.size()/12:
				var t:=M.transform_at(p,i)
				# Actual AABB encloses every existing LOD; no lost crown bounds.
				for mesh:Mesh in meshes:
					var b:=t*mesh.get_aabb()
					checks+=1
					if not box.grow(.001).encloses(b):failures+=1
				for step in 16:
					var dir:=Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
					var eye:=t.origin+dir*M.NEAR_ROOT
					checks+=1
					if eye.distance_to(box.get_center())>near_end:failures+=1
		var nodes:=[]
		for level in 3:
			var node:=MultiMeshInstance3D.new()
			node.name='ScanTree_test_a_%d_%d_0'%[level,tiles]
			node.layers=4
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.position=Vector3(tiles*20,1,0)
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=meshes[level]
			mm.instance_count=count
			mm.buffer=buffer
			node.multimesh=mm
			world.add_child(node)
			nodes.append(node)
		var before:=world.get_child_count()
		var made:=M.rebuild_eye(world,nodes,meshes,buffer)
		checks+=1
		if made!=parts.size()*4 or world.get_child_count()!=before-3+made:failures+=1
		var tier_counts:=[0,0,0,0]
		for n in world.get_children():
			if not n.has_meta('mist_tree_budget'):continue
			var meta:Dictionary=n.get_meta('mist_tree_budget')
			if not str(meta.source).ends_with('_%d_0'%tiles):continue
			var level:=meshes.find(n.multimesh.mesh)
			tier_counts[level]+=n.multimesh.instance_count
			checks+=1
			if n.layers!=4 or n.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or n.position!=Vector3(tiles*20,1,0):failures+=1
			checks+=1
			if n.multimesh.custom_aabb.size==Vector3.ZERO:failures+=1
		checks+=1
		if tier_counts!=[count,count,count,count]:failures+=1
	checks+=2
	if M.valid(PackedFloat32Array(),1):failures+=1
	if M.valid(PackedFloat32Array([0,0,0,0,0,0,0,0,0,0,0,0]),1):failures+=1
	print('MIST STATIC TREE BUDGET checks=',checks,' fails=',failures)
	world.free()
	quit(1 if failures else 0)
