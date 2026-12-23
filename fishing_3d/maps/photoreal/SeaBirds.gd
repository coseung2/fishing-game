extends Node3D
## Birds off the south coast in late August. Streaked shearwaters go by low
## over the swell on stiff wings, tipping from one side to the other as they
## ride the air off the waves; a few black-tailed gulls, done with nesting,
## wheel over the reef head and look in on the boat. Each bird's way is a
## function of the time alone, so it always faces where it is going and leans
## into its turns.

const Mesher := preload('res://assets/AquariumMeshes.gd')

## How the two are built and flown: wing from middle to tip, chord at the
## body, body length, metres a second.
const KINDS := {
	'gull': {'wing': .60, 'chord': .155, 'body': .46, 'pace': 8.0, 'crook': .17,
		'back': Color(.30, .32, .35), 'head': Color(.86, .86, .84), 'under': Color(.86, .86, .85), 'tip': Color(.025, .025, .03), 'bill': Color(.72, .50, .06), 'tail': Color(.86, .86, .85)},
	'shearwater': {'wing': .59, 'chord': .115, 'body': .48, 'pace': 12.5, 'crook': .08,
		'back': Color(.115, .10, .09), 'head': Color(.50, .48, .45), 'under': Color(.80, .79, .77), 'tip': Color(.05, .045, .04), 'bill': Color(.40, .38, .35), 'tail': Color(.07, .06, .055)},
}

## One small face of a feathered sheet as two triangles, seen from its one side
## and from its other.
const FACE_UP := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]
const FACE_DOWN := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]

var birds := []
var _mm := {}
var _clock := 0.0
var _track := FastNoiseLite.new()


## gulls: [middle, radius, how many]; low: how many shearwaters.
func setup(place: Node3D, gulls: Array, low: int) -> void:
	name = 'SeaBirds'
	place.add_child(self)
	_track.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_track.frequency = .05
	var rng := RandomNumberGenerator.new()
	rng.seed = 340317
	for g: Array in gulls:
		for i in g[2]:
			birds.append({'kind': 'gull', 'mid': g[0], 'r': g[1] * rng.randf_range(.45, 1.1), 'at': rng.randf() * TAU, 'turn': 1.0 if rng.randf() < .6 else -1.0, 'seed': rng.randf() * 900.0, 'size': rng.randf_range(.92, 1.06)})
	for i in low:
		birds.append({'kind': 'shearwater', 'way': rng.randf() * TAU, 'off': rng.randf_range(16.0, 95.0) * (1.0 if rng.randf() < .5 else -1.0), 'at': rng.randf() * 900.0, 'seed': rng.randf() * 900.0, 'size': rng.randf_range(.94, 1.05)})
	for kind: String in KINDS:
		var many := birds.filter(func(b: Dictionary) -> bool: return b.kind == kind).size()
		if many == 0: continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _shape(KINDS[kind])
		mm.instance_count = many
		place.unseen(mm)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/SeaBird.gdshader')
		m.set_shader_parameter('elbow', .42 * float(KINDS[kind].wing))
		m.set_shader_parameter('beat', 3.3 if kind == 'gull' else 4.4)
		node.material_override = m
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3.ONE * -260.0, Vector3.ONE * 520.0)
		add_child(node)
		_mm[kind] = mm


## Where a bird is at a time.
func _where(b: Dictionary, t: float) -> Vector3:
	var s: float = b.seed
	if b.kind == 'gull':
		var r: float = b.r * (1.0 + .30 * _track.get_noise_2d(t * 1.6, s))
		var a: float = b.at + b.turn * t * KINDS.gull.pace / b.r
		var drift: Vector3 = Vector3(_track.get_noise_2d(t * .9, s + 200.0), 0, _track.get_noise_2d(t * .9, s + 400.0)) * b.r * .7
		return b.mid + drift + Vector3(cos(a) * r, 3.2 * _track.get_noise_2d(t * 1.8, s + 600.0) * 1.6, sin(a) * r * .8)
	# Straight by, weaving across the wind, high on one tack and down in the
	# trough on the next.
	var run := fposmod(b.at + t * KINDS.shearwater.pace, 900.0) - 450.0
	var weave := t * .62 + s
	var way := Vector3(sin(b.way), 0, -cos(b.way))
	var side := Vector3(-way.z, 0, way.x)
	return way * run + side * (b.off + 9.0 * sin(weave) + 12.0 * _track.get_noise_2d(t * .5, s)) + Vector3.UP * (1.9 + 1.45 * sin(weave * 2.0 + .8))


func _process(dt: float) -> void:
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	var next := {}
	for b: Dictionary in birds:
		var i: int = next.get(b.kind, 0)
		next[b.kind] = i + 1
		var p := _where(b, _clock)
		var v := (_where(b, _clock + .16) - _where(b, _clock - .16)) / .32
		var a := (_where(b, _clock + .30) + _where(b, _clock - .30) - p * 2.0) / .09
		var flat := Vector3(v.x, 0, v.z).normalized()
		var right := Vector3(-flat.z, 0, flat.x)
		var lean := clampf(atan2(a.dot(right), 9.8), -1.15, 1.15)
		var turn := Basis.looking_at(v.normalized(), Vector3.UP) * Basis(Vector3.FORWARD, lean)
		# Far off a bird is less than a pixel, and shows as a black speck where
		# its wing's tip happens to fall: past that it is not drawn.
		var seen := 1.0 - smoothstep(75.0, 110.0, eye.distance_to(p))
		_mm[b.kind].set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * b.size * maxf(seen, .001)), p))
		# A gull rows a while and hangs a while; a shearwater hardly beats.
		var work := smoothstep(-.05, .35, _track.get_noise_2d(_clock * 3.0, b.seed + 800.0) + clampf(v.y * .16, -.2, .3)) if b.kind == 'gull' else .8 * smoothstep(.25, .45, _track.get_noise_2d(_clock * 5.0, b.seed + 800.0))
		_mm[b.kind].set_instance_custom_data(i, Color(work, fposmod(b.seed, 1.0), 0, 0))


## One bird, bill toward -z, wings out along x: feathers above and below each
## in their own colour (COLOR), so that its two sides differ as it tips.
static func _shape(k: Dictionary) -> ArrayMesh:
	var tool := Mesher.surface()
	var long: float = k.body
	# The body, nose to tail: [z, half width, half height, middle's height].
	var line := [[-.50, .004, .004, .004], [-.455, .013, .014, .006], [-.40, .036, .038, .010], [-.33, .043, .045, .010], [-.24, .052, .056, .002], [-.08, .062, .066, -.004], [.10, .054, .054, -.002], [.27, .032, .030, .004], [.40, .016, .012, .008]]
	const SIDES := 14
	for j in line.size() - 1:
		for i in SIDES:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var q: Array = line[j + c.y]
				var a := TAU * (i + c.x) / SIDES
				var n := Vector3(cos(a), sin(a), 0)
				var coat: Color = (k.back as Color) if sin(a) > .25 and q[0] > -.30 else ((k.head as Color) if q[0] < -.28 else (k.under as Color))
				if q[0] < -.44: coat = k.bill
				Mesher._vert(tool, Vector3(cos(a) * q[1], sin(a) * q[2] + q[3], q[0]) * long, n, Vector2.ZERO, coat)
	# Wings: ribs of an aerofoil, thick and rounded in front, hollow under and
	# drawn out thin behind: thickest at the shoulder, swept at the wrist, the
	# long feathers of the hand stepped along the trailing edge.
	const SPAN := 18
	const ROUND := 8
	for side: float in [-1.0, 1.0]:
		var ribs := []
		for i in SPAN + 1:
			var u := i / float(SPAN)
			var chord: float = k.chord * lerpf(1.0, .84, smoothstep(0.0, .45, u)) * (1.0 - pow(u, 3.2) * .94)
			var lead: float = -.10 * long - k.crook * long * sin(minf(u / .45, 1.0) * PI * .5) + smoothstep(.45, 1.0, u) * k.crook * long * 1.75
			var thick: float = k.chord * lerpf(.17, .030, pow(u, .7))
			var rib := []
			# From the trailing edge over the top to the front and back beneath.
			for j in ROUND * 2 + 1:
				var over := j <= ROUND
				var w := pow(absf(j - ROUND) / float(ROUND), 1.6)
				var step := .10 * chord * float(i % 2) * smoothstep(.72, 1.0, w) * smoothstep(.40, .55, u)
				var y := thick * (sqrt(w) * (1.0 - w) * (2.2 if over else 1.0) + .02 * (1.0 if over else -1.0)) - .10 * chord * w * w + .03 * sin(u * PI)
				rib.append(Vector3(side * (.035 * long + u * (k.wing - .035 * long)), .018 * long + y, lead + w * chord + step))
			ribs.append(rib)
		for i in SPAN:
			for j in ROUND * 2:
				var top := j < ROUND
				for c: Vector2i in (FACE_DOWN if side > 0.0 else FACE_UP):
					var p: Vector3 = ribs[i + c.x][j + c.y]
					var u := (i + c.x) / float(SPAN)
					var w := pow(absf(j + c.y - ROUND) / float(ROUND), 1.6)
					var across: Vector3 = ribs[mini(i + c.x + 1, SPAN)][j + c.y] - ribs[maxi(i + c.x - 1, 0)][j + c.y]
					var round_: Vector3 = ribs[i + c.x][mini(j + c.y + 1, ROUND * 2)] - ribs[i + c.x][maxi(j + c.y - 1, 0)]
					var n := across.cross(round_).normalized() * side
					var coat: Color = (k.back if top else k.under)
					if top and w > .92 and u < .72: coat = (coat as Color).lerp(Color(.8, .8, .8), .5 if k.bill.r > .5 else 0.0)
					# Each feather a little lighter at its edge.
					coat = coat * (1.0 + .10 * (float((i + c.x) % 2) - .5) * smoothstep(.25, .7, w))
					coat = coat.lerp(k.tip, smoothstep(.70, .82, u) if top else maxf(smoothstep(.80, .90, u), smoothstep(.80, 1.0, w) * .6))
					coat.a = 1.0
					Mesher._vert(tool, p, n, Vector2(u, 1), coat)
	# The tail, a short fan; a black-tailed gull has a band across its end.
	for top: float in [1.0, -1.0]:
		for i in 6:
			for j in 2:
				for c: Vector2i in (FACE_UP if top > 0.0 else FACE_DOWN):
					var a := lerpf(-.30, .30, (i + c.x) / 6.0)
					var r: float = [.0, .62, 1.0][j + c.y]
					var coat: Color = k.tail
					if k.bill.r > .5 and j + c.y > 0: coat = k.tip
					Mesher._vert(tool, Vector3(sin(a) * r * .24, .008 + top * .002 / long, .28 + cos(a) * r * .24) * long, Vector3(0, top, 0), Vector2.ZERO, coat)
	tool.index()
	return tool.commit()
