extends MeshInstance3D
static var geometry={}
var coating=ShaderMaterial.new()
func setup(i):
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
	material_override=coating
	layers=2
	cast_shadow=SHADOW_CASTING_SETTING_OFF
func motion(speed,strength):
	coating.set_shader_parameter('rate',speed)
	coating.set_shader_parameter('beat',strength)
