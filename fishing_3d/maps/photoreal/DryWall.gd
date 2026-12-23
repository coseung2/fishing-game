extends RefCounted
## Dry-stone walling (batdam): angular field stones fitted against each other,
## each bearing on the two below it, with only cracks of light between. The
## stones are the cells of a shaken running bond seen from the side, broken
## through the wall's thickness, so neighbours always meet.

const LONG := .36 # From one stone to the next along a course, m.
const TALL := .25 # From one course to the next, m.
const COURSES := 5
const CRACK := .008 # Half the gap between two stones, m.


## One stretch of wall from x = `from` to `to`. line: Callable(x) -> z.
## ground: Callable(x, z) -> y. open: Callable(x) -> true in a gateway.
## Returns the arrays of one mesh; COLOR.r is each stone's own shade.
static func shape(from: float, to: float, line: Callable, ground: Callable, open: Callable, seed_value: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(floori(from / LONG), floori(to / LONG)):
		for j in COURSES:
			var at := _site(i, j, seed_value)
			if not at.is_finite(): continue
			if open.call(at.x): continue
			var own := _chance(i, j, 3, seed_value)
			# The crest is ragged: stones gone, and here and there a dip.
			var worn := .5 + .5 * sin(at.x * .37 + seed_value)
			if j == COURSES - 1 and own > .62 - .4 * worn: continue
			if j == COURSES - 2 and own > .97 - .12 * worn: continue
			var poly := PackedVector2Array()
			for k in 9: poly.append(Vector2.from_angle(k * TAU / 9.0 + own) * LONG * 1.0)
			for dj in range(-2, 3):
				for di in range(-2, 3):
					if di == 0 and dj == 0: continue
					var to_it := _site(i + di, j + dj, seed_value) - at
					if not to_it.is_finite(): continue
					poly = _cut(poly, to_it.normalized(), to_it.length() * .5 - CRACK)
			if poly.size() < 3: continue
			var z: float = line.call(at.x)
			var foot: float = ground.call(at.x, z)
			_stone(points, normals, colours, indices, Vector3(at.x, foot - .10 + at.y, z + (_chance(i, j, 4, seed_value) - .5) * .12), poly, .23 + .07 * _chance(i, j, 5, seed_value) - .012 * j, own, i * 31 + j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Where a stone sits in the wall's face. One in six is not there, and those
## round it are the bigger for it.
static func _site(i: int, j: int, seed_value: int) -> Vector2:
	if _chance(i, j, 11, seed_value) < .17: return Vector2.INF
	var x := (i + .5 * (j & 1)) * LONG
	return Vector2(x + (_chance(i, j, 1, seed_value) - .5) * LONG * .62, j * TALL + (_chance(i, j, 2, seed_value) - .5) * TALL * .62 + .03 * sin(x * 1.7 + seed_value))


static func _stone(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector3, poly: PackedVector2Array, half: float, own: float, salt: int) -> void:
	var n := poly.size()
	var middle := Vector2.ZERO
	for p in poly: middle += p / n
	# Front face, its broken arris, the bed through the wall, and the back.
	var rings := []
	for r: Vector2 in [Vector2(-1.0, .60), Vector2(-.74, .97), Vector2(.74, .97), Vector2(1.0, .60)]:
		var ring := PackedVector3Array()
		for k in n:
			var p := middle + (poly[k] - middle) * r.y
			var chip := (_chance(k, int(r.x * 50.0), 7, salt) - .5)
			ring.append(at + Vector3(p.x, p.y, r.x * half + chip * .055))
		rings.append(ring)
	var heart := at + Vector3(middle.x, middle.y, 0)
	var shade := Color(own, 1, 1)
	# Each belt keeps its own corners, so the arrises stay sharp.
	for r in 3:
		var first := points.size()
		for e in 2:
			for k in n:
				var p: Vector3 = rings[r + e][k]
				var way := Vector3(p.x - heart.x, p.y - heart.y, 0).normalized()
				points.append(p)
				normals.append((way + Vector3(0, 0, [-1.1, 0.0, 1.1][r]) + (p - heart).normalized() * .25).normalized())
				colours.append(shade)
		for k in n:
			var l := (k + 1) % n
			_face(points, indices, first + k, first + l, first + n + l, heart)
			_face(points, indices, first + k, first + n + l, first + n + k, heart)
	for side in 2:
		var ring: PackedVector3Array = rings[0 if side == 0 else 3]
		var out := -1.0 if side == 0 else 1.0
		var first := points.size()
		points.append(heart + Vector3((own - .5) * .06, 0, out * half * 1.10))
		normals.append(Vector3((own - .5) * .3, .1, out).normalized())
		colours.append(shade)
		for k in n:
			points.append(ring[k])
			normals.append((Vector3(0, 0, out) + (ring[k] - heart).normalized() * .3).normalized())
			colours.append(shade)
		for k in n: _face(points, indices, first, first + 1 + k, first + 1 + (k + 1) % n, heart)


static func _face(points: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int, heart: Vector3) -> void:
	var out := (points[c] - points[a]).cross(points[b] - points[a])
	if out.dot(points[a] + points[b] + points[c] - heart * 3.0) < 0.0: indices.append_array([a, c, b])
	else: indices.append_array([a, b, c])


static func _cut(poly: PackedVector2Array, way: Vector2, far: float) -> PackedVector2Array:
	return preload('res://maps/photoreal/Columns.gd')._cut(poly, way, far)


static func _chance(i: int, j: int, salt: int, seed_value: int) -> float:
	return fposmod(sin(float(i * 127 + j * 311 + salt * 74 + seed_value * 13)) * 43758.5453, 1.0)
