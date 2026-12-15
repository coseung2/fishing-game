extends RefCounted
## West threshold and landfall at Reservoir.lodge()/pier().
## The yard here is already flat at y=.57; none of these parts is collision.

const Props := preload("res://assets/Props.gd")
const YARD_SURFACE := 0.576
const SECTIONS := [
	# x, z, left/right half-width. The last cross-section is parallel to
	# the dock edge, so the gravel stops on land rather than over the planks.
	Vector4(4.42, 42.00, 0.64, 0.61),
	Vector4(4.00, 41.94, 0.65, 0.62),
	Vector4(3.62, 41.82, 0.62, 0.65),
	Vector4(3.18, 41.61, 0.68, 0.60),
	Vector4(2.75, 41.48, 0.66, 0.64),
	Vector4(2.35, 41.35, 0.69, 0.61),
	Vector4(1.86, 41.10, 0.63, 0.65),
	Vector4(1.35, 40.82, 0.64, 0.68),
	Vector4(0.99, 40.37, 0.62, 0.65),
	Vector4(0.63, 39.92, 0.66, 0.64),
	Vector4(0.30, 39.46, 0.62, 0.66),
	Vector4(0.15, 39.07, 0.61, 0.64),
]
const CROSS := [-1.0, -0.82, -0.57, 0.0, 0.57, 0.82, 1.0]


static func place(world: Node3D) -> void:
	var group := Node3D.new()
	group.name = &"HeroApproach"
	world.add_child(group)

	var gravel := Props.surface("bicolour_gravel").duplicate() as StandardMaterial3D
	gravel.uv1_triplanar = false
	gravel.uv1_world_triplanar = false
	gravel.uv1_scale = Vector3.ONE
	gravel.vertex_color_use_as_albedo = true
	gravel.albedo_color = Color("c9b99c")
	gravel.normal_scale = 0.72
	_part(group, &"WeatheredGravel", _gravel_mesh(), Vector3.ZERO, gravel)

	var concrete := Props.surface("concrete_floor_worn_001").duplicate() as StandardMaterial3D
	concrete.albedo_color = Color("aaa291")
	concrete.normal_scale = 0.64
	# Thin surface cap on the existing .65-m floor, not a fake step-up ramp.
	_box(group, &"ThresholdCap", Vector3(4.687, 0.652, 42),
			Vector3(0.365, 0.006, 1.82), concrete)

	var timber := Props.surface("distressed_painted_planks").duplicate() as StandardMaterial3D
	timber.albedo_color = Color("97a19b")
	timber.normal_scale = 0.78
	# The jambs wrap both faces and the reveal of the existing west wall.
	# They never narrow the 41–43 opening or lower the existing soffit.
	_box(group, &"DockSideJamb", Vector3(4.60, 2.031, 40.946),
			Vector3(0.25, 2.758, 0.10), timber)
	_box(group, &"YardSideJamb", Vector3(4.60, 2.031, 43.054),
			Vector3(0.25, 2.758, 0.10), timber)
	_box(group, &"CeilingEdge", Vector3(4.486, 3.492, 42),
			Vector3(0.056, 0.15, 2.208), timber)


static func _box(parent: Node3D, label: StringName, at: Vector3,
		size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(parent, label, mesh, at, material)


static func _part(parent: Node3D, label: StringName, mesh: Mesh,
		at: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.position = at
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


static func _gravel_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(SECTIONS.size() - 1):
		for k in range(CROSS.size() - 1):
			var a := _point(i, CROSS[k])
			var b := _point(i, CROSS[k + 1])
			var c := _point(i + 1, CROSS[k + 1])
			var d := _point(i + 1, CROSS[k])
			_triangle(tool, a, b, c, Vector3(CROSS[k], CROSS[k + 1], CROSS[k + 1]))
			_triangle(tool, a, c, d, Vector3(CROSS[k], CROSS[k + 1], CROSS[k]))
	tool.index()
	tool.generate_tangents()
	return tool.commit()


static func _point(i: int, t: float) -> Vector3:
	var section: Vector4 = SECTIONS[i]
	var before: Vector4 = SECTIONS[maxi(0, i - 1)]
	var after: Vector4 = SECTIONS[mini(i + 1, SECTIONS.size() - 1)]
	var direction := Vector2(after.x - before.x, after.y - before.y).normalized()
	var across := Vector2(-direction.y, direction.x)
	if i == 0:
		across = Vector2(0, -1)
	elif i == SECTIONS.size() - 1:
		across = Vector2(1, 0)
	var p := Vector2(section.x, section.y) + across * t * (section.z if t < 0 else section.w)
	return Vector3(p.x, YARD_SURFACE, p.y)


static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		t: Vector3) -> void:
	# Godot front faces are clockwise, keeping the planar strip single-sided.
	_vertex(tool, a, t.x)
	if (b - a).cross(c - a).y > 0:
		_vertex(tool, c, t.z)
		_vertex(tool, b, t.y)
	else:
		_vertex(tool, b, t.y)
		_vertex(tool, c, t.z)


static func _vertex(tool: SurfaceTool, p: Vector3, t: float) -> void:
	# Patches of ground colour soften the margins without alpha, an extra
	# light, or consuming Reservoir's global random sequence.
	var border := smoothstep(0.58, 1.0, absf(t))
	var grain := 0.97 + 0.03 * sin(p.x * 2.4 + p.z * 1.8)
	var tint := Color(grain, grain, grain).lerp(Color("aba18b"), border * 0.79)
	tool.set_color(tint)
	tool.set_normal(Vector3.UP)
	tool.set_uv(Vector2(p.x, p.z) * 0.82)
	tool.add_vertex(p)
