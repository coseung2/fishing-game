extends SceneTree
## Synthetic geometry and poses only, proves row/count semantics and callable
## boundary, not RTX performance. This is never a substitute for real payload.
const Ops:=preload("ProbeOps.gd")
func _initialize()->void:
	var shape:=[]
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.FORWARD])
	var ground:=Ops.measure_mesh_collision(shape,func(land,arrays):
		var solid:=ConcavePolygonShape3D.new()
		solid.set_faces(arrays[Mesh.ARRAY_VERTEX])
		var body:=StaticBody3D.new()
		var one:=CollisionShape3D.new()
		one.shape=solid
		body.add_child(one)
		land.add_child(body))
	assert(ground.triangles==1 and ground.collision_children==1)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shape)
	var poses:=[Transform3D(Basis.from_euler(Vector3(.1,.2,.3)).scaled(Vector3(2.,3.,4.)),Vector3(1.,2.,3.)),Transform3D(Basis.IDENTITY,Vector3(4.,5.,6.)),Transform3D(Basis.from_euler(Vector3(.4,.5,.6)),Vector3(15.,2.,3.))]
	var centre:=Vector3(1.,3.,2.)
	var rows:=Ops.pack_rows(poses,centre)
	for i in poses.size():
		var j:=i*12
		var b:=Basis(Vector3(rows[j],rows[j+4],rows[j+8]),Vector3(rows[j+1],rows[j+5],rows[j+9]),Vector3(rows[j+2],rows[j+6],rows[j+10]))
		var recovered:=Transform3D(b,Vector3(rows[j+3],rows[j+7],rows[j+11]))
		var expected:Transform3D=poses[i]
		expected.origin-=centre
		assert(recovered.is_equal_approx(expected))
	var a:=Ops.measure_mm(poses,[[mesh,mesh,mesh]],false)
	var b:=Ops.measure_mm(poses,[[mesh,mesh,mesh]],true)
	assert(a.poses==3 and a.cells==2 and a.batches==6 and a.lod_slots==9)
	assert(a.transform_calls==9 and a.buffer_calls==0)
	assert(b.poses==3 and b.cells==2 and b.batches==6 and b.lod_slots==9)
	assert(b.transform_calls==0 and b.buffer_calls==6 and b.buffer_bytes==432)
	print("CYPRESS_PROBE_FIXTURE_PASS packed_rows=3 setters=9 bulk_calls=6 bytes=432")
	quit()
