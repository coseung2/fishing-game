extends Node3D
## Photoreal tier: water thrown up where something breaks the surface (a fish
## leaving or re-entering the water, a jump, the float landing). Three parts,
## as a real splash has them:
##   - droplets: small, lit, glinting in the sun and stretched along their
##     flight, thrown up and falling back under gravity;
##   - fine spray that drifts and thins, loose handfuls of droplets as large
##     as the splash is hard (SplashSpray.gdshader);
##   - a foam patch on the surface that spreads as a ring and breaks up.
## MapBase.splash_burst() builds one per place and calls burst(). On places
## with a sea swell the drops start on the moving surface (MapBase.swell_at,
## close to the water) and the foam rides it exactly (SplashFoam.gdshader
## and WaterReal.gdshader share Swell.gdshaderinc).

const POOL := 8 # A thrashing fish throws several small splashes a second.
const FOAM := "res://maps/photoreal/SplashFoam.gdshader"
const SPRAY := "res://maps/photoreal/SplashSpray.gdshader"
const RockKit := preload("res://maps/RockKit.gd")
const FOAM_LIFE := 2.6
const FOAM_LIFT := .03 # Just above the water, so the water never hides it.

var _drops: Array[GPUParticles3D] = []
var _mists: Array[GPUParticles3D] = []
var _foams: Array[MeshInstance3D] = []
var _ages: PackedFloat32Array = []
var _next := 0


func _init() -> void:
	var dot := RockKit.puff()
	for i in POOL:
		var drops := _emitter(_drop_process(), _drop_pass(dot), 64, .95)
		# Each drop faces the camera and stretches along its flight.
		drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		_drops.append(drops)
		_mists.append(_emitter(_mist_process(), _mist_pass(), 12, 1.1))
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


## Throw up water at `at`: on the surface, or above it for water shaken off a
## fish in the air (then no foam). force 1 is a fish landing back; share
## (0..1) thins the droplets for small splashes like the float. foam false
## keeps the drops where `at` is, off the surface, with no foam patch.
func burst(at: Vector3, force := 1.0, share := 1.0, foam := true) -> void:
	var i := _next
	_next = (_next + 1) % POOL
	var surface := Vector3(at.x, _water_y(at.x, at.z), at.z)
	var on_water := foam and at.y < surface.y + .3
	for emitter: GPUParticles3D in [_drops[i], _mists[i]]:
		emitter.position = surface if on_water else at
		var mat := emitter.process_material as ParticleProcessMaterial
		mat.initial_velocity_min = (1.3 if emitter == _drops[i] else .25) * force
		mat.initial_velocity_max = (3.1 if emitter == _drops[i] else .7) * force
		mat.emission_sphere_radius = .06 + .1 * force
		if emitter == _mists[i]:
			# A float puts up a hand's breadth of it, a great fish a metre.
			mat.scale_min = .10 + .32 * force
			mat.scale_max = .16 + .62 * force
		emitter.amount_ratio = clampf(share, .1, 1.0)
		emitter.restart()
	if not on_water:
		return
	var patch := _foams[i]
	patch.position = Vector3(at.x, FOAM_LIFT, at.z) # The shader adds the swell.
	patch.scale = Vector3.ONE * (.3 + 2.2 * force)
	# A reused patch starts fresh this frame, not at the age it left off.
	var look := patch.material_override as ShaderMaterial
	look.set_shader_parameter("age", 0.0)
	look.set_shader_parameter("swell", _swell())
	look.set_shader_parameter("swell_time", _swell_clock())
	look.set_shader_parameter("sea_offset", _sea_offset())
	patch.visible = true
	_ages[i] = 0.0


## The same parts drawn once at `at`, wherever that is.
func warm(at: Vector3) -> void:
	burst(at, 1.0, 1.0, false)
	var patch := _foams[POOL - 1]
	patch.position = at
	patch.visible = true
	_ages[POOL - 1] = FOAM_LIFE - .2


func _process(delta: float) -> void:
	var clock := _swell_clock()
	for i in POOL:
		if _ages[i] >= FOAM_LIFE:
			continue
		_ages[i] += delta
		var look := _foams[i].material_override as ShaderMaterial
		look.set_shader_parameter("age", _ages[i] / FOAM_LIFE)
		look.set_shader_parameter("swell_time", clock)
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
	var map = _map()
	if map == null:
		return 0.0
	var at := to_global(Vector3(x, 0, z))
	return map.swell_at(at.x, at.z)


## The place's swell clock (0 where there is none), for the foam's swell_time.
func _swell_clock() -> float:
	var map = _map()
	if map != null and map.has_method("swell_clock"):
		return map.swell_clock()
	return 0.0


## The place's swell, for the foam to ride (0 on still water).
func _swell() -> float:
	var map = _map()
	if map != null and "swell" in map:
		return float(map.swell)
	return 0.0


## The sea's own coordinates against the world's, for the foam's swell.
func _sea_offset() -> Vector2:
	var map = _map()
	if map != null and map.has_method("sea_shift"):
		return map.sea_shift()
	return Vector2.ZERO


func _emitter(process: ParticleProcessMaterial, pass_mesh: Mesh, amount: int, life: float) -> GPUParticles3D:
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


func _drop_process() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = .12
	m.direction = Vector3(0, 1, 0)
	m.spread = 38.0
	m.gravity = Vector3(0, -9.8, 0)
	m.damping_min = .2
	m.damping_max = .6
	m.scale_min = .5
	m.scale_max = 1.5
	# Drops stretch with speed and shrink as they break up.
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, .45))
	var curve := CurveTexture.new()
	curve.curve = shrink
	m.scale_curve = curve
	return m


func _drop_pass(dot: Texture2D) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(.017, .062)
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
			# Do not stream meshes in MapBase._rise before it stamps last_rise.
			_load_for_jump.call_deferred()
			return
		if _fish == null:
			return
		_fish.process_mode = Node.PROCESS_MODE_INHERIT
		_fish.motion(10.0, 0.12)
		_process(0.0)
		set_process(true)


	func _load_for_jump() -> void:
		if not _driver.is_visible_in_tree():
			_tried = false
			return
		_make_specimen()
		_visible()


	func _make_specimen() -> void:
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
