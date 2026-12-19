extends RefCounted
## The water's edge on a place's drawn ground, for the sheets that check the
## swash (place_kit_preview.gd at the kit places, shore_swash_preview.gd at
## the places with a look "shore"). Distances are measured on the ground mesh
## the shader draws (MapBase._land), not on the place's height(): a vertical
## step in height() at the shore is drawn as a slope across one mesh cell.

## A lap's second moment: this far into the water's slide back from the top
## of a lap (0 the top, 1 the lap's end).
const BACK := .7

var _tris := {}
var _points := PackedVector3Array()


## Index the drawn ground's triangles by 1 m cell (place._land, the mesh that
## MapBase.ground() or scan_ground() built).
func index(land: MeshInstance3D) -> void:
	_tris.clear()
	_points.clear()
	if land == null or land.mesh == null:
		return
	for surface in land.mesh.get_surface_count():
		var arrays := land.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if order.is_empty():
			order.resize(points.size())
			for i in points.size():
				order[i] = i
		for t in range(0, order.size() - 2, 3):
			var first := _points.size()
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for c in 3:
				var p: Vector3 = land.transform * points[order[t + c]]
				_points.append(p)
				lo = lo.min(Vector2(p.x, p.z))
				hi = hi.max(Vector2(p.x, p.z))
			for cx in range(floori(lo.x), floori(hi.x) + 1):
				for cz in range(floori(lo.y), floori(hi.y) + 1):
					var key := Vector2i(cx, cz)
					if not _tris.has(key):
						_tris[key] = []
					(_tris[key] as Array).append(first)


## The drawn ground's height at a point; height() where no triangle covers it.
func ground_y(place, q: Vector2) -> float:
	var cell: Array = _tris.get(Vector2i(floori(q.x), floori(q.y)), [])
	for first: int in cell:
		var a := _points[first]
		var b := _points[first + 1]
		var c := _points[first + 2]
		var v0 := Vector2(b.x - a.x, b.z - a.z)
		var v1 := Vector2(c.x - a.x, c.z - a.z)
		var v2 := Vector2(q.x - a.x, q.y - a.z)
		var det := v0.x * v1.y - v1.x * v0.y
		if absf(det) < .000001:
			continue
		var u := (v2.x * v1.y - v1.x * v2.y) / det
		var w := (v0.x * v2.y - v2.x * v0.y) / det
		if u >= -.0001 and w >= -.0001 and u + w <= 1.0001:
			return a.y + u * (b.y - a.y) + w * (c.y - a.y)
	return float(place.height(q.x, q.y))


## How far along a line from a point in the water the drawn ground first
## rises to a height, in metres, or -1 when it does not within 20 m.
func edge(place, from: Vector2, dir: Vector2, level: float) -> float:
	var last := ground_y(place, from)
	for k in range(1, 801):
		var q := from + dir * (k * .025)
		var y := ground_y(place, q)
		if y >= level:
			return (k - 1) * .025 + .025 * clampf((level - last) / maxf(y - last, .000001), 0.0, 1.0)
		last = y
	return -1.0


## Of sixteen lines from a point in the water, starting with `ahead`, the one
## whose bank lets the edge travel furthest (a wall or a steep rock barely
## shows the lap). Empty when no bank turns up within 20 m on any of them.
func best(place, from: Vector2, ahead: Vector2) -> Dictionary:
	var out := {}
	for turn in 16:
		var lap := along(place, from, ahead.rotated(TAU * turn / 16.0))
		if not lap.is_empty() and (out.is_empty() or lap.travel > out.travel):
			out = lap
	return out


## The height the place's water rests at: its water node's, as
## MapBase._shore_ground() takes it for swash_rest and the wet rim.
func rest_level(place) -> float:
	var w = place.get('water')
	return (w as Node3D).position.y if w is Node3D else 0.0


## Along one line: where it first meets ground at the water's rest level
## (rest_level), seen from 2.5 m back and 1.2 m up; the top
## of the first lap there (MapBase.swash_at) and BACK of the way through its
## slide back; how far the level falls between the two and how far the edge
## moves along the line. Empty when no bank turns up within 20 m.
func along(place, from: Vector2, dir: Vector2) -> Dictionary:
	var level := rest_level(place)
	var rest := edge(place, from, dir, level)
	if rest < 0.0:
		return {}
	var p := from + dir * rest
	var high := 0.0
	var top := -INF
	for k in 200:
		var h: float = place.swash_at(p.x, p.y, k * .05)
		if h > top:
			top = h
			high = k * .05
	var wave: Vector4 = place.SWASH_WAVE
	var back := high + BACK * (1.0 - wave.w) * wave.x
	var low: float = place.swash_at(p.x, p.y, back)
	var d_top := edge(place, from, dir, level + top)
	var d_low := edge(place, from, dir, level + low)
	var out := p - dir * 2.5
	var eye := Vector3(out.x, maxf(float(place.height(out.x, out.y)), level) + 1.2, out.y)
	return {'eye': eye, 'target': Vector3(p.x, level, p.y), 'high': high, 'back': back, 'at': p,
		'rise': top - low, 'travel': d_top - d_low if d_top >= 0.0 and d_low >= 0.0 else -1.0}
