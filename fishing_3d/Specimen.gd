extends MeshInstance3D
static var geometry={}
var coating=ShaderMaterial.new()
func set_detail(enabled):
	coating.set_shader_parameter('detail',enabled)
static var species=JSON.parse_string(FileAccess.get_file_as_string('res://catalog.json'))
const Library=preload('res://FishLibrary.gd')
func display_model(key,scan):
	var pair=Library.load_model(key,scan)
	mesh=pair[0]
	coating.shader=preload('res://Scales.gdshader')
	coating.set_shader_parameter('scanned',scan)
	coating.set_shader_parameter('atlas',not scan)
	if not scan: coating.set_shader_parameter('skin_tex',pair[1])
	material_override=coating
	layers=2
	cast_shadow=SHADOW_CASTING_SETTING_OFF
func setup(id):
	if id>=species.size():
		add_to_group('reservoir_fish')
		display_model(Library.scans[id-species.size()].uid,true)
		return
	var data=species[id]
	if data.has('pack') or data.has('scan'):
		add_to_group('reservoir_fish')
		display_model(data.get('scan',data.get('pack')),data.has('scan'))
		return
	var i=int(data.form)
	if id>=5:
		var tint=Color(data.color)
		coating.set_shader_parameter('tint',Color.WHITE.lerp(tint,.52))
		var profile=[Vector3(1,.91,1),Vector3(1,.8,.86),Vector3(1,1.22,1),Vector3(1,.82,.8),Vector3(1,1.42,.78),Vector3(1,.85,.85),Vector3(1,1.08,1),Vector3(1,1.17,1.14),Vector3(1,1.35,.38),Vector3(1,1.05,1.21)][id-5]
		coating.set_shader_parameter('profile',profile)
	add_to_group('reservoir_fish')
	if not geometry.has(i):
		var file=FileAccess.open('res://catch/fish%d.bin'%i,FileAccess.READ)
		var buffers=[]
		for k in 3: buffers.append(file.get_buffer(file.get_32()))
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=buffers[0].to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV]=buffers[1].to_vector2_array()
		arrays[Mesh.ARRAY_INDEX]=buffers[2].to_int32_array()
		var st=SurfaceTool.new()
		var raw=ArrayMesh.new()
		raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		st.create_from(raw,0)
		st.generate_normals()
		geometry[i]=st.commit()
	mesh=geometry[i]
	coating.shader=preload('res://Scales.gdshader')
	coating.set_shader_parameter('skin_tex',load('res://catch/fish%d.webp'%i))
	coating.set_shader_parameter('rows',float([15,11,18,13,16][i%5]))
	material_override=coating
	layers=2
	cast_shadow=SHADOW_CASTING_SETTING_OFF
func motion(speed,strength):
	coating.set_shader_parameter('rate',speed)
	coating.set_shader_parameter('beat',strength)
