extends 'res://maps/MapBase.gd'
## 솔개 강굽이: a stream winding down a wooded valley, waded and walked rather
## than fished from one spot. Four bends each scour a pool under their outer
## bank and lay a gravel bar inside; between them the water runs thin over
## riffles that can be crossed. The path takes the short way over the necks,
## so every pool is met from its bar, a cast away from where the fish lie.
const StreamCourse := preload('res://maps/StreamCourse.gd')
## Half the width of the built ground (ground(200, 1.0)).
const GROUND_HALF := 100.0
## How deep the angler can wade, in metres.
const WADE := .42

## [x, z, half width, depth] from the head down. The deep ones lie at the
## bends, the thin ones where the stream swings from one to the next.
const COURSE := [[-86, -112, 5.0, .5], [-62, -100, 5.0, .5], [-38, -89, 5.0, .45], [-19, -74, 4.6, .32], [-3, -62, 6.2, 1.5], [14, -57, 4.8, .3],
	[35, -51, 5.6, .8], [47, -35, 7.4, 2.7], [35, -18, 6.0, 1.0], [15, -11, 5.4, .26], [-6, -9, 5.0, .3],
	[-28, -3, 5.6, .8], [-43, 13, 7.0, 2.2], [-32, 31, 6.0, .9], [-12, 37, 5.4, .28], [8, 36, 5.0, .26],
	[31, 38, 5.8, .8], [45, 55, 7.8, 1.9], [37, 73, 6.4, .7], [22, 86, 5.4, .3], [0, 93, 5.2, .5], [-24, 104, 5.0, .4], [-44, 122, 5.0, .4]]
const PATH := [Vector2(-20, 74), Vector2(-4, 68), Vector2(12, 60), Vector2(17, 50), Vector2(8, 42), Vector2(4, 33), Vector2(-2, 24), Vector2(-10, 14),
	Vector2(-6, 4), Vector2(3, -4), Vector2(5, -15), Vector2(12, -26), Vector2(18, -36), Vector2(13, -46), Vector2(14, -57), Vector2(10, -68), Vector2(-4, -80)]
## The spring pool: still water in the wood, joined to the stream by its lip.
const SPRING := Vector2(-31, 50)
const SPRING_R := 7.0
## Where the bends are at their sharpest, the pool at the head, and the fords.
const CLIFF := Vector2(47, -35)
const UNDERCUT := Vector2(-43, 13)
const BEACH := Vector2(45, 55)
const HEAD_POOL := Vector2(-3, -62)
const RIFFLES := [Vector2(14, -57), Vector2(15, -11), Vector2(-6, -9), Vector2(-12, 37), Vector2(8, 36), Vector2(25, 83)]

var course = null
var _shore_map := PackedFloat32Array()
var _height_map := PackedFloat32Array()
## The great stones standing in the stream: [x, z, size]. Fish lie behind them.
var stones_in := []


## The course and the ground's shape; everything that asks for shore() or
## height() may come before the place is built.
func _ready_shape() -> void:
	if course != null: return
	noise.seed = 4707
	noise.frequency = .05
	course = StreamCourse.new(COURSE, PATH)
	var row: int = StreamCourse.ROW
	_shore_map.resize(row * row)
	_height_map.resize(row * row)
	for j in row:
		for i in row:
			var formed := _form(i - StreamCourse.HALF, j - StreamCourse.HALF)
			_shore_map[j * row + i] = formed.x
			_height_map[j * row + i] = formed.y


## The shore distance and the height at a grid point.
func _form(x: int, z: int) -> Vector2:
	var q: Array = course.at(x, z)
	var outer: float = q[4]
	var bend := absf(q[6])
	var rough := noise.get_noise_2d(x * 2.6, z * 2.6)
	var d: float = q[0] + rough * 1.55 + noise.get_noise_2d(x * 5.2 + 40.0, z * 5.2) * .85
	var here := Vector2(x, z)
	var h: float
	if d < 0.0:
		# The bed: the channel lies under the outer bank, the bar slopes in.
		var t: float = q[1] / q[2]
		var c := clampf(-q[6], -1.0, 1.0) * .45
		var v := (t - c) / (1.0 - c) if t > c else (t - c) / (1.0 + c)
		var deep: float = q[3] * (1.0 - minf(v * v, 1.0)) + .06 + rough * .05
		h = -minf(maxf(deep, .05), -d * lerpf(.16, .95, outer))
	else:
		# Inside a bend a wide bar of gravel, outside a cut bank.
		var inside := minf(d * .085, .62) + smoothstep(6.0, 13.0, d) * .75
		var outside := minf(d * .62, 1.25) + smoothstep(2.0, 9.0, d) * .35
		h = lerpf(inside, outside, clampf(lerpf(.5, outer, minf(bend * 1.6, 1.0)), 0.0, 1.0))
		h += smoothstep(3.0, 11.0, d) * noise.get_noise_2d(x * 1.5 + 9.0, z * 1.5) * .8
		# The rock face over the deepest pool, the high bank over the undercut.
		if outer > .5:
			# Low before the faces that stand there (BankFace), high behind them.
			var cliff := _near(here, CLIFF, Vector2(8, 0), 17.0)
			var cut := _near(here, UNDERCUT, Vector2(-7, 0), 14.0)
			h = lerpf(h, minf(h, -.55), maxf(smoothstep(.25, .6, cliff) * (1.0 - smoothstep(1.4, 2.6, d)), smoothstep(.08, .35, cut) * (1.0 - smoothstep(1.4, 2.2, d))))
			h += smoothstep(1.9, 5.2, d) * 9.6 * cliff
			# Slumped low here, standing high there.
			h += smoothstep(1.6, 3.0, d) * (1.1 + clampf(noise.get_noise_2d(x * 2.1 + 300.0, z * 2.1) * 2.4, -.85, .7)) * cut
		# The valley's sides.
		var out := pow(pow(absf(x), 3.2) + pow(absf(z) * .96, 3.2), .3125) + noise.get_noise_2d(x * .5, z * .5) * 9.0
		h += maxf(0.0, d - 18.0) * .16 + smoothstep(8.0, 30.0, d) * maxf(0.0, out - 60.0) * .25
	# The spring pool and its lip.
	var still := here.distance_to(SPRING) - SPRING_R + rough * 1.1
	var lip := Geometry2D.get_closest_point_to_segment(here, SPRING, Vector2(-30, 33))
	still = minf(still, here.distance_to(lip) - 1.5 + rough * .4)
	if still < 5.0:
		var low := -minf(-still * .34, 1.15) if still < 0.0 else minf(still * .2, 1.0)
		d = minf(d, still)
		h = minf(h, low) if still < 0.0 else lerpf(low, h, smoothstep(0.0, 5.0, still)) if h > low else h
	return Vector2(d, h)


static func _near(here: Vector2, bend: Vector2, off: Vector2, reach: float) -> float:
	return exp(-pow(here.distance_to(bend + off) / reach, 4.0))

func _read(map: PackedFloat32Array, x: float, z: float) -> float:
	var row: int = StreamCourse.ROW
	var fx := clampf(x + StreamCourse.HALF, 0.0, row - 1.001)
	var fz := clampf(z + StreamCourse.HALF, 0.0, row - 1.001)
	var i := int(fz) * row + int(fx)
	var u := fx - floorf(fx)
	return lerpf(lerpf(map[i], map[i + 1], u), lerpf(map[i + row], map[i + row + 1], u), fz - floorf(fz))

func shore(x, z):
	if course == null: _ready_shape()
	return _read(_shore_map, x, z)
func height(x, z):
	if course == null: _ready_shape()
	return _read(_height_map, x, z)
## The rock over the deepest pool and the hollowed bank under the oaks, from
## the course: [name, kind, bend, height over the terrain's, seed].
var cliff_face: MeshInstance3D
func _edge(bend: Vector2, reach: float) -> Array:
	var foot := []
	var from: float = course.along(bend.x, bend.y)
	var share: float = reach / course.length
	for i in int(reach * 4.0) + 1:
		var s := from - share + i / (reach * 4.0) * share * 2.0
		var side := -1.0 if course.bends[int(s * (course.line.size() - 1))] > 0.0 else 1.0
		var mid: Vector2 = course.point(s)
		var way: Vector2 = (course.point(s, side) - mid).normalized()
		var off: float = course.half_width(s) - 2.0
		while off < course.half_width(s) + 3.0 and shore(mid.x + way.x * off, mid.y + way.y * off) < -.15: off += .1
		foot.append([mid + way * off, way])
	# One smooth line, not every nick of the water's edge.
	var out := []
	for i in foot.size():
		var p := Vector2.ZERO
		var w := Vector2.ZERO
		for k in range(-5, 6):
			p += foot[clampi(i + k, 0, foot.size() - 1)][0]
			w += foot[clampi(i + k, 0, foot.size() - 1)][1]
		out.append([p / 11.0, w.normalized()])
	return out

func _faces() -> void:
	var BankFace := load('res://maps/photoreal/BankFace.gd')
	for row in [['cliff', 'rock', CLIFF, 17.0, 4.6, 31], ['undercut', 'soil', UNDERCUT, 13.5, 2.6, 77]]:
		var foot := _edge(row[2], row[3])
		var high := PackedFloat32Array()
		for i in foot.size():
			# Up to the ground behind, and running out at both ends.
			var p: Vector2 = foot[i][0] + foot[i][1] * (6.0 if row[1] == 'rock' else 3.0)
			var end := smoothstep(0.0, .22, i / float(foot.size())) * (1.0 - smoothstep(.78, 1.0, i / float(foot.size())))
			var up := float(height(p.x, p.y)) + .1
			high.append(maxf(.25, up * lerpf(.35, 1.0, end)))
		var face: MeshInstance3D = BankFace.build(self, row[0], row[1], foot, high, row[4], row[5])
		var rocks := {}
		if row[1] == 'rock':
			cliff_face = face
			rocks = BankFace.crag(foot, high, row[5])
			for id: String in rocks: load('res://maps/photoreal/ScanCover.gd').spread(self, id, rocks[id], 60.0, 190.0, true, .5)
		else:
			BankFace.roots(self, row[0], foot, high, 170, 8)
			_slump(foot, high)
		if dress != null: _grow(BankFace.ledges(face, .13 if row[1] == 'soil' else .02), row[1], row[5])

## What has come down off the hollow bank and lies at its foot: stones washed
## out of the soil and broken branches.
func _slump(foot: Array, high: PackedFloat32Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var by := {'grey_b': [], 'moss_b': [], 'branch': []}
	for i in 260:
		# In heaps under the low places, thin between them.
		var k := rng.randi_range(2, foot.size() - 3)
		if rng.randf() > .25 + maxf(0.0, 1.7 - high[k]) * .9: continue
		var at: Vector2 = foot[k][0] - foot[k][1] * rng.randf_range(-.5, .9)
		var pick := rng.randf()
		var id := 'grey_b' if pick < .4 else ('moss_b' if pick < .74 else 'branch')
		var size := rng.randf_range(.18, .5) if id != 'branch' else rng.randf_range(.6, 1.0)
		var y := maxf(float(height(at.x, at.y)), -.42) + rng.randf_range(-.1, .12)
		by[id].append(Transform3D(Basis(Vector3(rng.randfn(), .3, rng.randfn()).normalized(), rng.randfn(0.0, .5)) * Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(at.x, y, at.y)))
	for id: String in by:
		if not by[id].is_empty() and dress != null: load('res://maps/photoreal/ScanCover.gd').spread(self, id, by[id], 26.0, 120.0, true)

## What roots on a face: tufts, ferns and low shrubs wherever a ledge or the
## lip holds a little soil.
func _grow(held_by: Array, kind: String, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var by := {'grass': [], 'fern': [], 'shrub': []}
	for held: Array in held_by:
		var pick := rng.randf()
		var id := 'grass' if pick < (.42 if kind == 'rock' else .8) else ('fern' if pick < (.7 if kind == 'rock' else .92) else 'shrub')
		var size := rng.randf_range(.7, 1.25) * (.62 if id == 'shrub' else 1.0)
		var up: Vector3 = Vector3.UP.lerp(held[1], .35).normalized()
		var turned := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
		by[id].append(Transform3D(turned.scaled(Vector3.ONE * size), held[0] - up * .03))
	var Cover := load('res://maps/photoreal/ScanCover.gd')
	for id: String in by:
		if not by[id].is_empty(): Cover.spread(self, id, by[id], 16.0, 70.0, id != 'grass')

func ground_color(x, z) -> Color:
	if dress != null: return dress.colour(x, z)
	var d: float = shore(x, z)
	return Color('92836a').lerp(Color('66724c'), smoothstep(1.0, 4.0, d)).lerp(Color('4d5d55'), smoothstep(14.0, 30.0, d))

func spawn() -> Dictionary:
	return {'position': Vector3(35.0, height(35.0, 60.0) + .05, 60.0), 'yaw': 2.97, 'pitch': -.12}
func reset_point() -> Dictionary:
	return spawn()
func cast_blocked(_target: Vector3) -> bool:
	return false
func ambience() -> Dictionary:
	return {'birds': -19.0, 'wind': -22.0, 'shore': -13.0, 'shore_stream': 'res://maps/audio/riffle.ogg'}


func build():
	Props.bind_place(self)
	_seed_construction(147070311)
	_ready_shape()
	walk_radius = 74.0
	wade = WADE
	set_wind(Vector2(-.6, .8), .35)
	terrain()
	_set_stream_stones()
	_set_riffle_stones()
	_set_lies()
	if scanned: _faces()
	var spots := _tree_spots()
	if dress != null:
		dress.wood(spots)
		waterside_kit()
		dress.cover()
		dress.turn(.12) # Early autumn: the water plants are green yet.
	weather({
		'horizon': Vector3(.86, .85, .80), 'zenith': Vector3(.36, .50, .68),
		'cloud_light': Vector3(1, .97, .92), 'cloud_dark': Vector3(.66, .68, .72), 'cover': Vector2(.34, .72),
		'ambient': Color('d8d4c4'), 'ambient_energy': .82,
		'fog': .003, 'fog_color': Color('bcc3bb'), 'sun_scatter': .1,
		'sun_angle': Vector3(-26, -38, 0), 'sun_color': Color('ffe2b8'), 'sun_energy': 1.12,
		'deep': Vector3(.06, .12, .09), 'shallow': Vector3(.11, .17, .12),
		'reflect_far': Vector3(.84, .86, .80), 'reflect_near': Vector3(.74, .80, .72),
		'murk': 1.1, 'water_size': 212.0,
		'tonemap': Environment.TONE_MAPPER_FILMIC, 'exposure': 1.05, 'white': 6.0, 'bloom': .18,
	})
	if scanned:
		_run_water()
		# As at Sanbit: a whole wood casts these shadows, leaves are cut out
		# per pixel, and the stream has its own mirror.
		_shadow_atlas = 4096
		_view_msaa = Viewport.MSAA_2X
		reflection.msaa_3d = Viewport.MSAA_2X
		skies = preload('res://maps/photoreal/WeatherLook.gd').new()
		for c in get_children():
			if c is WorldEnvironment:
				c.environment.ssr_enabled = false
				skies.setup(self, c.environment)
	life()
	Props.release()

## One weather for sky, light, wind, water and rain (photoreal tier).
var skies = null
func hear(period: String, weather_id: String, _rod_tip := Vector3.INF) -> void:
	if skies != null: skies.want(period, weather_id)


func terrain():
	if scanned and dress == null: dress = preload('res://maps/photoreal/ScanDress.gd').new(self)
	if dress != null and dress.lay(200, 'forest_leaves_02', 'dry_river_pebbles', .36, .62, Vector2(.07, .055)): return
	ground(200, 1.0, preload('res://nature/forest_floorDiffuse.webp'), preload('res://nature/forest_floornor_gl.webp'), .27, .55,
		[preload('res://nature/rocky_terrain_02Diffuse.webp'), preload('res://nature/rocky_terrain_02nor_gl.webp'), .35, 1.4])


## The white water round every stone that breaks the stream: a cushion before
## it, a line off each shoulder and a torn tail.
func _breaks() -> Image:
	const FINE := 5
	var row: int = StreamCourse.ROW * FINE
	var map := Image.create_empty(row, row, false, Image.FORMAT_L8)
	for s: Array in stones_in + riffle_stones:
		var v: Vector2 = course.current(s[0], s[1])
		var speed := smoothstep(.18, .95, v.length())
		# One wholly under only humps the water.
		speed *= lerpf(.35, 1.0, smoothstep(-.12, .10, s[2] * .85 + float(height(s[0], s[1]))))
		if speed < .05: continue
		var way := v.normalized()
		var r: float = maxf(s[2] * .95, .22)
		var reach := int(r * 5.5 * FINE)
		var middle := Vector2i(roundi((s[0] + StreamCourse.HALF + .5) * FINE), roundi((s[1] + StreamCourse.HALF + .5) * FINE))
		for j in range(-reach, reach + 1):
			for i in range(-reach, reach + 1):
				var q := middle + Vector2i(i, j)
				if q.x < 0 or q.y < 0 or q.x >= row or q.y >= row: continue
				var off := Vector2(i, j) / (FINE * r)
				var a := off.dot(way)
				var b := absf(off.dot(way.orthogonal()))
				var white := .85 * exp(-pow(a + 1.0, 2.0) / .10 - b * b / .7)
				if a > -.7:
					white = maxf(white, .9 * exp(-pow(b - 1.0 - maxf(a, 0.0) * .16, 2.0) / .045) * exp(-maxf(a, 0.0) / 1.9))
					white = maxf(white, .95 * smoothstep(.6, 1.1, a) * exp(-b * b / .5) * exp(-maxf(a - 1.0, 0.0) / 1.5))
				white *= speed
				if white > map.get_pixelv(q).r: map.set_pixelv(q, Color(white, 0, 0))
	return map


## The water's own ways: a map of where it runs and how fast, for the shader.
func _run_water() -> void:
	var row: int = StreamCourse.ROW
	const FINE := 3
	var map := Image.create_empty(row, row, false, Image.FORMAT_RGF)
	for j in row:
		for i in row:
			var v: Vector2 = course.current(i - StreamCourse.HALF, j - StreamCourse.HALF)
			map.set_pixel(i, j, Color(v.x, v.y, 0))
	# It parts round every stone and lies slack behind it.
	map.resize(row * FINE, row * FINE, Image.INTERPOLATE_BILINEAR)
	for s: Array in stones_in + riffle_stones:
		var u: Vector2 = course.current(s[0], s[1])
		if u.length() < .05: continue
		var r: float = maxf(s[2] * .95, .3)
		var way := u.normalized()
		var reach := int(r * 4.0 * FINE) + 1
		var from := Vector2((s[0] + StreamCourse.HALF + .5) * FINE - .5, (s[1] + StreamCourse.HALF + .5) * FINE - .5)
		for j in range(-reach, reach + 1):
			for i in range(-reach, reach + 1):
				var q := Vector2i(roundi(from.x) + i, roundi(from.y) + j)
				if q.x < 0 or q.y < 0 or q.x >= row * FINE or q.y >= row * FINE: continue
				var off := (Vector2(q) - from) / (FINE * r)
				var far := maxf(off.length(), 1.0)
				var n := off.normalized()
				var c := map.get_pixelv(q)
				var v := Vector2(c.r, c.g)
				v += (v - n * 2.0 * v.dot(n)) / (far * far)
				var a := off.dot(way)
				if a > 0.0: v *= 1.0 - .75 * exp(-pow(off.dot(way.orthogonal()), 2.0) / .8) * exp(-a / 2.4)
				map.set_pixelv(q, Color(v.x, v.y, 0))
	var m: ShaderMaterial = water.material_override
	# Its pools throw the wood back in torn slivers, as the lake's water does.
	m.set_shader_parameter('lake', 1.2)
	m.set_shader_parameter('run_map', ImageTexture.create_from_image(map))
	m.set_shader_parameter('run_width', float(row))
	m.set_shader_parameter('running', 1.0)
	# Clear mountain water over brown stone: green only where it is deep.
	m.set_shader_parameter('absorb', Vector3(.25, .185, .33))
	m.set_shader_parameter('break_map', ImageTexture.create_from_image(_breaks()))


# --- Where fish lie ---------------------------------------------------------------

## [x, z, how far round it a lure is seen (m), how good it is, kind (Spots)].
## A lie worked over and over, trodden past or emptied goes quiet, and comes
## back in a few minutes: time to walk on to the next bend and return later.
var lies := []
## By lie: how fresh it is, 0 to 1, and when that was so (ms).
var _fresh := []
## The homes emptied of their fish, until another has moved in.
var _empty := {}
const RESTS := 240.0
## Behind a stone and under a bank lives one fish that suffers no other. With it
## caught the lie is empty, until another moves in.
const HOMES := ['boulder', 'undercut']
const MOVES_IN := 360.0
const TAKEN := {'deep': .6, 'riffle': .35}

func _set_lies() -> void:
	for s: Array in stones_in:
		# Behind the stone, out of the current.
		var way: Vector2 = course.ways[int(course.at(roundi(s[0]), roundi(s[1]))[5])]
		var deep := -float(height(s[0], s[1]))
		if deep > .3: lies.append([s[0] + way.x * s[2] * 1.2, s[1] + way.y * s[2] * 1.2, 2.4, .55 + minf(deep, 1.6) * .35 + s[2] * .25, 'boulder'])
	for at: Vector2 in [Vector2(-3, -62), Vector2(35, -50)]: lies.append([at.x, at.y, 3.4, .9, 'deep'])
	# Under the rock face and the hollow bank, close to the outer side.
	for off: float in [-.018, -.003, .012]: _lie_outside(course.along(CLIFF.x, CLIFF.y) + off, 1.25, 'deep')
	for off: float in [-.022, -.007, .008, .022]: _lie_outside(course.along(UNDERCUT.x, UNDERCUT.y) + off, 1.2, 'undercut')
	for off: float in [-.012, .002, .016]: _lie_outside(course.along(BEACH.x, BEACH.y) + off, 1.0, 'undercut')
	for at: Vector2 in RIFFLES: lies.append([at.x, at.y, 4.2, .7, 'riffle'])
	for lie in lies: _fresh.append([1.0, 0])

func _lie_outside(share: float, worth: float, kind: String) -> void:
	var bend: float = course.bends[int(share * (course.line.size() - 1))]
	var at: Vector2 = course.point(share, -signf(bend) * course.half_width(share) * .72)
	lies.append([at.x, at.y, 2.8, worth, kind])

func freshness(i: int) -> float:
	return minf(1.0, _fresh[i][0] + (Time.get_ticks_msec() - _fresh[i][1]) / 1000.0 / (MOVES_IN if _empty.has(i) else RESTS))

## How likely a fish is to be near a point and willing, about 0 to 1.3.
func lie_at(x: float, z: float) -> float:
	var best := .05
	for i in lies.size():
		var d: float = Vector2(lies[i][0] - x, lies[i][1] - z).length()
		if d < lies[i][2] * 2.0: best = maxf(best, lies[i][3] * exp(-pow(d / lies[i][2], 2.0)) * freshness(i))
	return best

func disturb(x: float, z: float, how_much: float) -> void:
	for i in lies.size():
		if freshness(i) >= 1.0: _empty.erase(i)
		if Vector2(lies[i][0] - x, lies[i][1] - z).length() < lies[i][2] * 1.6: _fresh[i] = [maxf(0.0, freshness(i) - how_much), Time.get_ticks_msec()]

## A fish has been hooked there.
func taken(x: float, z: float) -> void:
	# Its own lie only: the stone beside it has a fish of its own.
	var home := -1
	var near := 1.6
	for i in lies.size():
		var d: float = Vector2(lies[i][0] - x, lies[i][1] - z).length() / lies[i][2]
		if d < near: near = d; home = i
	if home < 0: return
	var left := maxf(0.0, freshness(home) - TAKEN.get(lies[home][4], 1.0))
	if lies[home][4] in HOMES: _empty[home] = true
	_fresh[home] = [left, Time.get_ticks_msec()]

## Feet on the bank: running by, or wading close, puts them down.
func tread(at: Vector3, speed: float, dt: float) -> void:
	if speed < .5: return
	var loud := (.05 if at.y < -.05 else 0.0) + (.10 if speed > 3.6 else 0.0)
	if loud > 0.0: disturb(at.x, at.z, loud * dt)

func spot_at(x: float, z: float) -> String:
	var best := ''
	var near := 1.5
	for lie: Array in lies:
		var d: float = Vector2(lie[0] - x, lie[1] - z).length() / lie[2]
		if d < near: near = d; best = lie[4]
	return best

func current_at(x: float, z: float) -> Vector2:
	return course.current(x, z)


# --- What the dresser asks ------------------------------------------------------

func trail(x: float, z: float, _d: float) -> float:
	return course.path(x, z)
func kit_path(x: float, z: float) -> bool:
	return course.path(x, z) < 1.3
func kit_clear(x: float, z: float, margin: float) -> bool:
	if maxf(absf(x), absf(z)) > GROUND_HALF - 4.0 - margin: return false
	if on_face(x, z, margin): return false
	return Vector2(x - 35.0, z - 60.0).length() > 1.6 + margin
## Whether a face stands over a point, where nothing grows on the terrain.
func on_face(x: float, z: float, margin := 0.0) -> bool:
	var here := Vector2(x, z)
	if course.outer(x, z) <= .5: return false
	var d: float = shore(x, z)
	return (d < 5.4 + margin and _near(here, CLIFF, Vector2(8, 0), 17.0) > .3) or (d < 2.2 + margin and _near(here, UNDERCUT, Vector2(-7, 0), 14.0) > .3)
func paved(x: float, z: float) -> bool:
	return on_face(x, z)
## Whether a point lies on a bend's bar, which the floods keep open.
func on_bar(x: float, z: float) -> bool:
	var q: Array = course.at(roundi(x), roundi(z))
	return q[4] < .3 and shore(x, z) < 9.0
func sunk_foot(x: float, z: float) -> float:
	var steep := Vector2(height(x + 1.0, z) - height(x - 1.0, z), height(x, z + 1.0) - height(x, z - 1.0)).length() * .5
	return minf(.06 + maxf(steep - .05, 0.0) * 1.1, .9)
func open_gravel(x: float, z: float) -> float:
	var outer: float = course.outer(x, z)
	if outer > .42: return 0.0
	var rough := noise.get_noise_2d(x * 3.1 + 60.0, z * 3.1) * 2.4
	return smoothstep(.42, .24, outer) * (1.0 - smoothstep(5.0, 9.0, float(shore(x, z)) + rough))
func keeps_view(x: float, z: float, d: float) -> bool:
	return d < 9.0 and on_bar(x, z)
func near_stance(x: float, z: float) -> bool:
	return on_bar(x, z) or course.path(x, z) < 5.0
func toward_water(x: float, z: float) -> Vector3:
	var q: Array = course.at(roundi(x), roundi(z))
	var to: Vector2 = course.line[int(q[5])] - Vector2(x, z)
	return Vector3(to.x, 0, to.y).normalized()
## An angle round the water stands for a share of the way down one bank and
## back up the other.
func round_shore(a: float, target: float) -> Vector3:
	var share := fposmod(a / TAU, 1.0) * 2.0
	var side := 1.0 if share < 1.0 else -1.0
	share = lerpf(.13, .87, share if share < 1.0 else 2.0 - share)
	var way: Vector2 = course.point(share, side) - course.point(share)
	var from: Vector2 = course.point(share)
	var lo := 0.0
	var hi := 1.0
	while hi < 26.0 and shore(from.x + way.x * hi, from.y + way.y * hi) < target: hi += 1.0
	lo = hi - 1.0
	for k in 10:
		var mid := (lo + hi) * .5
		if shore(from.x + way.x * mid, from.y + way.y * mid) < target: lo = mid
		else: hi = mid
	return Vector3(from.x + way.x * hi, 0, from.y + way.y * hi)
func kit_spot(rng: RandomNumberGenerator, _band: String, d_from: float, d_to: float) -> Vector2:
	var at := round_shore(rng.randf() * TAU, rng.randf_range(d_from, d_to))
	return Vector2(at.x, at.z)
func landmarks() -> Array:
	return [.35, .8, 1.25, 1.7, 2.2, 2.75, 3.5, 3.95, 4.4, 4.9, 5.4, 5.9]
func set_boulders() -> Array:
	return riffle_stones.map(func(s): return [s[3], s[0], s[1], s[2], s[4]]) + stones_in.map(func(s): return ['moss_a' if s[2] > .8 else 'grey_a', s[0], s[1], s[2], .42])


## Great stones in the stream, where the bed steps and round the pools, each
## one something to wade to, to cast behind and for a fish to lie behind.
func _set_stream_stones() -> void:
	var local := RandomNumberGenerator.new()
	local.seed = 5150
	for share: float in [.185, .2, .215, .235, .25, .305, .33, .36, .39, .415, .435, .455, .51, .55, .59, .615, .64, .66, .72, .77, .81]:
		for k in local.randi_range(1, 3):
			var w: float = course.half_width(share)
			var at: Vector2 = course.point(share + local.randf_range(-.008, .008), local.randf_range(-.75, .75) * w)
			if course.path(at.x, at.y) < 1.8 or shore(at.x, at.y) > -.5: continue
			var size := local.randf_range(.42, 1.0)
			stones_in.append([at.x, at.y, size])
			var ground_y: float = height(at.x, at.y)
			solid(Vector3(at.x, ground_y + size * .24, at.y), Vector3(size * 1.0, size * .7, size * 1.0), &'stone')


## What the riffles run over: stones thick across the shallows, a few standing
## clear of the water. [x, z, size, kind (ScanCover), sunk share]
var riffle_stones := []
func _set_riffle_stones() -> void:
	var local := RandomNumberGenerator.new()
	local.seed = 616
	for at: Vector2 in RIFFLES:
		var share: float = course.along(at.x, at.y)
		var w: float = course.half_width(share)
		for i in 46:
			var p: Vector2 = course.point(share + local.randfn(0.0, .011), local.randf_range(-.98, .98) * w)
			if course.path(p.x, p.y) < .55 or shore(p.x, p.y) > -.25: continue
			var size := local.randf_range(.24, .42) if local.randf() < .62 else local.randf_range(.45, .8)
			riffle_stones.append([p.x, p.y, size, ['moss_b', 'grey_b', 'moss_a'][i % 3] if size > .44 else ['moss_b', 'grey_b'][i % 2], .2])


## Where the wood stands, by kind (ScanDress.KINDS), with a solid trunk where
## the angler can come to it.
func _tree_spots() -> Array:
	var local := RandomNumberGenerator.new()
	local.seed = 147070311
	var groups := [[], [], [], []]
	for i in 2700:
		var x := local.randf_range(-97.0, 97.0)
		var z := local.randf_range(-97.0, 97.0)
		var h := local.randf_range(5.0, 13.0)
		var turn := local.randf() * TAU
		var pick := local.randf()
		var d: float = shore(x, z)
		if d < 2.4 or course.path(x, z) < 2.0 or on_bar(x, z) or not kit_clear(x, z, 1.5): continue
		# Glades on the necks, close wood up the sides.
		if noise.get_noise_2d(x * .9 + 80.0, z * .9) < lerpf(.08, -.6, smoothstep(8.0, 17.0, d)): continue
		var kind := 0 if pick < .2 else (2 if pick < .4 else (1 if pick < .78 else 3))
		var at := Vector3(x, height(x, z) - .35, z)
		groups[kind].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * h), at))
		if Vector2(x, z).length() < 78.0: solid(at + Vector3.UP * 2.0, Vector3(.34, 5, .34))
	return groups


## Things that move on their own: leaves off the bank trees, a pair of kites
## circling (the place's name), dragonflies over the margins, and fish rising
## where the water slows.
func life():
	drift('leaves', Vector3(0, 4, 10), Vector3(44, 2, 44), 60, {
		'color_a': Color('8f8a34'), 'color_b': Color('b6913c'), 'fall_height': 10.0, 'fall_speed': .4, 'size': .055})
	drift('motes', Vector3(16, 1.2, 44), Vector3(18, 1, 12), 40, {'blink': 0.0, 'color': Color('fff4d6'), 'size': .018, 'wander': .9, 'rise': .3, 'strength': .45})
	flock(Vector3(0, 26, 0), 24, 2, 2.2, Color('8b6b4a'), Color('2e2620'), 1.6)
	fish_rises(scan_rise_spots(72, 2.5, -.7), 6.0, .3, Color('6a6450'))
	for at: Array in [[-3, -62, 5.0], [14, -57, 7.0], [15, -11, 8.0], [-6, -9, 8.0], [-12, 37, 8.0], [8, 36, 8.0], [25, 83, 7.0]]:
		emitter('res://maps/audio/riffle.ogg', Vector3(at[0], .2, at[1]), at[2], -6.0, 34.0)
