extends "res://maps/LakeLife.gd"
## What lives on the mudflat in autumn. Shorebirds on their way south work the
## water's edge: far eastern curlews, long bills down the crabs' holes, and
## parties of dunlin running and stopping; they lift off before anyone gets
## near and come down again farther along. Egrets stand in the runnels. Crabs
## feed at the mouths of their burrows and mudskippers lie about the wet
## margin, and all of them are gone when a foot falls close. The sounds are
## worked out here: the curlew's rising whistle, the dunlin's trill, and the
## mud ticking as the air goes out of it.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
const Weir := preload('res://scripts/fishing/Weir.gd')
const Works := preload('res://maps/photoreal/TidalWorks.gd')
const Wetland := preload('res://maps/photoreal/Wetland.gd')
const Near := preload('res://maps/photoreal/TidalNear.gd')
const RATE := 22050

## Where each party feeds, and where it goes when put up: [x offset from the
## water's edge, z, side] in turn.
const PARTIES := [
	{'kind': 'dunlin', 'count': 15, 'spread': 3.4, 'homes': [[1.6, -7.0, -1], [2.0, -44.0, -1], [1.8, -30.0, 1]]},
	{'kind': 'dunlin', 'count': 12, 'spread': 3.0, 'homes': [[2.2, -30.0, 1], [1.8, -52.0, 1], [2.0, -26.0, -1]]},
	{'kind': 'dunlin', 'count': 18, 'spread': 5.0, 'homes': [[3.0, -66.0, 1], [3.0, -84.0, -1]]},
	{'kind': 'curlew', 'count': 3, 'spread': 6.0, 'homes': [[10.0, -34.0, 1], [9.0, -58.0, 1], [10.0, -40.0, -1]]},
	{'kind': 'curlew', 'count': 4, 'spread': 9.0, 'homes': [[12.0, -24.0, -1], [14.0, -70.0, -1], [12.0, -46.0, 1]]},
	{'kind': 'egret', 'count': 1, 'spread': .8, 'homes': [[.5, -20.5, -1], [.6, -48.0, 1]]},
	{'kind': 'egret', 'count': 1, 'spread': .8, 'homes': [[.6, -37.0, 1], [.5, -64.0, -1]]},
]
## How each bird stands and feeds: metres high at the hip's pivot, the neck's
## root, pace, seconds between probes, how near one may come.
const BIRDS := {
	'dunlin': {'neck': Vector3(0, .115, -.055), 'dip': 1.05, 'pace': .34, 'rest': [.25, 1.4], 'shy': 11.0, 'stride': .022, 'wing': .19},
	'curlew': {'neck': Vector3(0, .335, -.12), 'dip': 1.25, 'pace': .30, 'rest': [.8, 4.0], 'shy': 19.0, 'stride': .055, 'wing': .48},
	'egret': {'neck': Vector3(0, .56, -.12), 'dip': 1.0, 'pace': .10, 'rest': [4.0, 15.0], 'shy': 17.0, 'stride': .07, 'wing': .72},
}

var _parties := []
var _crabs := []
var _crab_mm: MultiMesh
var _skippers := []
var _skipper_mm: Array[MultiMesh] = []
var _skipper_nodes: Array[MultiMeshInstance3D] = []
var _tunes := {}
var _next_call := {'curlew': 5.0, 'dunlin': 9.0, 'tick': 1.0}
var _crab_turn := 0


func _init() -> void:
	calls = CALLS.filter(func(c: Dictionary) -> bool: return c.id == 'heron')
	beds = ['reservoir_rain']


static func heard(period_id: String, weather_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if weather_id == 'rain': out.append('빗소리')
	if period_id != 'night': out.append_array(['마도요', '민물도요', '갈매기'])
	if period_id != 'night' and weather_id != 'rain': out.append('왜가리')
	out.append_array(['물결', '펄에서 방울 터지는 소리'])
	return out


# The creek's bank, for the shared parts: a bearing is how far down it, signed
# by the side.
func _find_edge() -> void: pass
func _bearing(p: Vector3) -> float: return p.z
func _inward(p: Vector3) -> Vector3: return Vector3(signf(Shape.cx(p.z) - p.x), 0, 0)
func _from_water(_p: Vector3) -> float: return 1.0e3 # No frogs, no reeds in the water.
func _bank(a: float, off: float) -> Vector3:
	var side := -1.0 if rng.randf() < .5 else 1.0
	var z := clampf(a * 9.0 if absf(a) < 2.0 else a, -90.0, 12.0)
	return Vector3(Shape.cx(z) + side * (Shape.half_width(z) + absf(off) + 2.0), .8, z)
func _set_shoals() -> void: pass
## The tidal flat draws no expanding target-rings on its shallow film. The
## base _stir() raises rings directly, so stop it here as well.
func _stir(_dt: float) -> void: pass
func _ring(_p: Vector3, _size: float, _strong: float, _seconds: float) -> void: pass
func _set_skaters() -> void: pass
func _skate(_dt: float) -> void: pass
func _set_darters() -> void: pass
func _dart(_dt: float) -> void: pass
func _set_leaves() -> void: pass
func _set_deep() -> void: pass


func setup(place) -> void:
	super.setup(place)
	_tunes = {'curlew': _curlew(), 'dunlin': _dunlin(), 'tick': _tick()}
	if not world.scanned: return
	_set_birds()
	_set_crabs()
	_set_skippers()
	Near.build(self)


## After dark the day birds are down: nothing white stands out on the flats.
func set_night(on: bool) -> void:
	for n: Node in world.find_children("*", "MultiMeshInstance3D", true, false):
		var m: MultiMeshInstance3D = n
		if m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader.resource_path.ends_with("TidalBird.gdshader"):
			m.visible = not on
	# The near clutter (shells, pellets, shards, clods) goes to the night mud's
	# own dim blue-grey instead of glowing as white flecks on the dark flat.
	for n: Node in world.find_children("*", "MultiMeshInstance3D", true, false):
		var m: MultiMeshInstance3D = n
		if m.material_override is ShaderMaterial:
			var sm: ShaderMaterial = m.material_override
			if sm.shader != null and (sm.shader.resource_path.ends_with("TidalNear.gdshader") or sm.shader.resource_path.ends_with("TidalBird.gdshader")):
				sm.set_shader_parameter('night', 1.0 if on else 0.0)
	# Mudskippers are diurnal; their pale flanks would read as white flecks at night.
	for n: MultiMeshInstance3D in _skipper_nodes:
		n.visible = not on
	if on and world != null and world.water != null and world.water.material_override is ShaderMaterial:
		# The creek keeps the night sky and moon path in its surface; TidalFlat's
		# near-black night multiplier left it as a black plane.
		var wm: ShaderMaterial = world.water.material_override
		wm.set_shader_parameter('reflect_far', Vector3(1.10, 1.23, 1.52))
		wm.set_shader_parameter('reflect_near', Vector3(.90, 1.04, 1.30))
		wm.set_shader_parameter('night_reflect', 1.0)


# --- Sounds worked out here ------------------------------------------------------

static func _sound(seconds: float, wave: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(seconds * RATE)
	data.resize(count * 2)
	for i in count: data.encode_s16(i * 2, int(clampf(wave.call(i / float(RATE)), -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


## "Cur-lee": two low notes and three that rise and break.
static func _curlew() -> AudioStreamWAV:
	var notes := [[0.0, .30, 1150.0, 1350.0], [.42, .30, 1180.0, 1420.0], [.86, .42, 1250.0, 2150.0], [1.36, .42, 1300.0, 2250.0], [1.86, .46, 1320.0, 2180.0]]
	var turn := [0.0]
	var next := [0]
	return _sound(2.5, func(t: float) -> float:
		var out := 0.0
		# The five notes are chronological and disjoint. Samples arrive in
		# chronological order, so a finished note cannot sound again.
		while next[0] < notes.size():
			var n: Array = notes[next[0]]
			var u: float = (t - n[0]) / n[1]
			if u < 0.0: break
			if u > 1.0:
				next[0] += 1
				continue
			var f := lerpf(n[2], n[3], u * u) * (1.0 + .012 * sin(TAU * 27.0 * t))
			turn[0] += TAU * f / RATE
			var loud := pow(sin(PI * u), .6)
			out += (sin(turn[0]) + .16 * sin(turn[0] * 2.0) + .05 * sin(turn[0] * 3.0)) * loud * .55
			break
		return out)


## A rough falling trill.
static func _dunlin() -> AudioStreamWAV:
	var turn := [0.0]
	return _sound(.62, func(t: float) -> float:
		var u := t / .62
		turn[0] += TAU * lerpf(3350.0, 2500.0, u) * (1.0 + .05 * sin(TAU * 46.0 * t)) / RATE
		return sin(turn[0]) * (.45 + .55 * maxf(0.0, sin(TAU * 46.0 * t))) * pow(sin(PI * u), .7) * .4)


## Bubbles letting go in wet mud, a few at a time, each a short rising blip.
static func _tick() -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var pops := []
	for i in 13: pops.append([r.randf_range(0.0, 1.3), r.randf_range(700.0, 2100.0), r.randf_range(.10, .5), r.randf_range(90.0, 220.0)])
	# A pop is silent outside its 60 ms window. Accumulate the active
	# samples in the same pop order as the former full-sample scan.
	var count := int(1.5 * RATE)
	var samples := PackedFloat64Array()
	samples.resize(count)
	for p: Array in pops:
		# Include a sample beyond each rounded boundary, then apply the
		# original floating-point interval check.
		var first := maxi(0, int(floor(p[0] * RATE)) - 1)
		var end := mini(count, int(ceil((p[0] + .06) * RATE)) + 2)
		for i in range(first, end):
			var s: float = i / float(RATE) - p[0]
			if s < 0.0 or s > .06: continue
			samples[i] += sin(TAU * p[1] * s * (1.0 + 9.0 * s)) * exp(-s * p[3]) * p[2]
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count: data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


func _voice(tune: String, at: Vector3, db: float) -> void:
	if not world.audible: return
	for v in _voices:
		if v.playing: continue
		v.stream = _tunes[tune]
		v.position = at
		v.volume_db = db + rng.randf_range(-3.0, 1.0)
		v.pitch_scale = rng.randf_range(.93, 1.08)
		v.play()
		return


func _call(dt: float) -> void:
	for id: String in _next_call:
		_next_call[id] -= dt
		if _next_call[id] > 0.0: continue
		var quiet := 3.0 if weather == 'rain' or weather == 'fog' else 1.0
		if id == 'tick':
			_next_call[id] = rng.randf_range(1.6, 5.0)
			var a := rng.randf() * TAU
			var at := _seen + Vector3(cos(a) * 3.5, -1.4, sin(a) * 3.5)
			if weather != 'rain' and Shape.shore(at.x, at.z) > .3 and at.z < 21.0: _voice('tick', at, -23.0)
			continue
		_next_call[id] = rng.randf_range(14.0, 48.0) * quiet
		if period == 'night': continue
		var from := Vector3(rng.randf_range(-40, 40), 1.0, rng.randf_range(-70, -10))
		for p: Dictionary in _parties: if p.kind == id: from = p.at + Vector3.UP * .4
		_voice(id, from, -9.0 if id == 'curlew' else -16.0)


# --- Bodies ----------------------------------------------------------------------

## A body drawn through rings [middle, half width, half height, back colour,
## belly colour, how far it goes with the head].
static func _loft(st: SurfaceTool, rings: Array, sides: int) -> void:
	var rows := []
	for i in rings.size():
		var r: Array = rings[i]
		var way: Vector3 = (rings[mini(i + 1, rings.size() - 1)][0] - rings[maxi(i - 1, 0)][0]).normalized()
		var across := Vector3.RIGHT
		var up := across.cross(way).normalized()
		var row := []
		for s in sides + 1:
			var a := TAU * s / sides
			var n := across * cos(a) + up * sin(a)
			var back := smoothstep(-.35, .30, sin(a))
			row.append([r[0] + across * cos(a) * r[1] + up * sin(a) * r[2], n, (r[4] as Color).lerp(r[3], back), r[5]])
		rows.append(row)
	for i in rows.size() - 1:
		for s in sides:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var v: Array = rows[i + k.y][s + k.x]
				st.set_normal(v[1])
				st.set_color(v[2])
				st.set_uv(Vector2(v[3], 0))
				st.add_vertex(v[0])


## A thin limb through points; `leg` and how far down each is go into UV.y.
static func _limb(st: SurfaceTool, points: Array, radius: float, colour: Color, leg: float, tall: float, sides := 5) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var way := (b - a).normalized()
		var u := way.cross(Vector3.RIGHT if absf(way.x) < .9 else Vector3.UP).normalized()
		var v := way.cross(u)
		for s in sides:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var c := TAU * (s + k.x) / sides
				var n := u * cos(c) + v * sin(c)
				var p := (b if k.y == 1 else a) + n * radius
				st.set_normal(n)
				st.set_color(colour)
				st.set_uv(Vector2(0, leg * clampf(1.0 - p.y / tall, 0.0, 1.0) if leg != 0.0 else 0.0))
				st.add_vertex(p)


static func _lin(hex: String) -> Color: return Color(hex).srgb_to_linear()


static func _legs(st: SurfaceTool, hip: Vector3, wide: float, radius: float, colour: Color, toe: float) -> void:
	for side: float in [-1.0, 1.0]:
		var knee := Vector3(side * wide, hip.y * .52, hip.z + hip.y * .10)
		var foot := Vector3(side * wide * 1.05, radius, hip.z - .01)
		_limb(st, [Vector3(side * wide * .9, hip.y, hip.z), knee, foot], radius, colour, side, hip.y)
		for a: float in [-.5, 0.0, .5]: _limb(st, [foot, foot + Vector3(sin(a), 0, -cos(a)) * toe], radius * .7, colour, side, hip.y, 4)
		_limb(st, [foot, foot + Vector3(0, 0, toe * .4)], radius * .6, colour, side, hip.y, 3)


static func _bird(kind: String, flying: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		'dunlin':
			var back := _lin('7d7669')
			var side := _lin('d9d4c8')
			var bill := _lin('1c1a18')
			var rings := [[Vector3(0, .098, .100), .004, .003, back, side, 0.0], [Vector3(0, .102, .075), .017, .010, back * .8, side, 0.0], [Vector3(0, .105, .040), .029, .026, back, side, 0.0], [Vector3(0, .106, 0), .036, .034, back, side, 0.0], [Vector3(0, .113, -.035), .031, .031, back * .92, side, 0.0],
				[Vector3(0, .126, -.060), .020, .020, back, side * .8, .4], [Vector3(0, .143, -.071), .0165, .017, back, side * .85, .9], [Vector3(0, .150, -.084), .0150, .0155, back * .85, side * .9, 1.0], [Vector3(0, .148, -.099), .0085, .009, back, side * .8, 1.0],
				[Vector3(0, .146, -.106), .0032, .0034, bill, bill, 1.0], [Vector3(0, .142, -.122), .0024, .0024, bill, bill, 1.0], [Vector3(0, .134, -.138), .0014, .0014, bill, bill, 1.0]]
			if flying: for r in rings: r[1] *= .80; r[2] *= .80
			_loft(st, rings, 12)
			for s: float in [-1.0, 1.0]: _limb(st, [Vector3(s * .0135, .152, -.089), Vector3(s * .0155, .152, -.089)], .0022, _lin('0c0a09'), 0.0, 1.0, 5)
			if not flying: _legs(st, Vector3(0, .080, .004), .011, .0016, bill, .016)
		'curlew':
			var back := _lin('8c7556')
			var dark := _lin('5c4a35')
			var pale := _lin('c9b592')
			var bill := _lin('33261d')
			var rings := [[Vector3(0, .270, .235), .006, .004, dark, pale, 0.0], [Vector3(0, .278, .170), .038, .020, dark, pale, 0.0], [Vector3(0, .286, .090), .062, .050, back, pale, 0.0], [Vector3(0, .292, 0), .076, .071, dark.lerp(back, .5), pale, 0.0], [Vector3(0, .308, -.080), .062, .062, back, pale, 0.0],
				[Vector3(0, .345, -.130), .036, .038, back, pale, .35], [Vector3(0, .400, -.155), .022, .023, back, pale, .9], [Vector3(0, .450, -.165), .0195, .021, back, pale, 1.0], [Vector3(0, .478, -.180), .0235, .024, dark, pale, 1.0], [Vector3(0, .480, -.208), .020, .019, dark, pale, 1.0], [Vector3(0, .474, -.232), .0095, .0095, back, pale, 1.0],
				[Vector3(0, .470, -.246), .0052, .0056, bill, _lin('7a5245'), 1.0], [Vector3(0, .462, -.290), .0042, .0042, bill, _lin('6b483c'), 1.0], [Vector3(0, .442, -.340), .0034, .0034, bill, bill, 1.0], [Vector3(0, .410, -.386), .0027, .0027, bill, bill, 1.0], [Vector3(0, .378, -.412), .0018, .0018, bill, bill, 1.0]]
			if flying: for r in rings: r[1] *= .80; r[2] *= .80
			_loft(st, rings, 14)
			for s: float in [-1.0, 1.0]: _limb(st, [Vector3(s * .0205, .484, -.196), Vector3(s * .0232, .484, -.196)], .0034, _lin('0c0a09'), 0.0, 1.0, 6)
			if not flying: _legs(st, Vector3(0, .245, .010), .026, .0040, _lin('6f7a80'), .042)
		'egret':
			var white := _lin('e4e3dc')
			var grey := _lin('c3c4c2')
			var bill := _lin('c9a23a')
			var rings := [[Vector3(0, .440, .240), .010, .004, grey, grey, 0.0], [Vector3(0, .470, .150), .046, .026, white, grey, 0.0], [Vector3(0, .500, .040), .066, .070, white, grey, 0.0], [Vector3(0, .530, -.060), .058, .064, white, grey, 0.0], [Vector3(0, .565, -.125), .032, .036, white, white, .2],
				[Vector3(0, .620, -.150), .019, .020, white, white, .6], [Vector3(0, .690, -.130), .0145, .0155, white, white, .9], [Vector3(0, .760, -.108), .0135, .0145, white, white, 1.0], [Vector3(0, .815, -.125), .0145, .0150, white, white, 1.0], [Vector3(0, .842, -.158), .0170, .0165, white, white, 1.0], [Vector3(0, .840, -.195), .0125, .0115, white, white, 1.0],
				[Vector3(0, .836, -.215), .0062, .0066, bill, bill, 1.0], [Vector3(0, .826, -.270), .0038, .0040, bill, bill, 1.0], [Vector3(0, .815, -.312), .0012, .0012, bill, bill, 1.0]]
			# In the air its neck is drawn back and its legs trail.
			if flying:
				var tucked := [Vector3(0, .560, -.120), Vector3(0, .535, -.175), Vector3(0, .550, -.225), Vector3(0, .600, -.215), Vector3(0, .628, -.235), Vector3(0, .634, -.262), Vector3(0, .630, -.295), Vector3(0, .627, -.314), Vector3(0, .618, -.368), Vector3(0, .608, -.410)]
				for i in tucked.size(): rings[i + 4][0] = tucked[i]
				for s: float in [-1.0, 1.0]: _limb(st, [Vector3(s * .02, .475, .15), Vector3(s * .016, .455, .56)], .0046, _lin('1d1c1a'), 0.0, 1.0, 5)
			if flying: for r in rings: r[1] *= .80; r[2] *= .80
			_loft(st, rings, 14)
			var eye := Vector3(0, .846, -.180) if not flying else Vector3(0, .638, -.280)
			for s: float in [-1.0, 1.0]: _limb(st, [eye + Vector3(s * .0125, 0, 0), eye + Vector3(s * .0160, 0, 0)], .0028, _lin('17140f'), 0.0, 1.0, 6)
			if not flying: _legs(st, Vector3(0, .445, .010), .030, .0044, _lin('1d1c1a'), .060)
	if flying: _wings(st, kind)
	return st.commit()


## Both wings: an arm and a pointed hand, arched, darker toward the tips.
static func _wings(st: SurfaceTool, kind: String) -> void:
	var span: float = BIRDS[kind].wing * (0.82 if kind == 'egret' else 1.0)
	var body: float = {'dunlin': .118, 'curlew': .320, 'egret': .520}[kind]
	var arm := _lin({'dunlin': '6d675c', 'curlew': '806a4d', 'egret': 'dddcd6'}[kind])
	var hand := _lin({'dunlin': '3c3833', 'curlew': '3d3226', 'egret': 'dddcd6'}[kind])
	var bar := _lin({'dunlin': 'd8d4ca', 'curlew': 'a08a68', 'egret': 'd2d2cc'}[kind])
	const N := 14
	const C := 6
	for side: float in [-1.0, 1.0]:
		var grid := []
		for i in N + 1:
			var u := i / float(N)
			# An arm out from the shoulder, then the hand bent sharply back at
			# the wrist, so the spread wing reads as a bird's bent wing.
			const ELBOW := 0.40
			var arm_u := maxf((u - ELBOW) / (1.0 - ELBOW), 0.0)
			var chord: float = span * ({'dunlin': .30, 'curlew': .27, 'egret': .29}[kind] * (1.0 - pow(u, 2.3)) + .02) * (1.0 - .28 * smoothstep(ELBOW, 1.0, u))
			var lead := span * (-.11 - .15 * smoothstep(0.0, ELBOW, u) + .48 * pow(arm_u, 1.55))
			var bend := span * .075 * smoothstep(0.30, 0.46, u) * (1.0 - smoothstep(0.54, 0.76, u))
			var row := []
			for k in C + 1:
				var v := k / float(C)
				var p := Vector3(side * (u * span + .012), body + .055 * sin(pow(v, .6) * PI) * (1.0 - u) * span * 2.0 - bend, lead + v * chord * (1.0 - (.16 * absf(sin(u * 34.0)) * smoothstep(.45, .7, u) if k == C else 0.0)))
				var c := arm.lerp(hand, smoothstep(.45, .85, u)) if v < .74 else bar.lerp(hand, smoothstep(.45, .9, u))
				row.append([p, c])
			grid.append(row)
		for i in N:
			for k in C:
				for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var v: Array = grid[i + q.x][k + q.y]
					# Arched across and along: the light runs over it as over a curved thing.
					var u := (i + q.x) / float(N)
					var c := (k + q.y) / float(C)
					st.set_normal(Vector3(side * (.15 + .75 * u * u), 1.0, (c - .35) * 1.1).normalized())
					st.set_color(v[1])
					st.set_uv(Vector2(u, c))
					st.add_vertex(v[0])


func _animal(mesh: Mesh, count: int, set_: Dictionary, reach := 160.0) -> MultiMesh:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TidalBird.gdshader')
	for k in set_: m.set_shader_parameter(k, set_[k])
	var node := _many(mesh, count, reach, 1)
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node.multimesh


# --- Birds -------------------------------------------------------------------------

## Clear of the weir's stones and the spills round their foot.
const WEIR_KEEP := 4.2
const WEIR_AIR := 0.80 + 1.5

func _off_weir(x: float, z: float) -> Vector2:
	var dx: float = x - Weir.SITE.x
	var dz: float = z - Weir.SITE.y
	var d := sqrt(dx * dx + dz * dz)
	var keep: float = Weir.R_OUT + WEIR_KEEP
	if d >= keep: return Vector2(x, z)
	var ux: float = dx / d if d > 0.01 else 1.0
	var uz: float = dz / d if d > 0.01 else 0.0
	return Vector2(Weir.SITE.x + ux * keep, Weir.SITE.y + uz * keep)

func _spot(home: Array) -> Vector3:
	var z: float = home[1]
	var p := _off_weir(Shape.cx(z) + home[2] * (Shape.half_width(z) + home[0]), z)
	return Vector3(p.x, 0, p.y)


## Down on the mud beside a spot, out of deep water and out of the weir.
func _stand(at: Vector3) -> Vector3:
	var p := _off_weir(at.x, at.z)
	var x := p.x
	var z := p.y
	for i in 8:
		if Shape.height(x, z) > -.05: break
		x += signf(x - Shape.cx(z)) * .5
	var out := _off_weir(x, z)
	return Vector3(out.x, Shape.height(out.x, out.y) - .003, out.y)


func _set_birds() -> void:
	# Each species and pose has identical geometry; only the flock's
	# MultiMesh transforms/custom data and material are mutable. Keep the
	# six meshes local to this setup, never across worlds.
	var bodies := {}
	for p: Dictionary in PARTIES:
		if not bodies.has(p.kind):
			bodies[p.kind] = [_bird(p.kind, false), _bird(p.kind, true)]
		var pair: Array = bodies[p.kind]
		var spec: Dictionary = BIRDS[p.kind]
		var party := {'kind': p.kind, 'homes': p.homes, 'home': 0, 'at': _spot(p.homes[0]), 'spread': p.spread, 'up': 0.0, 'birds': [], 'spec': spec,
			'ground': _animal(pair[0], p.count, {'neck': spec.neck, 'dip': spec.dip, 'mottled': 0.0 if p.kind == 'egret' else 1.0}), 'air': _animal(pair[1], p.count, {'kind': 1.0, 'mottled': 0.0 if p.kind == 'egret' else 1.0})}
		for i in p.count:
			var off: Vector3 = Vector3(rng.randfn(0.0, .5), 0, rng.randfn(0.0, .5)) * float(p.spread)
			party.birds.append({'off': off, 'at': _stand(party.at + off), 'yaw': rng.randf() * TAU, 'goal': _stand(party.at + off), 'dip': 0.0, 'want': 0.0, 'wait': rng.randf() * 3.0, 'step': 0.0, 'go': 0.0, 'size': rng.randf_range(.84, .98), 'seed': rng.randf(), 'lag': rng.randf() * .9, 'flying': false, 'v': Vector3.ZERO})
		_parties.append(party)


const FLIGHT := 7.5
func _keep_birds(dt: float) -> void:
	for p: Dictionary in _parties:
		var spec: Dictionary = p.spec
		var near: float = Vector2(p.at.x - _seen.x, p.at.z - _seen.z).length()
		if p.up <= 0.0 and near < spec.shy + p.spread * .5 and p.kind != '' and _clock > 1.0:
			# Up and away, to the farthest of its other places.
			var best: int = p.home
			var far := -1.0
			for i in p.homes.size():
				var s := _spot(p.homes[i])
				var d := Vector2(s.x - _seen.x, s.z - _seen.z).length()
				if d > far:
					far = d
					best = i
			if best != p.home:
				p.home = best
				p.from = p.at
				p.at = _spot(p.homes[best])
				p.up = FLIGHT + 1.0
				_voice('curlew' if p.kind == 'curlew' else 'dunlin', p.from + Vector3.UP, -10.0)
				for b: Dictionary in p.birds:
					b.off = Vector3(rng.randfn(0.0, .5), 0, rng.randfn(0.0, .5)) * p.spread
					b.goal = _stand(p.at + b.off)
					b.start = b.at
		p.up = maxf(0.0, p.up - dt)
		if near > 130.0: continue
		for i in p.birds.size():
			var b: Dictionary = p.birds[i]
			var ground := Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -30, 0))
			var air := ground
			if p.up > 0.0:
				var t := clampf((FLIGHT + 1.0 - p.up - b.lag) / FLIGHT, 0.0, 1.0)
				if t > 0.0 and t < 1.0:
					var s := smoothstep(0.0, 1.0, t)
					var was: Vector3 = b.at
					var wide: Vector3 = (b.goal - b.start).cross(Vector3.UP).normalized() * (14.0 * sin(t * PI) * (1.0 if p.home % 2 else -1.0) + sin(t * 9.0 + b.seed * 6.0) * .5)
					b.at = (b.start as Vector3).lerp(b.goal, s) + wide + Vector3.UP * (2.2 + b.seed) * pow(sin(t * PI), .7)
					# Never past whoever put it up: its way bends round them.
					var clear: Vector3 = b.at - _seen
					clear.y = 0.0
					var room := clear.length()
					if room < 38.0: b.at += clear / maxf(room, .1) * (38.0 - room) * smoothstep(0.0, .22, t) * smoothstep(0.0, .22, 1.0 - t)
					# Over the weir no bird flies below 1.5 m above the wall top.
					var wd := Vector2(b.at.x - Weir.SITE.x, b.at.z - Weir.SITE.y).length()
					if wd < 16.0:
						var wk := 1.0 - smoothstep(11.0, 16.0, wd)
						var floor_y: float = Shape.height(Weir.SITE.x, Weir.SITE.y) + WEIR_AIR
						b.at.y = maxf(b.at.y, lerpf(b.at.y, maxf(b.at.y, floor_y), wk))
					var v: Vector3 = (b.at - was) / maxf(dt, .001)
					if v.length() > .3: b.yaw = lerp_angle(b.yaw, atan2(-v.x, -v.z), minf(1.0, dt * 8.0))
					b.step += dt * (34.0 if p.kind == 'dunlin' else (17.0 if p.kind == 'curlew' else 11.0))
					air = Transform3D((Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, clampf(v.y * .06, -.4, .5))).scaled(Vector3.ONE * b.size), b.at)
					p.air.set_instance_custom_data(i, Color(0, fposmod(b.step, TAU), {'dunlin': .85, 'curlew': .55, 'egret': .34}[p.kind], b.seed))
				elif t >= 1.0: b.at = b.goal
			if air.origin.y < -20.0:
				_feed(p, b, spec, dt)
				ground = Transform3D(Basis(Vector3.UP, b.yaw).scaled(Vector3.ONE * b.size), b.at)
				p.ground.set_instance_custom_data(i, Color(b.dip, fposmod(b.step, TAU), b.go * spec.stride, b.seed))
			p.ground.set_instance_transform(i, ground)
			p.air.set_instance_transform(i, air)


## Walk a little, stop, probe the mud; dunlin go in quick stitches.
func _feed(p: Dictionary, b: Dictionary, spec: Dictionary, dt: float) -> void:
	b.wait -= dt
	if b.wait <= 0.0:
		if b.want > 0.0:
			b.want = 0.0
			b.wait = rng.randf_range(.15, .5)
		elif rng.randf() < .62:
			b.want = rng.randf_range(.75, 1.0)
			b.wait = rng.randf_range(.18, .45) if p.kind == 'dunlin' else rng.randf_range(.5, 1.6)
		else:
			b.goal = _stand(p.at + b.off * rng.randf_range(.5, 1.2) + Vector3(rng.randfn(), 0, rng.randfn()) * p.spread * .22)
			b.wait = rng.randf_range(spec.rest[0], spec.rest[1])
	b.dip = lerpf(b.dip, b.want, minf(1.0, dt * (16.0 if p.kind == 'dunlin' else 6.0)))
	var to: Vector3 = b.goal - b.at
	to.y = 0.0
	var go: bool = to.length() > .06 and b.want <= 0.0
	b.go = lerpf(b.go, 1.0 if go else 0.0, minf(1.0, dt * 9.0))
	if to.length() > .06: b.yaw = lerp_angle(b.yaw, atan2(-to.x, -to.z), minf(1.0, dt * 5.0))
	if b.go > .05:
		b.at += Vector3(-sin(b.yaw), 0, -cos(b.yaw)) * spec.pace * b.go * dt
		b.step += dt * spec.pace / spec.stride * 1.6 * b.go
	b.at.y = Shape.height(b.at.x, b.at.z) - .012


# --- Crabs and mudskippers ------------------------------------------------------------

## A mud crab, one unit across: a broad shell with stalked eyes, its claws
## held before it, eight bent legs.
static func _crab() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shell := _lin('4a4335')
	var under := _lin('5b5241')
	var claw := _lin('7a6a4c')
	const N := 12
	for i in N:
		for j in 6:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a := TAU * (i + k.x) / N
				var b := PI * (j + k.y) / 6.0 - PI * .5
				var n := Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b))
				# Square before, narrower behind.
				var p := Vector3(signf(n.x) * pow(absf(n.x), .6) * .40 * (1.0 - .16 * n.z), .20 + n.y * .125, signf(n.z) * pow(absf(n.z), .75) * .24)
				st.set_normal(n)
				st.set_color(under.lerp(shell, smoothstep(-.2, .2, n.y)) * (.85 + .25 * absf(sin(n.x * 9.0 + n.z * 7.0))))
				st.set_uv(Vector2.ZERO)
				st.add_vertex(p)
	for side: float in [-1.0, 1.0]:
		_limb(st, [Vector3(side * .10, .28, -.20), Vector3(side * .13, .47, -.24)], .013, under, 0.0, 1.0, 5)
		_limb(st, [Vector3(side * .13, .46, -.24), Vector3(side * .132, .51, -.243)], .024, _lin('14110d'), 0.0, 1.0, 6)
		_limb(st, [Vector3(side * .26, .18, -.20), Vector3(side * .40, .20, -.36), Vector3(side * .24, .15, -.48)], .042, claw, 0.0, 1.0, 6)
		_limb(st, [Vector3(side * .24, .15, -.48), Vector3(side * .10, .10, -.50)], .030, claw * 1.1, 0.0, 1.0, 6)
		for l in 4:
			var z := -.10 + l * .095
			var out := .58 - absf(l - 1.4) * .05
			var pts := [Vector3(side * .34, .18, z), Vector3(side * out, .33, z + (l - 1.2) * .08), Vector3(side * (out + .17), .02, z + (l - 1.2) * .17)]
			for q in 2:
				var a: Vector3 = pts[q]
				var c: Vector3 = pts[q + 1]
				var way := (c - a).normalized()
				var u := way.cross(Vector3.BACK).normalized()
				var v := way.cross(u)
				for s in 4:
					for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var g := TAU * (s + k.x) / 4.0
						var n := u * cos(g) + v * sin(g)
						st.set_normal(n)
						st.set_color(shell * 1.15)
						# How far out along the leg, and which one, for its step.
						st.set_uv(Vector2((q + k.y) * .5, (l + 1.0) + (2.0 if side > 0.0 else 0.0)))
						st.add_vertex((c if k.y == 1 else a) + n * (.030 - .010 * (q + k.y)))
	return st.commit()


const CRABS := 230
func _set_crabs() -> void:
	_crab_mm = _animal(_crab(), CRABS, {'kind': 2.0, 'wet': .35})
	var tries := 0
	while _crabs.size() < CRABS and tries < 9000:
		tries += 1
		# Terrain rule: crabs colony on firm mud and seepweed fringes along the
		# tide line, wherever the ground makes room, never by view or walk.
		var side := -1.0 if rng.randf() < .5 else 1.0
		var z := rng.randf_range(-86.0, 18.0)
		var x := Shape.cx(z) + side * (Shape.half_width(z) + .8 + absf(rng.randfn(0.0, 8.0)))
		if absf(x) < 9.2 and z > 13.0: continue
		if absf(x - (24.0 + z * .12)) < 1.35 and z > -34.0 and z < 24.0: continue
		var in_berth := false
		for k in Shape.BERTHS.size():
			var b: Array = Shape.BERTHS[k]
			var at := Shape.berth(k)
			var way := Vector2(-sin(b[4]), -cos(b[4]))
			var off := Vector2(x - at.x, z - at.y)
			if absf(off.dot(way)) < b[5] * .62 + 1.3 and absf(off.cross(way)) < b[6] * .5 + .9:
				in_berth = true
				break
		if in_berth: continue
		if Shape.n(x * .33 + 8.0, z * .33) < .46: continue
		var h := Shape.height(x, z)
		if h < .10 or Shape.cut(x, z) > .03: continue
		var home := Vector3(x, h - .012, z)
		_crabs.append({'home': home, 'at': home, 'yaw': rng.randf() * TAU, 'goal': home, 'wait': rng.randf() * 4.0, 'in': 0.0, 'step': 0.0, 'go': 0.0, 'size': rng.randf_range(.040, .064), 'hide': 0.0})
	# None stand in the weir's pool, which is water; the dice stay as they were.
	_crabs = _crabs.filter(func(c: Dictionary) -> bool: return not Weir.in_pool(c.home.x, c.home.z, .2))
	_crab_mm.visible_instance_count = _crabs.size()


func _keep_crabs(dt: float) -> void:
	var foot := _seen - Vector3.UP * 1.5
	for i in _crabs.size():
		var c: Dictionary = _crabs[i]
		var far: float = Vector2(c.at.x - foot.x, c.at.z - foot.z).length()
		if far > 22.0:
			# Too small to see: settle it once and leave it.
			if c.go >= 0.0:
				c.go = -1.0
				_crab_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, c.yaw).scaled(Vector3.ONE * c.size), c.at))
			continue
		c.go = maxf(c.go, 0.0)
		if far < 3.4 and _speed > .35 or far < 1.3:
			c.hide = rng.randf_range(7.0, 20.0)
			c.goal = c.home
		c.hide -= dt
		c.wait -= dt
		var to: Vector3 = c.goal - c.at
		to.y = 0.0
		var left := to.length()
		var hurry: bool = c.hide > 0.0
		if left < .012:
			c.in = move_toward(c.in, 1.0 if hurry else 0.0, dt * (5.0 if hurry else .8))
			if not hurry and c.wait < 0.0 and c.in < .05:
				var a := rng.randf() * TAU
				c.goal = c.home + Vector3(cos(a), 0, sin(a)) * rng.randf_range(.03, .42)
				c.wait = rng.randf_range(1.0, 6.0)
		else:
			# Crabs run sideways.
			var want := atan2(-to.x, -to.z) + PI * .5
			c.yaw = lerp_angle(c.yaw, want, minf(1.0, dt * 9.0))
			var pace := .95 if hurry else .10
			c.at += to / left * minf(left, pace * dt)
			c.at.y = Shape.height(c.at.x, c.at.z) - .012
			c.step += dt * (46.0 if hurry else 13.0)
		c.go = lerpf(c.go, 1.0 if left > .012 else .0, minf(1.0, dt * 10.0))
		_crab_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, c.yaw).scaled(Vector3.ONE * c.size), c.at - Vector3.UP * (.014 + c.in * c.size * 1.1)))
		_crab_mm.set_instance_custom_data(i, Color(0, fposmod(c.step, TAU), c.go, fposmod(i * .377, 1.0)))


const SKIPPERS := 30
# The thinned meshes have no per-world material or pose state. Keep only these
# two immutable results in a shipped, valid-bake session; source runs always
# use the live import. The first visit still uses the exact original readback.
static var _skipper_meshes: Dictionary = {}
func _set_skippers() -> void:
	var cache_ok:bool = world.bake != null and not world.bake.parts.is_empty() and not FileAccess.file_exists((get_script() as Script).resource_path)
	var hit := cache_ok and _skipper_meshes.has('Body') and _skipper_meshes.has('Fins')
	var scene: Node = null if hit else load('res://catch/models/jjangttungeo.glb').instantiate()
	var made: Dictionary = {}
	for part in ['Body', 'Fins']:
		var mesh: ArrayMesh
		if hit:
			mesh = _skipper_meshes[part]
		else:
			var node: MeshInstance3D = scene.find_child(part, true, false)
			if node == null: continue
			mesh = Works.thinned(node.mesh, 900)
			made[part] = mesh
		var m := StandardMaterial3D.new()
		m.albedo_texture = load('res://catch/models/jjangttungeo_' + ('fins' if part == 'Fins' else 'body') + '.webp')
		m.albedo_color = Color(.62, .60, .58)
		m.roughness = .28
		m.metallic_specular = .5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if part == 'Fins':
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = .4
		var o := _many(mesh, SKIPPERS, 160.0, 1)
		o.material_override = m
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_skipper_mm.append(o.multimesh)
		_skipper_nodes.append(o)
	if scene != null: scene.free()
	if cache_ok and not hit and made.size() == 2: _skipper_meshes = made
	for i in SKIPPERS:
		var at := Vector3.ZERO
		for t in 60:
			var side := -1.0 if rng.randf() < .5 else 1.0
			var z := rng.randf_range(-30.0, 15.0)
			at = Vector3(Shape.cx(z) + side * (Shape.half_width(z) + rng.randf_range(.45, 3.2)), 0, z)
			at.y = Shape.height(at.x, at.z) - .010
			if at.y > .0 and at.y < .34: break
		_skippers.append({'at': at, 'yaw': rng.randf() * TAU, 'wait': rng.randf() * 6.0, 'left': 0.0, 'v': 0.0, 'hop': 0.0, 'size': rng.randf_range(.11, .165), 'gone': 0.0, 'home': at, 'drawn': false})
	_skippers = _skippers.filter(func(s: Dictionary) -> bool: return not Weir.in_pool(s.home.x, s.home.z, .2))


func _keep_skippers(dt: float) -> void:
	for i in _skippers.size():
		var s: Dictionary = _skippers[i]
		var far: float = Vector2(s.at.x - _seen.x, s.at.z - _seen.z).length()
		if far > 34.0 and s.drawn: continue
		s.drawn = true
		s.wait -= dt
		s.gone -= dt
		var scared: bool = s.gone <= 0.0 and far < 4.2 and _speed > .4
		if scared:
			# Off across the mud in skips and into the creek.
			s.yaw = atan2(0.0, signf(Shape.cx(s.at.z) - s.at.x))
			s.left = 5.0
			s.v = 1.9
			s.gone = rng.randf_range(14.0, 30.0)
		elif s.wait <= 0.0 and s.gone <= 0.0:
			s.wait = rng.randf_range(1.5, 9.0)
			s.yaw += rng.randf_range(-.9, .9)
			var back: Vector3 = s.home - s.at
			if back.length() > 1.2: s.yaw = atan2(-back.z, back.x)
			s.left = rng.randf_range(.04, .22)
			s.v = rng.randf_range(.12, .35)
			if rng.randf() < .16:
				s.v = 1.1
				s.left = rng.randf_range(.25, .5)
		if s.gone > 0.0 and s.left <= 0.0:
			if s.gone < .1:
				s.at = s.home
			for mm in _skipper_mm: mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -30, 0)))
			continue
		var wag := 0.0
		if s.left > 0.0:
			var go: float = minf(s.left, s.v * dt)
			s.left -= go
			s.hop += dt * (15.0 if s.v > 1.0 else 9.0)
			s.at += Vector3(cos(s.yaw), 0, -sin(s.yaw)) * go
			wag = sin(s.hop * 1.6) * .22
			var bed := Shape.height(s.at.x, s.at.z) - .010
			if bed < -.02 and s.gone > 0.0:
				_ring(Vector3(s.at.x, 0, s.at.z), .5, .7, 1.4)
				s.left = 0.0
			elif bed < -.01: s.left = 0.0
			s.at.y = bed
		var lift: float = absf(sin(s.hop)) * .05 if s.left > 0.0 and s.v > 1.0 else 0.0
		var pose := Basis(Vector3.UP, s.yaw + wag) * Basis(Vector3.BACK, .10 + lift * 3.0)
		var xf := Transform3D(pose.scaled(Vector3.ONE * s.size), s.at + Vector3.UP * (s.size * .085 + lift))
		for mm in _skipper_mm: mm.set_instance_transform(i, xf)


func _process(dt: float) -> void:
	super._process(dt)
	dt = minf(dt, .1)
	_call(dt)
	if _ring_mm == null: return
	_keep_birds(dt)
	_keep_crabs(dt)
	_keep_skippers(dt)
