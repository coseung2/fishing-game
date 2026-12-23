extends Node3D
## Fine meshes of the mudflat that follow the eye, each vertex set by the
## flat's own shape (TidalMud.gdshader), and the flats that run on past the
## terrain mesh to the sea. Walking and collision stay on the terrain.

## [width in metres, cells across] from the finest out.
const RINGS := [[9.6, 240], [25.6, 320], [64.0, 320], [140.8, 352]]
const SNAP := .8
const Shape := preload('res://maps/photoreal/TidalShape.gd')

var _mud: ShaderMaterial


static func dress(land: MeshInstance3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TidalMud.gdshader')
	for pair in [['gravel', 'dry_river_pebbles'], ['turf', 'sparse_grass'], ['mud', 'brown_mud_02']]:
		m.set_shader_parameter(pair[0] + '_albedo', load('res://assets/photoreal/%s_diff.webp' % pair[1]))
		m.set_shader_parameter(pair[0] + '_normal', load('res://assets/photoreal/%s_nor.webp' % pair[1]))
	Shape.runs.generate_mipmaps()
	m.set_shader_parameter('runs', ImageTexture.create_from_image(Shape.runs))
	land.material_override = m
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func setup(place: Node3D, mud: ShaderMaterial) -> void:
	name = 'TidalMud'
	_mud = mud
	place.add_child(self)
	mud.set_shader_parameter('reaches', Vector4(RINGS[0][0], RINGS[1][0], RINGS[2][0], RINGS[3][0]) * .5)
	for i in RINGS.size():
		var wide: float = RINGS[i][0]
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * wide
		plane.subdivide_width = RINGS[i][1] - 1
		plane.subdivide_depth = RINGS[i][1] - 1
		_part(plane, i + 1.0, load('res://maps/photoreal/ScanTrees.gd').EYE_LAYER, AABB(Vector3(-wide * .5, -5, -wide * .5), Vector3(wide, 10, wide)), self)
	_part(_beyond(), 5.0, 1, AABB(Vector3(-2600, -5, -2600), Vector3(5200, 10, 5200)), place)
	_part(_dike_on(), 6.0, 1, AABB(Vector3(-1000, -5, 15), Vector3(2000, 12, 40)), place)


func _part(mesh: Mesh, part: float, layers: int, box: AABB, under: Node) -> void:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = _mud
	o.set_instance_shader_parameter('part', part)
	o.layers = layers
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb = box
	under.add_child(o)


## The dike where it runs on past the terrain, its cells square to it.
func _dike_on() -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	const DOWN := 40
	const LONG := 44
	for side: float in [-1.0, 1.0]:
		var from := points.size()
		for i in LONG + 1:
			for j in DOWN + 1:
				points.append(Vector3(side * (119.4 + 880.0 * pow(i / float(LONG), 1.7)), 0, 19.0 + j * .74))
				normals.append(Vector3.UP)
		for i in LONG:
			for j in DOWN:
				var c := from + i * (DOWN + 1) + j
				indices.append_array([c, c + 1, c + DOWN + 2, c, c + DOWN + 2, c + DOWN + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Rings of cells that widen with distance, from inside the terrain's edge.
func _beyond() -> ArrayMesh:
	const ROUND := 288
	const OUT := 64
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in OUT + 1:
		var r := 1.0 * pow(22.0, pow(j / float(OUT), 1.25))
		for i in ROUND + 1:
			var a := TAU * i / ROUND
			var way := Vector2(cos(a), sin(a))
			# A square inside, to meet the terrain's, and a circle far out.
			var square := 119.0 / maxf(absf(way.x), absf(way.y))
			var at := way * lerpf(square, 119.0, smoothstep(1.0, 6.0, r)) * r
			points.append(Vector3(at.x, 0, at.y))
			normals.append(Vector3.UP)
	for j in OUT:
		for i in ROUND:
			var c := j * (ROUND + 1) + i
			indices.append_array([c, c + 1, c + ROUND + 2, c, c + ROUND + 2, c + ROUND + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var at := cam.global_position
	position = Vector3(snappedf(at.x, SNAP), 0, snappedf(at.z, SNAP))
	_mud.set_shader_parameter('eye_at', Vector2(position.x, position.z))
