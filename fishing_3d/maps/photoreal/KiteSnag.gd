extends Node3D
## The dead pine the kites nest in (SolgaeBend.gd): its top snapped off, bark
## left only low down, stubs of broken boughs, a heavy nest of sticks in the
## fork of one limb and a kite sitting beside it, turning its head now and
## then. The origin is the foot of the trunk. One mesh of wood and sticks in
## two weights, near and far of FAR, each under KiteSnagWood.gdshader, and the
## kite under KiteFeathers.gdshader.

const TOP := 19.0
const FAR := 60.0
const SEEN := 400.0
## Which way the nest's limb reaches: to the left of the trunk, near square to the
## line of sight from the path's first view and from the stretch past it, so
## the nest and the bird stand against the sky.
const OUT := Vector3(-.42, 0, .908)
const ASIDE := Vector3(.908, 0, .42)
## Metres of trunk to one repeat of the bark and wood scans.
const GRAIN := 1.5
## Where the woodpeckers have been: [height, way round, size].
const HOLES := [[9.15, .55, .10], [9.72, .82, .085], [10.35, .62, .12], [13.3, 1.15, .15], [6.7, .2, .09], [11.6, 2.6, .11]]

var _head: MeshInstance3D
var _age := 0.0


## The arrays of one mesh as they are gathered. COLOR is what the wood shader
## reads, not a colour: r how much bark is left, g a nest stick, b broken
## wood, a the stick's own tone.
class Build:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func add(p: Vector3, n: Vector3, t: Vector3, uv: Vector2, c: Color) -> int:
		points.append(p)
		normals.append(n)
		tangents.append_array(PackedFloat32Array([t.x, t.y, t.z, -1.0]))
		uvs.append(uv)
		colours.append(c)
		return points.size() - 1

	## A triangle wound to face `out`.
	func face(a: int, b: int, c: int, out: Vector3) -> void:
		# Godot's front faces run clockwise.
		if (points[c] - points[a]).cross(points[b] - points[a]).dot(out) < 0.0:
			indices.append_array(PackedInt32Array([a, c, b]))
		else:
			indices.append_array(PackedInt32Array([a, b, c]))

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made


func _ready() -> void:
	var wood := ShaderMaterial.new()
	wood.shader = load('res://maps/photoreal/KiteSnagWood.gdshader')
	for map: Array in [['wood', 'rough_wood_diff'], ['wood_relief', 'rough_wood_nor'], ['bark', 'knotted_pine_bark_diff'], ['bark_relief', 'knotted_pine_bark_nor']]:
		wood.set_shader_parameter(map[0], load('res://assets/photoreal/%s.webp' % map[1]))
	var holes := PackedVector4Array()
	for h: Array in HOLES:
		var at := _spine(h[0]) + Vector3(cos(h[1]), 0, sin(h[1])) * _girth(h[0]) * _round(h[1], h[0])
		holes.append(Vector4(at.x, at.y, at.z, h[2]))
	wood.set_shader_parameter('holes', holes)
	for fine: bool in [true, false]:
		var build := Build.new()
		_trunk(build, fine)
		_boughs(build, fine)
		_nest(build, fine)
		var o := _hang(build.mesh(), wood, self)
		if fine: o.visibility_range_end = FAR
		else:
			o.visibility_range_begin = FAR
			o.visibility_range_end = SEEN
	_kite()


func _process(delta: float) -> void:
	if _head == null: return
	_age += delta
	# A look this way or that every few seconds, and a long stare between.
	var looks := [0.0, .8, .8, -.2, -1.0, 0.0, .45, -.6]
	var aim: float = looks[int(_age / 2.7) % looks.size()]
	_head.rotation.y = lerp_angle(_head.rotation.y, aim, 1.0 - exp(-delta * 9.0))


func _hang(made: Mesh, mat: Material, under: Node3D) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = made
	o.material_override = mat
	o.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	under.add_child(o)
	return o


# --- The tree ---------------------------------------------------------------

## The trunk's middle at a height: bowed by the wind, more the higher it goes.
static func _spine(y: float) -> Vector3:
	var t := clampf(y / TOP, 0.0, 1.0)
	return Vector3(1.25 * t * t + .24 * sin(y * .37), y, -.75 * t * t + .18 * (sin(y * .29 + 1.7) - sin(1.7)))


## Old wood is never quite round: the share of its girth this way at y.
static func _round(turn: float, y: float) -> float:
	return 1.0 + .07 * sin(turn * 3.0 + y * .9) + .05 * sin(turn * 7.0 - y * 1.7) + .045 * sin(y * 2.3 + turn)


static func _girth(y: float) -> float:
	return lerpf(.66, .25, clampf(y / TOP, 0.0, 1.0))


static func _bark_at(y: float) -> float:
	return 1.0 - smoothstep(2.5, 9.5, y)


func _trunk(build: Build, fine: bool) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var y := -.7
	while y < TOP:
		path.append(_spine(y))
		radii.append(_girth(y))
		y += (.09 if y < 1.0 else .28) if fine else (.5 if y < 1.0 else 1.6)
	path.append(_spine(TOP))
	radii.append(_girth(TOP))
	_tube(build, path, radii, 32 if fine else 10, {'snapped': .75, 'roots': true, 'bark': true})
	# Splinters standing up from the break.
	for s: Array in [[.4, 1.05, .09], [2.3, .7, .07], [3.9, .45, .08], [5.2, .8, .05]]:
		var from := _spine(TOP - .35) + Vector3(cos(s[0]), 0, sin(s[0])) * _girth(TOP) * .72
		_limb(build, [from, from + Vector3(cos(s[0]) * .05, s[1], sin(s[0]) * .05)], s[2], .004, 5 if fine else 3, {'broken': .6})


## A bough from one point through the rest, tapering.
func _limb(build: Build, ways: Array, from: float, to: float, sides: int, opts := {}) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var steps: int = 1 if sides <= 3 else (3 if sides <= 6 else 5)
	for i in ways.size() - 1:
		var a: Vector3 = ways[maxi(i - 1, 0)]
		var b: Vector3 = ways[i]
		var c: Vector3 = ways[i + 1]
		var d: Vector3 = ways[mini(i + 2, ways.size() - 1)]
		for k in steps:
			path.append(b.cubic_interpolate(c, a, d, k / float(steps)))
	path.append(ways[ways.size() - 1])
	for i in path.size():
		var t := i / float(path.size() - 1)
		# Stout where it leaves the wood.
		radii.append(lerpf(from, to, t) * (1.0 + .45 * exp(-t * 9.0)))
	_tube(build, path, radii, sides, opts)


## Where the nest's limb forks.
static func _fork() -> Vector3:
	return _spine(15.1) + OUT * 2.6 + Vector3.UP * 1.3


static func _nest_middle() -> Vector3:
	return _fork() + Vector3.UP * .38 + OUT * .05


func _boughs(build: Build, fine: bool) -> void:
	var sides := 12 if fine else 6
	var foot := _spine(15.1)
	var fork := _fork()
	var up := Vector3.UP
	# The nest's limb, and the fork that holds it: one prong runs on to the
	# kite's perch, one stands up behind the sticks.
	_limb(build, [foot, foot + OUT * 1.25 + up * .5, fork], .26, .17, sides)
	_limb(build, [fork, fork + OUT * .75 + up * .24, fork + OUT * 1.35 + up * .56, fork + OUT * 1.8 + up * .72], .13, .045, sides, {'snapped': .12})
	_limb(build, [fork, fork + OUT * .3 + ASIDE * .45 + up * .55, fork + OUT * .28 + ASIDE * .62 + up * 1.35], .10, .03, sides, {'snapped': .1})
	_limb(build, [fork, fork + OUT * .45 - ASIDE * .55 + up * .2, fork + OUT * .6 - ASIDE * .85 + up * .7], .085, .025, sides, {'snapped': .08})
	# Two more heavy boughs, broken short.
	var low := _spine(11.6)
	_limb(build, [low, low - OUT * 1.1 + up * .25, low - OUT * 1.9 + up * .15 + ASIDE * .2, low - OUT * 2.3 + up * .5], .19, .09, sides, {'snapped': .28})
	var high := _spine(17.3)
	_limb(build, [high, high + ASIDE * .7 + up * .5, high + ASIDE * .95 + up * 1.15], .12, .055, sides, {'snapped': .2})
	# Stubs: [height, way round, length, thickness, rise].
	for s: Array in [[2.9, 3.6, .35, .13, .2], [4.8, .9, .6, .11, .45], [6.3, 4.7, .3, .12, .1], [7.9, 2.1, .95, .10, .5],
			[9.4, 5.6, .5, .09, .3], [10.6, .2, .75, .08, .55], [12.8, 4.1, 1.1, .10, .35], [14.0, 1.3, .55, .08, .6], [18.0, 3.4, .5, .07, .4]]:
		var way := Vector3(cos(s[1]), 0, sin(s[1]))
		var from := _spine(s[0]) + way * _girth(s[0]) * .55
		var tip := from + way * (float(s[2]) + _girth(s[0]) * .45) + up * float(s[2]) * float(s[4])
		_limb(build, [from, from.lerp(tip, .5) + up * .05, tip], float(s[3]) * 1.3, float(s[3]) * .7, 9 if fine else 3,
			{'snapped': float(s[3]) * 1.5, 'bark': float(s[0]) < 7.0})


## A tube along `path` with its foot inside the wood it grows from. opts:
## snapped (how ragged a broken end, in metres), roots (flare the foot),
## bark (keeps bark low down), twig (a nest stick of this tone), broken.
func _tube(build: Build, path: PackedVector3Array, radii: PackedFloat32Array, sides: int, opts := {}) -> void:
	var rows := path.size()
	var first := build.points.size()
	var round_it := maxf(1.0, roundf(TAU * radii[0] / GRAIN))
	var snapped: float = opts.get('snapped', 0.0)
	var twig: float = opts.get('twig', -1.0)
	var splinter := path[rows - 1].x * 7.0 + path[rows - 1].z * 3.0
	var u := Vector3.ZERO
	var run := 0.0
	for i in rows:
		var way := (path[mini(i + 1, rows - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i == 0: u = way.cross(Vector3.RIGHT if absf(way.x) < .9 else Vector3.BACK)
		u = (u - way * u.dot(way)).normalized()
		var v := way.cross(u)
		if i > 0: run += path[i].distance_to(path[i - 1])
		var y := path[i].y
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var n := u * cos(a) + v * sin(a)
			var r := radii[i]
			if opts.get('roots', false):
				# The butt spreads into the ground in five uneven roots.
				var turn := atan2(n.z, n.x)
				var ridge := pow(maxf(0.0, cos(turn * 5.0 + sin(turn * 2.0) * 1.3)), 3.0)
				var low := maxf(y, 0.0)
				r *= 1.0 + .34 * exp(-low / .75) + (.25 + 1.15 * ridge) * exp(-low / .28)
				r *= _round(turn, y)
			var p := path[i] + n * r
			if snapped > 0.0 and i == rows - 1:
				var jag := .5 * sin(a * 2.0 + splinter) + .3 * sin(a * 5.0 + splinter * 2.3) + .35 * absf(sin(a * 8.0 + splinter)) - .2
				p += way * jag * snapped
			var tone := Color(_bark_at(y) if opts.get('bark', false) else 0.0, 0.0, opts.get('broken', 0.0), 0.0)
			if twig >= 0.0: tone = Color(0.0, 1.0, 0.0, twig)
			build.add(p, n, v * cos(a) - u * sin(a), Vector2(s / float(sides) * round_it, run / GRAIN), tone)
	var wide := sides + 1
	for i in rows - 1:
		for s in sides:
			var a := first + i * wide + s
			var out := build.normals[a] + build.normals[a + 1]
			build.face(a, a + 1, a + wide + 1, out)
			build.face(a, a + wide + 1, a + wide, out)
	_smooth(build, first, rows, sides)
	if snapped <= 0.0: return
	# The broken end: the wood torn across, sunk in the middle.
	var end := first + (rows - 1) * wide
	var torn: Vector3 = (path[rows - 1] - path[rows - 2]).normalized()
	var mid: Vector3 = path[rows - 1] - torn * snapped * .3
	for s in sides:
		var a: Vector3 = build.points[end + s]
		var b: Vector3 = build.points[end + s + 1]
		var n: Vector3 = (b - mid).cross(a - mid).normalized()
		if n.dot(torn) < 0.0: n = -n
		var t: Vector3 = (a - mid).normalized()
		var i := build.add(mid, n, t, Vector2(.5, .5), Color(0, 0, 1, 0))
		var j := build.add(a, n, t, Vector2(.5, .5) + Vector2(a.x - mid.x, a.z - mid.z) / GRAIN, Color(0, 0, 1, 0))
		var k := build.add(b, n, t, Vector2(.5, .5) + Vector2(b.x - mid.x, b.z - mid.z) / GRAIN, Color(0, 0, 1, 0))
		build.face(i, j, k, torn)


## Normals from the faces as they lie, joined across the seam.
func _smooth(build: Build, first: int, rows: int, sides: int) -> void:
	var wide := sides + 1
	var sum := PackedVector3Array()
	sum.resize(rows * wide)
	for i in rows - 1:
		for s in sides:
			var a := i * wide + s
			for tri: Array in [[a, a + 1, a + wide + 1], [a, a + wide + 1, a + wide]]:
				var p: Vector3 = build.points[first + tri[0]]
				var n: Vector3 = (build.points[first + tri[2]] - p).cross(build.points[first + tri[1]] - p)
				if n.dot(build.normals[first + tri[0]] + build.normals[first + tri[2]]) < 0.0: n = -n
				for k: int in tri: sum[k] += n
	for i in rows:
		var seam := sum[i * wide] + sum[i * wide + sides]
		sum[i * wide] = seam
		sum[i * wide + sides] = seam
	for i in sum.size():
		if sum[i].length_squared() > 1e-12: build.normals[first + i] = sum[i].normalized()


# --- The nest ---------------------------------------------------------------

## A metre and a half of laid sticks, deepest round the rim, a few poking well out.
func _nest(build: Build, fine: bool) -> void:
	var middle := _nest_middle()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# The packed heart of it, so that no sky shows through the middle.
	var around := 16 if fine else 8
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for ring: Array in [[-.33, .1], [-.23, .46], [-.03, .63], [.13, .60], [.20, .38], [.12, .02]]:
		path.append(middle + Vector3.UP * float(ring[0]))
		radii.append(ring[1])
	_tube(build, path, radii, around, {'twig': .12})
	var sticks := 400 if fine else 100
	for i in sticks:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var along := Vector3(-out.z, 0, out.x)
		var stray := i % 9 == 0
		var at := middle + out * rng.randf_range(.42, .68) + Vector3.UP * clampf(rng.randfn(0.0, .13), -.27, .27)
		var lean := rng.randfn(0.0, .35) + (rng.randf_range(.5, 1.0) if stray else 0.0)
		var way := (along + out * lean + Vector3.UP * rng.randfn(.06 if stray else 0.0, .22)).normalized()
		var long := rng.randf_range(.6, 1.05) if stray else rng.randf_range(.4, .8)
		var thick := rng.randf_range(.013, .029)
		var bend := Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * .05
		var tone := rng.randf()
		var a_end := at - way * long * (.25 if stray else .5)
		var b_end := at + way * long * (.75 if stray else .5)
		var line := PackedVector3Array([a_end, at + bend, b_end]) if fine else PackedVector3Array([a_end, b_end])
		var wide := thick * (1.0 if fine else 1.9)
		var girths := PackedFloat32Array([wide, wide * .85, wide * .3]) if fine else PackedFloat32Array([wide, wide * .45])
		_tube(build, line, girths, 4 if fine else 3, {'twig': tone})


# --- The kite ---------------------------------------------------------------

## A black kite at rest, 0.6 m from bill to forked tail, its feet at the
## origin, facing -z. COLOR is its plumage.
func _kite() -> void:
	var dark := Color('2e2620').srgb_to_linear()
	var back := Color('4c3a2a').srgb_to_linear()
	var brown := Color('8b6b4a').srgb_to_linear()
	var pale := Color('9c8569').srgb_to_linear()
	var yellow := Color('c29a3a').srgb_to_linear()
	var bird := Build.new()
	# The body, from the rump up to the throat: [y, z, half width, half depth].
	_loft(bird, [[.085, .095, .02, .02], [.12, .065, .055, .05], [.17, .02, .082, .078], [.23, -.035, .084, .082], [.29, -.075, .064, .064], [.335, -.10, .042, .045], [.36, -.115, .028, .03]],
		func(n: Vector3) -> Color: return back if n.z + n.y * .8 > .2 else brown)
	# Folded wings, shoulder to the crossed tips behind.
	for side: float in [-1.0, 1.0]:
		var cuts := []
		for c: Array in [[.30, -.075, .045, .058], [.255, -.02, .085, .085], [.19, .05, .083, .078], [.12, .13, .060, .060], [.055, .21, .030, .040], [-.005, .29, .004, .012]]:
			cuts.append([c[0], c[1], .013 * float(c[2]) / .085 + .003, c[3]])
		_loft(bird, cuts, func(_n: Vector3) -> Color: return back, side * .072, side * .008)
		# Feathered thighs and yellow feet on the branch.
		_loft(bird, [[.13, .01, .03, .03], [.07, -.005, .022, .022], [.04, -.012, .012, .012]], func(_n: Vector3) -> Color: return brown, side * .035, side * .032)
		_loft(bird, [[.045, -.012, .009, .009], [.008, -.018, .009, .009], [-.002, -.05, .005, .006]], func(_n: Vector3) -> Color: return yellow, side * .033, side * .033)
	# The primaries' dark ends and the long forked tail, hanging past the perch.
	for side: float in [-1.0, 1.0]:
		_loft(bird, [[.10, .15, .028, .012], [.04, .23, .020, .008], [-.015, .31, .010, .004], [-.045, .355, .002, .002]],
			func(_n: Vector3) -> Color: return dark, side * .030, side * .006)
		_loft(bird, [[.105, .085, .030, .010], [.03, .16, .034, .007], [-.05, .235, .036, .005], [-.135, .315, .006, .002]],
			func(_n: Vector3) -> Color: return dark.lerp(back, .35), side * .022, side * .062)
	var feathers := ShaderMaterial.new()
	feathers.shader = load('res://maps/photoreal/KiteFeathers.gdshader')
	var body := _hang(bird.mesh(), feathers, self)
	body.visibility_range_end = SEEN
	# On the broken tip of the fork's long prong, side on to the path and looking
	# back toward the nest, the tail out over nothing.
	var perch := _fork() + OUT * 1.74 + Vector3.UP * (.71 + .052)
	body.position = perch
	body.basis = Basis.looking_at(-OUT, Vector3.UP).scaled(Vector3.ONE * 1.15)
	# The head, turning on the neck.
	var head := Build.new()
	var neck := Vector3(0, .355, -.11)
	_loft(head, [[.343 - neck.y, -.085 - neck.z, .024, .024], [.372 - neck.y, -.10 - neck.z, .044, .044], [.395 - neck.y, -.128 - neck.z, .045, .042], [.398 - neck.y, -.163 - neck.z, .028, .026], [.392 - neck.y, -.178 - neck.z, .016, .015]],
		func(n: Vector3) -> Color: return back if n.y > .55 else pale)
	_loft(head, [[.392 - neck.y, -.174 - neck.z, .016, .016], [.388 - neck.y, -.196 - neck.z, .010, .012], [.372 - neck.y, -.210 - neck.z, .002, .003]],
		func(n: Vector3) -> Color: return yellow if n.z > -.2 else dark)
	for side: float in [-1.0, 1.0]:
		_loft(head, [[.040, -.038, .001, .001], [.040, -.043, .008, .008], [.040, -.049, .001, .001]], func(_n: Vector3) -> Color: return dark, side * .042, side * .042)
	_head = _hang(head.mesh(), feathers, body)
	_head.position = neck
	_head.visibility_range_end = SEEN


## A closed skin over elliptic sections [y, z, half width, half depth], each
## across the line to the next, `x0` to `x1` off the middle; tint by normal.
static func _loft(build: Build, sections: Array, tint: Callable, x0 := 0.0, x1 := INF) -> void:
	if x1 == INF: x1 = x0
	const SIDES := 8
	var first := build.points.size()
	var rows := sections.size()
	for i in rows:
		var t := i / float(rows - 1)
		var here: Array = sections[i]
		var next: Array = sections[mini(i + 1, rows - 1)]
		var last: Array = sections[maxi(i - 1, 0)]
		var way := Vector3(0, float(next[0]) - float(last[0]), float(next[1]) - float(last[1])).normalized()
		var deep := way.cross(Vector3.RIGHT).normalized()
		var centre := Vector3(lerpf(x0, x1, t), here[0], here[1])
		for s in SIDES:
			var a := TAU * s / SIDES
			var p := centre + Vector3.RIGHT * cos(a) * float(here[2]) + deep * sin(a) * float(here[3])
			var n := (Vector3.RIGHT * cos(a) / maxf(here[2], .001) + deep * sin(a) / maxf(here[3], .001)).normalized()
			build.add(p, n, way, Vector2(s / float(SIDES), t), tint.call(n))
	for i in rows - 1:
		for s in SIDES:
			var a := first + i * SIDES + s
			var b := first + i * SIDES + (s + 1) % SIDES
			var out := build.normals[a] + build.normals[b]
			build.face(a, b, b + SIDES, out)
			build.face(a, b + SIDES, a + SIDES, out)
	for end: int in [0, rows - 1]:
		var row := first + end * SIDES
		var centre := Vector3.ZERO
		for s in SIDES: centre += build.points[row + s] / SIDES
		var other := first + (1 if end == 0 else rows - 2) * SIDES
		var inner := Vector3.ZERO
		for s in SIDES: inner += build.points[other + s] / SIDES
		var out := (centre - inner).normalized()
		var hub := build.add(centre, out, Vector3.RIGHT, Vector2.ZERO, build.colours[row])
		for s in SIDES: build.face(hub, row + s, row + (s + 1) % SIDES, out)
