extends RefCounted
## Jeju columnar basalt: the shaken-grid Voronoi prisms of Columns.gd, but the
## joints are tight (1-2.5 cm, a few wider up to 5 cm) and every kept cell is
## one solid worn head. Too-close grid points are dropped so their ground
## merges into a neighbour instead of leaving slivers; heads carry a dished
## top, chipped corners, a bevel under the rim and drums that shift sideways
## at their horizontal joints.

static func shape(area: Rect2, cell: float, top: Callable, foot: Callable, seed_value: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var wide := int(area.size.x / cell) + 1
	var deep := int(area.size.y / (cell * .866)) + 1
	var raw := {}
	var pace := FastNoiseLite.new()
	pace.seed = seed_value
	pace.frequency = .24 / cell
	pace.fractal_octaves = 2
	for j in range(-3, deep + 4):
		for i in range(-3, wide + 4):
			var off := Vector2(_chance(i, j, 1, seed_value) - .5, _chance(i, j, 2, seed_value) - .5) * cell * .12
			var p := area.position + Vector2((i + .5 * (j & 1)) * cell, j * cell * .866)
			raw[Vector2i(i, j)] = p + off + Vector2(pace.get_noise_2d(p.x, p.y), pace.get_noise_2d(p.x + 71.0, p.y - 33.0)) * cell * .16
	# Merge tiny cells: of two grid points closer than .60 cell, keep the lower
	# index and let it own the ground between them.
	var sites := {}
	var keys := raw.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for key: Vector2i in keys:
		var at: Vector2 = raw[key]
		var drop := false
		for dj in range(-2, 3):
			for di in range(-2, 3):
				if di == 0 and dj == 0: continue
				var other := Vector2i(key.x + di, key.y + dj)
				if not raw.has(other): continue
				var by: Vector2i = other
				if by.y > key.y or (by.y == key.y and by.x > key.x):
					if at.distance_to(raw[other]) < cell * .55:
						drop = true
		if not drop: sites[key] = at
	for j in deep:
		for i in wide:
			if not sites.has(Vector2i(i, j)): continue
			var at: Vector2 = sites[Vector2i(i, j)]
			var high: float = top.call(at.x, at.y)
			if high == -INF: continue
			var poly := PackedVector2Array()
			for k in 8: poly.append(Vector2.from_angle(k * TAU / 8.0) * cell * 2.2)
			for dj in range(-3, 4):
				for di in range(-3, 4):
					var other := Vector2i(i + di, j + dj)
					if (di == 0 and dj == 0) or not sites.has(other): continue
					var to: Vector2 = sites[other] - at
					var way := to.normalized()
					var gap := minf(_margin(i, j, seed_value) + _margin(i + di, j + dj, seed_value), .048)
					poly = _cut(poly, way, to.length() * .5 - gap * .5)
			if poly.size() < 3: continue
			var own := _chance(i, j, 3, seed_value)
			var tilt := Vector2(_chance(i, j, 4, seed_value) - .5, _chance(i, j, 5, seed_value) - .5) * .07
			var down: float = minf(foot.call(at.x, at.y), high - .3)
			var serial := i * 97 + j * 53
			var worn := .30 + .70 * _chance(i, j, 10, seed_value)
			_centred(points, normals, colours, indices, at, poly, high, down, tilt, own, serial, seed_value, worn)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _margin(i: int, j: int, seed_value: int) -> float:
	var m := .006 + .0065 * _chance(i, j, 11, seed_value)
	if _chance(i, j, 12, seed_value) > .82:
		m += .003 + .008 * _chance(i, j, 13, seed_value)
	return m


static func _centred(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float) -> void:
	var middle := Vector2.ZERO
	for p in poly: middle += p / poly.size()
	var moved := PackedVector2Array()
	for p in poly: moved.append(p - middle)
	_prism(points, normals, colours, indices, at + middle, moved, high, down, tilt, own, serial, seed_value, worn)


static func _prism(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float) -> void:
	var n := poly.size()
	var shade := Color(own, 1, 0)
	# Dished top 3-6 cm deep; some heads hold a flat-bottomed puddle
	# (COLOR.b carries the puddle mask into Basalt.gdshader for Jeju).
	var puddle := _chance(serial, 0, 21, seed_value) < .15
	var dish := lerpf(.028, .052, worn) + .004 * float(puddle)
	var rin := (.36 if puddle else .60) + .07 * _chance(serial, 0, 22, seed_value)
	var centre_y := high - dish - .001 * float(puddle)
	var first := points.size()
	points.append(Vector3(at.x, centre_y, at.y))
	normals.append(Vector3(-tilt.x * .6, 1, -tilt.y * .6).normalized())
	colours.append(Color(own, 1, 1 if puddle else 0))
	for k in n:
		var p := poly[k]
		var q := p * rin
		var iy := centre_y + .002 + (0.0 if puddle else dish * .38) + q.dot(tilt)
		points.append(Vector3(at.x + q.x, iy, at.y + q.y))
		normals.append(Vector3(q.normalized().x * .25 - tilt.x, 1, q.normalized().y * .25 - tilt.y).normalized())
		colours.append(Color(own, 1, 0))
	var rim_q: Array[Vector2] = []
	var rim_y: Array[float] = []
	var shoulder_y: Array[float] = []
	for k in n:
		var p := poly[k]
		var chip := _chance(serial * 7 + k, 0, 6, seed_value)
		var cut := 0.0
		if chip > .45: cut = .04 + .24 * pow(_chance(serial * 5 + k, 0, 8, seed_value), 1.4)
		var shrink := 1.0 - cut - .02 * (1.0 - worn)
		var drop := .008 + .018 * worn + .003 * _chance(serial * 3 + k, 0, 9, seed_value)
		if chip > .80: drop += .012 + .014 * _chance(serial + k * 11, 0, 10, seed_value)
		drop = minf(drop, .042)
		var q := p * shrink
		var ry := high + q.dot(tilt) - drop
		rim_q.append(q)
		rim_y.append(ry)
		shoulder_y.append(ry - .018 - .028 * _chance(serial + k * 13, 0, 12, seed_value))
		points.append(Vector3(at.x + q.x, ry, at.y + q.y))
		normals.append(Vector3(q.normalized().x * .55 - tilt.x * .5, .85, q.normalized().y * .55 - tilt.y * .5).normalized())
		colours.append(shade)
	for k in n:
		var l := (k + 1) % n
		indices.append_array([first, first + 1 + k, first + 1 + l])
		indices.append_array([first + 1 + k, first + 1 + n + k, first + 1 + n + l, first + 1 + k, first + 1 + n + l, first + 1 + l])
	# Stacked drums: each lower ring may sit a few centimetres sideways.
	var levels: Array = []
	var slips: Array = []
	var shifts: Array = []
	var y := high - .11
	while y > down:
		var idx := levels.size()
		var drum := .36 + .86 * fposmod(own * 7.3 + serial * .031 + idx * .618, 1.0)
		y -= drum
		levels.append(maxf(y, down))
		slips.append(1.0 + .030 * sin(own * 17.3 + serial * .031 + idx * 1.9))
		shifts.append(Vector2(sin(own * 13.7 + idx * 2.1 + serial * .07), cos(own * 9.1 + idx * 1.7 + serial * .05)) * .012)
	for k in n:
		var a := poly[k]
		var b := poly[(k + 1) % n]
		var way := Vector2(b.y - a.y, a.x - b.x).normalized()
		if way.dot(a + b) < 0.0: way = -way
		var face := Vector3(way.x, .04, way.y).normalized()
		var from := points.size()
		for e in 2:
			var p := a if e == 0 else b
			var idx := k if e == 0 else (k + 1) % n
			points.append(Vector3(at.x + rim_q[idx].x, rim_y[idx], at.y + rim_q[idx].y))
			normals.append((face + Vector3(p.normalized().x, .5, p.normalized().y) * .4).normalized())
			colours.append(shade)
		for e in 2:
			var p := a if e == 0 else b
			var yy := shoulder_y[k] if e == 0 else shoulder_y[(k + 1) % n]
			points.append(Vector3(at.x + p.x, yy, at.y + p.y))
			normals.append((face + Vector3(p.normalized().x, 0, p.normalized().y) * .35).normalized())
			colours.append(Color(own, 1, 0))
		for m in levels.size():
			for e in 2:
				var p := (a if e == 0 else b) * float(slips[m]) + (shifts[m] as Vector2)
				points.append(Vector3(at.x + p.x, float(levels[m]), at.y + p.y))
				var rad := (a if e == 0 else b).normalized()
				normals.append((face + Vector3(rad.x, 0, rad.y) * .32).normalized())
				colours.append(Color(own, .82 if m > 0 else 1.0, 0))
		var rings := levels.size() + 2
		for m in rings - 1:
			var c := from + m * 2
			if (points[c + 1] - points[c]).cross(points[c + 2] - points[c]).dot(face) < 0.0: indices.append_array([c, c + 1, c + 2, c + 1, c + 3, c + 2])
			else: indices.append_array([c, c + 2, c + 1, c + 1, c + 2, c + 3])


static func _cut(poly: PackedVector2Array, way: Vector2, far: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var da := a.dot(way) - far
		var db := b.dot(way) - far
		if da <= 0.0: out.append(a)
		if (da < 0.0) != (db < 0.0) and absf(da - db) > 1e-9: out.append(a.lerp(b, da / (da - db)))
	return out


static func _chance(i: int, j: int, salt: int, seed_value: int) -> float:
	return fposmod(sin(float(i * 127 + j * 311 + salt * 74 + seed_value * 13)) * 43758.5453, 1.0)
