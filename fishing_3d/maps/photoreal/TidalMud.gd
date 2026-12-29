extends Node3D
## Fine meshes of the mudflat that follow the eye, each vertex set by the
## flat's own shape (TidalMud.gdshader), and the flats that run on past the
## terrain mesh to the sea. Walking and collision stay on the terrain.

## The patch right under the eye, where every hole and pellet is really there.
const CLOSE := [4.0, 256]
## [width in metres, cells across] from the finest out.
const RINGS := [[9.6, 288], [25.6, 512], [64.0, 384], [140.8, 288]]
const SNAP := .8
## A fine patch of the packed footing round the stone weir, fixed in the world:
## every view draws the same 6 cm triangles there, so burial does not change
## with the camera's mesh rings. Other rings discard where it draws.
const WEIR_W := 26.0
const WEIR_CELLS := 434
const WEIR_PART := 0.6
## Baked foot-distance map of the standing wall stones (make_wall.py's
## write_dist_map): 841 x 841 bytes, 2.5 cm cells over 21 m round Weir.SITE,
## 0 under/at a stone foot and 255 at 8 cm away. Fallen stones move in and out
## of the wall, so TidalWeir draws their contact shade as per-slot decals.
## Keep these numbers in step with make_wall.py and TidalMud.gdshader.
const WEIR_DIST := 'res://maps/photoreal/weir_dist.bin'
const DIST_AT := Vector2(2.5, -20.5)
const DIST_SPAN := 21.0
const DIST_N := 841
const DIST_RANGE := 0.08
const Shape := preload('res://maps/photoreal/TidalShape.gd')

var _mud: ShaderMaterial
var _weir_patch: MeshInstance3D

## The baked fields are rebuilt as CPU Images on each arrival. Keep only the
## latest texture per fixed field, not a material or any tide/stand state.
## Compare CPU bytes (including generated mips) exactly: same dimensions
## alone are not enough. PackedByteArray is copy-on-write, so a later update
## to an input Image cannot mutate the saved byte snapshot.
class TextureCache:
	const SLOTS := [&'runs', &'rills_map', &'pool_map', &'ground_map', &'flat_n_map', &'weir_dist']
	var _slots := {}
	var _lock := Mutex.new()

	func _match(entry: Dictionary, meta: Array, data: PackedByteArray) -> bool:
		return not entry.is_empty() and entry.meta == meta and entry.data == data

	func texture(slot: StringName, image: Image, generated_mips: bool) -> ImageTexture:
		if slot not in SLOTS: return ImageTexture.create_from_image(image)
		var meta := [image.get_width(), image.get_height(), image.get_format(), image.has_mipmaps(), generated_mips]
		var data := image.get_data()
		_lock.lock()
		var entry: Dictionary = _slots.get(slot, {})
		if _match(entry, meta, data):
			var hit: ImageTexture = entry.texture
			_lock.unlock()
			return hit
		_lock.unlock()
		# Build from the exact CPU snapshot, never from a renderer readback.
		# Do not hold the cache lock during resource creation: map builds
		# can run on worker threads and resource creation may wait on render.
		var snapshot := Image.create_from_data(meta[0], meta[1], meta[3], meta[2], data)
		var made := ImageTexture.create_from_image(snapshot)
		_lock.lock()
		entry = _slots.get(slot, {})
		if _match(entry, meta, data):
			# A simultaneous caller already published exactly these pixels.
			made = entry.texture
		else:
			_slots[slot] = {"meta": meta, "data": data, "texture": made}
		_lock.unlock()
		return made

static var _static_textures := TextureCache.new()


static func dress(land: MeshInstance3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TidalMud.gdshader')
	for pair in [['gravel', 'dry_river_pebbles'], ['turf', 'sparse_grass'], ['mud', 'brown_mud_02']]:
		m.set_shader_parameter(pair[0] + '_albedo', load('res://assets/photoreal/%s_diff.webp' % pair[1]))
		m.set_shader_parameter(pair[0] + '_normal', load('res://assets/photoreal/%s_nor.webp' % pair[1]))
	Shape.runs.generate_mipmaps()
	m.set_shader_parameter('runs', _static_textures.texture(&'runs', Shape.runs, true))
	if Shape.rills != null:
		Shape.rills.generate_mipmaps()
		m.set_shader_parameter('rills_map', _static_textures.texture(&'rills_map', Shape.rills, true))
		if Shape.pools != null: m.set_shader_parameter('pool_map', _static_textures.texture(&'pool_map', Shape.pools, false))
		if Shape.grounds != null: m.set_shader_parameter('ground_map', _static_textures.texture(&'ground_map', Shape.grounds, false))
	if Shape.flat_n != null:
		Shape.flat_n.generate_mipmaps()
		m.set_shader_parameter('flat_n_map', _static_textures.texture(&'flat_n_map', Shape.flat_n, true))
	_ensure_dist()
	if not _weir_dist.is_empty():
		var dimg := Image.create_from_data(DIST_N, DIST_N, false, Image.FORMAT_R8, _weir_dist)
		m.set_shader_parameter('weir_dist', _static_textures.texture(&'weir_dist', dimg, false))
	land.material_override = m
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func setup(place: Node3D, mud: ShaderMaterial) -> void:
	name = 'TidalMud'
	_mud = mud
	place.add_child(self)
	mud.set_shader_parameter('reaches', Vector4(RINGS[0][0], RINGS[1][0], RINGS[2][0], RINGS[3][0]) * .5)
	mud.set_shader_parameter('close_reach', CLOSE[0] * .5)
	for i in range(-1, RINGS.size()):
		var ring: Array = CLOSE if i < 0 else RINGS[i]
		var wide: float = ring[0]
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * wide
		plane.subdivide_width = ring[1] - 1
		plane.subdivide_depth = ring[1] - 1
		_part(plane, .75 if i < 0 else i + 1.0, load('res://maps/photoreal/ScanTrees.gd').EYE_LAYER, AABB(Vector3(-wide * .5, -5, -wide * .5), Vector3(wide, 10, wide)), self)
	var wp := PlaneMesh.new()
	wp.size = Vector2.ONE * WEIR_W
	wp.subdivide_width = WEIR_CELLS - 1
	wp.subdivide_depth = WEIR_CELLS - 1
	_weir_patch = _part(wp, WEIR_PART, load('res://maps/photoreal/ScanTrees.gd').EYE_LAYER, AABB(Vector3(-WEIR_W * .5, -5, -WEIR_W * .5), Vector3(WEIR_W, 10, WEIR_W)), self)
	_weir_patch.name = 'TidalMud_weir_patch'
	_weir_patch.position = Vector3(Shape.WEIR_AT.x, 0, Shape.WEIR_AT.y)
	_part(_beyond(), 5.0, 1, AABB(Vector3(-2600, -5, -2600), Vector3(5200, 10, 5200)), place)
	_part(_dike_on(), 6.0, 1, AABB(Vector3(-1000, -5, 15), Vector3(2000, 12, 40)), place)


func _part(mesh: Mesh, part: float, layers: int, box: AABB, under: Node) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = _mud
	o.set_instance_shader_parameter('part', part)
	o.layers = layers
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb = box
	under.add_child(o)
	return o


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


# --- What stands on the mud ----------------------------------------------------------

## How much each cell of the runnels' grid lies under something: plants, posts
## and hulls darken and wet the mud they stand in.
static var _under := PackedByteArray()

static func stand(x: float, z: float, reach: float, much: float) -> void:
	if _under.is_empty(): _under.resize(Shape.RUNS_WIDE * Shape.RUNS_DOWN)
	var cx := (x - Shape.RUNS_AT.x) / Shape.RUNS_CELL - .5
	var cz := (z - Shape.RUNS_AT.y) / Shape.RUNS_CELL - .5
	var r := reach / Shape.RUNS_CELL
	for j in range(maxi(ceili(cz - r), 0), mini(floori(cz + r), Shape.RUNS_DOWN - 1) + 1):
		for i in range(maxi(ceili(cx - r), 0), mini(floori(cx + r), Shape.RUNS_WIDE - 1) + 1):
			var k := j * Shape.RUNS_WIDE + i
			var here := much * (1.0 - Vector2(i - cx, j - cz).length() / r)
			if here > 0.0: _under[k] = mini(255, _under[k] + int(here * 255.0))


static func settle(mud: ShaderMaterial) -> void:
	if _under.is_empty(): return
	var image := Image.create_from_data(Shape.RUNS_WIDE, Shape.RUNS_DOWN, false, Image.FORMAT_R8, _under)
	image.generate_mipmaps()
	mud.set_shader_parameter('stands', ImageTexture.create_from_image(image))
	_under = PackedByteArray()


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var at := cam.global_position
	position = Vector3(snappedf(at.x, SNAP), 0, snappedf(at.z, SNAP))
	if _weir_patch != null: _weir_patch.position = Vector3(Shape.WEIR_AT.x - position.x, 0, Shape.WEIR_AT.y - position.z)
	_mud.set_shader_parameter('eye_at', Vector2(position.x, position.z))


# --- What the ground mesh actually draws -------------------------------------------------
## The same values as TidalMud.gdshader's vertex step: the flat's shape and
## pool carve, plus the broad lumps and baked rills that the nearest rings
## carry (both packed flat at the weir footing, Shape.weir_packed).
static var _vertex_cache := {}
static var _weir_dist := PackedByteArray()
static var _dist_ready := false


static func _ensure_dist() -> void:
	if _dist_ready: return
	_dist_ready = true
	if not FileAccess.file_exists(WEIR_DIST): return
	var b := FileAccess.get_file_as_bytes(WEIR_DIST)
	if b.size() == DIST_N * DIST_N: _weir_dist = b


## Bilinear sample of the baked stone-foot distance, in metres (0 at a foot,
## DIST_RANGE or more away), matching the shader's linear texture read.
static func weir_dist_at(x: float, z: float) -> float:
	_ensure_dist()
	if _weir_dist.is_empty(): return DIST_RANGE
	var fu := (x - DIST_AT.x) / DIST_SPAN * float(DIST_N) - 0.5
	var fv := (z - DIST_AT.y) / DIST_SPAN * float(DIST_N) - 0.5
	var x0 := floori(fu)
	var z0 := floori(fv)
	var tx := fu - float(x0)
	var tz := fv - float(z0)
	var ix0 := clampi(x0, 0, DIST_N - 1)
	var ix1 := clampi(x0 + 1, 0, DIST_N - 1)
	var iz0 := clampi(z0, 0, DIST_N - 1)
	var iz1 := clampi(z0 + 1, 0, DIST_N - 1)
	var a := float(_weir_dist[iz0 * DIST_N + ix0]) * (1.0 - tx) + float(_weir_dist[iz0 * DIST_N + ix1]) * tx
	var b := float(_weir_dist[iz1 * DIST_N + ix0]) * (1.0 - tx) + float(_weir_dist[iz1 * DIST_N + ix1]) * tx
	return (a * (1.0 - tz) + b * tz) / 255.0 * DIST_RANGE


static func drawn_vertex(part: float, wx: float, wz: float, ground_fn: Callable) -> float:
	var key := Vector3i(roundi(wx * 4096.0), roundi(wz * 4096.0), roundi(part * 4.0))
	if _vertex_cache.has(key): return float(_vertex_cache[key])
	var y: float = ground_fn.call(wx, wz)
	if part > 0.5:
		var pack: float = Shape.weir_packing(wx, wz)
		if part < 2.5:
			y += Shape.lumps(wx, wz) * (1.0 - pack)
		if part < 1.5 and pack < 0.999:
			y -= Shape.rill_drawn(wx, wz) * (1.0 - pack)
	_vertex_cache[key] = y
	return y


## The ring mesh the camera's eye position actually shows at (x, z):
## [part, half width, cells].
static func active_ring(eye: Vector2, x: float, z: float) -> Array:
	var ex := snappedf(eye.x, SNAP)
	var ez := snappedf(eye.y, SNAP)
	var away := maxf(absf(x - ex), absf(z - ez))
	if away < CLOSE[0] * .5 - .14: return [.75, CLOSE[0] * .5, CLOSE[1]]
	for i in RINGS.size():
		if away < RINGS[i][0] * .5 - .14 or i == RINGS.size() - 1:
			return [i + 1.0, RINGS[i][0] * .5, RINGS[i][1]]
	return [4.0, RINGS[3][0] * .5, RINGS[3][1]]


## Height of the drawn mud at (x, z) for an eye at `eye` (world x, z): the
## active ring's real cell triangle, with each corner at its vertex-shader
## height. This is what a rendered stone actually rests against.
static func drawn_at(eye: Vector2, x: float, z: float, ground_fn: Callable) -> float:
	var ex := snappedf(eye.x, SNAP)
	var ez := snappedf(eye.y, SNAP)
	var ring: Array
	var over_patch := Shape.weir_packed(x, z) > 0.002 and absf(x - Shape.WEIR_AT.x) <= WEIR_W * .5 - .06 and absf(z - Shape.WEIR_AT.y) <= WEIR_W * .5 - .06
	if over_patch:
		ring = [WEIR_PART, WEIR_W * .5, WEIR_CELLS]
		ex = Shape.WEIR_AT.x
		ez = Shape.WEIR_AT.y
	else:
		ring = active_ring(eye, x, z)
	var part: float = ring[0]
	var half: float = ring[1]
	var cells: int = ring[2]
	var step := half * 2.0 / float(cells - 1)
	var u := (ex + half - x) / step
	var w := (ez + half - z) / step
	var i := clampi(int(floorf(u)), 0, cells - 2)
	var j := clampi(int(floorf(w)), 0, cells - 2)
	var fu := clampf(u - float(i), 0.0, 1.0)
	var fw := clampf(w - float(j), 0.0, 1.0)
	var x0 := ex + half - float(i) * step
	var x1 := x0 - step
	var z0 := ez + half - float(j) * step
	var z1 := z0 - step
	var h00 := drawn_vertex(part, x0, z0, ground_fn)
	var h10 := drawn_vertex(part, x1, z0, ground_fn)
	var h01 := drawn_vertex(part, x0, z1, ground_fn)
	var h11 := drawn_vertex(part, x1, z1, ground_fn)
	if fu + fw <= 1.0:
		return h00 + fu * (h10 - h00) + fw * (h01 - h00)
	return h11 + (1.0 - fu) * (h01 - h11) + (1.0 - fw) * (h10 - h11)
