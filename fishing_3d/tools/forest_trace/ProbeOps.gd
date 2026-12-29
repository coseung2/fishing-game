extends RefCounted
## Standalone microbench on real bake arrays/poses and original mesh objects.
## This is NOT the full Cypress builder or actual GPU execution time.

static func measure_mesh_collision(shape: Array, make_body: Callable) -> Dictionary:
	var t := Time.get_ticks_usec()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shape)
	var mesh_us := Time.get_ticks_usec()-t
	t=Time.get_ticks_usec()
	var land:=MeshInstance3D.new()
	land.mesh=mesh
	var instance_us:=Time.get_ticks_usec()-t
	t=Time.get_ticks_usec()
	make_body.call(land,shape)
	var collision_us:=Time.get_ticks_usec()-t
	var body_nodes:=land.get_child_count()
	var points:PackedVector3Array=shape[Mesh.ARRAY_VERTEX]
	var indices:Variant=shape[Mesh.ARRAY_INDEX]
	var result:Dictionary={"mesh_create_us":mesh_us,"mesh_instance_us":instance_us,"collision_create_us":collision_us,"vertices":points.size(),"triangles":int((indices.size() if indices != null else points.size())/3),"collision_children":body_nodes}
	t=Time.get_ticks_usec()
	land.free()
	result["free_us"]=Time.get_ticks_usec()-t
	return result

## Godot TRANSFORM_3D row-major 3x4 layout. Same local pose rows as setter path.
static func pack_rows(poses: Array, centre: Vector3) -> PackedFloat32Array:
	var buffer:=PackedFloat32Array()
	buffer.resize(poses.size()*12)
	for j in poses.size():
		var p:Transform3D=poses[j]
		p.origin-=centre
		var b:=p.basis
		var o:=p.origin
		var i:=j*12
		buffer[i]=b.x.x;buffer[i+1]=b.y.x;buffer[i+2]=b.z.x;buffer[i+3]=o.x
		buffer[i+4]=b.x.y;buffer[i+5]=b.y.y;buffer[i+6]=b.z.y;buffer[i+7]=o.y
		buffer[i+8]=b.x.z;buffer[i+9]=b.y.z;buffer[i+10]=b.z.z;buffer[i+11]=o.z
	return buffer

## Exact CypressGround._batch tiling/variant/centre, limited to original base shore poses.
static func measure_mm(poses: Array, shapes: Array, bulk: bool) -> Dictionary:
	var result := {"poses":poses.size(),"cells":0,"batches":0,"lod_slots":0,"alloc_mesh_count_us":0,"transform_calls":0,"transform_loop_us":0,"pack_us":0,"set_buffer_us":0,"buffer_calls":0,"buffer_bytes":0,"node_new_us":0,"node_multimesh_assign_us":0,"attach_us":0,"free_us":0,"bulk":bulk}
	var holder:=Node3D.new()
	var t:=Time.get_ticks_usec()
	var cells:={}
	for v:Transform3D in poses:
		var tx:=floori(v.origin.x/10.)
		var tz:=floori(v.origin.z/10.)
		var variant:=posmod(tx*139+tz*37+floori(tx*.37+tz*.73),shapes.size())
		var k:=Vector3i(tx,variant,tz)
		if not cells.has(k): cells[k]=[]
		cells[k].append(v)
	result["partition_us"]=Time.get_ticks_usec()-t
	result["cells"]=cells.size()
	for k:Vector3i in cells:
		var poses_:Array=cells[k]
		var centre:=Vector3.ZERO
		for v:Transform3D in poses_: centre+=v.origin
		centre/=float(poses_.size())
		var buffer:=PackedFloat32Array()
		if bulk:
			t=Time.get_ticks_usec()
			buffer=pack_rows(poses_,centre)
			result.pack_us+=Time.get_ticks_usec()-t
		for l in 3:
			t=Time.get_ticks_usec()
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=shapes[k.y][l]
			mm.instance_count=poses_.size()
			result.alloc_mesh_count_us+=Time.get_ticks_usec()-t
			if bulk:
				t=Time.get_ticks_usec()
				mm.buffer=buffer
				result.set_buffer_us+=Time.get_ticks_usec()-t
				result.buffer_calls+=1
				result.buffer_bytes+=buffer.size()*4
			else:
				t=Time.get_ticks_usec()
				for j in poses_.size():
					var p:Transform3D=poses_[j]
					p.origin-=centre
					mm.set_instance_transform(j,p)
				result.transform_loop_us+=Time.get_ticks_usec()-t
				result.transform_calls+=poses_.size()
			t=Time.get_ticks_usec()
			var node:=MultiMeshInstance3D.new()
			result.node_new_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			node.multimesh=mm
			result.node_multimesh_assign_us+=Time.get_ticks_usec()-t
			node.position=centre
			t=Time.get_ticks_usec()
			holder.add_child(node)
			result.attach_us+=Time.get_ticks_usec()-t
			result.batches+=1
			result.lod_slots+=poses_.size()
	t=Time.get_ticks_usec()
	holder.free()
	result.free_us=Time.get_ticks_usec()-t
	return result
