extends Node3D
## A chemical light, the glass stick a night angler clips to the rod's tip and
## the float's antenna: the bite is seen in the dark by how it moves. It is
## fitted at dusk and taken off by day.

const Glow := preload('res://assets/ChemGlow.gdshader')
const Glass := preload('res://assets/Chemlight.gdshader')
const LONG := .037

var _glass: ShaderMaterial
var _halo: ShaderMaterial
var _light: OmniLight3D


## lit: whether it also throws its light on what is by it (the rod's own does;
## a float's falls on open water).
static func build(lit: bool) -> Node3D:
	var made: Node3D = load('res://assets/Chemlight.gd').new()
	made.name = 'Chemlight'
	made._make(lit)
	made.hide()
	return made


func _make(lit: bool) -> void:
	# The stick is a drawn glass tube, round at both ends, in a clear sleeve
	# that grips the blank.
	_glass = ShaderMaterial.new()
	_glass.shader = Glass
	var tube := MeshInstance3D.new()
	tube.mesh = _tube([[-.5, 0.0], [-.485, .55], [-.45, .86], [-.40, 1.0], [.38, 1.0], [.43, .82], [.47, .46], [.5, 0.0]], .00225, LONG)
	tube.material_override = _glass
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tube)
	_halo = ShaderMaterial.new()
	_halo.shader = Glow
	var card := QuadMesh.new()
	card.size = Vector2.ONE * 2.0
	var halo := MeshInstance3D.new()
	halo.mesh = card
	halo.material_override = _halo
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.custom_aabb = AABB(Vector3.ONE * -.4, Vector3.ONE * .8)
	add_child(halo)
	if lit:
		_light = OmniLight3D.new()
		_light.light_color = Color('a8ff52')
		_light.omni_range = .9
		_light.omni_attenuation = 1.6
		_light.shadow_enabled = false
		_light.light_specular = .4
		_light.light_volumetric_fog_energy = .04
		add_child(_light)


## level: 0 off the rod, up to 1 in full dark.
func shine(level: float) -> void:
	visible = level > .01
	_glass.set_shader_parameter('level', level)
	_halo.set_shader_parameter('level', level)
	if _light != null: _light.light_energy = .22 * level


## A turned form along y from [height, radius] rows, both as shares.
static func _tube(rows: Array, radius: float, long: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 14
	for i in rows.size() - 1:
		for j in sides:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
				var row: Array = rows[i + c.x]
				var a := TAU * (j + c.y) / sides
				st.set_smooth_group(0)
				st.set_uv(Vector2((j + c.y) / float(sides), row[0] + .5))
				st.add_vertex(Vector3(cos(a) * row[1] * radius, row[0] * long, sin(a) * row[1] * radius))
	st.index()
	st.generate_normals()
	return st.commit()
