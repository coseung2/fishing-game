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

# Three long fractures crossing one another on the platform. Each leaves a
# narrow open joint and a height step of 8-25 cm across it.
const FRACTURE_GAPS := [.05, .06, .04]
const FRACTURE_STEP := [.12, .20, .09]
const FRACTURES := [
	[Vector2(-32.0, -2.5), Vector2(34.0, 4.6)],
	[Vector2(-9.0, 10.0), Vector2(4.0, -10.0)],
	[Vector2(-18.0, 8.0), Vector2(22.0, -8.0)],
]
# One low head that sat as a thin slab by the coast: lowered just under the
# fill (never deleted).
const LOWER_HEADS := [Vector2(11.6, 11.4), Vector2(11.0, 11.5), Vector2(10.8, 11.6)]
const HOLES := [
	# Missing columns on the seaward apron become tidal pools in the swell.
	Vector2(7.0, -4.4), Vector2(-7.2, -10.6),
	Vector2(16.5, -2.3), Vector2(-16.0, -9.8),
]


static func shape(area: Rect2, _cell: float, top: Callable, foot: Callable, seed_value: int, tight: Callable = Callable(), audit: Array = [], lod: bool = false) -> Array:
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
			var m := .0022 + .0038 * _chance(gi, gj, 11, seed_value)
			if _chance(gi, gj, 12, seed_value) > .90:
				m += .001 + .002 * _chance(gi, gj, 13, seed_value)
			margins.append(.001 if is_tight else m)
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
				if absf(sites[idx].x - sites[oid].x) > 2.2 or absf(sites[idx].y - sites[oid].y) > 2.2: continue
				if sites[idx].distance_to(sites[oid]) < .78 * (sizes[idx] + sizes[oid]):
					ok = true; break
			if not ok: alive[idx] = false
	# Every head's top height, then the neighbour rule: a head more than .5 m
	# over its six nearest neighbours is brought down to their highest +.35 m.
	var highs: Array = []
	highs.resize(sites.size())
	for idx in sites.size():
		if not alive[idx]: continue
		var at1: Vector2 = sites[idx]
		var base1: float = top.call(at1.x, at1.y)
		var step1 := _step_at(at1, seed_value) if not tights[idx] else .04
		highs[idx] = base1 + step1
		for lh: Vector2 in LOWER_HEADS:
			if at1.distance_to(lh) < .62:
				highs[idx] = base1 - .16
	for _pass in 2:
		for idx in sites.size():
			if not alive[idx]: continue
			var near_d: Array = []
			var near_h: Array = []
			for oid in sites.size():
				if oid == idx or not alive[oid]: continue
				var dd: float = sites[idx].distance_to(sites[oid])
				if dd > 4.2: continue
				if near_d.size() < 6:
					near_d.append(dd)
					near_h.append(float(highs[oid]))
				else:
					var far_k := 0
					for q in 6:
						if near_d[q] > near_d[far_k]: far_k = q
					if dd < near_d[far_k]:
						near_d[far_k] = dd
						near_h[far_k] = float(highs[oid])
			if near_h.is_empty(): continue
			var maxn := -INF
			for hh in near_h: maxn = maxf(maxn, float(hh))
			if float(highs[idx]) > maxn + .5:
				highs[idx] = maxn + .35
	# Emit the Voronoi cell of every kept site inside this tile.
	for idx in sites.size():
		if not alive[idx]: continue
		var at: Vector2 = sites[idx]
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
					if tights[idx] and tights[oid]: gap = .0012
					else:
						var hi := maxi(idx, oid)
						var lo2 := mini(idx, oid)
						gap = minf(margins[idx] + margins[oid] + .0015 * _chance(lo2, hi, 45, seed_value), .020)
					poly = _cut(poly, way, dist * .5 - gap * .5)
		if poly.size() < 3: continue
		# Head outlines: 4 sides 12%, 5 sides 34%, 6 sides 38%, 7 sides 16%,
		# with the sides kept uneven (one long, one short) instead of a honeycomb.
		var rr := _chance(idx, 0, 60, seed_value)
		var want := 4
		if lod:
			want = 4
		else:
			if rr >= .46 and rr < .84: want = 6
			elif rr >= .84: want = 7
			elif rr >= .12: want = 5
		poly = _conform(poly, want, idx * 131 + seed_value, seed_value)
		var own := .05 + .45 * _chance(idx, 0, 3, seed_value)
		var glued := false
		var high: float = float(highs[idx])
		var clump := _clump_cell(at)
		var ta := _chance(clump.x, clump.y, 54, seed_value) * TAU
		var tm := lerpf(.035, .105, _chance(clump.x, clump.y, 55, seed_value))
		var jit := Vector2(_chance(idx, 0, 56, seed_value) - .5, _chance(idx, 0, 57, seed_value) - .5) * .010
		var tilt := Vector2(cos(ta), sin(ta)) * tm + jit
		var down: float = minf(foot.call(at.x, at.y), high - .3)
		audit.append([at, down, high])
		var worn := .34 + .66 * _chance(idx, 0, 10, seed_value)
		var serial := idx * 97 + seed_value
		# A fracture line splits every column it crosses into two halves with a
		# narrow open joint, so the break runs through several heads at once.
		var split := _split(poly, at)
		if split.size() == 2:
			var a: PackedVector2Array = split[0]
			var b: PackedVector2Array = split[1]
			var own2 := fposmod(own + .37, 1.0)
			var ha := high + _frac_offset(at + _poly_centre(a))
			var hb := high + _frac_offset(at + _poly_centre(b))
			_centred(points, normals, colours, indices, at, a, ha, down, tilt, own, serial, seed_value, worn, glued, false, (not tights[idx]) and at.x > -4.0 and at.x < 30.0, lod)
			_centred(points, normals, colours, indices, at, b, hb, down, tilt, own2, serial + 7919, seed_value, worn, glued, false, (not tights[idx]) and at.x > -4.0 and at.x < 30.0, lod)
		else:
			_centred(points, normals, colours, indices, at, poly, high + _frac_offset(at), down, tilt, own, serial, seed_value, worn, glued, false, (not tights[idx]) and at.x > -4.0 and at.x < 30.0, lod)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Warped 5 m group cell: head sizes and tilts are shared across a clump
## 3-7 m across.
static func _clump_cell(p: Vector2) -> Vector2i:
	var wx := p.x + 1.1 * sin(p.y * .55 + 1.7)
	var wy := p.y + 1.1 * sin(p.x * .48 - .6)
	return Vector2i(floori(wx / 5.2), floori(wy / 5.2))


## Local column diameter (metres) in broad clusters, scaled 0.6-1.5x per clump.
static func _size_at(p: Vector2, seed_value: int) -> float:
	var s := float(seed_value % 17) * .37
	var f := .62 * sin(p.x * .265 + s * .7) + .38 * sin(p.y * .33 - s * .41) + .24 * sin(p.x * .71 - p.y * .53 + s * .13)
	var base := .60
	if f < -.50: base = .25
	elif f < -.35: base = .35
	elif f < -.18: base = .45
	elif f < .05: base = .60
	elif f < .55: base = .72
	elif f < .88: base = .82
	else: base = .90
	var c := _clump_cell(p)
	return base * lerpf(.60, 1.50, _chance(c.x, c.y, 53, seed_value))


static func _glue_at(p: Vector2, seed_value: int) -> bool:
	var s := float(seed_value % 13) * .29
	var g := .58 * sin(p.x * .19 + 2.1 + s) + .38 * sin(p.y * .23 - 1.3) + .22 * sin((p.x - p.y) * .37 + .6 + s)
	return g > .30


## Cluster step height in bands 0, 20, 36 or 50 cm, at a spacing small enough
## for several different levels to show in one camera view.
static func _step_at(p: Vector2, seed_value: int) -> float:
	# Flat plates of 4-12 neighbouring heads at one height; the plate outline
	# wanders and neighbouring plates sit 10-26 cm apart, so most pairs join in
	# one continuous surface and only plate edges break step.
	var s := float(seed_value % 11) * .37
	var wx := p.x + .32 * sin(p.y * .57 + s) + .14 * sin(p.y * 1.31 + 1.7)
	var wy := p.y + .32 * sin(p.x * .52 + 2.1 + s) + .14 * sin(p.x * 1.21 + .6)
	var cell := 2.35
	var gx := floori(wx / cell)
	var gy := floori(wy / cell)
	var even := ((gx + gy) & 1) == 0
	var base := .035 * _chance(gx, gy, 72, seed_value) if even else .14 + .10 * _chance(gx, gy, 71, seed_value)
	# Tiny per-head unevenness (0-2.4 cm), so a plate still reads as stone.
	base += .024 * (_chance(roundi(p.x * 4.0), roundi(p.y * 4.0), 47, seed_value) - .5)
	return maxf(base, 0.0)


## Cluster tilt (radians, about 1-2.5 degrees), shared across a group.
static func _tilt_at(p: Vector2, seed_value: int) -> Vector2:
	# A whole plate leans 1.5-2.8 degrees in one direction, so its heads share
	# a nearly flat top; plate boundaries change direction and step.
	var cell := 2.35
	var gi := floori(p.x / cell)
	var gj := floori(p.y / cell)
	var a := _chance(gi, gj, 61, seed_value) * TAU
	var mag := lerpf(.026, .049, _chance(gi, gj, 62, seed_value))
	var wob := Vector2(_chance(gi, gj, 63, seed_value) - .5, _chance(gi, gj, 64, seed_value) - .5) * .003
	return Vector2(cos(a), sin(a)) * mag + wob



## Force a Voronoi cell to the wanted side count and uneven side lengths:
## drop vertices joining short edges, split the longest edge with a small
## outward kink, then pull alternate vertices in/out so no edge set repeats.
static func _conform(poly_in: PackedVector2Array, want: int, serial: int, seed_value: int) -> PackedVector2Array:
	var p := PackedVector2Array(poly_in)
	# Only clip corners the joint can absorb (< 5 mm cut) so every seam stays
	# under 2 cm, then split a long side by a tiny inward kink for irregular
	# outlines. No radial shrinking: heads stay in their own cells.
	while p.size() > want and p.size() > 4:
		var best := -1
		var bestv := INF
		for k in p.size():
			var a := p[(k - 1 + p.size()) % p.size()]
			var b := p[k]
			var c := p[(k + 1) % p.size()]
			var chord := a.distance_to(c)
			if chord < 1e-4: continue
			var depth := absf((b - a).cross(c - a)) / chord
			if depth > .005: continue
			var e := minf(a.distance_to(b), b.distance_to(c))
			if e < bestv: bestv = e; best = k
		if best < 0: break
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
		var kink := clampf(bl * .06, .002, .005) * (.6 + .8 * _chance(serial, bi, 66, seed_value))
		p.insert(bi + 1, m - out * kink)
	return p

static func _poly_centre(p: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in p: c += q
	return c / maxf(float(p.size()), 1.0)


static func _frac_offset(p: Vector2) -> float:
	var best := INF
	var off := 0.0
	for i in FRACTURES.size():
		var seg: Array = FRACTURES[i]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var d := b - a
		var l := maxf(d.length(), .01)
		var n := Vector2(-d.y, d.x) / l
		var c := n.dot(p - a)
		if absf(c) < best:
			best = absf(c)
			off = signf(c) * float(FRACTURE_STEP[i]) * .5
	return off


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


static func _centred(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float, glued: bool, cap_bottom:=false, can_pool:=false, lod:=false) -> void:
	var middle := Vector2.ZERO
	for p in poly: middle += p / poly.size()
	var moved := PackedVector2Array()
	for p in poly: moved.append(p - middle)
	_prism(points, normals, colours, indices, at + middle, moved, high, down, tilt, own, serial, seed_value, worn, glued, cap_bottom, can_pool, lod)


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


static func _prism(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector2, poly: PackedVector2Array, high: float, down: float, tilt: Vector2, own: float, serial: int, seed_value: int, worn: float, glued: bool, cap_bottom:=false, can_pool:=false, lod:=false) -> void:
	var n0 := poly.size()
	var tone := _chance(serial, 0, 46, seed_value)
	var shade := Color(own, 1, 0, tone)
	var puddle := false
	# Five percent of heads are broken off on a slant, one side cut well lower.
	var broken := (not glued) and _chance(serial, 0, 35, seed_value) < .08
	var slant := Vector2.ZERO
	if broken:
		var sa := _chance(serial, 0, 36, seed_value) * TAU
		slant = Vector2(cos(sa), sin(sa)) * lerpf(.12, .26, _chance(serial, 0, 37, seed_value))
	# Every head carries a shallow dish (centre 1-4 cm low); a broken cap is
	# also slanted so no top reads as a dead-flat saw cut.
	var dish := lerpf(.010, .040, _chance(serial, 0, 40, seed_value)) * (.35 if glued else 1.0)
	var bigbreak := (not glued) and not lod and _chance(serial, 0, 38, seed_value) < .28
	var bk1 := int(_chance(serial, 0, 39, seed_value) * n0) % n0
	var bk2on := _chance(serial, 0, 42, seed_value) < .58
	var bk3on := _chance(serial, 0, 44, seed_value) < .32
	var rin := (.48 if puddle else .60) + .07 * _chance(serial, 0, 22, seed_value)
	var centre_y := high - dish
	var first := points.size()
	var pool_dir := Vector2(cos(_chance(serial, 0, 23, seed_value) * TAU), sin(_chance(serial, 0, 24, seed_value) * TAU))
	var pcol := Color(own, 1, 0, tone)
	var middle := Vector2.ZERO
	for p in poly: middle += p / n0
	middle /= float(n0)
	# Build one shared broken outline: every vertical corner is worn back
	# 2-4 cm (a small chamfer facet), then the chosen big break is nibbled by
	# 2-4 differently angled cuts so it reads as a stepped, irregular fracture
	# rather than one big triangular plane. Top, shoulder and every drum use
	# this same outline, so new faces carry consistent normals and shade.
	var outline := PackedVector2Array(poly)
	for k in n0:
		if lod: break
		var dirv := poly[k] - middle
		var rlen := dirv.length()
		if rlen < .07: continue
		var d := lerpf(.020, .040, _chance(serial * 5 + k, 0, 47, seed_value))
		var cutp := _cut(outline, dirv / rlen, rlen - d)
		if cutp.size() >= 3: outline = cutp
	if bigbreak:
		var corners: Array[int] = [bk1]
		if bk2on: corners.append((bk1 + 1) % n0)
		if bk3on: corners.append((bk1 + n0 - 1) % n0)
		for ci in corners.size():
			var corner := poly[int(corners[ci])]
			var rad := corner - middle
			var rlen := rad.length()
			if rlen < .07: continue
			var dir0 := rad / rlen
			var cut_m := (.08 + .17 * _chance(serial + ci * 53, 0, 43, seed_value)) if ci == 0 else (.035 + .095 * _chance(serial + ci * 53, 0, 43, seed_value))
			var facets := 2 + int(_chance(serial + ci * 7, 0, 48, seed_value) * 3.0)
			for f in facets:
				var t := (float(f) + .32) / (float(facets) + .18)
				var ang := (_chance(serial + ci * 17 + f, 0, 49, seed_value) - .5) * 1.2
				var way := dir0.rotated(ang)
				var depth := minf(cut_m * t, rlen * .40)
				var cutp := _cut(outline, way, corner.dot(way) - depth)
				if cutp.size() >= 3: outline = cutp
	var n := outline.size()
	if n < 3: return
	var rim_q: Array[Vector2] = []
	var rim_y: Array[float] = []
	var shoulder_y: Array[float] = []
	for k in n:
		var p := outline[k]
		var chip := _chance(serial * 7 + k, 0, 6, seed_value)
		var cut := 0.0
		if chip > .46: cut = .002 + .005 * _chance(serial * 5 + k, 0, 8, seed_value)
		var shrink := 1.0 - cut - .002 * (1.0 - worn)
		var drop := .003 + .007 * worn + .002 * _chance(serial * 3 + k, 0, 9, seed_value)
		if chip > .80: drop += .003 + .004 * _chance(serial + k * 11, 0, 10, seed_value)
		drop = minf(drop, .016)
		var plen := maxf(p.length(), .05)
		# Worn arris: the upper rim sits 2-4 cm inside the face, then steps
		# out to the shoulder just below so the top edge is rounded, not sharp.
		var arris := 0.0 if lod else lerpf(.020, .040, _chance(serial * 9 + k, 0, 50, seed_value))
		var q := p * shrink * clampf(1.0 - arris / plen, .82, .985)
		var ry := high + q.dot(tilt + slant) - drop
		rim_q.append(q)
		rim_y.append(ry)
		shoulder_y.append(ry - (.006 + .009 * _chance(serial + k * 13, 0, 12, seed_value)))
	# centre and inner ring of the dished top
	points.append(Vector3(at.x, centre_y, at.y))
	normals.append(Vector3(-tilt.x * .6, 1, -tilt.y * .6).normalized())
	colours.append(pcol)
	for k in n:
		var p := outline[k]
		var q := p * rin
		var iy := centre_y + .002 + dish * .38 + q.dot(tilt + slant)
		points.append(Vector3(at.x + q.x, iy, at.y + q.y))
		normals.append(Vector3(q.normalized().x * .25 - tilt.x, 1, q.normalized().y * .25 - tilt.y).normalized())
		colours.append(Color(own, 1, 0, tone))
	for k in n:
		var q := rim_q[k]
		points.append(Vector3(at.x + q.x, rim_y[k], at.y + q.y))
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
		var drum := (.36 + .86 * fposmod(own * 7.3 + serial * .031 + idx * .618, 1.0)) * (2.7 if lod else 1.0)
		y -= drum
		levels.append(maxf(y, down))
		slips.append(1.0 + .030 * sin(own * 17.3 + serial * .031 + idx * 1.9))
		shifts.append(Vector2(sin(own * 13.7 + idx * 2.1 + serial * .07), cos(own * 9.1 + idx * 1.7 + serial * .05)) * .012)
	for k in n:
		var a := outline[k]
		var b := outline[(k + 1) % n]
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
			colours.append(Color(own, 1, 0, tone))
		for m in levels.size():
			for e in 2:
				var p := (a if e == 0 else b) * float(slips[m]) + (shifts[m] as Vector2)
				points.append(Vector3(at.x + p.x, float(levels[m]), at.y + p.y))
				var rad := (a if e == 0 else b).normalized()
				normals.append((face + Vector3(rad.x, 0, rad.y) * .32).normalized())
				colours.append(Color(own, .82 if m > 0 else 1.0, 0, tone))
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
		colours.append(Color(own, .8, 0, tone))
		for k in n:
			var p := outline[k] * bot_slip + bot_shift
			points.append(Vector3(at.x + p.x, bot_y, at.y + p.y))
			normals.append(dn)
			colours.append(Color(own, .8, 0, tone))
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
