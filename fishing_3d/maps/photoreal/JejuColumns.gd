extends RefCounted
## Jeju columnar basalt: the shaken-grid Voronoi prisms of Columns.gd, but the
## joints are tight (1-2 cm, only some wider), the heads are worn or chipped
## rather than a field of even flags, and the sides keep their drums.

static func shape(area: Rect2, cell: float, top: Callable, foot: Callable, seed_value: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var wide := int(area.size.x / cell) + 1
	var deep := int(area.size.y / (cell * .866)) + 1
	var sites := {}
	var pace := FastNoiseLite.new()
	pace.seed = seed_value
	pace.frequency = .24 / cell
	pace.fractal_octaves = 2
	for j in range(-2, deep + 2):
		for i in range(-2, wide + 2):
			var off := Vector2(_chance(i, j, 1, seed_value) - .5, _chance(i, j, 2, seed_value) - .5) * cell * .60
			var p := area.position + Vector2((i + .5 * (j & 1)) * cell, j * cell * .866)
			sites[Vector2i(i, j)] = p + off + Vector2(pace.get_noise_2d(p.x, p.y), pace.get_noise_2d(p.x + 71.0, p.y - 33.0)) * cell * 1.5
	for j in deep:
		for i in wide:
			var at: Vector2 = sites[Vector2i(i, j)]
			var high: float = top.call(at.x, at.y)
			if high == -INF: continue
			var poly := PackedVector2Array()
			for k in 8: poly.append(Vector2.from_angle(k * TAU / 8.0) * cell * 1.15)
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var other := Vector2i(i + di, j + dj)
					if (di == 0 and dj == 0) or not sites.has(other): continue
					var to: Vector2 = sites[other] - at
					var way := to.normalized()
					# Half the space between the two faces; each cell brings
					# its own share, so most joints are 1-2 cm, a few wider.
					var gap := (_margin(i, j, seed_value) + _margin(i + di, j + dj, seed_value)) * .5
					poly = _cut(poly, way, to.length() * .5 - gap)
			if poly.size() < 3: continue
			var own := _chance(i, j, 3, seed_value)
			var tilt := Vector2(_chance(i, j, 4, seed_value) - .5, _chance(i, j, 5, seed_value) - .5) * .13
			var down: float = minf(foot.call(at.x, at.y), high - .3)
			var serial := i * 97 + j * 53
			# Two in five have lost a corner or half their head, but only by a
			# worn chip here, so the head stays level with the walkable floor.
			if _chance(i, j, 6, seed_value) < .42:
				var way := Vector2.from_angle(_chance(i, j, 7, seed_value) * TAU)
				var far := cell * (.02 + .30 * _chance(i, j, 8, seed_value))
				var kept := _cut(poly, way, far)
				var broken := _cut(poly, -way, -far)
				if kept.size() >= 3 and broken.size() >= 3 and _broad(broken) > cell * .16:
					var drop := .022 + .020 * _chance(i, j, 9, seed_value)
					_centred(points, normals, colours, indices, at, broken, maxf(high - drop, down + .1), down, tilt * -1.6, own * .9, serial + 7, seed_value, .2)
					poly = kept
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
	var m := .004 + .0065 * _chance(i, j, 11, seed_value)
	if _chance(i, j, 12, seed_value) > .84:
		m += .008 + .018 * _chance(i, j, 13, seed_value)
	# A few heads have lost a whole shoulder: the crack opens wide enough to
	# see the sand, gravel and standing water down in it.
	if _chance(i, j, 14, seed_value) > .982 or _chance(i, j, 17, seed_value) > .965 or _chance(i, j, 18, seed_value) > .965:
		m += .18 + .05 * _chance(i, j, 13, seed_value)
	return m


static func _broad(poly: PackedVector2Array) -> float:
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly: box = box.expand(p)
	return minf(box.size.x, box.size.y)


static func _centred(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float) -> void:
	var middle := Vector2.ZERO
	for p in poly: middle += p / poly.size()
	var moved := PackedVector2Array()
	for p in poly: moved.append(p - middle)
	_prism(points, normals, colours, indices, at + middle, moved, high, down, tilt, own, serial, seed_value, worn)


static func _prism(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float) -> void:
	var n := poly.size()
	var shade := Color(own, 1, 1)
	# The worn top: a shallow dish inside a rounded, chipped rim.
	var first := points.size()
	points.append(Vector3(at.x, high - .010, at.y))
	normals.append(Vector3(-tilt.x, 1, -tilt.y).normalized())
	colours.append(shade)
	for ring in 2:
		for k in n:
			var p := poly[k]
			var q: Vector2
			var drop: float
			if ring == 0:
				q = p * .84
				drop = .003
			else:
				var chip := _chance(serial * 7 + k, 0, 6, seed_value)
				var shrink := lerpf(.958, 1.0, chip) - .018 * (1.0 - worn)
				q = p * shrink
				# Worn corners roll low; a few are knocked away.
				drop = .014 + .022 * chip + .010 * (1.0 - worn)
				if _chance(serial * 5 + k, 0, 8, seed_value) > .86:
					drop += .016 + .012 * _chance(serial * 3 + k, 0, 9, seed_value)
			points.append(Vector3(at.x + q.x, high + q.dot(tilt) - drop, at.y + q.y))
			var out := q.normalized() * (.17 if ring == 0 else .78)
			normals.append(Vector3(out.x - tilt.x, 1, out.y - tilt.y).normalized())
			colours.append(shade)
	for k in n:
		var l := (k + 1) % n
		indices.append_array([first, first + 1 + k, first + 1 + l])
		indices.append_array([first + 1 + k, first + 1 + n + k, first + 1 + n + l, first + 1 + k, first + 1 + n + l, first + 1 + l])
	# The sides, crossed every so often by a joint where a drum has shifted.
	var levels := [0.0]
	var y := high - .030
	while y > down:
		var drum := .38 + .78 * fposmod(own * 7.3 + serial * .031 + levels.size() * .618, 1.0)
		y -= drum
		levels.append(maxf(y, down))
	for k in n:
		var a := poly[k]
		var b := poly[(k + 1) % n]
		var way := Vector2(b.y - a.y, a.x - b.x).normalized()
		if way.dot(a + b) < 0.0: way = -way
		var face := Vector3(way.x, .04, way.y).normalized()
		var from := points.size()
		for m in levels.size():
			for e in 2:
				# Each drum bulges a little between its joints.
				var slip := 1.0 - .035 * fposmod(own * 13.7 + m * .37 + serial * .013, 1.0) * float(m > 0)
				var p := (a if e == 0 else b) * slip
				var h: float = high - .030 + p.dot(tilt) if m == 0 else levels[m]
				points.append(Vector3(at.x + p.x, h, at.y + p.y))
				normals.append((face + Vector3((a if e == 0 else b).normalized().x, 0, (a if e == 0 else b).normalized().y) * .35).normalized())
				colours.append(Color(own, .82 if m > 0 else 1.0, 1))
		for m in levels.size() - 1:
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
