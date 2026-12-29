extends RefCounted
## What grows on the high flat late in October: seepweed (Suaeda japonica),
## thin forking stems set with short fleshy leaves gone crimson and purple, in
## broken patches with bare mud between the plants; and islands of dry reed
## and salt grass among them. Every leaf is a solid shape.

const Outer := preload('res://maps/photoreal/TidalOuter.gd')
const Shape := preload('res://maps/photoreal/TidalShape.gd')
const Weir := preload('res://scripts/fishing/Weir.gd')
const Wetland := preload('res://maps/photoreal/Wetland.gd')
const Works := preload('res://maps/photoreal/TidalWorks.gd')
const Mud := preload('res://maps/photoreal/TidalMud.gd')
const FOLIAGE := 'res://maps/photoreal/TidalPlant.gdshader'
## The leaves' reds, sRGB: foot, body, tip. Two thirds of the seepweed stand
## carries the magenta-purple of Suaeda japonica late in October (#8E3048),
## a quarter is brown-red and the rest has gone yellow-green.
const REDS := [['321622', '7a3844', '843b5e'], ['2d1624', '6f3249', '7e3754'], ['2f211d', '633f39', '75504a'], ['394628', '58673c', '737a48']]
## How each kind grows: stems, height, spread, how upright its twigs are.
const HABITS := [[13, .30, .14, 1.0], [15, .36, .13, 1.15], [11, .28, .16, .85], [12, .33, .15, .95]]
const DRY := ['443d2c', '756646', '968257']
const HAY := ['383423', '62583a', '83744e']
## Islands of reed: x, z, reach, how many clumps.
const REEDS := [[-15.5, 18.6, 2.6, 60], [-27.0, 12.5, 4.0, 110], [-43.0, 17.5, 5.0, 150], [-62.0, 9.0, 5.0, 110], [-33.0, -3.0, 2.4, 40],
	[14.2, 19.4, 2.0, 44], [18.0, 15.0, 2.2, 46], [35.0, 15.5, 4.2, 120], [49.0, 9.5, 4.6, 120], [63.0, 17.0, 5.0, 120], [41.0, -4.0, 2.6, 44], [-78.0, 16.0, 6.0, 120], [80.0, 12.0, 6.0, 110]]


static func build(w) -> void:
	_seepweed(w)
	_reeds(w)
	if w.has_meta(&'tidal_outer_layout'): w.remove_meta(&'tidal_outer_layout')


static func _skin(w, tall: float, back: Color, stiff: float, tint := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(FOLIAGE)
	m.set_shader_parameter('roughness', .78)
	m.set_shader_parameter('tint', tint)
	m.set_shader_parameter('backlight', back)
	m.set_shader_parameter('piece_height', tall)
	m.set_shader_parameter('stiffness', stiff)
	m.set_shader_parameter('flutter', .004)
	return w.windy(m)


## One plant a third of a metre high. `leaves` how many on each twig, `fat` how
## much larger each is drawn to stand for the ones a lighter mesh leaves out.
static func _plant(kind: int, leaves: int, fat: float, sides: int, stems_scale := 1.0, twigs := 11) -> ArrayMesh:
	var reds: Array = REDS[kind]
	var habit: Array = HABITS[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + kind
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := Wetland._lin(reds[0])
	var body := Wetland._lin(reds[1])
	var tip := Wetland._lin(reds[2])
	# Gravel-dull by a third: less saturated than the crimson autumn stand.
	var fg := (foot.r + foot.g + foot.b) / 3.0
	var bg := (body.r + body.g + body.b) / 3.0
	var tg := (tip.r + tip.g + tip.b) / 3.0
	foot = foot.lerp(Color(fg, fg, fg), .35)
	body = body.lerp(Color(bg, bg, bg), .35)
	tip = tip.lerp(Color(tg, tg, tg), .35)
	for s in maxi(int(round(float(habit[0]) * stems_scale)), 4):
		var a := s * 2.4 + rng.randf_range(-.7, .7)
		var out := Vector3(cos(a), 0, sin(a))
		var tall: float = habit[1] * rng.randf_range(.55, 1.2)
		var spread: float = habit[2] * rng.randf_range(.25, 1.35)
		var at := func(t: float) -> Vector3: return out * (.008 + spread * pow(t, 1.4)) + Vector3(0, tall * t, 0)
		if sides > 0: Wetland._tube(st, [[at.call(0.0), .0026, foot], [at.call(.5), .0018, foot.lerp(body, .5)], [at.call(1.0), .0007, body]], sides)
		for k in twigs:
			var t := .08 + k * (.86 / twigs)
			var from: Vector3 = at.call(minf(t, 1.0))
			var b := a + k * 2.1 + rng.randf_range(-.5, .5)
			var way := (Vector3(cos(b), 0, sin(b)) * .8 + out * .3 + Vector3.UP * rng.randf_range(.6, 1.3) * float(habit[3])).normalized()
			var long := rng.randf_range(.045, .10) * (1.25 - t * .6)
			if sides > 0: Wetland._tube(st, [[from, .0011, foot.lerp(body, .6)], [from + way * long, .0007, body]], 3)
			for i in leaves:
				var u := (i + rng.randf()) / leaves
				var c := i * 2.4 + rng.randf()
				var leaf := (Vector3(cos(c), .55, sin(c)) + way * .9).normalized()
				var shade := body.lerp(tip, clampf(t * .7 + rng.randf_range(-.25, .45), 0.0, 1.0)) * rng.randf_range(.75, 1.2)
				_leaf(st, from + way * long * u, leaf, rng.randf_range(.012, .024) * pow(fat, .65), .0024 * fat, shade)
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


## Keep the exact arrays read from the original mesh BEFORE the final upload.
## Reading the final mesh and re-uploading rounds packed normals a second time.
## These four small compressed records replace renderer readbacks on valid bakes.
const FAR_SEEPWEED_MAX_BYTES := 256 * 1024
static func _far_seepweed_arrays(kind: int) -> Array:
	return Works.thinned_arrays(_plant(kind, 1, 7.2, 0, 0.85, 11), 70)


static func _far_seepweed_digest(blob: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(blob)
	return hash.finish()


static func _pack_far_seepweed(arrays: Array) -> Dictionary:
	var plain := var_to_bytes(arrays)
	if plain.size() > FAR_SEEPWEED_MAX_BYTES: return {}
	var blob := plain.compress(FileAccess.COMPRESSION_ZSTD)
	return {"size": plain.size(), "blob": blob, "digest": _far_seepweed_digest(blob)}


static func _valid_far_seepweed(a: Variant) -> bool:
	if not a is Array or a.size() != Mesh.ARRAY_MAX: return false
	var v: Variant = a[Mesh.ARRAY_VERTEX]
	if not v is PackedVector3Array or v.size() < 3 or v.size() > 4096: return false
	var n: int = v.size()
	for pair in [[Mesh.ARRAY_NORMAL, TYPE_PACKED_VECTOR3_ARRAY, n], [Mesh.ARRAY_TANGENT, TYPE_PACKED_FLOAT32_ARRAY, n * 4],
			[Mesh.ARRAY_COLOR, TYPE_PACKED_COLOR_ARRAY, n], [Mesh.ARRAY_TEX_UV, TYPE_PACKED_VECTOR2_ARRAY, n]]:
		var data: Variant = a[pair[0]]
		if typeof(data) != pair[1] or data.size() != pair[2]: return false
	for slot in range(Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX):
		if a[slot] != null: return false
	var ix: Variant = a[Mesh.ARRAY_INDEX]
	if ix == null:
		if n % 3 != 0: return false
	else:
		if not ix is PackedInt32Array or ix.is_empty() or ix.size() % 3 != 0 or ix.size() > 16384: return false
		for i: int in ix:
			if i < 0 or i >= n: return false
	for i in n:
		var c: Color = a[Mesh.ARRAY_COLOR][i]
		if not v[i].is_finite() or not a[Mesh.ARRAY_NORMAL][i].is_finite() or not a[Mesh.ARRAY_TEX_UV][i].is_finite(): return false
		if not is_finite(c.r) or not is_finite(c.g) or not is_finite(c.b) or not is_finite(c.a): return false
	for t: float in a[Mesh.ARRAY_TANGENT]:
		if not is_finite(t): return false
	return true


static func _unpack_far_seepweed(record: Variant) -> Array:
	if not record is Dictionary or not record.get("size") is int or record["size"] <= 0 or record["size"] > FAR_SEEPWEED_MAX_BYTES: return []
	if not record.get("blob") is PackedByteArray or record.blob.size() > FAR_SEEPWEED_MAX_BYTES: return []
	if record.get("digest") != _far_seepweed_digest(record.blob): return []
	var plain: PackedByteArray = record.blob.decompress(record["size"], FileAccess.COMPRESSION_ZSTD)
	if plain.size() != record["size"]: return []
	var arrays: Variant = bytes_to_var(plain)
	return arrays if _valid_far_seepweed(arrays) else []


static func _far_seepweed(w, kind: int) -> ArrayMesh:
	var live: Array = [[]]
	var make := func() -> Dictionary:
		live[0] = _far_seepweed_arrays(kind)
		return _pack_far_seepweed(live[0]) if preload("res://maps/Baked.gd").recording else {}
	var record: Variant = w.keep("seepweed_far_" + str(kind), make)
	var arrays: Array = live[0] if not live[0].is_empty() else _unpack_far_seepweed(record)
	if arrays.is_empty(): arrays = _far_seepweed_arrays(kind)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _seepweed(w) -> void:
	var spots: PackedFloat32Array = w.keep('seepweed', func() -> PackedFloat32Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = 52102
		var out := PackedFloat32Array()
		for j in 430:
			for i in 800:
				var x := -92.0 + (i + rng.randf()) * .23
				var z := -75.0 + (j + rng.randf()) * .23
				var dice := rng.randf()
				var turn := rng.randf() * TAU
				var luck := rng.randf()
				var pick := rng.randf()
				var m := Shape.marsh(x, z)
				if m <= 0.0 or not _root(x, z): continue
				# Only on the dry crowns: the higher third of the marsh ground.
				var h0 := Shape.height(x, z)
				if h0 < .145 or Shape.cut(x, z) > .025: continue
				var lown := (Shape.height(x + 2.2, z) + Shape.height(x - 2.2, z) + Shape.height(x, z + 2.2) + Shape.height(x, z - 2.2)) * .25
				if h0 - lown < .006: continue
				# Patches a few metres wide, thickening to shoulder to shoulder
				# inside and breaking up into seedlings at the edges and strays.
				var stand := Shape.n(x * .12 + 7.0, z * .12 + 3.0) * .42 + Shape.n(x * .37 + 21.0, z * .37 + 11.0) * .30 + Shape.n(x * 1.25 + 3.0, z * 1.25) * .20 + Shape.n(x * 2.3 + 11.0, z * 2.3 + 5.0) * .08
				stand += .09 * (m - .6)
				# A ragged edge: core, a thin fringe, then scattered strays 3 to 6 m out.
				var core := smoothstep(.43, .52, stand)
				var fringe := smoothstep(.34, .43, stand) * (1.0 - core)
				var strays := smoothstep(.27, .34, stand) * (1.0 - smoothstep(.34, .41, stand))
				if dice > core * .52 + fringe * .24 + strays * .11 + .0015: continue
				var age := Shape.n(x * .27 + 19.0, z * .27 + 3.0)
				var size := lerpf(.55, 1.05, luck) * lerpf(.75, 1.45, age) if luck > .42 else lerpf(.14, .42, luck / .42)
				if core < .3 and pick < .8: size *= lerpf(.30, .65, luck)
				if strays > fringe and pick < .85: size = lerpf(.18, .52, luck)
				if core >= .3 and luck > .97: size = 1.75
				# Four kinds mixed in finer drifts: magenta, brown-red and yellow-green.
				var zone := Shape.n(x * .17 + 5.0, z * .17 + 9.0) * .60 + Shape.n(x * .61 + 2.0, z * .61 + 7.0) * .40
				var kind := 0
				if zone < .38: kind = 0 if Shape.n(x * .51 + 1.0, z * .51) < .5 else 1
				elif zone < .50: kind = 2
				else: kind = 3
				# Nothing stands in the weir's pool or on its stones and spills;
				# the dice were already rolled.
				if Weir.in_pool(x, z, .25): continue
				if Vector2(x - Weir.SITE.x, z - Weir.SITE.y).length() < Weir.R_OUT + 3.2: continue
				out.append_array([x, Shape.height(x, z) - .030 * minf(size, 1.0), z, turn, size, kind])
		return out)
	for i in range(0, spots.size(), 6): Mud.stand(spots[i], spots[i + 2], .14 + .34 * spots[i + 4], .55 + .45 * minf(spots[i + 4], 1.0))
	for k in 4:
		var levels := [_plant(k, 6, 1.0, 4, 1.0, 10), _plant(k, 2, 1.9, 3, 0.75, 6), _far_seepweed(w, k)]
		var poses := []
		for i in range(0, spots.size(), 6):
			if int(spots[i + 5]) != k: continue
			var s := spots[i + 4]
			poses.append(Transform3D(Basis(Vector3.UP, spots[i + 3]).scaled(Vector3(s * 1.15, s, s * 1.15)), Vector3(spots[i], spots[i + 1], spots[i + 2])))
		var skin := _skin(w, .40, Color(.10, .025, .03), 1.8, Color('b4aab0'))
		Works.field(w, levels, [7.0, 18.0, 120.0], poses, skin, 8.0, false)
		if k in [1, 3]: Outer.field(w, "suaeda" if k == 1 else "glasswort", levels, [7.0, 18.0, 110.0], skin)


static func _root(x: float, z: float) -> bool:
	if absf(x) < 9.2 and z > 13.0: return false
	if absf(x - 24.0 - z * .12) <= 1.15: return false
	# Clear of the hulls lying aground and their warps.
	for k in Shape.BERTHS.size():
		var b: Array = Shape.BERTHS[k]
		var at := Shape.berth(k)
		var way := Vector2(-sin(b[4]), -cos(b[4]))
		var off := Vector2(x - at.x, z - at.y)
		if absf(off.dot(way)) < b[5] * .62 + 1.3 and absf(off.cross(way)) < b[6] * .5 + .9: return false
	return true


## A clump of dry reed: canes, hanging blades, and nodding plumes gone pale.
static func _reed(seed_value: int, light: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cane := Wetland._lin('857860')
	var butt := Wetland._lin('4a4030')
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
		Wetland._tube(st, [[foot, .0050 if not light else .0075, butt], [foot.lerp(mid, .35), .0044 if not light else .0062, butt.lerp(cane, .75)], [mid, .0036, cane], [top, .0020, cane]], 3 if light else 5)
		# Blades leave the cane by turns and hang broken in the wind.
		for k in (4 if light else 7):
			var t := .22 + .10 * k * (7.0 / 4.0 if light else 1.0)
			var from := foot.lerp(mid, t * 2.0) if t < .5 else mid.lerp(top, t * 2.0 - 1.0)
			Wetland._blade(st, {'at': from, 'yaw': a + k * 2.6 + rng.randf_range(-.5, .5), 'height': rng.randf_range(.20, .42), 'width': rng.randf_range(.012, .020) * (2.6 if light else 1.0),
				'lean': rng.randf_range(.8, 1.7), 'curve': 1.5, 'droop': rng.randf_range(.25, .9), 'twist': rng.randf_range(-1.2, 1.2), 'segs': 2 if light else 5, 'pal': DRY, 'bright': rng.randf_range(.7, 1.15), 'up_bias': .3, 'dry': true})
		# Old broken canes and fallen blades crowd its foot.
		for k in (4 if light else 7):
			var fa := rng.randf() * TAU
			var fr := rng.randf_range(.0, .26)
			var stub := Vector3(cos(fa) * fr, 0, sin(fa) * fr)
			if k % 2 == 0: Wetland._tube(st, [[stub, .0046 if not light else .0075, butt], [stub + Vector3(rng.randfn(0.0, .06), rng.randf_range(.12, .50), rng.randfn(0.0, .06)), .0034 if not light else .0058, butt.lerp(cane, .5)]], 3)
			else: Wetland._blade(st, {'at': stub, 'yaw': fa, 'height': rng.randf_range(.16, .40), 'width': rng.randf_range(.012, .020) * (3.0 if light else 1.0), 'lean': rng.randf_range(.5, 1.6), 'curve': 1.6, 'droop': rng.randf_range(.25, .8), 'twist': rng.randf_range(-1.0, 1.0), 'segs': 2 if light else 3, 'pal': ['3b3325', '675a42', '8f8163'], 'bright': rng.randf_range(.7, 1.1), 'up_bias': .3, 'dry': true})
		if s % 3 == 2: continue
		var side := (lean.normalized() + Vector3(rng.randfn(0.0, .3), 0, rng.randfn(0.0, .3))).normalized()
		var arms := 6 if light else 15
		for k in arms:
			var u := k / float(arms - 1)
			var fa := k * 2.4
			var base := top + Vector3(0, -.22 + u * .22, 0)
			var out := (Vector3(cos(fa), 0, sin(fa)) * .45 + side * .75).normalized()
			var long := rng.randf_range(.10, .20) * (1.0 - u * .35)
			var wide := rng.randf_range(.0045, .0085) * (2.6 if light else 1.0)
			Wetland._tube(st, [[base, .0024 if light else .0012, plume], [base + out * long * .5 + Vector3(0, long * .30, 0), wide, plume.lerp(pale, .6)], [base + out * long - Vector3(0, long * .10, 0), .0017 if light else .0008, pale]], 3 if light else 4)
	return st.commit()


## One blade: broad where it leaves its sheath, folded along its rib, twisting
## and hanging over as it thins to nothing.
static func _leaf_blade(st: SurfaceTool, rng: RandomNumberGenerator, foot: Vector3, yaw: float, long: float, wide: float, lean: float, droop: float, tones: Array, segs: int) -> void:
	var out := Vector3(cos(yaw), 0, sin(yaw))
	var turn := rng.randf_range(-1.3, 1.3)
	var kink := 2.0 if wide > .010 or rng.randf() > .3 else rng.randf_range(.45, .8)
	var last := []
	for i in segs + 1:
		var t := i / float(segs)
		var bend := lean * pow(t, 1.6) + (.55 * (t - kink) if t > kink else 0.0)
		var at := foot + out * long * bend + Vector3(0, long * (t - droop * t * t * t - (.9 * (t - kink) if t > kink else 0.0)), 0)
		at.y = maxf(at.y, .004)
		var side := Vector3(-sin(yaw + turn * t), .18 * sin(turn * t * 2.0), cos(yaw + turn * t))
		# A blade keeps a narrow ribbon to its tip so far LOD never leaves specks in the air.
		var w := wide * maxf(1.0 - pow(t, 1.8), .48) * (.68 + .32 * smoothstep(0.0, .18, t))
		var up := (Vector3.UP * .8 - out * .5 * (1.0 - t)).normalized()
		var tone: Color = (tones[0] as Color).lerp(tones[1], smoothstep(.02, .35, t)).lerp(tones[2], smoothstep(.55, 1.0, t))
		var here := [[at + side * w, (up + side * .7).normalized(), tone], [at - up * w * .45, up, tone * .72], [at - side * w, (up - side * .7).normalized(), tone]]
		if i > 0:
			for k in 2:
				Wetland._tri(st, last[k], here[k], here[k + 1])
				Wetland._tri(st, last[k], here[k + 1], last[k + 1])
		last = here


## A tuft of salt grass gone to hay. kind 0 a full old one, 1 trodden and
## thrown down one way, 2 a few tall thin leaves, 3 a stubble of short ones.
static func _hay(kind: int, light: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 70 + kind
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spec: Array = [[64, .14, .46, .10], [44, .16, .40, .13], [16, .30, .62, .05], [38, .05, .17, .12]][kind]
	var count: int = spec[0]
	if light: count = maxi(7, count / 4)
	for i in count:
		var a := rng.randf() * TAU
		var r: float = spec[3] * sqrt(rng.randf())
		var foot := Vector3(cos(a) * r, -.012, sin(a) * r)
		var yaw := a + rng.randfn(0.0, .7) if kind != 1 else rng.randfn(.4, .55)
		var long := rng.randf_range(spec[1], spec[2])
		var old := rng.randf()
		var tones := [Wetland._lin('352d20'), Wetland._lin('6d6345').lerp(Wetland._lin('857752'), old), Wetland._lin('9c8f6c').lerp(Wetland._lin('b9b09a'), old)]
		for k in 3: tones[k] *= rng.randf_range(.72, 1.15)
		_leaf_blade(st, rng, foot, yaw, long, rng.randf_range(.0045, .0085) * (2.6 if light else 1.0), rng.randf_range(.15, .75) if kind != 1 else rng.randf_range(.7, 1.5), rng.randf_range(.05, .45), tones, 2 if light else 7)
	return st.commit()


## The shared kit's tufts, drawn close as this place's own hay.
static func own_tufts(w, nodes: Array) -> void:
	var skin := _skin(w, .55, Color(.14, .125, .07), 1.4)
	var near := []
	var far := []
	for k in 3:
		near.append(_hay([0, 2, 1][k], false))
		far.append(_hay([0, 2, 1][k], true))
	var nth := 0
	for node: Node in nodes:
		var o := node as MultiMeshInstance3D
		if o == null: continue
		var far_one: bool = o.has_meta('wetland_middle')
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = (far if far_one else near)[(nth / 2) % 3]
		mm.instance_count = o.multimesh.instance_count
		# Held by whoever laid them: each asked of the renderer waits.
		var held: Array = o.get_meta(&'laid_poses', [])
		for i in mm.instance_count:
			var t: Transform3D = held[i] if i < held.size() else o.multimesh.get_instance_transform(i)
			var s := .55 + 1.25 * pow(Shape.h(floorf(t.origin.x * 9.0), floorf(t.origin.z * 9.0)), 1.7)
			var ground := Shape.height(t.origin.x, t.origin.z)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, t.origin.x * 7.0).scaled(Vector3.ONE * s), Vector3(t.origin.x, ground - .012, t.origin.z)))
			if not far_one: Mud.stand(t.origin.x, t.origin.z, .34 * s, .6)
		o.multimesh = mm
		o.material_override = skin
		nth += 1


static func _reeds(w) -> void:
	var sets: Array = w.keep('reeds', func() -> Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = 52103
		var tall := PackedFloat32Array()
		var low := PackedFloat32Array()
		for ii in REEDS.size():
			var isle: Array = REEDS[ii]
			# Two or three overlapping lobes of their own size and heading, so
			# an island runs out in fingers and gaps rather than a round blob.
			var lobes := []
			var lr := RandomNumberGenerator.new()
			lr.seed = 700 + ii * 13
			var spread := lr.randf_range(-.55, .55)
			for l in 2 + (ii % 2):
				var la := spread + l * 2.2 + lr.randf_range(-.45, .45)
				var off: float = isle[2] * lr.randf_range(.30, .70)
				lobes.append([isle[0] + cos(la) * off * 1.45, isle[1] + sin(la) * off * .75, isle[2] * lr.randf_range(.45, .85)])
			for i in isle[3] * 2:
				var lb: Array = lobes[i % lobes.size()]
				var a := rng.randf() * TAU
				var r: float = lb[2] * sqrt(rng.randf()) * 1.18
				var x: float = lb[0] + cos(a) * r * 1.35
				var z: float = lb[1] + sin(a) * r * .8
				if z > 22.2 or not _root(x, z) or Shape.shore(x, z) < 4.2: continue
				# Its edge runs in and out, and paths lie open through it.
				var rel := 9.0
				for other: Array in lobes: rel = minf(rel, Vector2((x - other[0]) / (other[2] * 1.35), (z - other[1]) / (other[2] * .8)).length())
				var thick := Shape.n(x * .55 + 21.0, z * .55) * .65 + Shape.n(x * 1.7, z * 1.7 + 12.0) * .35 - .62 * pow(minf(rel, 1.3), 2.0)
				if thick < -.02: continue
				var s := rng.randf_range(.55, 1.15) * lerpf(.62, 1.22, smoothstep(-.02, .40, thick))
				var turn := rng.randf() * TAU
				if Weir.in_pool(x, z, .25): continue
				if Vector2(x - Weir.SITE.x, z - Weir.SITE.y).length() < Weir.R_OUT + 3.2: continue
				tall.append_array([x, Shape.height(x, z) - .05, z, turn, s])
			for i in isle[3] * 2:
				var lb: Array = lobes[i % lobes.size()]
				var a := rng.randf() * TAU
				var r: float = lb[2] * rng.randf_range(.0, 1.3)
				var x: float = lb[0] + cos(a) * r * 1.35
				var z: float = lb[1] + sin(a) * r * .8
				if z > 22.4 or not _root(x, z) or Shape.shore(x, z) < 4.0 or Shape.n(x * .8 + 3.0, z * .8 + 61.0) < .42: continue
				var lturn := rng.randf() * TAU
				var lsize := rng.randf_range(.45, 1.5)
				if Weir.in_pool(x, z, .25): continue
				if Vector2(x - Weir.SITE.x, z - Weir.SITE.y).length() < Weir.R_OUT + 3.2: continue
				low.append_array([x, Shape.height(x, z) - .012, z, lturn, lsize])
		for i in 9000:
			var x := rng.randf_range(-95.0, 95.0)
			var z := rng.randf_range(-6.0, 23.0)
			# Swards here, bare mud there.
			var sward := Shape.n(x * .16 + 70.0, z * .16) * .55 + Shape.n(x * .7, z * .7 + 14.0) * .45
			if sward < .60 or not _root(x, z) or Shape.shore(x, z) < 5.0 or Shape.cut(x, z) > .04: continue
			var sturn := rng.randf() * TAU
			var ssize := lerpf(.35, 1.5, pow(rng.randf(), 1.8)) * lerpf(.7, 1.3, smoothstep(.60, .74, sward))
			if Weir.in_pool(x, z, .25): continue
			if Vector2(x - Weir.SITE.x, z - Weir.SITE.y).length() < Weir.R_OUT + 3.2: continue
			low.append_array([x, Shape.height(x, z) - .012, z, sturn, ssize])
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
	for b: PackedFloat32Array in sets:
		for i in range(0, b.size(), 5): Mud.stand(b[i], b[i + 2], .30 * b[i + 4] + .10, .55)
	for k in 3: Works.field(w, [_reed(60 + k, false), _reed(60 + k, true)], [11.0, 170.0], posed.call(sets[0], k, 3), cane, 12.0, false)
	for k in 4:
		var levels := [_hay(k, false), _hay(k, true)]
		var skin := _skin(w, .55, Color(.14, .125, .07), 1.4)
		Works.field(w, levels, [10.0, 90.0], posed.call(sets[1], k, 4), skin, 14.0, false)
		if k == 1: Outer.field(w, "grass", levels, [10.0, 90.0], skin)


# --- The windbreak ------------------------------------------------------------------

## A Korean black pine that has stood in the sea wind all its life, about
## eight metres tall: a stout leaning trunk forking near its head, bare
## below, heavy limbs, the needles in flat dark pads along their upper sides.
static func _pine(seed_value: int, light: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Wetland._lin('3d342d')
	var plate := Wetland._lin('4a4039')
	var red := Wetland._lin('52443a')
	var sides := 6 if light else 10
	var high := rng.randf_range(6.8, 8.4)
	var lean := Vector3(rng.randf_range(.5, 1.5), 0, rng.randf_range(-.5, .5))
	var kink := rng.randf_range(-.35, .35)
	var trunk := func(t: float) -> Vector3: return lean * pow(t, 1.5) + Vector3(kink * sin(t * 5.2), high * t, .25 * sin(t * 4.1 + seed_value))
	var rings := []
	for i in 13:
		var t := i / 12.0
		var tone := bark.lerp(plate, rng.randf()).lerp(red, smoothstep(.55, 1.0, t))
		rings.append([trunk.call(t), lerpf(.20, .045, pow(t, .8)) + .07 * exp(-t * 26.0), tone])
	Wetland._tube(st, rings, sides)
	var crown: Vector3 = trunk.call(.72)
	var limbs := 19
	for b in limbs:
		var t := lerpf(.40, 1.0, pow(b / float(limbs - 1), .85))
		var a := b * 2.4 + rng.randf_range(-.6, .6)
		var out := Vector3(cos(a), 0, sin(a))
		# Longer on the lee side, short in the wind; none much above the head.
		var long := lerpf(2.7, 1.0, smoothstep(.55, 1.0, t)) * rng.randf_range(.6, 1.1) * (1.0 + .35 * out.dot(lean.normalized()))
		if t < .5: long *= rng.randf_range(.35, .9)
		var from: Vector3 = trunk.call(t)
		var limb := func(u: float) -> Vector3: return from + out * long * u + out.cross(Vector3.UP) * .22 * sin(u * 4.0 + b) + Vector3(0, long * (.16 * u - .22 * sin(u * PI) * .5 + .16 * u * u), 0)
		Wetland._tube(st, [[limb.call(0.0), lerpf(.075, .035, t), bark], [limb.call(.35), lerpf(.052, .026, t), plate], [limb.call(.7), .024, red], [limb.call(1.0), .008, red]], 4 if light else 6)
		for k in 6:
			var u := .34 + k * .132
			var way := (out * .7 + out.cross(Vector3.UP) * (1.0 if k % 2 else -1.0) * rng.randf_range(.5, 1.1)).normalized()
			var reach := long * rng.randf_range(.20, .36) * (1.15 - u * .5)
			var root: Vector3 = limb.call(minf(u, 1.0))
			var tip := root + way * reach + Vector3(0, reach * rng.randf_range(-.1, .95), 0)
			if not light: Wetland._tube(st, [[root, .012, red], [tip, .005, red]], 3)
			_pad(st, rng, root.lerp(tip, .62), rng.randf_range(.26, .56) * (1.2 - .35 * t), crown, light)
	for k in 4: _pad(st, rng, trunk.call(.97) + Vector3(rng.randfn(0.0, .3), .10 + .10 * k, rng.randfn(0.0, .3)), .46, crown, light)
	return st.commit()


## A flattened pad of needle tufts.
static func _pad(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, reach: float, crown: Vector3, light: bool) -> void:
	var under := Wetland._lin('10170d')
	var upper := Wetland._lin('2b3a20')
	for i in (13 if light else 34):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf())
		var lift := rng.randf()
		var foot := at + Vector3(cos(a) * r * reach, (lift - .40) * reach * .95 * (1.15 - r * r), sin(a) * r * reach)
		var way := (Vector3(cos(a) * r, .55 + .5 * lift, sin(a) * r) + Vector3(rng.randfn(0.0, .3), 0, rng.randfn(0.0, .3))).normalized()
		var soft := ((foot - crown).normalized() * .5 + Vector3.UP * .55 + way * .3).normalized()
		var tone := under.lerp(upper, clampf(lift * .8 + .2 * r + rng.randfn(0.0, .12), 0.0, 1.0)) * rng.randf_range(.62, 1.28)
		for k in (5 if light else 9):
			var needle := (way + Vector3(rng.randfn(0.0, .55), rng.randfn(0.0, .35), rng.randfn(0.0, .55))).normalized()
			var long := rng.randf_range(.13, .22) * (1.25 if light else 1.0)
			var wide := needle.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized() * (.024 if light else .0115)
			# Each needle tilts its own way, so a pad catches the light in
			# facets of dark and green rather than one flat olive sheet.
			var soft_k := (soft + Vector3(rng.randfn(0.0, .34), rng.randfn(0.0, .22), rng.randfn(0.0, .34))).normalized()
			Wetland._tri(st, [foot - wide, soft_k, tone * .75], [foot + wide, soft_k, tone * .75], [foot + needle * long, soft_k, tone * 1.15])


static func windbreak(w, sets: Array) -> void:
	Outer.prepare(w, sets)
	for k in sets.size():
		var levels := []
		for light: bool in [false, true]:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w.keep('pine', func() -> Array: return _pine(80 + k * 7, light).surface_get_arrays(0)))
			levels.append(mesh)
		var skin := _skin(w, 8.0, Color(.05, .06, .03), 5.0)
		Works.field(w, levels, [48.0, 420.0], sets[k], skin, 24.0, false)
		if k == 0: Outer.field(w, "pine", levels, [37.0, 280.0], skin)
