extends SceneTree
## B3 source-only fixture: exact #415 role relationships and original state.
const S := preload("res://tools/gpu_cover/GpuCoverB3Source.gd")
var textures: Dictionary={}
var checks:=0
var failures:=0

func _initialize(): call_deferred("_go")

func _check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _mat(path: String) -> ShaderMaterial:
	if not textures.has(path):
		var tex:=ImageTexture.create_from_image(Image.create(2,2,false,Image.FORMAT_RGBA8))
		tex.take_over_path(path)
		textures[path]=tex
	var m:=ShaderMaterial.new()
	m.shader=load("res://maps/photoreal/TreeScan.gdshader")
	m.set_shader_parameter("colour",textures[path])
	m.set_shader_parameter("piece_height",2.0)
	return m

func _mesh(m: Material) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.add_vertex(Vector3(-.5,0,0))
	st.add_vertex(Vector3(.5,0,0))
	st.add_vertex(Vector3(0,2,.5))
	var out:=st.commit()
	out.surface_set_material(0,m)
	return out

func _node(world: Node3D,mesh: ArrayMesh,poses: Array[Transform3D],label: String,b: float,e: float,layer: int,shadow: int,at: Vector3,laid:=true) -> MultiMeshInstance3D:
	var n:=MultiMeshInstance3D.new()
	n.name=label
	n.multimesh=MultiMesh.new()
	n.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	n.multimesh.mesh=mesh
	n.multimesh.instance_count=poses.size()
	for i in poses.size(): n.multimesh.set_instance_transform(i,poses[i])
	n.layers=layer
	n.cast_shadow=shadow
	n.position=at
	n.visibility_range_begin=b
	n.visibility_range_end=e
	if laid: n.set_meta("laid",poses)
	world.add_child(n)
	return n

func _family(world: Node3D, meshes: Array[ArrayMesh], old: ArrayMesh, poses: Array[Transform3D], at: Vector3, mid: float, bias: float=1.0) -> void:
	for l in 3:
		var n:=_node(world,meshes[l],poses,"ScanTree_pine_a_%d_0_0"%l,[0.,27.,mid][l],[27.,mid,0.][l],4,0,at)
		n.lod_bias=bias
	var sh:=_node(world,old,poses,"ScanTreeShade_pine_a_0_0",0,86,4,3,at)
	var sm:=old.surface_get_material(0).duplicate()
	sm.set_shader_parameter("gaps",.47)
	sh.material_override=sm
	var mr:=_node(world,old,poses,"ScanTreeMirror_pine_a_0_0",0,0,1,0,at)
	var mm:=old.surface_get_material(0).duplicate()
	mm.set_shader_parameter("mirror_only",true)
	mr.material_override=mm

func _go():
	var world:=Node3D.new()
	root.add_child(world)
	var pose:=Transform3D(Basis(Vector3.UP,.3).scaled(Vector3(.9,1,.8)),Vector3(2.125,1.875,3.25))
	var poses:Array[Transform3D]=[pose,pose]
	var meshes:Array[ArrayMesh]=[]
	for paint in ["l0","l0","l1"]:
		meshes.append(_mesh(_mat("res://assets/photoreal/trees/pine_a_%s_color.webp"%paint)))
	var old:=_mesh(_mat("res://assets/photoreal/trees/pine_a_l2_color.webp"))
	_node(world,meshes[0],poses,"No_laid_before",0,27,4,0,Vector3.ZERO,false)
	_family(world,meshes,old,poses,Vector3(10,0,10),60)
	_family(world,meshes,old,poses,Vector3(-30,.25,15),60)
	# Same species/meshes but different render state: separate whole family.
	_family(world,meshes,old,poses,Vector3(30,0,10),60,1.25)
	var other: Array[ArrayMesh]=[]
	for m in meshes: other.append(m.duplicate())
	_family(world,other,old,poses,Vector3(70,0,10),60)
	_family(world,meshes,old,poses,Vector3(50,0,10),92)
	_node(world,meshes[0],poses,"Unknown_without_laid",0,27,4,0,Vector3.ZERO,false)
	var captured:=S.collect_b3(world)
	var rows:Array=captured.rows
	print("B3_SOURCE ",captured.coverage)
	_check(rows.size()==9,"9 grouped destinations")
	_check(int(captured.coverage.selected_tree_nodes)==12,"12 original main nodes")
	_check(int(captured.coverage.selected_physical_trees)==8,"8 physical trees, duplicate poses kept")
	_check(int(captured.coverage.selected_lod_slots)==24,"24 LOD slots")
	_check(int(captured.coverage.legacy_families)==1,"92m family remains stock")
	_check(int(captured.coverage.selected_auto_named)>0,"auto-renamed sources selected")
	if rows.size()==9:
		_check(rows[0].member_names.size()==2 and rows[0].count==4,"shared identity merge")
		_check(rows[3].member_names.size()==1 and rows[3].count==2,"render state split")
		_check(rows[6].mesh!=rows[0].mesh and rows[6].member_names.size()==1,"mesh identity split")
		_check(rows[0].source_bytes==rows[1].source_bytes and rows[1].source_bytes==rows[2].source_bytes,"same world poses all tiers")
		_check(rows[2].mesh!=old and rows[2].lod_limits==Vector2(60,0),"old proxy not fine L2")
		var raw:PackedByteArray=rows[0].source_bytes
		_check(raw.size()==192 and raw.slice(0,48)==raw.slice(48,96) and raw.slice(96,144)==raw.slice(144),"duplicate bytes retained")
		_check(raw.decode_float(12)==12.125 and raw.decode_float(28)==1.875 and raw.decode_float(44)==13.25 and raw.decode_float(108)==-27.875 and raw.decode_float(124)==2.125,"correct composed float32 position")
		var b3=load("res://tools/gpu_cover/GpuCoverB3.gd").new()
		rows[0].view_mask=1
		var abi:PackedByteArray=b3._encode_group(rows[0],0,0,0)
		_check(abi.size()==112 and abi.decode_u32(8)==4 and abi.decode_u32(12)==12 and abi.decode_float(100)==27.0 and abi.decode_float(104)==1.0,"B2 compatible 112B ABI")
		b3.detach()
	for child in world.get_children():
		_check(child.visible,"source not hidden/changed")
	world.queue_free()
	await process_frame
	print("B3_SOURCE_TRIAL checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
