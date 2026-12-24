extends RefCounted
## Jeju columnar basalt: irregular clusters of worn column heads, not a grid.
## Site spacing follows a low-frequency size field (clusters of 30-90 cm
## columns), so the Voronoi cells are 4-7 sided and differ in size by region.
## Each cluster carries its own tilt and step height (6-24 cm); a few straight
## fractures split columns across many cells; selected spots have lost their
## columns entirely (the gap floor shows as a gravel/water hollow); weathered
## zones overlap their rounded shoulders so neighbouring heads read as one.
## Every kept cell is a prism with a dished top, chipped corners, a bevel
## under the rim and drums that shift sideways at horizontal joints.

const FRACTURE_GAPS := [.16, .03, .12, .10, .11, .04, .14, .18, .05]
const FRACTURES := [
	[Vector2(-8.5, -4.4), Vector2(8.0, -3.0)],
	[Vector2(-7.0, -6.9), Vector2(6.5, -4.5)],
	[Vector2(12.0, -1.2), Vector2(24.0, 1.6)],
	[Vector2(-35.0, -2.6), Vector2(-22.0, 2.4)],
	[Vector2(28.0, -2.0), Vector2(42.0, 3.0)],
	[Vector2(-3.4, -2.0), Vector2(3.2, 1.2)],
	# Wide open cracks running from the shelf toward the water.
	[Vector2(-9.2, 7.5), Vector2(-4.2, -5.8)],
	[Vector2(8.6, 8.2), Vector2(4.4, -6.6)],
	[Vector2(-15.0, 4.6), Vector2(-11.0, -4.4)],
]
const HOLES := [
	# Missing columns on the seaward apron become tidal pools in the swell.
	Vector2(7.0, -4.4), Vector2(-7.2, -10.6),
	Vector2(16.5, -2.3), Vector2(-16.0, -9.8),
]


static func shape(area: Rect2, _cell: float, top: Callable, foot: Callable, seed_value: int, tight: Callable = Callable()) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	# Variable-radius packing on a fine jittered lattice: candidate sites are
	# taken in a deterministic order and kept only when far enough from the
	# already accepted ones for their local size.
	var step := .22
	var bucket := 1.3
	var minp := area.position - Vector2(1.2, 1.2)
	var maxp := area.end + Vector2(1.2, 1.2)
	var nx := int(ceil((maxp.x - minp.x) / step))
	var nz := int(ceil((maxp.y - minp.y) / step))
	var sites: Array[Vector2] = []
	var sizes: Array[float] = []
	var glues: Array[bool] = []
	var margins: Array[float] = []
	var tights: Array[bool] = []
	var buckets := {}
	for gz in nz:
		for gx in nx:
			var gi := gx + gz * 31 + seed_value * 101
			var gj := gz * 17 + seed_value * 57
			var fx := gx if (gz & 1) == 0 else nx - 1 - gx
			var p := minp + Vector2((fx + .15 + .7 * _chance(gi, gj, 1, seed_value)) * step,
				(gz + .15 + .7 * _chance(gi, gj, 2, seed_value)) * step)
			var sz := _size_at(p, seed_value) * (.95 + .10 * _chance(gi, gj, 3, seed_value))
			var bx := floori(p.x / bucket)
			var by := floori(p.y / bucket)
			var drop := false
			for dj in range(-1, 2):
				if drop: break
				for di in range(-1, 2):
					var key := Vector2i(bx + di, by + dj)
					if not buckets.has(key): continue
					for oid: int in buckets[key]:
						if p.distance_to(sites[oid]) < .48 * (sz + sizes[oid]):
							drop = true
							break
					if drop: break
			if drop: continue
			var sid := sites.size()
			sites.append(p)
			sizes.append(sz)
			var is_tight := tight.is_valid() and bool(tight.call(p.x, p.y))
			tights.append(is_tight)
			glues.append(false)
			var m := .005 + .007 * _chance(gi, gj, 11, seed_value)
			if _chance(gi, gj, 12, seed_value) > .85:
				m += .003 + .008 * _chance(gi, gj, 13, seed_value)
			margins.append(.0012 if is_tight else m)
			var bkey := Vector2i(bx, by)
			if not buckets.has(bkey): buckets[bkey] = []
			buckets[bkey].append(sid)
	# Which sites become heads: inside the tile, not a hole, with a top, minus
	# the few missing heads away from the walking/stance strip.
	var alive: Array = []
	alive.resize(sites.size())
	alive.fill(false)
	for idx in sites.size():
		var at0: Vector2 = sites[idx]
		if at0.x < area.position.x or at0.x >= area.end.x or at0.y < area.position.y or at0.y >= area.end.y: continue
		if _near_hole(at0): continue
		var top0: float = top.call(at0.x, at0.y)
		if top0 == -INF: continue
		if not tights[idx] and _chance(idx, 0, 33, seed_value) < .03:
			if not (absf(at0.x) < 3.3 and at0.y < 17.0) and at0.y > -1.0 and at0.y < 22.0 and top0 < .9:
				continue
		alive[idx] = true
	# No head left standing alone without a neighbour: either it touches a
	# neighbouring head or it is dropped (nothing floats in the water).
	for _pass in 3:
		for idx in sites.size():
			if not alive[idx]: continue
			var ok := false
			for oid in sites.size():
				if oid == idx or not alive[oid]: continue
				if sites[idx].distance_to(sites[oid]) < .78 * (sizes[idx] + sizes[oid]):
					ok = true; break
			if not ok: alive[idx] = false
	# Emit the Voronoi cell of every kept site inside this tile.
	for idx in sites.size():
		if not alive[idx]: continue
		var at: Vector2 = sites[idx]
		var base_high: float = top.call(at.x, at.y)
		var bx := floori(at.x / bucket)
		var by := floori(at.y / bucket)
		var poly := PackedVector2Array()
		for k in 8: poly.append(Vector2.from_angle(k * TAU / 8.0) * 1.25)
		for dj in range(-2, 3):
			for di in range(-2, 3):
				var key := Vector2i(bx + di, by + dj)
				if not buckets.has(key): continue
				for oid: int in buckets[key]:
					if oid == idx: continue
					var to: Vector2 = sites[oid] - at
					var dist := to.length()
					if dist > 2.55 or dist < 1e-5: continue
					var way := to / dist
					var gap: float
					if glues[idx] and glues[oid]: gap = -.022
					elif tights[idx] and tights[oid]: gap = .0024
					else:
						var hi := maxi(idx, oid)
						var lo2 := mini(idx, oid)
						gap = minf(margins[idx] + margins[oid] + .008 * _chance(lo2, hi, 45, seed_value), .062)
					poly = _cut(poly, way, dist * .5 - gap * .5)
		if poly.size() < 3: continue
		# Head outlines: 4 sides 12%, 5 sides 34%, 6 sides 38%, 7 sides 16%,
		# with the sides kept uneven (one long, one short) instead of a honeycomb.
		var rr := _chance(idx, 0, 60, seed_value)
		var want := 4
		if rr >= .46 and rr < .84: want = 6
		elif rr >= .84: want = 7
		elif rr >= .12: want = 5
		poly = _conform(poly, want, idx * 131 + seed_value, seed_value)
		var own := .05 + .45 * _chance(idx, 0, 3, seed_value)
		var glued := false
		var step_h := _step_at(at, seed_value) if not tights[idx] else .04
		var high := base_high + step_h + (.003 * _chance(idx, 0, 44, seed_value) if glued else 0.0)
		var tilt := _tilt_at(at, seed_value) + Vector2(_chance(idx, 0, 4, seed_value) - .5, _chance(idx, 0, 5, seed_value) - .5) * .008
		if tilt.length() > .044: tilt = tilt.normalized() * .044
		var down: float = minf(foot.call(at.x, at.y), high - .3)
		var worn := 1.0 if glued else .34 + .66 * _chance(idx, 0, 10, seed_value)
		var serial := idx * 97 + seed_value
		# A fracture line splits every column it crosses into two halves with a
		# narrow open joint, so the break runs through several heads at once.
		var split := _split(poly, at)
		if split.size() == 2:
			var a: PackedVector2Array = split[0]
			var b: PackedVector2Array = split[1]
			var own2 := fposmod(own + .37, 1.0)
			_centred(points, normals, colours, indices, at, a, high, down, tilt, own, serial, seed_value, worn, glued, false, (not tights[idx]) and at.x > -4.0 and at.x < 30.0)
			_centred(points, normals, colours, indices, at, b, high, down, tilt, own2, serial + 7919, seed_value, worn, glued, false, (not tights[idx]) and at.x > -4.0 and at.x < 30.0)
		else:
			_centred(points, normals, colours, indices, at, poly, high, down, tilt, own, serial, seed_value, worn, glued, false, (not tights[idx]) and at.x > -4.0 and at.x < 30.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Local column diameter (metres) in broad clusters, not uniform noise.
static func _size_at(p: Vector2, seed_value: int) -> float:
	var s := float(seed_value % 17) * .37
	var f := .62 * sin(p.x * .265 + s * .7) + .38 * sin(p.y * .33 - s * .41) + .24 * sin(p.x * .71 - p.y * .53 + s * .13)
	# 25 cm to 1.1 m: the smallest heads gather in patches of their own.
	if f < -.45: return .25
	if f < -.32: return .33
	if f < -.20: return .40
	if f < .15: return .52
	if f < .55: return .72
	if f < .85: return .92
	return 1.08


static func _glue_at(p: Vector2, seed_value: int) -> bool:
	var s := float(seed_value % 13) * .29
	var g := .58 * sin(p.x * .19 + 2.1 + s) + .38 * sin(p.y * .23 - 1.3) + .22 * sin((p.x - p.y) * .37 + .6 + s)
	return g > .30


## Cluster step height in bands 0, 20, 36 or 50 cm, at a spacing small enough
## for several different levels to show in one camera view.
static func _step_at(p: Vector2, seed_value: int) -> float:
	# Three broad step bands stepping down toward the water (z decreasing),
	# 16-18 cm each; the bands wander sideways so they do not read as rules.
	var s := float(seed_value % 11) * .37
	var d := p.y + 2.4 * sin(p.x * .12 + s) + 1.2 * sin(p.x * .30 + 1.6) + .5 * sin(p.y * .11 + 2.0)
	var h := 0.0
	if d > 8.2: h = .52
	elif d > 4.1: h = .34
	elif d > 0.0: h = .16
	h += .028 * (_chance(floori(p.x / 1.9), floori(p.y / 1.9), 47, seed_value) - .5)
	# Walking in, the stance and the fishing shelf: no head stands more than
	# .40 m above its neighbours, so no raised column blocks a view.
	var hugging := p.distance_to(Vector2(0.0, -3.4)) < 4.2
	var walk := p.y > -9.0 and p.y < 16.5 and p.x > -26.0 and p.x < 26.0
	if hugging or walk: h *= .73
	return maxf(h, 0.0)


## Cluster tilt (radians, about 1-2.5 degrees), shared across a group.
static func _tilt_at(p: Vector2, seed_value: int) -> Vector2:
	# Groups of 3-6 neighbouring heads tilt together 2-7 degrees in their own
	# direction, so tops are never all level and no two groups match.
	var cell := 1.12
	var gi := floori(p.x / cell)
	var gj := floori(p.y / cell)
	var a := _chance(gi, gj, 61, seed_value) * TAU
	var mag := lerpf(.052, .105, _chance(gi, gj, 62, seed_value))
	# A slight per-head wobble keeps one group from reading as a single slab.
	var wob := Vector2(_chance(gi, gj, 63, seed_value) - .5, _chance(gi, gj, 64, seed_value) - .5) * .008
	return Vector2(cos(a), sin(a)) * mag + wob



## Force a Voronoi cell to the wanted side count and uneven side lengths:
## drop vertices joining short edges, split the longest edge with a small
## outward kink, then pull alternate vertices in/out so no edge set repeats.
static func _conform(poly_in: PackedVector2Array, want: int, serial: int, seed_value: int) -> PackedVector2Array:
	var p := PackedVector2Array(poly_in)
	while p.size() > want and p.size() > 4:
		var best := 0
		var bestv := INF
		for k in p.size():
			var a := p[(k - 1 + p.size()) % p.size()]
			var b := p[k]
			var c := p[(k + 1) % p.size()]
			var e := minf(a.distance_to(b), b.distance_to(c))
			if e < bestv: bestv = e; best = k
		p.remove_at(best)
	while p.size() < want and p.size() < 8:
		var cen := Vector2.ZERO
		for q in p: cen += q
		cen /= p.size()
		var bi := 0
		var bl := 0.0
		for k in p.size():
			var l := p[k].distance_to(p[(k + 1) % p.size()])
			if l > bl: bl = l; bi = k
		var a := p[bi]
		var b := p[(bi + 1) % p.size()]
		var m := (a + b) * .5
		var out := m - cen
		if out.length() < 1e-4: out = Vector2.RIGHT
		out = out.normalized()
		var kink := clampf(bl * .08, .007, .020) * (.6 + .8 * _chance(serial, bi, 66, seed_value))
		p.insert(bi + 1, m - out * kink)
	if p.size() >= 4:
		var cen2 := Vector2.ZERO
		for q in p: cen2 += q
		cen2 /= p.size()
		for k in p.size():
			var dir := p[k] - cen2
			if dir.length() > 1e-4:
				var f := .88 + .11 * _chance(serial, k * 7, 67, seed_value)
				p[k] = cen2 + dir * f
	return p

static func _near_hole(p: Vector2) -> bool:
	for h: Vector2 in HOLES:
		if p.distance_to(h) < .30: return true
	return false


## Cut a polygon along the first fracture segment that crosses it, leaving a
## 3 cm joint between the two halves.
static func _split(poly: PackedVector2Array, at: Vector2) -> Array:
	for fi in FRACTURES.size():
		var seg: Array = FRACTURES[fi]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var off := a - at
		var dir := b - a
		var length := dir.length()
		if length < .01: continue
		var n := Vector2(-dir.y, dir.x) / length
		var along := off.dot(dir) / (length * length)
		if along < -.03 or along > 1.03: continue
		var c := n.dot(off)
		if absf(c) > 2.5: continue
		var lo := INF
		var hi := -INF
		for p in poly:
			var d := p.dot(n)
			lo = minf(lo, d)
			hi = maxf(hi, d)
		var g: float = FRACTURE_GAPS[fi]
		if c <= lo + g or c >= hi - g: continue
		var pa := _cut(poly, n, c - g)
		var pb := _cut(poly, -n, -(c + g))
		if pa.size() >= 3 and pb.size() >= 3: return [pa, pb]
	return []


static func _centred(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float, glued: bool, cap_bottom:=false, can_pool:=false) -> void:
	var middle := Vector2.ZERO
	for p in poly: middle += p / poly.size()
	var moved := PackedVector2Array()
	for p in poly: moved.append(p - middle)
	_prism(points, normals, colours, indices, at + middle, moved, high, down, tilt, own, serial, seed_value, worn, glued, cap_bottom, can_pool)


## A free-standing broken column fragment: a capped prism from y=0 to length,
## used for pieces that have fallen and lie tilted on the shelf.
static func block_mesh(seed_value: int, length: float, radius: float, sides: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var poly := PackedVector2Array()
	for k in sides:
		var a := TAU * k / sides + (_chance(k, 0, 51, seed_value) - .5) * .38
		var r := radius * (.78 + .35 * _chance(k, 0, 52, seed_value))
		poly.append(Vector2(cos(a), sin(a)) * r)
	var own := .35 + .4 * _chance(1, 0, 53, seed_value)
	var tilt := Vector2(_chance(0, 0, 54, seed_value) - .5, _chance(0, 0, 55, seed_value) - .5) * .07
	_centred(points, normals, colours, indices, Vector2.ZERO, poly, length, 0.0, tilt, own, seed_value * 17, seed_value, .7, false, true)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _prism(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float, glued: bool, cap_bottom:=false, can_pool:=false) -> void:
	var n := poly.size()
	var shade := Color(own, 1, 0)
	# Dished top 3-6 cm deep; a few percent of land heads hold a small standing
	# pool (COLOR.b into JejuBasalt). Glued weathered heads keep a much flatter
	# top so their overlap hides the seam.
	var puddle := false
	# Five percent of heads are broken off on a slant, one side cut well lower.
	var broken := (not glued) and _chance(serial, 0, 35, seed_value) < .08
	var slant := Vector2.ZERO
	if broken:
		var sa := _chance(serial, 0, 36, seed_value) * TAU
		slant = Vector2(cos(sa), sin(sa)) * lerpf(.12, .26, _chance(serial, 0, 37, seed_value))
	var dish := .016 if glued else lerpf(.028, .052, worn) + (.007 if puddle else 0.0)
	var rin := (.48 if puddle else .60) + .07 * _chance(serial, 0, 22, seed_value)
	var centre_y := high - dish
	var first := points.size()
	var pool_dir := Vector2(cos(_chance(serial, 0, 23, seed_value) * TAU), sin(_chance(serial, 0, 24, seed_value) * TAU))
	var pcol := Color(own, 1, 0)
	points.append(Vector3(at.x, centre_y, at.y))
	normals.append(Vector3(-tilt.x * .6, 1, -tilt.y * .6).normalized())
	colours.append(pcol)
	for k in n:
		var p := poly[k]
		var q := p * rin
		var iy := centre_y + .002 + dish * .38 + q.dot(tilt + slant)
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
		if not glued and chip > .34: cut = .05 + .28 * pow(_chance(serial * 5 + k, 0, 8, seed_value), 1.3)
		var shrink := (1.0 if glued else 1.0 - cut - .02 * (1.0 - worn))
		var drop := (.0025 + .0015 * _chance(serial * 3 + k, 0, 9, seed_value)) if glued else (.006 + .018 * worn + .003 * _chance(serial * 3 + k, 0, 9, seed_value))
		if not glued and chip > .80: drop += .012 + .014 * _chance(serial + k * 11, 0, 10, seed_value)
		drop = minf(drop, .042)
		var q := p * shrink
		var ry := high + q.dot(tilt + slant) - drop
		rim_q.append(q)
		rim_y.append(ry)
		shoulder_y.append(ry - ((.007 + .006 * _chance(serial + k * 13, 0, 12, seed_value)) if glued else (.018 + .028 * _chance(serial + k * 13, 0, 12, seed_value))))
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
	if cap_bottom:
		var bot_slip := 1.0
		var bot_shift := Vector2.ZERO
		var bot_y := down
		if levels.size() > 0:
			var last := levels.size() - 1
			bot_slip = float(slips[last])
			bot_shift = shifts[last]
			bot_y = float(levels[last])
		var bc := points.size()
		var dn := Vector3(0, -1, 0)
		points.append(Vector3(at.x, bot_y, at.y))
		normals.append(dn)
		colours.append(Color(own, .8, 0))
		for k in n:
			var p := poly[k] * bot_slip + bot_shift
			points.append(Vector3(at.x + p.x, bot_y, at.y + p.y))
			normals.append(dn)
			colours.append(Color(own, .8, 0))
		for k in n:
			var l := (k + 1) % n
			var c0 := points[bc]
			var pa := points[bc + 1 + k]
			var pb := points[bc + 1 + l]
			if (pa - c0).cross(pb - c0).dot(dn) < 0.0: indices.append_array([bc, bc + 1 + k, bc + 1 + l])
			else: indices.append_array([bc, bc + 1 + l, bc + 1 + k])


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
