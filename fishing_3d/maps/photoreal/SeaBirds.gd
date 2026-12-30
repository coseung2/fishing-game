extends Node3D
## Birds off the south coast in late August. A few black-tailed gulls, done
## with nesting, rest on the reef/boats, float and fly on individual routes.
## Their way says nothing of fish. The brown ones do:
## streaked shearwaters fly by what the sea is doing (watch, Boils.gd). With
## nothing up they go round wide and high; over a school they gather and wheel;
## when it feeds they come down to it and plunge; when it is gone they sit on
## the water. To a great flock others come in from far off.

const Mesher := preload('res://assets/AquariumMeshes.gd')
const Habitat := preload('res://maps/photoreal/BirdHabitat.gd')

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

const Boils := preload('res://scripts/fishing/Boils.gd')
## A shearwater goes about one of these.
enum { FLY, PLUNGE, UNDER, SIT }
## How many of them are never far off, and how many a great flock is.
const ABOUT := 8
const FLOCK := 24
## Metres off at which a bird is gone for good.
const GONE := 125.0
## A far shearwater is kept as a speck: in sight to just past the farthest
## boil (500 m), never smaller than MIN_PX pixels on a 1920x1080 screen with
## a 70 degree vertical view, the wing span at scale 1 being SPAN_M metres.
const FAR_M := 520.0
const FADED_M := 580.0
const MIN_PX := 3.6
const PX_RAD := 1080.0 / (2.0 * tan(deg_to_rad(35.0)))
const SPAN_M := 1.18

## A shearwater has gone in after a fish, or come out: where, and how hard.
signal struck(at: Vector3, force: float)

var birds := []
var _mm := {}
var _clock := 0.0
var _track := FastNoiseLite.new()
var _place: Node3D
var _sea := {'stage': Boils.CALM}
var _dice := RandomNumberGenerator.new()
var _gull_groups:Array[Habitat.Live]=[]
var _gull_buffer:=PackedFloat32Array()
var _gull_counts:=PackedInt32Array()
var _gull_away:=PackedInt32Array()


## gulls: [middle, radius, how many]; low: how many shearwaters.
func setup(place: Node3D, gulls: Array, low: int) -> void:
	name = 'SeaBirds'
	_place = place
	place._live_sea_birds=self
	_dice.seed = 88213
	var home: Node3D = place.call('sea_parent') if place.has_method('sea_parent') else place
	home.add_child(self)
	_track.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_track.frequency = .05
	var rng := RandomNumberGenerator.new()
	rng.seed = 340317
	for g: Array in gulls:
		for i in g[2]:
			birds.append({'kind': 'gull', 'mid': g[0], 'r': g[1] * rng.randf_range(.45, 1.1), 'at': rng.randf() * TAU, 'turn': 1.0 if rng.randf() < .6 else -1.0, 'seed': rng.randf() * 900.0, 'size': rng.randf_range(.92, 1.06)})
	for i in low:
		var a := i * TAU / ABOUT + rng.randf() * .7
		var one := {'kind': 'shearwater', 'near': i < ABOUT, 'turn': 1.0 if rng.randf() < .7 else -1.0, 'seed': rng.randf() * 900.0, 'size': rng.randf_range(.94, 1.05),
			'mood': FLY, 'far': rng.randf(), 'high': rng.randf(), 'wait': rng.randf_range(0.0, 5.0), 'fold': 0.0, 'work': 0.0, 'lean': 0.0, 'yaw': 0.0}
		one['pos'] = Vector3(sin(a), 0, cos(a)) * (36.0 if one.near else GONE + 20.0) + Vector3.UP * 19.0
		one['vel'] = Vector3(cos(a), 0, -sin(a)) * 9.0
		birds.append(one)
	for kind: String in KINDS:
		var many := birds.filter(func(b: Dictionary) -> bool: return b.kind == kind).size()
		if many == 0: continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _shape(KINDS[kind])
		mm.instance_count = many
		if kind=="gull": _gull_buffer.resize(many*16)
		place.unseen(mm)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/SeaGull.gdshader') if kind == 'gull' else load('res://maps/photoreal/SeaBird.gdshader')
		m.set_shader_parameter('elbow', .42 * float(KINDS[kind].wing))
		m.set_shader_parameter('beat', 3.3 if kind == 'gull' else 4.4)
		if kind == 'gull': m.set_shader_parameter('live_gull', true)
		node.material_override = m
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-Habitat.REACH,-120,-Habitat.REACH),Vector3(2*Habitat.REACH,420,2*Habitat.REACH)) if kind=="gull" else AABB(Vector3.ONE * -600.0, Vector3.ONE * 1200.0)
		add_child(node)
		_mm[kind] = mm


## The scale share of a shearwater at `dist` metres from the eye: full at
## hand, shrinking with distance, and from the near fade on held at the least
## size that still draws MIN_PX pixels (a speck of 2 to 3 px at 1080p) until
## past the farthest boil. 0 when gone.
static func _far_seen(dist: float) -> float:
	if dist >= FADED_M: return 0.0
	var near := 1.0 - smoothstep(85.0, 120.0, dist)
	var least := MIN_PX * dist / (SPAN_M * PX_RAD)
	return maxf(near, least) * (1.0 - smoothstep(FAR_M, FADED_M, dist))


## Make habitat groups only once all map support geometry has been built.
func prepare_live_gulls() -> void:
	if not _gull_groups.is_empty(): return
	var groups := {}
	for b: Dictionary in birds:
		if b.kind != "gull": continue
		if not groups.has(b.mid): groups[b.mid]=[]
		groups[b.mid].append(b)
	for mid: Vector3 in groups:
		var members: Array = groups[mid]
		var seeds := []
		var sizes:=PackedFloat32Array()
		for b: Dictionary in members:
			seeds.append(int(b.seed*100000.0))
			sizes.append(b.size)
		var live := Habitat.prepare(_place,self,mid,members[0].r,"gull",1.0,seeds,true,true,sizes)
		for i in members.size():
			members[i].live=live[i]
			live[i].habitat=_gull_counts.size()
		_gull_counts.append(members.size())
		_gull_away.append(0)
		_gull_groups.append_array(live)


## What the sea is doing now (Boils.now).
func watch(sea: Dictionary) -> void:
	_sea = sea


func _water(x: float, z: float) -> float:
	# Stored in the sea's own coordinates, which shift past the boat.
	var at: Vector3 = to_global(Vector3(x, 0, z))
	return _place.swell_at(at.x, at.z)


## The shearwaters by a step of time.
func fly(dt: float) -> void:
	var stage: int = _sea.stage
	var over := Vector3(_sea.at.x, 0, _sea.at.y) if stage != Boils.CALM else Vector3.ZERO
	var way := Vector3(_sea.way.x, 0, _sea.way.y) * float(_sea.pace) if stage in [Boils.FOUND, Boils.FEEDING] else Vector3.ZERO
	var wide: float = _sea.get('wide', 0.0)
	for b: Dictionary in birds:
		if b.kind != 'shearwater': continue
		var called: bool = stage != Boils.CALM and (b.near or _sea.great)
		var p: Vector3 = b.pos
		if not called and not b.near and Vector2(p.x, p.z).length() > GONE: continue
		var v: Vector3 = b.vel
		b.wait -= dt
		match b.mood:
			SIT:
				# It rides the swell, and turns slowly to the breeze.
				p.y = _water(p.x, p.z) + .015
				b.yaw += .05 * _track.get_noise_2d(_clock * 2.0, b.seed) * dt
				b.fold = move_toward(b.fold, 1.0, dt * 1.5)
				b.work = 0.0
				b.lean = 0.0
				b.pos = p
				if stage != Boils.SUNK and b.wait <= 0.0:
					b.mood = FLY
					b.vel = Vector3(-sin(b.yaw), .25, -cos(b.yaw)) * 4.0
				continue
			UNDER:
				if b.wait <= 0.0:
					b.mood = FLY
					b.pos = Vector3(p.x, _water(p.x, p.z) + .12, p.z)
					b.vel = Vector3(v.x, 0, v.z).normalized() * 3.0 + Vector3.UP * 2.2
					b.wait = _dice.randf_range(1.6, 5.5)
					struck.emit(b.pos, .16)
				continue
			PLUNGE:
				v += Vector3(0, -9.8 * dt, 0)
				b.fold = move_toward(b.fold, .62, dt * 4.0)
				b.work = 0.0
				p += v * dt
				if p.y <= _water(p.x, p.z) + .05:
					b.mood = UNDER
					b.wait = _dice.randf_range(.5, 1.3)
					struck.emit(Vector3(p.x, 0, p.z), .34)
				b.pos = p
				b.vel = v
				continue
		# How far round what, how high, and how fast. A bird not called keeps
		# wheeling by the berth rather than going over to a far school.
		var mid := over if called else Vector3.ZERO
		var r := 30.0 + 24.0 * float(b.far)
		var high := 15.5 + 8.0 * float(b.high)
		var pace: float = KINDS.shearwater.pace * .8
		var hard := .10
		if called:
			match stage:
				Boils.FOUND:
					r = 3.5 + (wide + 3.0) * float(b.far)
					high = 8.3 + 3.4 * float(b.high)
					pace = 7.4
					hard = .40
				Boils.FEEDING:
					r = 1.5 + (wide + .5) * float(b.far)
					high = 2.1 + 1.6 * float(b.high)
					pace = 5.6
					hard = .85
				Boils.SUNK:
					r = 1.0 + (wide + 2.0) * float(b.far)
					high = -.2
					pace = 4.8
					hard = .55
		elif not b.near: r = GONE + 60.0
		var out := (p - mid) * Vector3(1, 0, 1)
		var off := maxf(out.length(), .3)
		out /= off
		# Round it; from far out straight to it, and never quite the same way.
		# A long way off they hurry across, so a school 500 m out has its
		# birds above it inside the passing stage.
		var astray := clampf((off - r) / maxf(r * .6, 3.0), -1.0, 1.0)
		var round_ := Vector3(-out.z, 0, out.x) * float(b.turn)
		var hurry := 1.0 + 3.0 * smoothstep(40.0, 220.0, off)
		var want := (round_ * sqrt(1.0 - .96 * astray * astray) - out * astray).normalized() * pace * (1.35 if off > r * 2.0 + 10.0 else 1.0) * hurry + way
		want += Vector3(_track.get_noise_2d(_clock * 6.0, b.seed), 0, _track.get_noise_2d(_clock * 6.0, b.seed + 300.0)) * pace * .7
		# Low down only once it is there.
		var lift := high + maxf(off - r - 4.0, 0.0) * .16 + 1.1 * _track.get_noise_2d(_clock * 5.0, b.seed + 500.0) * (1.0 if high > 4.0 else .45) - p.y
		want.y = clampf(lift * .9, -4.2, 2.6)
		var gain := want - v
		v += gain.limit_length(9.0 * dt)
		p += v * dt
		p.y = maxf(p.y, _water(p.x, p.z) + .05)
		var side := Vector3(-v.z, 0, v.x).normalized()
		b.lean = lerpf(b.lean, clampf(atan2(gain.limit_length(9.0).dot(side), 9.8), -1.0, 1.0), 1.0 - exp(-dt * 5.0))
		b.fold = move_toward(b.fold, 0.0, dt * 3.0)
		b.work = move_toward(b.work, smoothstep(-.35, .30, _track.get_noise_2d(_clock * 7.0, b.seed + 800.0) + hard - .45 + v.y * .10), dt * 2.5)
		b.pos = p
		b.vel = v
		if called and stage == Boils.FEEDING and b.wait <= 0.0 and off < wide + 1.0 and p.y < 4.2:
			b.mood = PLUNGE
			b.vel = v * .6 + Vector3.DOWN * 1.5
		elif called and stage == Boils.SUNK and p.y < _water(p.x, p.z) + .16 and off < wide + 4.0:
			b.mood = SIT
			b.yaw = atan2(-v.x, -v.z)
			b.wait = _dice.randf_range(0.0, 7.0)
			struck.emit(p, .10)


func _process(dt: float) -> void:
	_clock += dt
	fly(minf(dt, .05))
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	var next := {}
	var inv := global_transform.affine_inverse()
	var actor: Vector3 = _place.bird_player()
	var local_player := inv*actor if actor.is_finite() else Vector3.INF
	var breeze := inv.basis*Vector3(_place.wind_dir.x,0,_place.wind_dir.y)
	_gull_away.fill(0)
	for g:Habitat.Live in _gull_groups:
		if Habitat.on_journey(g.motion): _gull_away[g.habitat]+=1
	for b: Dictionary in birds:
		var i: int = next.get(b.kind, 0)
		next[b.kind] = i + 1
		if b.kind == 'shearwater':
			var level := Vector3(b.vel.x, 0, b.vel.z)
			var facing := Vector3(-sin(b.yaw), 0, -cos(b.yaw)) if b.mood == SIT or level.length() < .2 else (b.vel as Vector3 if b.mood == PLUNGE else level + Vector3.UP * clampf(b.vel.y, -1.6, 1.6)).normalized()
			var pose := Basis.looking_at(facing, Vector3.UP if absf(facing.y) < .98 else Vector3.RIGHT) * Basis(Vector3.FORWARD, b.lean if b.mood == FLY else 0.0)
			var dist := eye.distance_to(to_global(b.pos))
			var far := _far_seen(dist)
			if b.mood == UNDER: far = 0.0
			# Far off it is a dark silhouette, not a pale underside lost in the
			# sky; seen almost edge-on its wings and body are thinner than a
			# pixel, so a far bird is made deep enough to cover one.
			var dark := smoothstep(45.0, 80.0, dist) if far > 0.0 else 0.0
			var s: float = b.size * maxf(far, .001)
			var fat := 1.0
			if far > 0.0 and dist > 55.0:
				var px: float = PX_RAD / maxf(dist, 1.0)
				fat = clampf(1.5 / maxf(.145 * s * px, .0001), 1.0, 6.0)
			var b3 := pose * Basis.from_scale(Vector3(s, s * fat, s * fat))
			_mm.shearwater.set_instance_transform(i, Transform3D(b3, b.pos if far > 0.0 else Vector3(0, -60, 0)))
			_mm.shearwater.set_instance_custom_data(i, Color(b.work, fposmod(b.seed, 1.0), b.fold, dark))
			continue
		if not b.has("live"): prepare_live_gulls()
		var live:Habitat.Live=b.live
		var state:=live.motion
		var was:=Habitat.on_journey(state)
		var group:int=live.habitat
		state.allow_depart=_gull_away[group]<maxi(1,ceili(_gull_counts[group]*.35))
		Habitat.redraw(_place,self,_gull_buffer,i,live,b.mid,b.size,minf(dt,.1),inv,local_player,breeze,_place.gust,true)
		if not was and Habitat.on_journey(state): _gull_away[group]+=1
	if _mm.has("gull"): _mm.gull.buffer=_gull_buffer


## One bird, bill toward -z, wings out along x: feathers above and below each
## in their own colour (COLOR), so that its two sides differ as it tips.
static func _shape(k: Dictionary) -> ArrayMesh:
	var tool := Mesher.surface()
	var long: float = k.body
	var live_gull: bool = k.bill.r > .5
	if live_gull: tool.set_uv2(Vector2.ZERO)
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
					if live_gull: tool.set_uv2(Vector2(w, 1.0 if top else 0.0))
					Mesher._vert(tool, p, n, Vector2(u, 1), coat)
	# The tail, a short fan; a black-tailed gull has a band across its end.
	if live_gull: tool.set_uv2(Vector2.ZERO)
	for top: float in [1.0, -1.0]:
		for i in 6:
			for j in 2:
				for c: Vector2i in (FACE_UP if top > 0.0 else FACE_DOWN):
					var a := lerpf(-.30, .30, (i + c.x) / 6.0)
					var r: float = [.0, .62, 1.0][j + c.y]
					var coat: Color = k.tail
					if k.bill.r > .5 and j + c.y > 0: coat = k.tip
					Mesher._vert(tool, Vector3(sin(a) * r * .24, .008 + top * .002 / long, .28 + cos(a) * r * .24) * long, Vector3(0, top, 0), Vector2.ZERO, coat)
	if k.bill.r > .5: preload("res://maps/photoreal/Bird.gd").append_legs(tool,.60)
	tool.index()
	return tool.commit()
