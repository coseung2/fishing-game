extends RefCounted
## A stream's course through a place: where its water, its bends and the
## anglers' path run, worked out once on a metre grid and read back between
## the grid's points. The place shapes its ground from it and fishing asks it
## what kind of water lies at a point.
##
## nodes: [x, z, half width, depth] from the head down. The line through them
## is smooth. paths: points of the trodden path. ponds: [x, z, radius, depth],
## still water joined to the stream.

const HALF := 104
const ROW := HALF * 2 + 1
## Samples along the line lie about this far apart (m).
const APART := 1.25
## Curvature at which a bend counts as full: a turn of this radius (m).
const TIGHT := 19.0

var line := PackedVector2Array()
var widths := PackedFloat32Array()
var depths := PackedFloat32Array()
## Which way the line turns, -1 to 1, positive toward `right`.
var bends := PackedFloat32Array()
var ways := PackedVector2Array()
var length := 0.0
var _at := PackedFloat32Array()   # nearest sample, with its fraction
var _side := PackedFloat32Array() # metres from the middle, + to the right
var _path := PackedFloat32Array() # metres from the path
var _paths := PackedVector2Array()


func _init(nodes: Array, paths: Array) -> void:
	_run_line(nodes)
	_paths = _smooth(PackedVector2Array(paths))
	_lay_grid()


static func _curve(a: float, b: float, c: float, d: float, t: float) -> float:
	return .5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t)


static func _smooth(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in p.size() - 1:
		var a := p[maxi(i - 1, 0)]
		var d := p[mini(i + 2, p.size() - 1)]
		var n := maxi(1, int(p[i].distance_to(p[i + 1]) / APART))
		for k in n: out.append(Vector2(_curve(a.x, p[i].x, p[i + 1].x, d.x, k / float(n)), _curve(a.y, p[i].y, p[i + 1].y, d.y, k / float(n))))
	out.append(p[p.size() - 1])
	return out


func _run_line(nodes: Array) -> void:
	for i in nodes.size() - 1:
		var a: Array = nodes[maxi(i - 1, 0)]
		var b: Array = nodes[i]
		var c: Array = nodes[i + 1]
		var d: Array = nodes[mini(i + 2, nodes.size() - 1)]
		var n := maxi(1, int(Vector2(b[0], b[1]).distance_to(Vector2(c[0], c[1])) / APART))
		for k in n:
			var t := k / float(n)
			line.append(Vector2(_curve(a[0], b[0], c[0], d[0], t), _curve(a[1], b[1], c[1], d[1], t)))
			var e := t * t * (3.0 - 2.0 * t)
			widths.append(lerpf(b[2], c[2], e))
			depths.append(lerpf(b[3], c[3], e))
	var n := line.size()
	for i in n:
		var way := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).normalized()
		ways.append(way)
		length += line[i].distance_to(line[maxi(i - 1, 0)])
	var raw := PackedFloat32Array()
	for i in n:
		var a := ways[maxi(i - 3, 0)]
		var b := ways[mini(i + 3, n - 1)]
		raw.append(a.angle_to(b) / (APART * 6.0) * TIGHT)
	for i in n:
		var sum := 0.0
		for k in range(-6, 7): sum += raw[clampi(i + k, 0, n - 1)]
		bends.append(clampf(sum / 13.0, -1.0, 1.0))


## Every grid point's nearest sample: a coarse look at every eighth, then a
## close one round the best.
func _lay_grid() -> void:
	for grid: PackedFloat32Array in [_at, _side, _path]: grid.clear()
	_at.resize(ROW * ROW)
	_side.resize(ROW * ROW)
	_path.resize(ROW * ROW)
	for j in ROW:
		for i in ROW:
			var p := Vector2(i - HALF, j - HALF)
			var near := _nearest(line, p)
			var k := int(near.x)
			var way := ways[k]
			var off := p - line[k].lerp(line[mini(k + 1, line.size() - 1)], near.x - k)
			var c := j * ROW + i
			_at[c] = near.x
			_side[c] = off.length() * (1.0 if way.x * off.y - way.y * off.x >= 0.0 else -1.0)
			_path[c] = _nearest(_paths, p).y


## The nearest place on a line: its sample with the fraction to the next, and
## how far away it is.
static func _nearest(on: PackedVector2Array, p: Vector2) -> Vector2:
	var best := 1e9
	var at := 0
	var last := on.size() - 1
	var k := 0
	while k <= last:
		var d := on[k].distance_squared_to(p)
		if d < best: best = d; at = k
		k += 8
	for q in range(maxi(at - 8, 0), mini(at + 8, last) + 1):
		var d := on[q].distance_squared_to(p)
		if d < best: best = d; at = q
	var out := Vector2(at, sqrt(best))
	for q in [at - 1, at]:
		if q < 0 or q >= last: continue
		var t := clampf((p - on[q]).dot(on[q + 1] - on[q]) / on[q].distance_squared_to(on[q + 1]), 0.0, 1.0)
		var d := on[q].lerp(on[q + 1], t).distance_to(p)
		if d < out.y: out = Vector2(q + minf(t, .999), d)
	return out


static func _cell(x: float, z: float) -> int:
	return clampi(roundi(z) + HALF, 0, ROW - 1) * ROW + clampi(roundi(x) + HALF, 0, ROW - 1)


## What the ground needs at a point, each from the nearest sample:
## [metres past the water's edge, metres from the middle (+ right), half width,
##  depth, how far it lies to a bend's outer side (0 inner, .5 straight, 1 outer)].
func at(i: int, j: int) -> Array:
	var c := clampi(j + HALF, 0, ROW - 1) * ROW + clampi(i + HALF, 0, ROW - 1)
	var s := _at[c]
	var k := int(s)
	var m := mini(k + 1, line.size() - 1)
	var f := s - k
	var w := lerpf(widths[k], widths[m], f)
	var side := _side[c]
	var bend := lerpf(bends[k], bends[m], f)
	return [absf(side) - w, side, w, lerpf(depths[k], depths[m], f), .5 - .5 * bend * signf(side), s, bend]


func path(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, ROW - 1.001)
	var fz := clampf(z + HALF, 0.0, ROW - 1.001)
	var i := int(fz) * ROW + int(fx)
	var u := fx - floorf(fx)
	return lerpf(lerpf(_path[i], _path[i + 1], u), lerpf(_path[i + ROW], _path[i + ROW + 1], u), fz - floorf(fz))


## How far down the stream a point lies, 0 at the head to 1.
func along(x: float, z: float) -> float:
	return _at[_cell(x, z)] / float(line.size() - 1)


## Metres to the bend's outer side: see at()[4].
func outer(x: float, z: float) -> float:
	return at(roundi(x), roundi(z))[4]


## The point a share of the way down, `off` metres to the right of the middle.
func point(share: float, off := 0.0) -> Vector2:
	var s := clampf(share, 0.0, 1.0) * (line.size() - 1.001)
	var k := int(s)
	var way := ways[k]
	return line[k].lerp(line[k + 1], s - k) + Vector2(-way.y, way.x) * off


func half_width(share: float) -> float:
	return widths[int(clampf(share, 0.0, 1.0) * (line.size() - 1))]


## Which way the water goes at a point and how fast (m/s): quick where it is
## shallow and narrow, slow over the pools and along the edges.
func current(x: float, z: float) -> Vector2:
	var q := at(roundi(x), roundi(z))
	if q[0] > 0.0: return Vector2.ZERO
	var share: float = 1.0 - pow(clampf(absf(q[1]) / q[2], 0.0, 1.0), 3.0)
	return ways[int(q[5])] * clampf(5.2 / (q[2] * (q[3] + .35)), .12, 1.5) * lerpf(.25, 1.0, share)
