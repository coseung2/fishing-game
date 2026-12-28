extends Node3D
## Photoreal tier: water thrown up where something breaks the surface (a fish
## leaving or re-entering the water, a jump, the float landing). Four parts,
## as a real splash has them:
##   - a thin sheet standing up round the place, that leans out, tears and
##     falls (SplashSheet.gdshader);
##   - the drops it tears into, on the same arcs (SplashDrops.gdshader), the
##     larger of which ring the water again where they come down;
##   - fine spray that drifts and thins, loose handfuls of droplets as large
##     as the splash is hard (SplashSpray.gdshader);
##   - a foam patch on the surface that spreads as a ring and breaks up.
## MapBase.splash_burst() uses one common pool; Lake hands it to the next place. On places
## with a sea swell the drops start on the moving surface (MapBase.swell_at,
## close to the water) and the foam rides it exactly (SplashFoam.gdshader
## and WaterReal.gdshader share Swell.gdshaderinc).

const POOL := 8 # A thrashing fish throws several small splashes a second.
const FOAM := "res://maps/photoreal/SplashFoam.gdshader"
const SPRAY := "res://maps/photoreal/SplashSpray.gdshader"
const SHEET := "res://maps/photoreal/SplashSheet.gdshader"
const DROPS := "res://maps/photoreal/SplashDrops.gdshader"
const BIG := 14 # As in SplashDrops.gdshader,
const DROPS_ALL := 110 # and so is this.
const LEAST_SHEET := .09 # Under this it only spits.
const RockKit := preload("res://maps/RockKit.gd")
const FOAM_LIFE := 2.6
const FOAM_LIFT := .03 # Just above the water, so the water never hides it.

var _drops: Array[GPUParticles3D] = []
var _mists: Array[GPUParticles3D] = []
var _foams: Array[MeshInstance3D] = []
var _sheets: Array[MeshInstance3D] = []
var _flights: PackedFloat32Array = [] # Seconds each sheet has been up.
var _dice := RandomNumberGenerator.new()
var _ages: PackedFloat32Array = []
var _next := 0


func _init() -> void:
	_dice.seed = 90417
	var dot := RockKit.puff()
	var wall := _wall()
	for i in POOL:
		var drops := _emitter(_drop_process(), _drop_pass(dot), DROPS_ALL, 1.3)
		# Each drop faces the camera and stretches along its flight.
		drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		_drops.append(drops)
		_mists.append(_emitter(_mist_process(), _mist_pass(), 9, .75))
		var foam := MeshInstance3D.new()
		var quad := PlaneMesh.new()
		quad.size = Vector2(1, 1)
		# A few rows, so the patch bends over a swell crest with the water.
		quad.subdivide_width = 4
		quad.subdivide_depth = 4
		foam.mesh = quad
		var look := ShaderMaterial.new()
		look.shader = load(FOAM)
		look.set_shader_parameter("seed", float(i) * 7.31)
		foam.material_override = look
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		foam.layers = 2 # Out of the water's mirror, like the fish.
		foam.visible = false
		add_child(foam)
		_foams.append(foam)
		_ages.append(FOAM_LIFE)
		var sheet := MeshInstance3D.new()
		sheet.mesh = wall
		var film := ShaderMaterial.new()
		film.shader = load(SHEET)
		sheet.material_override = film
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.layers = 2
		sheet.visible = false
		sheet.custom_aabb = AABB(Vector3(-2, -.5, -2), Vector3(4, 3, 4))
		add_child(sheet)
		_sheets.append(sheet)
		_flights.append(9.0)


## The common pool is detached between maps. Keep the GPU resources, not
## world-space particles, previous map timers or a used hidden warmup slot.
func reset_for_place() -> void:
	assert(not is_inside_tree() and get_parent() == null)
	_next = 0
	_dice.seed = 90417
	transform = Transform3D.IDENTITY
	for i in POOL:
		_drops[i].visible = false
		_drops[i].emitting = false
		_mists[i].visible = false
		_mists[i].emitting = false
		_sheets[i].visible = false
		_foams[i].visible = false
		_flights[i] = 9.0
		_ages[i] = FOAM_LIFE
	# Normal bursts replace their slot parameters. Warmup instead displays
	# the last sheet and patch without a burst, so restore their defaults.
	var patch := _foams[POOL - 1]
	patch.scale = Vector3.ONE
	for key in [&"age", &"swell", &"swell_time", &"sea_offset"]:
		patch.material_override.set_shader_parameter(key, null)
	for key in [&"age", &"base", &"up", &"out_", &"feed", &"seed", &"lean"]:
		_sheets[POOL - 1].material_override.set_shader_parameter(key, null)


## Throw up water at `at`: on the surface, or above it for water shaken off a
## fish in the air (then no foam). force 1 is a fish landing back; share
## (0..1) thins the droplets for small splashes like the float. foam false
## keeps the drops where `at` is, off the surface, with no foam patch.
func burst(at: Vector3, force := 1.0, share := 1.0, foam := true) -> void:
	var i := _next
	_next = (_next + 1) % POOL
	var surface := Vector3(at.x, _water_y(at.x, at.z), at.z)
	var on_water := foam and at.y < surface.y + .3
	_throw(i, surface if on_water else at, force, share, on_water)
	var mist := _mists[i]
	mist.position = surface if on_water else at
	var haze := mist.process_material as ParticleProcessMaterial
	haze.initial_velocity_min = .35 * force
	haze.initial_velocity_max = 1.3 * force
	haze.emission_sphere_radius = .06 + .1 * force
	# A float puts up a hand's breadth of it, a great fish a metre.
	haze.scale_min = .07 + .14 * force
	haze.scale_max = .11 + .26 * force
	mist.amount_ratio = clampf(share, .1, 1.0)
	mist.restart()
	mist.visible = true
	if not on_water:
		return
	var patch := _foams[i]
	patch.position = Vector3(at.x, FOAM_LIFT, at.z) # The shader adds the swell.
	patch.scale = Vector3.ONE * (.25 + 1.55 * force)
	# A reused patch starts fresh this frame, not at the age it left off.
	var look := patch.material_override as ShaderMaterial
	look.set_shader_parameter("age", 0.0)
	look.set_shader_parameter("swell", _swell())
	look.set_shader_parameter("swell_time", _swell_clock())
	look.set_shader_parameter("sea_offset", _sea_offset())
	patch.visible = true
	_ages[i] = 0.0


## The sheet and its drops: one set of numbers for both, so they part company
## where the sheet tears.
func _throw(i: int, at: Vector3, force: float, share: float, on_water: bool) -> void:
	var f := clampf(force, .02, 1.6)
	var up := 3.05 * pow(f, .62)
	var run := .95 * pow(f, .52)
	var base := .025 + .10 * f
	var feed := .045 + .075 * minf(f, 1.0)
	var lean := Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(.05, .32)
	var seed_value := _dice.randf() * 60.0
	var big: Array[Vector4] = []
	var falls: Array = []
	for k in BIG:
		var bearing := _dice.randf() * TAU
		var tilt := 1.0 + Vector2.from_angle(bearing).dot(lean)
		var leave := _dice.randf() * feed * .5
		var rise := up * _dice.randf_range(.72, 1.22) * tilt
		var away := run * _dice.randf_range(.7, 1.5) * tilt
		big.append(Vector4(bearing, leave, rise, away))
		var flight := 2.0 * rise / 9.81
		var there := at + Vector3(cos(bearing), 0, sin(bearing)) * (base + away * flight)
		falls.append([leave + flight, there, clampf(f, .15, 1.0)])
	var drops := _drops[i]
	drops.position = Vector3.ZERO
	# The drops fly in world coordinates (local_coords is off); `at` may be in
	# the shifted sea's own coordinates when this splash hangs under OpenSea's
	# sea_root, so hand the shader the world point it starts from.
	var from_world: Vector3 = to_global(at) if is_inside_tree() else at
	drops.visibility_aabb = AABB(at - Vector3(2.5, 1, 2.5), Vector3(5, 4, 5))
	var mat := drops.process_material as ShaderMaterial
	mat.set_shader_parameter("given", big)
	mat.set_shader_parameter("from", from_world)
	mat.set_shader_parameter("water_y", from_world.y - .01 if on_water else -99.0)
	mat.set_shader_parameter("loose", 0.0 if on_water else 1.0)
	var numbers := {"base": base, "up": up, "out_": run, "feed": feed, "seed": seed_value, "lean": lean}
	for key: String in numbers: mat.set_shader_parameter(key, numbers[key])
	drops.amount_ratio = clampf(share, .14, 1.0)
	drops.restart()
	drops.visible = true
	var sheet := _sheets[i]
	sheet.visible = on_water and f >= LEAST_SHEET
	_flights[i] = 0.0 if sheet.visible else 9.0
	if not on_water: return
	var film := sheet.material_override as ShaderMaterial
	sheet.position = at
	numbers.up = up * .74
	numbers.age = 0.0
	for key: String in numbers: film.set_shader_parameter(key, numbers[key])
	var map := _map()
	if map != null and map.get("_live") != null:
		# LiveWater keeps its grid in world coordinates, so move the drops it
		# will ring the water with out of the splash's own frame.
		var world_falls := []
		for fall: Array in falls.slice(0, mini(ceili(DROPS_ALL * drops.amount_ratio), BIG)):
			var p: Vector3 = to_global(fall[1]) if is_inside_tree() else fall[1]
			world_falls.append([fall[0], Vector3(p.x, 0.0, p.z), fall[2]])
		map._live.expect(world_falls)


## The same parts drawn once at `at`, wherever that is.
func warm(at: Vector3) -> void:
	burst(at, 1.0, 1.0, false)
	var sheet := _sheets[POOL - 1]
	sheet.position = at
	sheet.visible = true
	_flights[POOL - 1] = .5
	var patch := _foams[POOL - 1]
	patch.position = at
	patch.visible = true
	_ages[POOL - 1] = FOAM_LIFE - .2


func _process(delta: float) -> void:
	var clock := _swell_clock()
	for i in POOL:
		if _flights[i] < 1.0:
			_flights[i] += delta
			(_sheets[i].material_override as ShaderMaterial).set_shader_parameter("age", _flights[i])
			if _flights[i] >= 1.0: _sheets[i].visible = false
		if _ages[i] >= FOAM_LIFE:
			continue
		_ages[i] += delta
		var look := _foams[i].material_override as ShaderMaterial
		look.set_shader_parameter("age", _ages[i] / FOAM_LIFE)
		look.set_shader_parameter("swell_time", clock)
		look.set_shader_parameter("sea_offset", _sea_offset())
		if _ages[i] >= FOAM_LIFE:
			_foams[i].visible = false


## The place this splash belongs to: the map itself, or the sea that shifts
## past the boat under it (OpenSea).
func _map() -> Node:
	var node := get_parent()
	while node != null:
		if node.has_method("swell_at"):
			return node
		node = node.get_parent()
	return null


## Height of the water at x, z: the sea swell where the place has one, else 0.
## swell_at runs on the place's clock, which the photoreal water's swell
## follows too (MapBase sets its swell_time), so the drops start on the
## surface as it is drawn now.
func _water_y(x: float, z: float) -> float:
	var map := _map()
	if map == null:
		return 0.0
	var at := to_global(Vector3(x, 0.0, z)) if is_inside_tree() else Vector3(x, 0.0, z)
	return map.swell_at(at.x, at.z)


## The place's swell clock (0 where there is none), for the foam's swell_time.
func _swell_clock() -> float:
	var map := _map()
	if map != null and map.has_method("swell_clock"):
		return map.swell_clock()
	return 0.0


## The place's swell, for the foam to ride (0 on still water).
func _swell() -> float:
	var map := _map()
	if map != null and "swell" in map:
		return float(map.swell)
	return 0.0


## The sea's own coordinates against the world's, for the foam's swell.
func _sea_offset() -> Vector2:
	var map := _map()
	if map != null and map.has_method("sea_shift"):
		return map.sea_shift()
	return Vector2.ZERO


## A strip closed into a ring: UV.x round it, UV.y up it.
static func _wall() -> ArrayMesh:
	const ROUND := 72
	const TALL := 14
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var order := PackedInt32Array()
	for j in TALL + 1:
		for i in ROUND + 1:
			var a := TAU * i / ROUND
			points.append(Vector3(cos(a), float(j) / TALL, sin(a)))
			normals.append(Vector3(cos(a), 0, sin(a)))
			tangents.append_array([-sin(a), 0.0, cos(a), 1.0])
			uvs.append(Vector2(float(i) / ROUND, float(j) / TALL))
	for j in TALL:
		for i in ROUND:
			var c := j * (ROUND + 1) + i
			order.append_array([c, c + 1, c + ROUND + 1, c + 1, c + ROUND + 2, c + ROUND + 1])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TANGENT] = tangents
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


func _emitter(process: Material, pass_mesh: Mesh, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = .92
	p.randomness = .4
	p.emitting = false
	p.local_coords = false
	p.layers = 2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	p.process_material = process
	p.draw_pass_1 = pass_mesh
	add_child(p)
	return p


func _drop_process() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DROPS)
	return m


func _drop_pass(dot: Texture2D) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(.021, .021)
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = dot
	look.albedo_color = Color(.86, .93, .95, .8)
	look.roughness = .05
	look.metallic_specular = .9
	look.vertex_color_use_as_albedo = true
	quad.material = look
	return quad


func _mist_process() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = .12
	m.direction = Vector3(0, 1, 0)
	m.spread = 60.0
	m.gravity = Vector3(0, -.6, 0)
	m.damping_min = 1.5
	m.damping_max = 2.5
	m.scale_min = .25
	m.scale_max = .55
	var grow := Curve.new()
	grow.add_point(Vector2(0, .4))
	grow.add_point(Vector2(1, 1.3))
	var curve := CurveTexture.new()
	curve.curve = grow
	m.scale_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	m.color_ramp = ramp
	return m


func _mist_pass() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var look := ShaderMaterial.new()
	look.shader = load(SPRAY)
	quad.material = look
	return quad

## The fish seen leaping far off: a skin for MapBase's jumper, whose motion
## stays its own. Builds none of the particles above.
static func make_rise_fish() -> Node3D:
	return RiseFish.new()


class RiseFish extends Node3D:
	## MapBase already times and turns a plain leaping body. It stays as the
	## driver, unseen, and one catalog specimen is shown in its place. Which
	## species it is is scenery, not a draw.

	const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
	const Specimen := preload("res://Specimen.gd")
	## The driver's bodies are 22 to 50 cm long: nothing smaller is stretched to
	## that, and nothing is shown longer than its kind grows.
	const SMALLEST_CM := 22
	const NOSE_TO_TRAVEL := Basis(Vector3.UP, PI * 0.5) # Model +X to driver's -Z.

	var weights: Array = []
	var _driver: MeshInstance3D
	var _fish: Specimen
	var _tried := false
	var _longest := 1.0


	func _ready() -> void:
		set_process(false)
		_driver = get_parent() as MeshInstance3D
		if _driver == null:
			queue_free()
			return
		process_priority = 1 # Read the pose after the map's own _process.
		_driver.visibility_changed.connect(_visible)
		_visible()


	func _visible() -> void:
		var shown := _driver.is_visible_in_tree()
		if not shown:
			if _fish != null:
				_fish.process_mode = Node.PROCESS_MODE_DISABLED
			set_process(false)
			return
		if not _tried:
			_tried = true
			# Do not stream meshes in MapBase._rise before it records the rise.
			_load_for_jump.call_deferred()
			return
		if _fish == null:
			return
		_fish.process_mode = Node.PROCESS_MODE_INHERIT
		_fish.motion(10.0, 0.12)
		_process(0.0)
		set_process(true)


	## The kind that leaps here, or -1 once it is made.
	func leaper() -> int:
		return -1 if _tried else _pick()


	## Makes the fish before its first leap, once its files are in memory.
	func make_ready() -> void:
		if _tried: return
		_tried = true
		_make_specimen()
		_visible()


	func _load_for_jump() -> void:
		if not _driver.is_visible_in_tree():
			_tried = false
			return
		_make_specimen()
		_visible()


	func _pick() -> int:
		# Among those that leap and are large enough, the highest listed weight,
		# the earlier row first where they tie; where the place has none that
		# leaps, any large enough. No draw or RNG;
		# missing/incomplete imported models keep the old silhouette.
		var pick := -1
		var rank := 0
		for i in Catalog.species_count():
			var weight := 1 if weights.is_empty() else (int(weights[i]) if i < weights.size() else 0)
			if weight > 0 and Catalog.leaps(i): weight += 1000
			if weight <= rank or Catalog.nominal_cm_for(i) < SMALLEST_CM:
				continue
			var stem := Catalog.model_for(i)
			if stem.is_empty():
				continue
			var path := "res://catch/models/" + stem
			if ResourceLoader.exists(path + ".glb", "PackedScene") \
					and ResourceLoader.exists(path + "_body.webp", "Texture2D") \
					and ResourceLoader.exists(path + "_fins.webp", "Texture2D") \
					and ResourceLoader.exists(path + "_normal.webp", "Texture2D"):
				pick = i
				rank = weight
		return pick


	func _make_specimen() -> void:
		var pick := _pick()
		if pick < 0:
			return
		var fish := Specimen.new()
		add_child(fish)
		fish.setup(pick)
		if fish._model == null or fish._player == null:
			fish.queue_free()
			return
		for part: MeshInstance3D in fish.find_children("*", "MeshInstance3D", true, false):
			# It is an airborne fish: preserve the original mirror/shadow mask.
			part.layers = _driver.layers
			part.cast_shadow = _driver.cast_shadow
		_fish = fish
		_longest = Catalog.nominal_cm_for(pick) * .01
		_driver.layers = 0 # Hide the sphere, not its transform or visibility.


	func _process(_dt: float) -> void:
		var span := _driver.basis.get_scale().abs()
		# Undo the old ellipsoid width/height; keep its existing nose-tail length.
		# The basis rotation is local, so the shared trajectory still steers +X.
		_fish.basis = NOSE_TO_TRAVEL * Basis.from_scale(Vector3(1.0, span.z / span.y, span.z / span.x) * minf(1.0, _longest / span.z))
