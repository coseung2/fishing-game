extends Node3D
## What lives round the reservoir and what it sounds like. Schools of fry
## follow the shallows and gather under the pier, bolt when a float lands or
## somebody runs, and drift up to an angler who stands still. Carp cruise
## below them, skaters row over the surface, darters hunt, perch on the pier
## posts and, given a quiet angler, on the rod's tip. Frogs dive in ahead of
## footsteps. Leaves come down and lie on the water.
##
## The sounds run everywhere; what is seen is for the photoreal tier. Sounds
## follow the game's hour and weather (hear), like Soundscape's beds.
## Nothing here touches the fishing: no bite, no save, no shared random state.

const DIR := 'res://assets/photoreal/life/'
const AUDIO := 'res://maps/audio/'
## Decibels of each looping bed by part of the day.
const BEDS := {
	'reservoir_day': {'dawn': -20.0, 'day': -12.0, 'dusk': -20.0, 'night': -80.0},
	'reservoir_rain': {'dawn': -80.0, 'day': -80.0, 'dusk': -80.0, 'night': -80.0},
	'reservoir_night': {'dawn': -20.0, 'day': -80.0, 'dusk': -14.0, 'night': -9.0},
}
## What the weather does to the insects and to the frogs, in decibels.
const INSECTS := {'clear': 0.0, 'overcast': -2.0, 'rain': -16.0, 'fog': -4.0}
## One-off calls: the voice, its name for the lodge's page, where it comes
## from, its level, and the mean seconds between calls by part of the day
## (0: silent). wet: rain brings it out, so the gap shortens and any hour will do.
const CALLS := [
	{'id': 'pond_frog', 'name': '참개구리', 'takes': 5, 'from': 'reeds', 'db': -9.0, 'gap': {'dawn': 22.0, 'day': 34.0, 'dusk': 12.0, 'night': 9.0}, 'wet': true},
	{'id': 'tree_frog', 'name': '청개구리', 'takes': 3, 'from': 'reeds', 'db': -13.0, 'gap': {'dawn': 45.0, 'day': 0.0, 'dusk': 16.0, 'night': 10.0}, 'wet': true},
	{'id': 'woodpecker', 'name': '딱따구리', 'takes': 4, 'from': 'wood', 'db': -6.0, 'gap': {'dawn': 32.0, 'day': 48.0, 'dusk': 0.0, 'night': 0.0}, 'wet': false},
	{'id': 'eagle_owl', 'name': '수리부엉이', 'takes': 3, 'from': 'wood', 'db': -7.0, 'gap': {'dawn': 0.0, 'day': 0.0, 'dusk': 80.0, 'night': 42.0}, 'wet': false},
	{'id': 'tit', 'name': '박새', 'takes': 5, 'from': 'wood', 'db': -9.0, 'gap': {'dawn': 11.0, 'day': 19.0, 'dusk': 40.0, 'night': 0.0}, 'wet': false},
	{'id': 'heron', 'name': '왜가리', 'takes': 2, 'from': 'reeds', 'db': -12.0, 'gap': {'dawn': 75.0, 'day': 170.0, 'dusk': 90.0, 'night': 0.0}, 'wet': false},
	{'id': 'dock_creak', 'name': '잔교 삐걱이는 소리', 'takes': 3, 'from': 'pier', 'db': -17.0, 'gap': {'dawn': 26.0, 'day': 26.0, 'dusk': 26.0, 'night': 26.0}, 'wet': true},
	{'id': 'frog_plop', 'name': '', 'takes': 2, 'from': 'edge', 'db': -12.0, 'gap': {'dawn': 60.0, 'day': 90.0, 'dusk': 40.0, 'night': 32.0}, 'wet': true},
]
const RAIN_GAP := 6.0
const VOICES := 4
## Bearings the waterline is measured at.
const BEARINGS := 256

## The calls heard here; StreamLife leaves out what a stream has not.
var calls: Array = CALLS
## And which of the looping beds.
var beds: Array = BEDS.keys()

var world
var rng := RandomNumberGenerator.new()
var period := 'day'
var weather := 'clear'
## The tip of the angler's rod while it is still, else INF (Lake sets it).
var rod_tip := Vector3.INF
var _edge := PackedFloat32Array()
var _beds := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next := {}
var _reeds: AudioStreamPlayer3D
var _clock := 0.0
var _seen := Vector3.ZERO
var _speed := 0.0
var _still := 0.0
## Decoration is off by default. Explicit opt-in remains for repeatable A/B tests.
## The explicit OFF flag wins if both are supplied; no setting or save field.
## SmeltShoals and CypressLife have their own installation paths and are unchanged.
var decorative_shoals := OS.get_cmdline_user_args().has("--decorative-shoals") and not OS.get_cmdline_user_args().has("--no-decorative-shoals")
var _shoals := []
var _darters := []
var _skaters := []
var _rings := []
var _ring_mm: MultiMesh
var _ring_mat: ShaderMaterial
var _leaf_mats: Array[ShaderMaterial] = []
var _falling: MultiMesh
var _body_mm: Array[MultiMesh] = []
var _skater_mm: MultiMesh
var _perches := PackedVector3Array()
var _silt: ShaderMaterial
var _frog_rest := 6.0
var _rise_in := 4.0


func setup(place) -> void:
	name = 'LakeLife'
	world = place
	world.add_child(self)
	rng.seed = 90210
	_find_edge()
	_set_sounds()
	world.splashed.connect(startle)
	if not world.scanned or not ResourceLoader.exists(DIR + 'fry.glb'): return
	_set_rings()
	_set_shoals()
	_set_skaters()
	_set_darters()
	_set_leaves()
	_set_deep()


# --- Sound ------------------------------------------------------------------

func _set_sounds() -> void:
	for id in beds:
		var bed := AudioStreamPlayer.new()
		bed.stream = load(AUDIO + id + '.ogg')
		# A cached stream may already be playing as another place's ambience.
		if not bed.stream.loop: bed.stream.loop = true
		bed.volume_db = -80.0
		add_child(bed)
		_beds[id] = bed
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 9.0
		v.attenuation_filter_cutoff_hz = 5200
		v.attenuation_filter_db = -16
		add_child(v)
		_voices.append(v)
	_reeds = AudioStreamPlayer3D.new()
	_reeds.stream = load(AUDIO + 'reeds.ogg')
	if not _reeds.stream.loop: _reeds.stream.loop = true
	_reeds.unit_size = 2.6
	_reeds.volume_db = -80.0
	add_child(_reeds)
	for call in calls: _next[call.id] = rng.randf_range(2.0, 14.0)


## The game's hour and weather; Lake says so every frame it plays.
func hear(period_id: String, weather_id: String) -> void:
	period = period_id
	weather = weather_id


static func bed_db(id: String, period_id: String, weather_id: String) -> float:
	if id == 'reservoir_rain': return -9.0 if weather_id == 'rain' else -80.0
	var db: float = BEDS[id].get(period_id, -80.0)
	return db if db <= -80.0 else db + float(INSECTS.get(weather_id, 0.0))


## Mean seconds between two calls now, or 0 while the animal keeps quiet.
static func gap(call: Dictionary, period_id: String, weather_id: String) -> float:
	var g: float = call.gap.get(period_id, 0.0)
	if weather_id == 'rain':
		return minf(g, RAIN_GAP * 2.0) if call.wet and g > 0.0 else (RAIN_GAP * 2.0 if call.wet else 0.0)
	return g


## What can be heard now, by name, for the lodge's page.
static func heard(period_id: String, weather_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if weather_id == 'rain': out.append('빗소리')
	if bed_db('reservoir_night', period_id, weather_id) > -30.0: out.append('귀뚜라미')
	if bed_db('reservoir_day', period_id, weather_id) > -30.0: out.append('풀벌레')
	for call in CALLS:
		if not call.name.is_empty() and gap(call, period_id, weather_id) > 0.0: out.append(call.name)
	return out


func _sing(dt: float) -> void:
	var on: bool = world.audible
	for id in _beds:
		var bed: AudioStreamPlayer = _beds[id]
		var want := bed_db(id, period, weather)
		var play: bool = on and want > -80.0
		bed.volume_db = lerpf(bed.volume_db, want, minf(1.0, dt * .7)) if bed.playing else -50.0
		if play and not bed.playing: bed.play(rng.randf() * bed.stream.get_length() * .8)
		elif bed.playing and (not on or (not play and bed.volume_db < -62.0)): bed.stop()
	var bank := _from_water(_seen)
	if on and absf(bank) < 9.0:
		var a := _bearing(_seen)
		if not _reeds.playing:
			_reeds.play(rng.randf() * 20.0)
			_reeds.position = _bank(a + .10, -.6)
		_reeds.position = _reeds.position.lerp(_bank(a + .10, -.6), minf(1.0, dt * .5))
		_reeds.volume_db = lerpf(_reeds.volume_db, -21.0 + 13.0 * world.wind_gust(_reeds.position), minf(1.0, dt * 1.5))
	elif _reeds.playing: _reeds.stop()
	for call in calls:
		var mean := gap(call, period, weather)
		if mean <= 0.0: continue
		_next[call.id] = minf(_next[call.id], mean * 2.0) - dt
		if _next[call.id] > 0.0: continue
		_next[call.id] = mean * rng.randf_range(.45, 1.6)
		var at := _from(call.from)
		if call.id == 'frog_plop': _ring(at, .55, .75, 1.6)
		if on: say(call.id, at, call.db)


## Somewhere fitting for a call to come from, near enough to be heard.
func _from(kind: String) -> Vector3:
	var a := _bearing(_seen) + rng.randf_range(-.75, .75)
	match kind:
		'reeds': return _bank(a, rng.randf_range(-1.0, .8)) + Vector3.UP * .2
		'edge': return _bank(a, -.9)
		'pier': return Vector3([-1.38, 1.38][rng.randi() % 2], .3, 23.3 + 3.0 * rng.randi_range(0, 5))
	return _bank(a, rng.randf_range(12.0, 26.0)) + Vector3.UP * 7.0


## One of a call's recordings: id.ogg, id_2.ogg and so on.
static func take(id: String, pick: int) -> String:
	for call in CALLS:
		if call.id == id and pick % int(call.takes) > 0: return '%s_%d' % [id, pick % int(call.takes) + 1]
	return id


func say(id: String, at: Vector3, db: float) -> void:
	if not world.audible: return
	for v in _voices:
		if v.playing: continue
		v.stream = load(AUDIO + take(id, rng.randi()) + '.ogg')
		v.position = at
		v.volume_db = db + rng.randf_range(-3.0, 1.0)
		v.pitch_scale = rng.randf_range(.94, 1.07)
		v.play()
		return


# --- What moves ---------------------------------------------------------------

## Where round the water a point lies, as _bank counts it.
func _bearing(p: Vector3) -> float: return atan2(p.x, p.z)


## Which way open water lies from a point in the shallows.
func _inward(p: Vector3) -> Vector3: return -Vector3(p.x, 0, p.z).normalized()


## A point on the bank at this bearing, off metres up from the waterline.
## The waterline is where the ground itself comes up through the lake: the
## lodge's raised yard reaches out past the map's own shore().
func _bank(a: float, off: float) -> Vector3:
	var turn := fposmod(a / TAU * BEARINGS, float(BEARINGS))
	var i := int(turn) % BEARINGS
	var r := lerpf(_edge[i], _edge[(i + 1) % BEARINGS], turn - floorf(turn)) + off
	return Vector3(sin(a) * r, 0.0, cos(a) * r)


## Metres up the bank from the waterline; below zero out on the lake.
func _from_water(p: Vector3) -> float:
	return Vector2(p.x, p.z).length() - Vector2(_bank(atan2(p.x, p.z), 0.0).x, _bank(atan2(p.x, p.z), 0.0).z).length()


func _find_edge() -> void:
	for i in BEARINGS:
		var a := i * TAU / BEARINGS
		var lo := 18.0
		var hi := 52.0
		# Out from the middle to the first dry ground, then close in on it.
		var out := lo
		while out < hi and world.height(sin(a) * out, cos(a) * out) < 0.0: out += .5
		lo = out - .5
		hi = out
		for k in 7:
			var mid := (lo + hi) * .5
			if world.height(sin(a) * mid, cos(a) * mid) < 0.0: lo = mid
			else: hi = mid
		_edge.append(lo)


func _shape(file: String, part: String) -> Mesh:
	var scene: Node = load(DIR + file + '.glb').instantiate()
	var node: MeshInstance3D = scene.find_child(part, true, false)
	var mesh: Mesh = node.mesh
	scene.free()
	return mesh


func _many(mesh: Mesh, count: int, reach: float, layers := 2) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	world.unseen(mm)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.layers = layers # Out of the lake's mirror (layer 1) unless asked.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	add_child(node)
	return node


func _fish(file: String, level: String, skin: String, tint: Vector3, wag: float, cruise: float) -> ArrayMesh:
	var mesh: ArrayMesh = _shape(file, level).duplicate()
	for i in mesh.get_surface_count():
		var fins := mesh.surface_get_material(i) != null and mesh.surface_get_material(i).resource_name == 'fins'
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/Shoal.gdshader')
		m.set_shader_parameter('skin', load('res://catch/models/' + skin + ('_fins.webp' if fins else '_body.webp')))
		m.set_shader_parameter('fins', 1.0 if fins else 0.0)
		m.set_shader_parameter('tint', tint)
		m.set_shader_parameter('wag', wag)
		m.set_shader_parameter('cruise', cruise)
		mesh.surface_set_material(i, m)
	return mesh


func _set_shoals() -> void:
	var fry := []
	if decorative_shoals:
		fry = [_fish('fry', 'l0', 'minnow', Vector3(.34, .34, .25), .11, .10),
			_fish('fry', 'l1', 'minnow', Vector3(.34, .34, .25), .11, .10)]
	# Along the shallows, most of them where people stand, and two that hang
	# about the pier's piles.
	for home in [.16, -.17, .42, -.46, .85, -.95, 1.7, -1.8, 2.6, -2.7]:
		var path := PackedVector3Array()
		if decorative_shoals:
			for i in 40:
				var u := i * TAU / 40.0
				path.append(_swum(_bank(home + .13 * cos(u), -1.5 + .8 * sin(u)), .22))
		else: path.resize(40) # Only the length is needed to advance the visual RNG.
		_shoal(fry, _clear_way(path, .22) if decorative_shoals else path, rng.randi_range(60, 100), .066, .32, .16)
	for side in [-1.0, 1.0]:
		var path := PackedVector3Array()
		if decorative_shoals:
			for i in 40:
				var u := i * TAU / 40.0
				path.append(_swum(Vector3(side * 2.1 + 1.0 * cos(u), 0, 29.5 + 4.6 * sin(u)), .26))
		else: path.resize(40) # Only the length is needed to advance the visual RNG.
		_shoal(fry, _clear_way(path, .26) if decorative_shoals else path, 90, .068, .36, .15)
	var carp := []
	if decorative_shoals:
		carp = [_fish('carp', 'l0', 'common_carp', Vector3(.42, .37, .27), .085, .30),
			_fish('carp', 'l1', 'common_carp', Vector3(.42, .37, .27), .085, .30)]
	for k in 4:
		var path := PackedVector3Array()
		var turn := rng.randf() * TAU
		if decorative_shoals:
			for i in 56:
				var u := i * TAU / 56.0
				path.append(_swum(Vector3((3.6 + 1.1 * k) * cos(u + turn) + sin(u * 2.0) * 1.2, 0, 27.5 + (6.5 - .6 * k) * sin(u + turn)), .48 + .10 * k))
		else: path.resize(56) # Only the length is needed to advance the visual RNG.
		_shoal(carp, _clear_way(path, .48 + .10 * k) if decorative_shoals else path, 1 + k % 2, .52 + .09 * k, .8, .24, true)


## The point at the depth a school keeps there: under the surface, off the bed.
func _swum(at: Vector3, deep: float) -> Vector3:
	for i in 24:
		if world.height(at.x, at.z) < -.22: break
		at += _inward(at) * .15
	return Vector3(at.x, minf(-.07, maxf(-deep, world.height(at.x, at.z) + .10)), at.z)


## The bed heaves between two points of a path as well: draw both in toward the
## open lake until the way between them is deep enough to swim.
func _clear_way(path: PackedVector3Array, deep: float) -> PackedVector3Array:
	for sweep in 60:
		var clear := true
		for i in path.size():
			var k := (i + 1) % path.size()
			for j in [.25, .5, .75]:
				var p := path[i].lerp(path[k], j)
				if world.height(p.x, p.z) < p.y - .07: continue
				clear = false
				for e in [i, k]: path[e] = _swum(path[e] + _inward(path[e]) * .12, deep)
		if clear: break
	return path


func _shoal(meshes: Array, path: PackedVector3Array, count: int, long: float, half: float, pace: float, big := false) -> void:
	var nodes := []
	for mesh in meshes: nodes.append(_many(mesh, count, 4.0))
	for i in count:
		# Denser toward the middle, longer than it is wide; the near and the
		# far shape swim in the same places.
		var a := rng.randf() * TAU
		var r := half * pow(rng.randf(), .62)
		var s := long * rng.randf_range(.72, 1.25)
		var slot := Vector3(cos(a) * r * 1.7, rng.randf_range(-.07, .05), sin(a) * r)
		if big: slot = Vector3(-.7 * i, -.05 * i, .35 * i)
		var place := Transform3D(Basis.from_scale(Vector3.ONE * s), slot)
		var own := Color(rng.randf(), rng.randf(), .05 + .05 * rng.randf() if not big else .10, rng.randf() if not big else 0.0)
		for node in nodes:
			node.multimesh.set_instance_transform(i, place)
			node.multimesh.set_instance_custom_data(i, own)
	# OFF still consumes the same decoration-only random stream so the other
	# animals, calls and surface rings start and continue at the same places.
	if nodes.is_empty():
		rng.randi() # path start
		rng.randf() # yaw
		rng.randf() # beat
		rng.randf() # seed
		return
	# Their shadows slide over the bed below them: nothing says hanging in
	# water more plainly.
	nodes[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	nodes[0].visibility_range_end = 7.0 if not big else 9.0
	nodes[-1].visibility_range_begin = 7.0 if not big else 9.0
	nodes[-1].visibility_range_end = 26.0 if not big else 34.0
	var from := rng.randi() % path.size()
	_shoals.append({'nodes': nodes, 'path': path, 's': float(from), 'pace': pace, 'speed': pace, 'yaw': rng.randf() * TAU,
		'beat': rng.randf() * 9.0, 'fear': 0.0, 'dart': Vector3.ZERO, 'push': Vector3.ZERO, 'curve': 0.0, 'big': big, 'seed': rng.randf() * 100.0, 'at': path[from]})


## Something broke the surface at p: fry close by bolt away from it.
func startle(p: Vector3, force := 1.0) -> void:
	for s in _shoals:
		var away: Vector3 = s.at - p
		away.y = 0.0
		var near := away.length()
		var reach := (3.6 if not s.big else 2.6) * clampf(.5 + force, .6, 1.4)
		if near > reach: continue
		s.fear = maxf(s.fear, 1.0 - .5 * near / reach)
		s.push = away.normalized() * (1.9 if not s.big else 1.5) * s.fear


func _swim(dt: float) -> void:
	for s in _shoals:
		var path: PackedVector3Array = s.path
		var n := path.size()
		var gone: float = Vector2(s.at.x - _seen.x, s.at.z - _seen.z).length()
		if gone > 42.0: continue
		if _speed > 4.2 and gone < 3.0 and s.fear < .2: startle(_seen, .7)
		var i := int(s.s) % n
		var here := path[i].lerp(path[(i + 1) % n], fposmod(s.s, 1.0))
		var step := maxf(.02, path[i].distance_to(path[(i + 1) % n]))
		var want: float = s.pace * (.75 + .5 * sin(_clock * .23 + s.seed) * sin(_clock * .11 + s.seed * 2.0))
		if _still > 6.0 and gone < 4.5 and not s.big and s.fear < .1:
			# Somebody quiet on the bank: they come and hang about in front.
			var ahead := path[(i + 2) % n]
			var closer: bool = Vector2(ahead.x - _seen.x, ahead.z - _seen.z).length() < gone
			want = s.pace * (.9 if closer else .12)
		s.speed = lerpf(s.speed, want, minf(1.0, dt * .8))
		s.s = fposmod(s.s + s.speed * dt / step, float(n))
		s.fear = maxf(0.0, s.fear - dt * .42)
		s.push = s.push.lerp(Vector3.ZERO, minf(1.0, dt * 1.9))
		s.dart = (s.dart + s.push * dt).lerp(Vector3.ZERO, minf(1.0, dt * .16))
		var at: Vector3 = here + s.dart
		if world.height(at.x, at.z) > at.y - .06:
			s.dart *= .86
			at = here + s.dart
		var v: Vector3 = at - s.at
		v.y = 0.0
		var pace := v.length() / maxf(dt, .001)
		if pace > .01:
			var turn: float = wrapf(atan2(-v.z, v.x) - s.yaw, -PI, PI)
			var turned: float = turn * minf(1.0, dt * (2.2 + 9.0 * s.fear))
			s.yaw += turned
			s.curve = lerpf(s.curve, clampf(turned / maxf(dt * pace, .001) * .10, -.5, .5), minf(1.0, dt * 2.0))
		s.at = at
		s.beat += dt * ((9.0 if not s.big else 2.3) + pace * (26.0 if not s.big else 5.0))
		var tight: float = 1.0 + .22 * sin(_clock * .31 + s.seed) + 1.1 * s.fear
		for node in s.nodes:
			node.transform = Transform3D(Basis(Vector3.UP, s.yaw), at)
			node.set_instance_shader_parameter('centre', at)
			node.set_instance_shader_parameter('beat', fposmod(s.beat, TAU * 100.0))
			node.set_instance_shader_parameter('spread', tight)
			node.set_instance_shader_parameter('curve', s.curve)
			node.set_instance_shader_parameter('fear', s.fear)


func _set_rings() -> void:
	var card := PlaneMesh.new()
	card.size = Vector2(2, 2)
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load('res://maps/photoreal/WaterRings.gdshader')
	card.material = _ring_mat
	var node := _many(card, 28, 60.0)
	_ring_mm = node.multimesh
	for i in _ring_mm.instance_count:
		_ring_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .001), Vector3(0, -40, 0)))
		_rings.append(-99.0)


## A ring that spreads to size metres, strong 0..1, over seconds.
func _ring(p: Vector3, size: float, strong: float, seconds: float) -> void:
	if _ring_mm == null or Vector2(p.x - _seen.x, p.z - _seen.z).length() > 45.0: return
	var pick := 0
	for i in _rings.size():
		if _rings[i] < _rings[pick]: pick = i
	_rings[pick] = _clock + seconds
	_ring_mm.set_instance_transform(pick, Transform3D(Basis.from_scale(Vector3(size, 1, size)), Vector3(p.x, .014, p.z)))
	_ring_mm.set_instance_custom_data(pick, Color(fposmod(_clock, 64.0), strong, 1.0 / seconds, 0))


func _fade_rings() -> void:
	_ring_mat.set_shader_parameter('now', fposmod(_clock, 64.0))
	for i in _rings.size():
		if _rings[i] > 0.0 and _rings[i] < _clock:
			_rings[i] = -99.0
			_ring_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .001), Vector3(0, -40, 0)))


func _set_skaters() -> void:
	var mesh: ArrayMesh = _shape('strider', 'strider').duplicate()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color('4a3d30')
	m.roughness = .55
	mesh.surface_set_material(0, m)
	var node := _many(mesh, 26, 60.0)
	node.visibility_range_end = 0.0
	_skater_mm = node.multimesh
	for i in _skater_mm.instance_count:
		var home := _skater_home(i)
		_skaters.append({'home': home, 'at': home, 'v': Vector3.ZERO, 'yaw': rng.randf() * TAU, 'next': rng.randf() * 2.0, 'size': rng.randf_range(.018, .025)})


func _skater_home(i: int) -> Vector3:
	var home := _bank([.13, -.14, .3, -.33, .7, -.8][i % 6] + rng.randf_range(-.04, .04), rng.randf_range(-3.2, -.7))
	if i % 3 == 0: home = Vector3([-2.4, 2.5][i % 2] + rng.randf_range(-.6, .6), 0, rng.randf_range(24.0, 34.0))
	return home


func _skate(dt: float) -> void:
	for i in _skaters.size():
		var k: Dictionary = _skaters[i]
		if absf(k.at.x - _seen.x) + absf(k.at.z - _seen.z) > 26.0: continue
		k.next -= dt
		var scared: bool = _speed > 1.0 and Vector2(k.at.x - _seen.x, k.at.z - _seen.z).length() < 1.6
		if k.next <= 0.0 or (scared and k.next > .3):
			# One stroke of the middle legs, then a glide.
			k.next = rng.randf_range(.5, 3.2) if not scared else .25
			var back: Vector3 = k.home - k.at
			k.yaw += rng.randf_range(-.8, .8)
			if back.length() > .9: k.yaw = lerp_angle(k.yaw, atan2(-back.z, back.x), .7)
			k.v = Vector3(cos(k.yaw), 0, -sin(k.yaw)) * rng.randf_range(.35, .95)
			_ring(k.at, .20, .6, .9)
		k.v = k.v.lerp(Vector3.ZERO, minf(1.0, dt * 3.4))
		k.at += k.v * dt
		_skater_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, k.yaw).scaled(Vector3.ONE * k.size), k.at + Vector3.UP * .004))


## Where darters sit, and the open water they keep coming back over.
var hunt := Vector3(0, 0, 31)
var darter_tints := {'abdomen': Vector3(.20, .012, .004), 'thorax': Vector3(.085, .036, .012), 'eye': Vector3(.055, .010, .005)}
func _set_perches() -> void:
	for j in 6:
		for x in [-1.38, 1.38]: _perches.append(Vector3(x, 1.405, 23.3 + 3.0 * j))
	for a in [.12, -.13, .2, -.22, .34, -.36]: _perches.append(_bank(a, -.3) + Vector3.UP * .8)


func _set_darters() -> void:
	_set_perches()
	var body: ArrayMesh = _shape('dragonfly', 'body').duplicate()
	for i in body.get_surface_count():
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/Dragonfly.gdshader')
		m.set_shader_parameter('colour', darter_tints.get(body.surface_get_material(i).resource_name, Vector3(.3, .05, .02)))
		body.surface_set_material(i, m)
	var wings: ArrayMesh = _shape('dragonfly', 'wings').duplicate()
	var film := ShaderMaterial.new()
	film.shader = load('res://maps/photoreal/Dragonfly.gdshader')
	film.set_shader_parameter('part', 1.0)
	wings.surface_set_material(0, film)
	for mesh in [body, wings]: _body_mm.append(_many(mesh, 9, 60.0).multimesh)
	for i in 9:
		var at := _perches[(i * 5) % _perches.size()]
		_darters.append({'at': at, 'v': Vector3.ZERO, 'goal': at, 'perch': i % 2 == 0, 'landed': i % 2 == 0, 'next': rng.randf_range(2.0, 9.0), 'yaw': rng.randf() * TAU, 'beat': 0.0, 'size': rng.randf_range(.044, .054), 'rod': false})


func _dart(dt: float) -> void:
	for i in _darters.size():
		var d: Dictionary = _darters[i]
		d.next -= dt
		if d.rod:
			if rod_tip.is_finite(): d.goal = rod_tip + Vector3.UP * .008
			else:
				d.rod = false
				d.next = 0.0
		if d.landed and not d.rod and _speed > 1.2 and d.at.distance_to(_seen) < 1.5: d.next = 0.0
		if d.next <= 0.0:
			var pick := rng.randf()
			d.landed = false
			d.perch = pick < .45
			d.rod = false
			if d.perch and _still > 12.0 and rod_tip.is_finite() and d.at.distance_to(rod_tip) < 14.0 and not _darters.any(func(o): return o.rod) and pick < .22:
				d.rod = true
				d.goal = rod_tip
			elif d.perch:
				d.goal = _perches[rng.randi() % _perches.size()]
				if d.goal.distance_to(d.at) > 14.0 or _darters.any(func(o): return o != d and o.perch and o.goal.distance_to(d.goal) < .3): d.perch = false
			if not d.perch and not d.rod:
				d.goal = d.at + Vector3(rng.randf_range(-4.0, 4.0), 0, rng.randf_range(-4.0, 4.0))
				d.goal = d.goal.lerp(hunt, .18)
				d.goal.y = rng.randf_range(.45, 1.9)
			d.next = rng.randf_range(6.0, 16.0) if d.perch else rng.randf_range(.8, 3.6)
		var to: Vector3 = d.goal - d.at
		if d.landed:
			d.at = d.goal
			d.beat = lerpf(d.beat, 0.0, minf(1.0, dt * 9.0))
		else:
			# Darts fast, brakes hard and hangs on the spot.
			d.v = d.v.lerp(to.limit_length(1.0) * 5.2, minf(1.0, dt * 4.5))
			d.at += d.v * dt + Vector3(sin(_clock * 5.1 + i), cos(_clock * 6.3 + i * 2.0), sin(_clock * 4.3 + i * 3.0)) * .012 * dt * 6.0
			d.beat = lerpf(d.beat, 1.0, minf(1.0, dt * 12.0))
			if d.v.length() > .35: d.yaw = lerp_angle(d.yaw, atan2(-d.v.z, d.v.x), minf(1.0, dt * 9.0))
			if d.perch and to.length() < .05: d.landed = true
		var pose := Basis(Vector3.UP, d.yaw) * Basis(Vector3.BACK, .16 if d.landed else clampf(-d.v.length() * .05, -.25, .0))
		var lift: float = .135 * d.size if d.landed else 0.0
		for mm in _body_mm:
			mm.set_instance_transform(i, Transform3D(pose.scaled(Vector3.ONE * d.size), d.at + Vector3.UP * lift))
			mm.set_instance_custom_data(i, Color(d.beat, fposmod(i * .37, 1.0), 0, 0))


func _set_leaves() -> void:
	var cover = load('res://maps/photoreal/ScanCover.gd')
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/LeafDrift.gdshader')
		m.set_shader_parameter('colour', cover._texture({'scan': 'shrub_01'}, 'color'))
		m.set_shader_parameter('relief', cover._texture({'scan': 'shrub_01'}, 'normal'))
		m.set_shader_parameter('afloat', float(k))
		world.windy(m)
		_leaf_mats.append(m)
	for shape in 3:
		var leaf: ArrayMesh = _shape('leaves', 'leaf%d' % shape).duplicate()
		leaf.surface_set_material(0, _leaf_mats[1])
		var node := _many(leaf, 210, 60.0)
		for i in 210:
			# The breeze sets most of them against the lee bank and the pier.
			var a := atan2(world.wind_dir.x, world.wind_dir.y) + rng.randfn(0.0, .9) if i % 3 else rng.randf_range(-.35, .35)
			var at := _bank(a, -.25 - absf(rng.randfn(0.0, 2.4)))
			if i % 7 == 0: at = Vector3([-1.75, 1.75][i % 2] + rng.randfn(0.0, .22), 0, rng.randf_range(23.0, 37.0))
			node.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(.5, .95)), at))
	var single: ArrayMesh = _shape('leaves', 'leaf1').duplicate()
	single.surface_set_material(0, _leaf_mats[0])
	var falling := _many(single, 26, 400.0)
	falling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_falling = falling.multimesh
	for i in _falling.instance_count: _falling.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(.55, .95))))


## The water's own body: weed beds rooted in the shallows, leaning with the
## lake, and silt and tiny drifting life that give the light something to
## fall on between the surface and the bed.
func _set_deep() -> void:
	if world.get('_soil') == null: return # Weeds are rooted in the relief ground.
	var cover = load('res://maps/photoreal/ScanCover.gd')
	var beds := {'weed_ribbon': [], 'weed_bushy': []}
	for patch in 46:
		var a: float = [.17, -.18, .3, -.32, .5, -.55][patch % 6] + rng.randf_range(-.07, .07) if patch < 26 else rng.randf() * TAU
		var middle := _bank(a, rng.randf_range(-4.2, -1.5))
		if patch % 6 == 5: middle = Vector3([-2.7, 2.7][rng.randi() % 2], 0, rng.randf_range(31.0, 36.5))
		var kind: String = 'weed_ribbon' if rng.randf() < .68 else 'weed_bushy'
		for i in rng.randi_range(7, 17):
			var p := middle + Vector3(rng.randfn(0.0, .62), 0, rng.randfn(0.0, .62))
			var bed: float = world.height(p.x, p.z)
			if bed > -.28 or bed < -1.9: continue
			# Never standing out of the water: ribbons reach .8 m at size 1.
			var size := minf(rng.randf_range(.6, 1.15), (-bed + .12) / (1.1 if kind == 'weed_ribbon' else .5))
			beds[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled((Vector3(.72, 1.4, .72) if kind == 'weed_ribbon' else Vector3.ONE) * size), Vector3(p.x, bed - .03, p.z)))
	# The weed lines fish patrol (Reservoir.POINTS), thick enough to see from
	# the bank and cast along.
	var thick := RandomNumberGenerator.new()
	thick.seed = 311
	for point in world.get('POINTS') if world.get('POINTS') != null else []:
		if point[3] != 'weedline': continue
		var middle := Vector2(point[0], point[1])
		var out: Vector2 = (middle * .97 - middle).normalized()
		for i in 190:
			# A band along the bank, its lake side sharp.
			var p := middle - out * absf(thick.randfn(0.0, 1.0)) + out.orthogonal() * thick.randf_range(-3.4, 3.4)
			var bed: float = world.height(p.x, p.y)
			if bed > -.3 or bed < -2.0: continue
			var kind := 'weed_ribbon' if thick.randf() < .6 else 'weed_bushy'
			var size := minf(thick.randf_range(.9, 1.5), (-bed + .10) / (1.1 if kind == 'weed_ribbon' else .5))
			beds[kind].append(Transform3D(Basis(Vector3.UP, thick.randf() * TAU).scaled((Vector3(.72, 1.4, .72) if kind == 'weed_ribbon' else Vector3.ONE) * size), Vector3(p.x, bed - .03, p.y)))
	for kind in beds:
		world._soil.dress(cover.skin(world, kind))
		var had: int = world.get_child_count()
		cover.spread(world, kind, beds[kind], 8.0, 24.0)
		for i in range(had, world.get_child_count()):
			if world.get_child(i) is GeometryInstance3D: world.get_child(i).layers = 2
	_set_silt()


func _set_silt() -> void:
	var speck := QuadMesh.new()
	speck.size = Vector2(2, 2)
	_silt = ShaderMaterial.new()
	_silt.shader = load('res://maps/photoreal/Silt.gdshader')
	speck.material = _silt
	var node := _many(speck, 900, 400.0)
	for i in 900:
		node.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf(), rng.randf(), rng.randf()) * 9.0))
		node.multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))


## A frog sitting at the water's edge goes in ahead of whoever walks up, and
## fish come up to feed out on the lake.
func _stir(dt: float) -> void:
	_frog_rest -= dt
	var bank := _from_water(_seen)
	if _frog_rest <= 0.0 and _speed > .8 and bank < 2.6 and bank > -.5:
		_frog_rest = rng.randf_range(16.0, 45.0)
		var at := _bank(_bearing(_seen) + rng.randf_range(-.07, .07), -.7)
		_ring(at, .6, .8, 1.8)
		say('frog_plop', at, -8.0)
		startle(at, .4)
	_rise_in -= dt
	if _rise_in > 0.0 or _ring_mm == null: return
	_rise_in = -log(maxf(.02, rng.randf())) * 5.0 + 1.0
	var a := rng.randf() * TAU
	var at := Vector3(_seen.x, 0, _seen.z) + Vector3(cos(a), 0, sin(a)) * rng.randf_range(6.0, 24.0)
	if world.height(at.x, at.z) > -.5 or world.cast_blocked(at): return
	_ring(at, rng.randf_range(.7, 1.3), .75, rng.randf_range(2.2, 3.4))


func _process(dt: float) -> void:
	dt = minf(dt, .1)
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var eye := cam.global_position
		if _seen == Vector3.ZERO or eye.distance_to(_seen) > 6.0: _seen = eye
		_speed = lerpf(_speed, Vector2(eye.x - _seen.x, eye.z - _seen.z).length() / maxf(dt, .001), minf(1.0, dt * 6.0))
		_seen = eye
		_still = _still + dt if _speed < .25 else 0.0
	_sing(dt)
	_stir(dt)
	if _ring_mm != null: _fade_rings()
	_swim(dt)
	_skate(dt)
	_dart(dt)
	for m in _leaf_mats: m.set_shader_parameter('eye', _seen)
	if cam != null and _silt != null:
		# Round the patch of water in front of the eye, which is where it looks.
		var ahead := -cam.global_basis.z
		_silt.set_shader_parameter('middle', _seen + Vector3(ahead.x, 0, ahead.z) * 3.2)
	# Leaves come down under the trees, hardly any out on the open lake.
	if _falling != null: _falling.visible_instance_count = int(_falling.instance_count * clampf(remap(_from_water(_seen), -14.0, 3.0, .15, 1.0), .15, 1.0))
