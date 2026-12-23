extends "res://maps/LakeLife.gd"
## Late-autumn Fuji; inherit LakeLife's actual instanced fry, swimming and
## startle response, not its summer insect/frog sounds or Sanbit coordinates.
const Soles := preload("res://assets/photoreal/fuji/audio_life/FujiSoles.gd")
const CommonSoles := preload("res://scripts/audio/SurfaceFootsteps.gd")
const SHORE := "res://assets/photoreal/fuji/audio_life/shore.ogg"
const TIT := [preload("res://maps/audio/tit_4.ogg"), preload("res://maps/audio/tit_5.ogg")]
const HERON := preload("res://maps/audio/heron_2.ogg")
const TREE_PERCHES := [Vector3(-16, 6.1, 23), Vector3(7, 5.2, 24), Vector3(-30, 5.4, 20)]
const BANK_PERCHES := [Vector3(-33, 2.4, -3), Vector3(19, 2.2, -9)]
const HOMES := [Vector2(-18.4, 4.0), Vector2(6.5, 4.1)]
var _calls_rng := RandomNumberGenerator.new()
var _silence := [0.0, 0.0]
var _actor: WeakRef
var _stock: WeakRef
var _fuji_soles: Soles


static func beds() -> Dictionary:
	# The shared "birds" layer is actually reed/leaf-tip rustle here. Real
	# birds are individual, spatial and time gated, not a repeating chorus.
	return {"birds": -22.0, "birds_stream": "res://maps/audio/reeds.ogg",
		"wind": -24.0, "shore": -10.0, "shore_stream": SHORE}


func setup(place) -> void:
	world = place
	name = "FujiShoreLife"
	rng.seed = 377626
	_calls_rng.seed = 377628
	_silence = [8.0, 51.0]
	world.add_child(self)
	for i in 2:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 9.0 if i == 0 else 14.0
		voice.max_distance = 48.0 if i == 0 else 76.0
		voice.attenuation_filter_cutoff_hz = 4500.0
		voice.attenuation_filter_db = -15.0
		add_child(voice)
		_voices.append(voice)
	# Distinguish materials on a *single* real terrain collider, using the
	# ground's paint at a successful walkable foot-ray hit. Add no collisions.
	if is_instance_valid(world._land):
		for body in world._land.get_children():
			if body is StaticBody3D: body.set_meta(&"footstep_surface", Soles.GROUND)
	if not world.scanned or not ResourceLoader.exists(DIR + "fry.glb"): return
	var close := _fish("fry", "l0", "bingeo", Vector3(.44, .47, .43), .095, .19)
	var far := _fish("fry", "l1", "bingeo", Vector3(.44, .47, .43), .095, .19)
	for i in HOMES.size():
		var route := route_for(world, i)
		if route.is_empty(): continue # Do not put a shoal in a future raised bank.
		_shoal([close, far], route, 9 if i == 0 else 13, .086, .29, .19)
		var school: Dictionary = _shoals.back()
		# Not yet inside the tree when built ahead; lay both LODs at the
		# correct home before their first visible physics/animation frame.
		for node in school.nodes:
			node.position = school.at
			node.set_instance_shader_parameter('centre', school.at)
	world.splashed.connect(startle)


## A small closed course in clear water, removed from the boats and shore;
## reject it rather than put a school on a bank/inside a future structure.
static func route_for(place, bank: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	var home: Vector2 = HOMES[bank]
	for i in 40:
		var a := TAU * float(i) / 40.0
		var p := home + Vector2(1.42 * cos(a) + .24 * sin(2*a), .92 * sin(a))
		var depth := .31 + .035 * sin(2*a + .4) + .07 * bank
		for offset: Vector2 in [Vector2.ZERO, Vector2(.8,.8), Vector2(-.8,.8), Vector2(.8,-.8), Vector2(-.8,-.8)]:
			var q := p + offset
			if place.drawn_height(q.x,q.y) > -depth-.17 or place.shore(q.x,q.y) > -1.3 or place.cast_blocked(Vector3(q.x,0,q.y)):
				return PackedVector3Array()
		points.append(Vector3(p.x, -depth, p.y))
	return points


## Listen to the exact game's period/weather. Winter flock chatter is sparse;
## no spring uguisu song, constant cicada, reservoir frogs or loud nightbirds.
static func call_gap(voice: int, hour: String, sky: String) -> float:
	if hour == "night" or sky == "rain": return 0.0
	var gap_s: float
	if voice == 0: gap_s = {"dawn": 23.0, "day": 38.0, "dusk": 66.0}.get(hour, 0.0)
	else: gap_s = {"dawn": 98.0, "day": 172.0, "dusk": 145.0}.get(hour, 0.0)
	return gap_s * (1.45 if sky == "fog" else (1.18 if sky == "overcast" else 1.0))


static func heard_here(hour: String, sky: String) -> PackedStringArray:
	var names := PackedStringArray(["호숫가 잔물결", "마른 잎과 갈대 소리"])
	if call_gap(0, hour, sky) > 0.0: names.append("나무 사이 작은 새")
	if call_gap(1, hour, sky) > 0.0: names.append("먼 물가의 왜가리")
	return names


func hear(period_id: String, weather_id: String) -> void:
	super.hear(period_id, weather_id)
	# Only a real angler takes Fuji's soles. Look/preview and mirror cameras
	# never receive them. Lake calls hear on the active map each played frame.
	if _actor == null or _actor.get_ref() == null:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null: lend_soles(cam.get_parent())


func lend_soles(walker: Node) -> void:
	if not (walker is CharacterBody3D) or not ("footsteps" in walker) or _actor != null and _actor.get_ref() != null: return
	var original = walker.get("footsteps")
	if not (original is CommonSoles) or original is Soles: return
	_fuji_soles = Soles.new()
	_fuji_soles.place = world
	add_child(_fuji_soles)
	_fuji_soles.set_enabled(original.enabled)
	original.set_enabled(false)
	_actor = weakref(walker)
	_stock = weakref(original)
	walker.set("footsteps", _fuji_soles)


func _exit_tree() -> void:
	# Lake removes the previous map before arriving at the next one. If another
	# owner already installed a provider, do not overwrite it on exit.
	var walker = _actor.get_ref() if _actor != null else null
	var original = _stock.get_ref() if _stock != null else null
	if is_instance_valid(walker) and is_instance_valid(original) and walker.get("footsteps") == _fuji_soles:
		walker.set("footsteps", original)
		original.set_enabled(_fuji_soles.enabled)
	_actor = null
	_stock = null


func power(on: bool) -> void:
	if not on:
		for v in _voices: v.stop()
		if is_instance_valid(_fuji_soles): _fuji_soles.hush()


func _birds(dt: float) -> void:
	if not world.audible:
		return
	for i in _voices.size():
		var gap_s := call_gap(i, period, weather)
		var v: AudioStreamPlayer3D = _voices[i]
		if gap_s <= 0.0:
			if v.playing: v.stop()
			continue
		_silence[i] = minf(float(_silence[i]), 1.6 * gap_s) - dt
		if _silence[i] > 0.0: continue
		_silence[i] = _calls_rng.randf_range(.62, 1.58) * gap_s
		var stands: Array = TREE_PERCHES if i == 0 else BANK_PERCHES
		var perch: Vector3 = stands[_calls_rng.randi() % stands.size()]
		if perch.distance_squared_to(_seen) > v.max_distance * v.max_distance: continue
		v.position = perch
		v.stream = TIT[_calls_rng.randi() % TIT.size()] if i == 0 else HERON
		v.volume_db = (-10.0 if i == 0 else -14.5) + _calls_rng.randf_range(-1.8, .8)
		v.pitch_scale = _calls_rng.randf_range(.985, 1.016)
		v.play()


func _process(dt: float) -> void:
	dt = minf(dt, .1)
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var eye := cam.global_position
	if _seen == Vector3.ZERO or eye.distance_to(_seen) > 6.0: _seen = eye
	_speed = lerpf(_speed, Vector2(eye.x - _seen.x, eye.z - _seen.z).length()/maxf(dt,.001), minf(1.0,6.0*dt))
	_seen = eye
	_still = _still + dt if _speed < .25 else 0.0
	_birds(dt)
	if not _shoals.is_empty(): _swim(dt)
