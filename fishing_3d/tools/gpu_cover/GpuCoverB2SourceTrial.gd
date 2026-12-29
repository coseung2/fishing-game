extends SceneTree
## Synthetic headless source-role/ABI fixture only; no product meshes or asset writes.
const S := preload("res://tools/gpu_cover/GpuCoverB2Source.gd")
func _initialize(): call_deferred("_go")
func _mat(path:String,h:=2.0)->ShaderMaterial:
	var tex:=ImageTexture.create_from_image(Image.create(2,2,false,Image.FORMAT_RGBA8))
	tex.take_over_path(path)
	var m:=ShaderMaterial.new()
	m.shader=load("res://maps/photoreal/TreeScan.gdshader")
	m.set_shader_parameter("colour",tex)
	m.set_shader_parameter("piece_height",h)
	return m
func _mesh(m:Material)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.add_vertex(Vector3(-.5,0,0))
	st.add_vertex(Vector3(.5,0,0))
	st.add_vertex(Vector3(0,2,.5))
	var out:=st.commit()
	out.surface_set_material(0,m)
	return out
func _node(world:Node3D,mesh:ArrayMesh,poses:Array[Transform3D],label:String,b:float,e:float,layer:int,shadow:int,laid:bool=true)->MultiMeshInstance3D:
	var n:=MultiMeshInstance3D.new()
	n.name=label
	n.multimesh=MultiMesh.new()
	n.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	n.multimesh.mesh=mesh
	n.multimesh.instance_count=poses.size()
	for i in poses.size(): n.multimesh.set_instance_transform(i,poses[i])
	n.layers=layer
	n.cast_shadow=shadow
	n.visibility_range_begin=b
	n.visibility_range_end=e
	if laid:n.set_meta("laid",poses)
	world.add_child(n)
	return n
func _go():
	var world:=Node3D.new()
	root.add_child(world)
	var pose:=Transform3D(Basis(Vector3.UP,.3).scaled(Vector3(.9,1.0,.8)),Vector3(2,0,3))
	var poses:Array[Transform3D]=[pose,pose]
	var mats:Array[ShaderMaterial]=[]
	var meshes:Array[ArrayMesh]=[]
	for l in 3:
		var mat:=_mat("res://assets/photoreal/trees/pine_a_l%d_color.webp"%l)
		mats.append(mat)
		meshes.append(_mesh(mat))
	for family in 2:
		for l in 3:
			_node(world,meshes[l],poses,"ScanTree_pine_a_%d_0_0"%l,[0.,27.,92.][l],[27.,92.,0.][l],4,0)
		var sh:=_node(world,meshes[2],poses,"ScanTreeShade_pine_a_0_0",0,86,4,3)
		var sm:=mats[2].duplicate()
		sm.set_shader_parameter("gaps",.47)
		sh.material_override=sm
		var mr:=_node(world,meshes[2],poses,"ScanTreeMirror_pine_a_0_0",0,0,1,0)
		var mm:=mats[2].duplicate()
		mm.set_shader_parameter("mirror_only",true)
		mr.material_override=mm
	var fern:=_mat("res://assets/photoreal/understory/fern_02_color.webp")
	fern.set_shader_parameter("stiffness",2.2)
	fern.set_shader_parameter("bend",.4)
	var fm:=_mesh(fern)
	_node(world,fm,poses,"ScanCover_fern_0_0_0_0",0,13,1,0)
	_node(world,fm,poses,"ScanCover_fern_0_0_0_1",13,72,1,0,false)
	var captured:=S.collect(world)
	var rows:Array=captured.rows
	var ok:bool=rows.size()==8 and captured.source_instances==16
	print("B2_SOURCE rows=",rows.size()," instances=",captured.source_instances," coverage=",captured.coverage)
	if ok:
		ok=rows[0].source_bytes==rows[1].source_bytes and rows[1].source_bytes==rows[2].source_bytes and rows[0].family!=rows[3].family and rows[6].source_bytes==rows[7].source_bytes and rows[0].source_bytes.size()==96 and int(captured.coverage.selected_auto_named)>0
		var x=load("res://tools/gpu_cover/GpuCoverB2.gd").new()
		rows[0].view_mask=1;rows[0].route_lod=true;rows[0].lod_limits=Vector2(0,27)
		var a:PackedByteArray=x._encode_group(rows[0],0,0,0)
		ok=ok and a.size()==112 and a.decode_u32(8)==2 and a.decode_u32(12)==12 and is_equal_approx(a.decode_float(100),27.) and is_equal_approx(a.decode_float(104),1.)
		x.detach()
		world.queue_free()
		await process_frame
		print("B2_SOURCE_ROLE_ABI ",ok)
		quit(0 if ok else 1)
	else:
		world.queue_free()
		await process_frame
		quit(1)
