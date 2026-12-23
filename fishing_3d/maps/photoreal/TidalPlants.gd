extends RefCounted
## What grows on the high flat late in October: seepweed (Suaeda japonica),
## thin forking stems set with short fleshy leaves gone crimson and purple, in
## broken patches with bare mud between the plants; and islands of dry reed
## and salt grass among them. Every leaf is a solid shape.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
const Wetland := preload('res://maps/photoreal/Wetland.gd')
const Works := preload('res://maps/photoreal/TidalWorks.gd')
const FOLIAGE := 'res://maps/photoreal/NatureFoliage.gdshader'
## The leaves' reds, sRGB: foot, body, tip.
const REDS := [['3e2622', '5f2329', '7e3331'], ['453028', '6f3230', '92503f'], ['33202a', '4f2029', '6a2c36']]
const DRY := ['57503e', '8f8262', 'b9ab8c']
const HAY := ['47432f', '7b7352', 'a89c74']
## Islands of reed: x, z, reach, how many clumps.
const REEDS := [[-15.5, 18.6, 2.6, 60], [-27.0, 12.5, 4.0, 110], [-43.0, 17.5, 5.0, 150], [-62.0, 9.0, 5.0, 110], [-33.0, -3.0, 2.4, 40],
	[14.2, 19.4, 2.0, 44], [18.0, 15.0, 2.2, 46], [35.0, 15.5, 4.2, 120], [49.0, 9.5, 4.6, 120], [63.0, 17.0, 5.0, 120], [41.0, -4.0, 2.6, 44], [-78.0, 16.0, 6.0, 120], [80.0, 12.0, 6.0, 110]]


static func build(w) -> void:
	_seepweed(w)
	_reeds(w)


static func _skin(w, tall: float, back: Color, stiff: float, tint := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(FOLIAGE)
	m.set_shader_parameter('roughness', .78)
	m.set_shader_parameter('tint', tint)
	m.set_shader_parameter('cutoff', 0.0)
	m.set_shader_parameter('relief_strength', 0.0)
	m.set_shader_parameter('backlight', back)
	m.set_shader_parameter('piece_height', tall)
	m.set_shader_parameter('stiffness', stiff)
	m.set_shader_parameter('flutter', .004)
	return w.windy(m)


## One plant a third of a metre high. `leaves` how many on each twig, `fat` how
## much larger each is drawn to stand for the ones a lighter mesh leaves out.
static func _plant(seed_value: int, reds: Array, leaves: int, fat: float, sides: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := Wetland._lin(reds[0])
	var body := Wetland._lin(reds[1])
	var tip := Wetland._lin(reds[2])
	for s in 8:
		var a := s * 2.4 + rng.randf_range(-.4, .4)
		var out := Vector3(cos(a), 0, sin(a))
		var tall := rng.randf_range(.20, .36)
		var spread := rng.randf_range(.03, .17)
		var at := func(t: float) -> Vector3: return out * (.008 + spread * pow(t, 1.4)) + Vector3(0, tall * t, 0)
		if sides > 0: Wetland._tube(st, [[at.call(0.0), .0032, foot], [at.call(.5), .0024, foot.lerp(body, .5)], [at.call(1.0), .0008, body]], sides)
		for k in 7:
			var t := .16 + k * .13
			var from: Vector3 = at.call(minf(t, 1.0))
			var b := a + k * 2.1 + rng.randf_range(-.5, .5)
			var way := (Vector3(cos(b), 0, sin(b)) * .8 + out * .3 + Vector3.UP * rng.randf_range(.75, 1.4)).normalized()
			var long := rng.randf_range(.045, .10) * (1.25 - t * .6)
			if sides > 0: Wetland._tube(st, [[from, .0016, foot.lerp(body, .6)], [from + way * long, .0007, body]], 3)
			for i in leaves:
				var u := (i + rng.randf()) / leaves
				var c := i * 2.4 + rng.randf()
				var leaf := (Vector3(cos(c), .55, sin(c)) + way * .9).normalized()
				var shade := body.lerp(tip, clampf(t * .7 + rng.randf_range(-.25, .45), 0.0, 1.0)) * rng.randf_range(.75, 1.2)
				_leaf(st, from + way * long * u, leaf, rng.randf_range(.012, .022) * pow(fat, .65), .0021 * fat, shade)
	return st.commit()


## A plump leaf: three sides, swelling and closing to a point.
static func _leaf(st: SurfaceTool, at: Vector3, way: Vector3, long: float, thick: float, colour: Color) -> void:
	var u := way.cross(Vector3.UP if absf(way.y) < .9 else Vector3.RIGHT).normalized()
	var v := way.cross(u)
	var ring := []
	for k in 3:
		var a := TAU * k / 3.0
		var n := u * cos(a) + v * sin(a)
		ring.append([at + way * long * .45 + n * thick, (n + way * .2 + Vector3.UP * .35).normalized(), colour])
	var root := [at, (-way + Vector3.UP * .4).normalized(), colour * .7]
	var end := [at + way * long, (way + Vector3.UP * .4).normalized(), colour * 1.12]
	for k in 3:
		Wetland._tri(st, root, ring[(k + 1) % 3], ring[k])
		Wetland._tri(st, end, ring[k], ring[(k + 1) % 3])


static func _seepweed(w) -> void:
	var spots: PackedFloat32Array = w.keep('seepweed', func() -> PackedFloat32Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = 52102
		var out := PackedFloat32Array()
		for j in 236:
			for i in 440:
				var x := -92.0 + (i + rng.randf()) * .42
				var z := -75.0 + (j + rng.randf()) * .42
				var dice := rng.randf()
				var turn := rng.randf() * TAU
				var size := rng.randf_range(.62, 1.25)
				var m := Shape.marsh(x, z)
				if dice > m * .80 or not _root(x, z): continue
				out.append_array([x, Shape.height(x, z) - .012, z, turn, size * lerpf(.75, 1.15, m)])
		return out)
	for k in 3:
		var levels := [_plant(40 + k, REDS[k], 5, 1.0, 4), _plant(40 + k, REDS[k], 2, 1.75, 3), _plant(40 + k, REDS[k], 1, 7.0, 0)]
		levels[2] = Works.thinned(levels[2], 150)
		var poses := []
		for i in range(k * 5, spots.size(), 15):
			var s := spots[i + 4]
			poses.append(Transform3D(Basis(Vector3.UP, spots[i + 3]).scaled(Vector3(s * 1.12, s, s * 1.12)), Vector3(spots[i], spots[i + 1], spots[i + 2])))
		Works.field(w, levels, [6.0, 17.0, 120.0], poses, _skin(w, .40, Color(.07, .02, .02), 1.8, Color('c0b4ba')), 12.0)


static func _root(x: float, z: float) -> bool:
	if absf(x) < 9.2 and z > 13.0: return false
	return absf(x - 24.0 - z * .12) > 1.15


## A clump of dry reed: canes, hanging blades, and nodding plumes gone pale.
static func _reed(seed_value: int, light: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cane := Wetland._lin('857860')
	var plume := Wetland._lin('7d7063')
	var pale := Wetland._lin('aa9e8c')
	for s in 7:
		var a := rng.randf() * TAU
		var r := rng.randf_range(.02, .22)
		var foot := Vector3(cos(a) * r, 0, sin(a) * r)
		var h := rng.randf_range(1.15, 1.95)
		var lean := Vector3(rng.randfn(0.0, .09) + .05, 0, rng.randfn(0.0, .09) + .05) * h
		var top := foot + lean + Vector3(0, h, 0)
		var mid := foot.lerp(top, .5) - lean * .14
		Wetland._tube(st, [[foot, .0042, cane], [mid, .0036, cane], [top, .0020, cane]], 3 if light else 5)
		# Blades leave the cane by turns and hang broken in the wind.
		for k in (4 if light else 7):
			var t := .22 + .10 * k * (7.0 / 4.0 if light else 1.0)
			var from := foot.lerp(mid, t * 2.0) if t < .5 else mid.lerp(top, t * 2.0 - 1.0)
			Wetland._blade(st, {'at': from, 'yaw': a + k * 2.6 + rng.randf_range(-.5, .5), 'height': rng.randf_range(.20, .42), 'width': rng.randf_range(.012, .020) * (1.5 if light else 1.0),
				'lean': rng.randf_range(.8, 1.7), 'curve': 1.5, 'droop': rng.randf_range(.3, 1.1), 'twist': rng.randf_range(-1.2, 1.2), 'segs': 3 if light else 5, 'pal': DRY, 'bright': rng.randf_range(.7, 1.15), 'up_bias': .3, 'dry': true})
		if s % 3 == 2: continue
		var side := (lean.normalized() + Vector3(rng.randfn(0.0, .3), 0, rng.randfn(0.0, .3))).normalized()
		var arms := 7 if light else 15
		for k in arms:
			var u := k / float(arms - 1)
			var fa := k * 2.4
			var base := top + Vector3(0, -.22 + u * .22, 0)
			var out := (Vector3(cos(fa), 0, sin(fa)) * .45 + side * .75).normalized()
			var long := rng.randf_range(.10, .20) * (1.0 - u * .35)
			var wide := rng.randf_range(.0045, .0085) * (1.6 if light else 1.0)
			Wetland._tube(st, [[base, .0012, plume], [base + out * long * .5 + Vector3(0, long * .30, 0), wide, plume.lerp(pale, .6)], [base + out * long - Vector3(0, long * .10, 0), .0008, pale]], 3 if light else 4)
	return st.commit()


## Low salt grass gone to hay, at the feet of the reeds and in the red patches.
static func _hay(seed_value: int, light: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Wetland._grass_clump(st, rng, {'blades': 26 if light else 46, 'radius': .15, 'height': [.16, .42], 'width': [.005, .009] if not light else [.009, .014],
		'lean': [.25, 1.0], 'curve': [1.6, 2.4], 'droop': [.05, .35], 'outward': .8, 'pal': HAY, 'twist': .7, 'up_bias': .5, 'dry_tips': .7, 'bright': [.7, 1.15], 'segs': 2 if light else 3})
	return st.commit()


static func _reeds(w) -> void:
	var sets: Array = w.keep('reeds', func() -> Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = 52103
		var tall := PackedFloat32Array()
		var low := PackedFloat32Array()
		for isle: Array in REEDS:
			for i in isle[3]:
				var a := rng.randf() * TAU
				var r: float = isle[2] * sqrt(rng.randf()) * rng.randf_range(.75, 1.0)
				var x: float = isle[0] + cos(a) * r * 1.35
				var z: float = isle[1] + sin(a) * r * .8
				if z > 22.2 or not _root(x, z) or Shape.shore(x, z) < 4.2: continue
				var s := rng.randf_range(.72, 1.12) * lerpf(1.08, .70, r / isle[2])
				tall.append_array([x, Shape.height(x, z) - .03, z, rng.randf() * TAU, s])
			for i in isle[3]:
				var a := rng.randf() * TAU
				var r: float = isle[2] * rng.randf_range(.4, 1.5)
				var x: float = isle[0] + cos(a) * r * 1.35
				var z: float = isle[1] + sin(a) * r * .8
				if z > 22.4 or not _root(x, z) or Shape.shore(x, z) < 4.0: continue
				low.append_array([x, Shape.height(x, z) - .015, z, rng.randf() * TAU, rng.randf_range(.7, 1.3)])
		for i in 2600:
			var x := rng.randf_range(-95.0, 95.0)
			var z := rng.randf_range(-6.0, 23.0)
			if Shape.n(x * .16 + 70.0, z * .16) < .60 or not _root(x, z) or Shape.shore(x, z) < 5.0: continue
			low.append_array([x, Shape.height(x, z) - .015, z, rng.randf() * TAU, rng.randf_range(.6, 1.15)])
		# Between the stones along the dike's foot and up its face.
		for i in 900:
			var x := rng.randf_range(-100.0, 100.0)
			var z := rng.randf_range(22.0, 31.0)
			if absf(x) < 8.8 or not _root(x, z) or Shape.n(x * .21, z * .3 + 40.0) < .52: continue
			low.append_array([x, Shape.height(x, z) + .02, z, rng.randf() * TAU, rng.randf_range(.8, 1.5)])
		return [tall, low])
	var posed := func(b: PackedFloat32Array, from: int, by: int) -> Array:
		var out := []
		for i in range(from * 5, b.size(), by * 5): out.append(Transform3D(Basis(Vector3.UP, b[i + 3]).scaled(Vector3.ONE * b[i + 4]), Vector3(b[i], b[i + 1], b[i + 2])))
		return out
	var cane := _skin(w, 1.95, Color(.17, .145, .10), 1.3)
	for k in 2: Works.field(w, [_reed(60 + k, false), _reed(60 + k, true)], [13.0, 170.0], posed.call(sets[0], k, 2), cane, 12.0)
	Works.field(w, [_hay(70, false), _hay(70, true)], [16.0, 110.0], posed.call(sets[1], 0, 1), _skin(w, .42, Color(.14, .125, .07), 1.4), 14.0, false)
