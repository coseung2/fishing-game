extends Node3D
## Real ground round the player (Forward+). MapBase.ground() draws the terrain
## at a metre a cell with a scan laid on it, so stones and roots in the scan
## are only a picture. This lays a fine mesh over it that follows the eye,
## raised by the scans' own measured height (GroundRelief.gdshaderinc), and
## beds loose scanned stones in it.
##
## The fine mesh never goes under the terrain mesh, so walking, collision and
## everything placed by drawn_height() stay as they are.

const Trees := preload('res://maps/photoreal/ScanTrees.gd')
const DIR := 'res://assets/photoreal/'
const COBBLES := DIR + 'understory/cobbles.glb'
## [width in metres, cells across, texture level its cells can carry].
const RINGS := [[10.0, 480, 2.3], [42.0, 336, 5.2]]
const SNAP := .125
const TILE := 6.0
## Where a stone's three meshes take over from each other.
const RANGES := [[0.0, 7.0], [7.0, 17.0], [17.0, 46.0]]

var _heights := PackedFloat32Array()
var _normals := PackedVector3Array()
var _row := 0
var _step := 1.0
var _half := 0.0
var _params := {}
var _dressed: Array[ShaderMaterial] = []


## land: MapBase.ground()'s mesh. relief: metres of lift of the main and the
## alt scan, whose <id>_height.webp must exist. calm: [Rect2, share], areas
## (floors, decks) where the ground may not rise as far.
static func lay(world, land: MeshInstance3D, step: float, half: float, main_id: String, alt_id: String, relief: Vector2, calm := []) -> Node3D:
	var node: Node3D = load('res://maps/photoreal/GroundPatch.gd').new()
	node.name = 'GroundPatch'
	node._setup(land, step, half, main_id, alt_id, relief, calm)
	world.add_child(node)
	return node


static func ready_for(main_id: String, alt_id: String) -> bool:
	return ResourceLoader.exists(DIR + main_id + '_height.webp') and ResourceLoader.exists(DIR + alt_id + '_height.webp')


func _setup(land: MeshInstance3D, step: float, half: float, main_id: String, alt_id: String, relief: Vector2, calm: Array) -> void:
	var a := land.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	_normals = a[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = a[Mesh.ARRAY_COLOR]
	_step = step
	_half = half
	_row = roundi(half * 2.0 / step) + 1
	_heights.resize(points.size())
	var shape := PackedFloat32Array()
	shape.resize(points.size() * 4)
	var tint := PackedByteArray()
	tint.resize(points.size() * 4)
	for i in points.size():
		var p := points[i]
		var n := _normals[i]
		var share := 1.0
		for c in calm: if c[0].has_point(Vector2(p.x, p.z)): share = minf(share, c[1])
		_heights[i] = p.y
		shape[i * 4] = p.y
		shape[i * 4 + 1] = share
		shape[i * 4 + 2] = n.x / n.y
		shape[i * 4 + 3] = n.z / n.y
		tint.encode_u32(i * 4, colours[i].to_abgr32())
	_params = {
		'ground_shape': ImageTexture.create_from_image(Image.create_from_data(_row, _row, false, Image.FORMAT_RGBAF, shape.to_byte_array())),
		'ground_tint': ImageTexture.create_from_image(Image.create_from_data(_row, _row, false, Image.FORMAT_RGBA8, tint)),
		'ground_half': half, 'ground_step': step, 'lift': relief,
		'main_height': load(DIR + main_id + '_height.webp'), 'alt_height': load(DIR + alt_id + '_height.webp'),
	}
	var soil: ShaderMaterial = land.material_override
	for key in ['main_scale', 'alt_scale']: _params[key] = soil.get_shader_parameter(key)
	dress(soil)
	for ring in RINGS:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * ring[0]
		plane.subdivide_width = ring[1] - 1
		plane.subdivide_depth = ring[1] - 1
		var node := MeshInstance3D.new()
		node.mesh = plane
		node.material_override = soil
		node.set_instance_shader_parameter('near_patch', ring[2])
		node.layers = Trees.EYE_LAYER
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-ring[0] * .5, -30, -ring[0] * .5), Vector3(ring[0], 60, ring[0]))
		add_child(node)


## Gives a material that includes GroundRelief.gdshaderinc this ground.
func dress(m: ShaderMaterial) -> void:
	for key in _params: m.set_shader_parameter(key, _params[key])
	_dressed.append(m)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var at := cam.global_position
	position = Vector3(snappedf(at.x, SNAP), 0, snappedf(at.z, SNAP))
	for m in _dressed: m.set_shader_parameter('ground_eye', at)


func _cell(x: float, z: float) -> int:
	return clampi(roundi((z + _half) / _step), 0, _row - 1) * _row + clampi(roundi((x + _half) / _step), 0, _row - 1)


## The terrain mesh's height, as MapBase.drawn_height() but from its vertices.
func level(x: float, z: float) -> float:
	var fx := clampf((x + _half) / _step, 0.0, _row - 1.001)
	var fz := clampf((z + _half) / _step, 0.0, _row - 1.001)
	var i := int(fz) * _row + int(fx)
	var u := fx - floorf(fx)
	var w := fz - floorf(fz)
	var a := _heights[i]
	var d := _heights[i + _row + 1]
	if u >= w: return a + u * (_heights[i + 1] - a) + w * (d - _heights[i + 1])
	return a + w * (_heights[i + _row] - a) + u * (d - _heights[i + _row])


## Beds loose stones. spots: [x, z, length in metres, colour, how deep 0..1].
func stones(world, spots: Array, rng: RandomNumberGenerator) -> void:
	var scene: Node = load(COBBLES).instantiate()
	var wear := []
	for id in ['namaqualand_stones_01', 'namaqualand_rocks_01']:
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/GroundStone.gdshader')
		for part in [['colour', '_color'], ['relief', '_normal'], ['arm', '_arm']]:
			m.set_shader_parameter(part[0], load(DIR + 'understory/' + id + part[1] + '.webp'))
		dress(m)
		wear.append(m)
	var kinds := []
	while true:
		var set_ := []
		for l in 3:
			var o := scene.find_child('%d_l%d' % [kinds.size(), l], true, false) as MeshInstance3D
			if o == null: break
			var mesh: ArrayMesh = o.mesh.duplicate()
			mesh.surface_set_material(0, wear[0 if kinds.size() < 5 else 1])
			set_.append(mesh)
		if set_.size() < 3: break
		kinds.append(set_)
	scene.free()
	var tiles := {}
	for s in spots:
		var c := Vector3i(floori(s[0] / TILE), 0, floori(s[1] / TILE))
		# Four of the forms to a tile keeps the draw calls down.
		c.y = (absi(c.x * 3 + c.z * 5) + rng.randi_range(0, 3) * 2) % kinds.size()
		if not tiles.has(c): tiles[c] = []
		tiles[c].append(s)
	for c: Vector3i in tiles:
		var set_: Array = kinds[c.y]
		var thick: float = set_[0].get_aabb().size.y
		var list: Array = tiles[c]
		var middle := Vector3((c.x + .5) * TILE, 0, (c.z + .5) * TILE)
		middle.y = level(middle.x, middle.z)
		var poses: Array[Transform3D] = []
		for s in list:
			var up := (_normals[_cell(s[0], s[1])] + Vector3(rng.randfn(0, .13), 0, rng.randfn(0, .13))).normalized()
			var flat := rng.randf_range(.72, 1.15)
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			b = b.scaled_local(Vector3(1, flat, rng.randf_range(.78, 1.1)) * float(s[2]))
			poses.append(Transform3D(b, Vector3(s[0], level(s[0], s[1]) + s[2] * thick * flat * (.5 - s[4]), s[1]) - middle))
		for l in 4:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = set_[mini(l, 2)] if l < 3 else set_[1]
			mm.instance_count = poses.size()
			for i in poses.size():
				mm.set_instance_transform(i, poses[i])
				mm.set_instance_color(i, list[i][3])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.position = middle
			node.layers = Trees.EYE_LAYER
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if l == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if l < 3: node.visibility_range_begin = RANGES[l][0]
			node.visibility_range_end = RANGES[l][1] if l < 3 else 15.0
			world.add_child(node)
