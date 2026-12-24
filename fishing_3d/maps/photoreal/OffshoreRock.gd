extends RefCounted
## Rock out at sea: the islands off the south coast, pale cliffs under a dark
## evergreen crown, and a bare reef head (여), one mass of bedded and jointed
## rock that the swell breaks on.


## One island as mesh arrays: a ridge of a few summits `long` metres from end
## to end, `high` at its top, broken off in cliffs at the sea. COLOR for
## Isle.gdshader: how wooded, how light its rock is.
static func island(long: float, high: float, seed_value: int, sheer := .30, summits := 5) -> Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.0
	noise.fractal_octaves = 5
	const ROUND := 300
	const RINGS := 34
	const CLIFF := 16
	var tops := []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	# The highest stands off the middle; a lone summit has a long shoulder.
	var chief := rng.randi() % maxi(summits, 1)
	for k in summits:
		var along := lerpf(-.62, .62, k / float(summits - 1)) if summits > 1 else -.16
		tops.append(Vector4(along + rng.randf_range(-.5, .5) / maxf(summits, 3.0) * .6, rng.randf_range(-.14, .14), 1.0 if k == chief else rng.randf_range(.30, .74), minf(rng.randf_range(1.2, 2.1) / maxf(summits, 3.0), .55)))
	if summits == 1:
		# Not a cone: a long asymmetric ridge with one high shoulder, a broken
		# middle summit and a low tail.
		tops = [Vector4(-.34 + rng.randf_range(-.06, .06), .02, .93, .44),
			Vector4(.10 + rng.randf_range(-.05, .05), -.04, 1.0, .36),
			Vector4(.43, .08, .50, .29), Vector4(-.59, -.05, .30, .21)]
	var span := Vector2(long * .5, long * .23)
	var land := func(q: Vector2) -> float:
		var h := 0.0
		for t: Vector4 in tops: h = maxf(h, t.z * exp(-(pow((q.x - t.x) / t.w, 2.0) + pow((q.y - t.y) / .55, 2.0)) * .8))
		return h + .13 * noise.get_noise_2d(q.x * 3.0 + 40.0, q.y * 2.0) + .06 * noise.get_noise_2d(q.x * 11.0, q.y * 7.0 + 9.0)
	var points := PackedVector3Array()
	for j in RINGS + CLIFF + 1:
		for i in ROUND + 1:
			var a := TAU * (i % ROUND) / ROUND
			var way := Vector2(cos(a), sin(a))
			# Coves and heads.
			var reach := .80 + .34 * noise.get_noise_2dv(way * 1.7) + .16 * noise.get_noise_2dv(way * 5.0) + .07 * noise.get_noise_2dv(way * 15.0)
			var brink := sheer * (.35 + 1.1 * absf(noise.get_noise_2dv(way * 2.3 + Vector2(5, 5))) + .35 * noise.get_noise_2dv(way * 9.0))
			brink = maxf(brink, 5.0 / high)
			if j <= RINGS:
				var s := pow(j / float(RINGS), .75) * .90
				var q := way * reach * s
				var y := lerpf(maxf(land.call(q), brink * .9), brink, smoothstep(.55, .90, s))
				y += (.05 * noise.get_noise_2d(q.x * 17.0 + 80.0, q.y * 6.0) + 6.0 / high * noise.get_noise_2d(q.x * long * .012, q.y * long * .008)) * (1.0 - smoothstep(.80, .90, s))
				points.append(Vector3(q.x * span.x, y * high, q.y * span.y))
				continue
			# The cliff: it leans back, stands out in buttresses that change with
			# height as well as along the shore, and ends in fallen rock.
			var c := (j - RINGS) / float(CLIFF)
			var y := brink * high * pow(1.0 - c, 1.0 + .8 * absf(noise.get_noise_2dv(way * 6.0 + Vector2(20, 0))))
			var q := way * reach * (.90 + .075 * pow(c, .7))
			var p := Vector3(q.x * span.x, y, q.y * span.y)
			var rough := minf(brink * high, long * .10) * smoothstep(0.0, .15, c)
			var out := Vector3(way.x / span.x, 0, way.y / span.y).normalized()
			p += out * rough * (.75 * noise.get_noise_3d(p.x * .022, p.y * .030, p.z * .022) + .35 * noise.get_noise_3d(p.x * .08, p.y * .11, p.z * .08))
			# Blocks lying along its foot, some standing clear of the water.
			p += out * long * .012 * smoothstep(.75, 1.0, c) * maxf(noise.get_noise_2dv(way * 31.0), 0.0) * 3.0
			p.y += smoothstep(.70, .9, c) * 9.0 * noise.get_noise_2dv(way * 47.0) - 6.0 * float(j == RINGS + CLIFF)
			points.append(p)
	var all := RINGS + CLIFF
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var wide := ROUND + 1
	for j in all + 1:
		for i in wide:
			var n := (points[j * wide + (i + 1 if i < ROUND else 1)] - points[j * wide + (i - 1 if i > 0 else ROUND - 1)]).cross(points[mini(j + 1, all) * wide + i] - points[maxi(j - 1, 0) * wide + i])
			n = n.normalized() if n.length_squared() > 1e-9 else Vector3.UP
			if n.y < 0.0: n = -n
			var p := points[j * wide + i]
			var rough := noise.get_noise_3d(p.x * .035, p.y * .06, p.z * .035)
			# Evergreen stands clump and open in patches above a pale, irregular
			# rock band; steep faces and the waterline stay bare rock.
			var clump := noise.get_noise_3d(p.x * .045, p.y * .065, p.z * .045)
			var stand := noise.get_noise_3d(p.x * .11 + 4.0, p.y * .09, p.z * .11)
			var band := smoothstep(0.9, 5.8, p.y + 3.2 * rough + 2.5 * clump + 1.1 * stand)
			var slope := smoothstep(-0.18, 0.30, n.y + .20 * rough + .08)
			var patch := smoothstep(-.30, .34, noise.get_noise_3d(p.x * .012 + p.y * .02, p.y * .10, p.z * .012))
			var clearing := smoothstep(-.08, .34, noise.get_noise_3d(p.x * .17 + 7.0, p.y * .10, p.z * .17 + 2.0))
			var green := clampf(band * lerpf(0.56, 1.0, slope) * (0.62 + 0.38 * patch) * (0.72 + 0.28 * clearing), 0.0, 1.0)
			normals.append(n)
			var tone := clampf(0.42 + 0.36 * noise.get_noise_3d(p.x * .024, p.y * .05, p.z * .024) + 0.24 * (1.0 - band), 0.0, 1.0)
			colours.append(Color(green, tone, 0, 1))
	var indices := PackedInt32Array()
	for j in all:
		for i in ROUND:
			var c := j * wide + i
			for t: Array in [[c, c + 1, c + wide + 1], [c, c + wide + 1, c + wide]]:
				var up := (points[t[1]] - points[t[0]]).cross(points[t[2]] - points[t[0]]).dot(normals[t[0]] + normals[t[1]] + normals[t[2]])
				indices.append_array(t if up < 0.0 else [t[0], t[2], t[1]])
	return _arrays(points, normals, colours, indices)


static func _arrays(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## How far the rock reaches from its middle at the waterline, in 48 directions
## from +x round by +z: where the sea breaks on it.
static func foot(points: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(48)
	out.fill(4.0)
	for p in points:
		if absf(p.y) > .30: continue
		var bin := int(fposmod(atan2(p.z, p.x) / TAU, 1.0) * 48.0) % 48
		out[bin] = maxf(out[bin], Vector2(p.x, p.z).length())
	return out


## Highest point of the rock mesh over each (x, z) point, in the mesh's own
## frame; -999 where no rock stands there. Used to measure the rock round the
## reef light's concrete base.
static func surface_tops(arrays: Array, at: PackedVector2Array) -> PackedFloat32Array:
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := PackedFloat32Array()
	out.resize(at.size())
	out.fill(-999.0)
	for i in range(0, idx.size(), 3):
		var a := pts[idx[i]]
		var b := pts[idx[i + 1]]
		var c := pts[idx[i + 2]]
		var x0 := minf(a.x, minf(b.x, c.x))
		var x1 := maxf(a.x, maxf(b.x, c.x))
		var z0 := minf(a.z, minf(b.z, c.z))
		var z1 := maxf(a.z, maxf(b.z, c.z))
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-9: continue
		for q in at.size():
			var p := at[q]
			if p.x < x0 or p.x > x1 or p.y < z0 or p.y > z1: continue
			var u := ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / d
			var w := ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / d
			var v := 1.0 - u - w
			if u < -1e-4 or w < -1e-4 or v < -1e-4: continue
			var y := u * a.y + w * b.y + v * c.y
			if y > out[q]: out[q] = y
	return out


# --- The reef head --------------------------------------------------------------------

## Its beds dip to the north-east; two sets of joints cut them.
static var DIP := Basis(Vector3(.62, 0, .78).normalized(), .27)
const CELL := .155

static var _noise: FastNoiseLite
static var _broad: FastNoiseLite


static func _lump(p: Vector3, at: Vector3, r: Vector3) -> float:
	return (((p - at) / r).length() - 1.0) * minf(r.x, minf(r.y, r.z))


## The mass before the sea has worked on it, metres outside (+) or inside (-).
static func _mass(p: Vector3) -> float:
	var f := _lump(p, Vector3(2.6, -1.2, .2), Vector3(6.4, 7.0, 5.0))
	for q: Array in [[Vector3(-5.6, -1.4, 1.4), Vector3(4.6, 4.0, 3.7)], [Vector3(7.6, -1.6, -2.4), Vector3(4.4, 2.9, 3.4)], [Vector3(-.6, -1.75, -.4), Vector3(11.6, 2.15, 8.0)], [Vector3(-1.4, -1.0, -4.4), Vector3(3.4, 3.1, 2.6)]]:
		var g := _lump(p, q[0], q[1])
		# Run together where they meet.
		var h := clampf(.5 + .5 * (f - g) / 1.1, 0.0, 1.0)
		f = lerpf(f, g, h) - 1.1 * h * (1.0 - h)
	# Broken off sheer on the weather side.
	return maxf(f, p.dot(Vector3(-.36, .22, -.90)) - 4.7)


## The same, bedded and jointed: [how far outside, how deep in a crack 0..1,
## the bed's own tone 0..1].
static func _rock(p: Vector3, made: Array) -> float:
	var f := _mass(p)
	var b := _broad.get_noise_3dv(p * .16)
	f += .46 * b + .14 * _broad.get_noise_3dv(p * .47 + Vector3(9, 3, 1))
	# Big planar breaks cut across the rounded lumps, giving broad angular
	# fracture faces that the flat face normals below catch the light with.
	for cut: Array in [[Vector3(.82, .16, .55), 5.9], [Vector3(-.42, .14, .90), 6.1], [Vector3(.22, .10, -.97), 5.6], [Vector3(-.88, .18, .44), 6.3], [Vector3(.64, .42, .64), 5.4], [Vector3(-.58, .34, -.74), 5.6]]:
		var way: Vector3 = (cut[0] as Vector3).normalized()
		var offset: float = float(cut[1])
		var at: float = offset + .28 * _broad.get_noise_3dv(p * .31 + Vector3(offset * 1.7, 0.0, offset * .9))
		f = maxf(f, p.dot(way) - at)
	# Beds of uneven thickness, each standing out or worn back by itself.
	var q := DIP * p
	var t := q.y / .82 + .85 * _broad.get_noise_2d(q.x * .11, q.z * .11) + .42 * _broad.get_noise_1d(q.y * .55)
	var k := floorf(t)
	var u := t - k
	var here := _bed(k, q)
	var next := _bed(k + 1.0 if u > .5 else k - 1.0, q)
	var near := minf(u, 1.0 - u)
	var step := lerpf(here, next, .5 * (1.0 - smoothstep(0.0, .055, near)))
	f -= step * 1.35 * (1.0 - .68 * smoothstep(2.2, 4.4, p.y))
	var crack := .90 * (1.0 - smoothstep(0.0, .12, near))
	# Joints: long, straight, uneven in their spacing, stopping at some beds.
	for s in 2:
		var way := Vector3(.80, .10, .59) if s == 0 else Vector3(-.55, .16, .82)
		var span := 2.7 if s == 0 else 2.2
		var d := p.dot(way) / span + .50 * _broad.get_noise_3dv(p * .11 + Vector3(40.0 * s, 0, 7)) + 13.7 * s
		var c := floorf(d)
		var e := (absf(d - c - .5) - .5) * -1.0 * span
		if _hash(c * 3.1 + k * float(s) * 1.7 + 50.0 * s) < .28: continue
		crack = maxf(crack, 1.0 - clampf(absf(e) / .24, 0.0, 1.0))
		# What stands on one side of a joint has slipped or been plucked.
		f += (_hash(c + 9.0 * s) - .5) * .92 * smoothstep(0.0, .16, e)
	f += .62 * crack * smoothstep(-1.6, -.15, f)
	# Only a faint pitting: the beds and joints shape the rock, not round knobs.
	f += .055 * _noise.get_noise_3dv(p * .85) + .018 * _noise.get_noise_3dv(p * 2.6)
	made[0] = clampf(crack, 0.0, 1.0)
	made[1] = _hash(k * 1.37 + 4.0)
	return f


static func _hash(x: float) -> float:
	return fposmod(sin(x * 127.1 + 11.7) * 43758.5453, 1.0)


static func _bed(k: float, q: Vector3) -> float:
	# Broken back along straight lines and not in curves.
	var a := absf(_broad.get_noise_3d(q.x * .22, k * 7.3, q.z * .22))
	return 1.15 * a - .35 + (_hash(k) - .5) * .62


## The reef head as mesh arrays about its middle, waterline at y 0: the field
## above drawn round its zero (surface nets), only where it comes near it.
## COLOR: open to the sky, how sound (0 in a crack), the bed's tone.
static func reef(seed_value: int) -> Array:
	_noise = FastNoiseLite.new()
	_noise.seed = seed_value
	_noise.frequency = 1.0
	_noise.fractal_octaves = 4
	_broad = FastNoiseLite.new()
	_broad.seed = seed_value + 5
	_broad.frequency = 1.0
	_broad.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_broad.fractal_type = FastNoiseLite.FRACTAL_NONE
	const LUMP := 6
	var low := Vector3(-14.0, -1.3, -11.0)
	var many := Vector3i(30, 9, 24) * LUMP
	var wide := many + Vector3i.ONE
	var row := wide.x
	var sheet := wide.x * wide.y
	var field := PackedFloat32Array()
	field.resize(sheet * wide.z)
	field.fill(9.0)
	var made := [0.0, 0.0]
	var live := []
	for bz in many.z / LUMP:
		for by in many.y / LUMP:
			for bx in many.x / LUMP:
				var from := Vector3i(bx, by, bz) * LUMP
				var far := _mass(low + (Vector3(from) + Vector3.ONE * LUMP * .5) * CELL)
				if absf(far) > 2.6:
					if far < 0.0:
						for z in range(from.z, from.z + LUMP + 1):
							for y in range(from.y, from.y + LUMP + 1):
								for x in range(from.x, from.x + LUMP + 1):
									var at := x + y * row + z * sheet
									if field[at] == 9.0: field[at] = -9.0
				else: live.append(from)
	for from: Vector3i in live:
		for z in range(from.z, from.z + LUMP + 1):
			for y in range(from.y, from.y + LUMP + 1):
				for x in range(from.x, from.x + LUMP + 1):
					var at := x + y * row + z * sheet
					if absf(field[at]) == 9.0: field[at] = _rock(low + Vector3(x, y, z) * CELL, made)
	# A point in every cell the surface crosses.
	var index := {}
	var points := PackedVector3Array()
	var corners := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
	var steps := PackedInt32Array()
	for c: Vector3i in corners: steps.append(c.x + c.y * row + c.z * sheet)
	const EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
	for from: Vector3i in live:
		for z in range(from.z, from.z + LUMP):
			for y in range(from.y, from.y + LUMP):
				for x in range(from.x, from.x + LUMP):
					var at := x + y * row + z * sheet
					var inside := 0
					for s in steps: inside += int(field[at + s] < 0.0)
					if inside == 0 or inside == 8: continue
					var sum := Vector3.ZERO
					var n := 0
					for e: Array in EDGES:
						var a := field[at + steps[e[0]]]
						var b := field[at + steps[e[1]]]
						if (a < 0.0) == (b < 0.0): continue
						sum += Vector3(corners[e[0]]).lerp(Vector3(corners[e[1]]), clampf(a / (a - b), .02, .98))
						n += 1
					index[at] = points.size()
					points.append(low + (Vector3(x, y, z) + sum / n) * CELL)
	# And a face across every edge it crosses.
	var indices := PackedInt32Array()
	var ways := [[1, row, sheet], [row, sheet, 1], [sheet, 1, row]]
	for at: int in index:
		for w: Array in ways:
			var a := field[at]
			var b := field[at + w[0]]
			if (a < 0.0) == (b < 0.0): continue
			var c := [at, at - w[1], at - w[1] - w[2], at - w[2]]
			if not (index.has(c[1]) and index.has(c[2]) and index.has(c[3])): continue
			for k: int in ([0, 2, 1, 0, 3, 2] if a < 0.0 else [0, 1, 2, 0, 2, 3]): indices.append(index[c[k]])
	indices = _whole(indices, points)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var n := (points[indices[i + 2]] - a).cross(points[indices[i + 1]] - a)
		for k in 3: normals[indices[i + k]] += n
	var colours := PackedColorArray()
	for i in points.size():
		var n := normals[i].normalized()
		normals[i] = n
		# How much of the sky it sees: how soon rock comes in the way.
		var open := 0.0
		for far: float in [.35, 1.0, 2.2]: open += clampf(_mass_near(field, points[i] + n * far + Vector3.UP * far * .35, low, wide) / far, 0.0, 1.0) / 3.0
		_rock(points[i], made)
		colours.append(Color(clampf(open * 1.35, 0.0, 1.0), 1.0 - made[0], made[1], 1))
	# Flat fracture faces: each triangle keeps its own normal, so the bedded
	# blocks, joint steps and cut planes read as a jointed rock mass in shape
	# rather than as rounded lumps with painted bands.
	var out_p := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var out_i := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var ia := indices[i]
		var ib := indices[i + 1]
		var ic := indices[i + 2]
		var a := points[ia]
		var b := points[ib]
		var c := points[ic]
		var fn := (c - a).cross(b - a)
		if fn.length_squared() < 1e-12: continue
		fn = fn.normalized()
		if fn.dot(normals[ia] + normals[ib] + normals[ic]) < 0.0: fn = -fn
		var mid := (a + b + c) / 3.0
		# Each fractured block gets its own tone, as the light catches it.
		var tone := (colours[ia].b + colours[ib].b + colours[ic].b) / 3.0
		tone = clampf(tone + (_hash(floorf(mid.x * .62 + 11.0) * 1.7 + floorf(mid.z * .62 + 5.0) * 2.3 + floorf(mid.y * .9 + 2.0) * .9) - .5) * .34, 0.0, 1.0)
		var base := out_p.size()
		var trio := [ia, ib, ic]
		for k in 3:
			var ix: int = trio[k]
			out_p.append(points[ix])
			out_n.append(fn)
			out_c.append(Color(colours[ix].r, colours[ix].g, tone, 1.0))
			out_i.append(base + k)
	return _arrays(out_p, out_n, out_c, out_i)


## Without the crumbs that hang in the air: each piece must reach the water.
static func _whole(indices: PackedInt32Array, points: PackedVector3Array) -> PackedInt32Array:
	var root := PackedInt32Array(range(points.size()))
	var find := func(i: int) -> int:
		while root[i] != i:
			root[i] = root[root[i]]
			i = root[i]
		return i
	for i in range(0, indices.size(), 3):
		var a: int = find.call(indices[i])
		for k in [1, 2]:
			var b: int = find.call(indices[i + k])
			if a != b: root[b] = a
	var low := {}
	for i in points.size():
		var r: int = find.call(i)
		low[r] = minf(low.get(r, INF), points[i].y)
	var out := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		if low[find.call(indices[i])] < -.4: out.append_array([indices[i], indices[i + 1], indices[i + 2]])
	return out


## The field at the nearest point of the grid already worked out.
static func _mass_near(field: PackedFloat32Array, p: Vector3, low: Vector3, wide: Vector3i) -> float:
	var at := Vector3i(((p - low) / CELL).round())
	if at.x < 0 or at.y < 0 or at.z < 0 or at.x >= wide.x or at.y >= wide.y or at.z >= wide.z: return 9.0
	return field[at.x + at.y * wide.x + at.z * wide.x * wide.y]
