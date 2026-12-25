extends RefCounted
## A ten-ton Korean charter fishing boat (낚시어선) in fibreglass: a flared hull
## with a rubbed strake and a capped bulwark, a low stainless rail, a hollow
## wheelhouse with panes one sees through, a roof crowded with radar, aerials,
## a raft and the squid lamps, and the gear a working deck carries. One mesh
## per finish (BoatSkin, BoatDeck, BoatGlass). Bow toward -z, the waterline at
## y 0, all in metres; the deck, the beam and the wheelhouse stand where
## maps/OpenSea.gd's floor and walls are.

const Mesher := preload('res://assets/AquariumMeshes.gd')

const DECK := 1.05
const STERN := 7.55
const BOW := -8.3
const HALF := 2.40
## How the stern is turned: its corners' radius, how far the transom swells
## out in the middle, how much it is drawn in under her for each metre down.
static var corner := .30
static var belly := 0.0
static var tuck := 0.0
## The bulwark's thickness, and the rail's height over it.
const WALL := .11
const RAIL := .30
## How far outboard of the rail a rod holder's tube is clamped, middle to middle.
const OFF_RAIL := .062
## The wheelhouse: half its width, its aft and fore ends, its height.
const HOUSE_X := 1.45
const HOUSE_AFT := 4.6
const HOUSE_FORE := .8
const HOUSE_H := 2.2

var tools := {}
var spec := {}


## Everything one boat is made of, by finish: name -> mesh arrays. full: with
## the gear of the deck one stands on; else what a boat shows from afar.
static func shape(full := true, own := {}) -> Dictionary:
	var one = new()
	one.spec = own
	# The others are an older build, round in the stern.
	corner = .30 if full else .90
	belly = 0.0 if full else .30
	tuck = 0.0 if full else .20
	one._hull(full)
	one._house(true)
	one._roof(true)
	one._rails(true)
	if full: one._deck_gear()
	else: one._stern_ladder()
	corner = .30
	belly = 0.0
	tuck = 0.0
	var out := {}
	for name: String in one.tools:
		var mesh := Mesher.finish(one.tools[name])
		out[name] = mesh.surface_get_arrays(0)
	return out


## Hangs a boat's parts on `parent`. Only what is broad goes in the water's
## mirror: a rail in a broken sea throws no picture.
static func hang(parent: Node3D, parts: Dictionary, mats: Dictionary, own := {}) -> void:
	for name: String in parts:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts[name])
		var o := MeshInstance3D.new()
		o.name = name
		o.mesh = mesh
		o.material_override = own.get(name, mats.get(name))
		# Only the hull, blue trim and glass throw a reflection in the water: the
		# white wheelhouse would smear into a pale plate behind the stern.
		if not name in ['hull', 'trim', 'glass']: o.layers = 2
		if name in ['glass', 'bulb']: o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The bulwark's moulded frames cast a many-lobed shadow across its own
		# inner sheet that reads as a leaf fluttering there; its softly shaped
		# foot and eave shading comes from the shader and the capping instead.
		if name == 'bulwark': o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(o)


## The finishes, by name.
static func finishes(world) -> Dictionary:
	# Where rain and rust have run down a wall for years: that of a concrete
	# one, whose marks the paint takes as shares of dirt.
	var stains: Dictionary = world.Fidelity.scan('concrete_wall_006')
	var skin := func(hex: String, more := {}) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/BoatSkin.gdshader')
		m.set_shader_parameter('paint', Color(hex))
		m.set_shader_parameter('floor_y', DECK)
		if not stains.is_empty(): m.set_shader_parameter('stains', stains.albedo)
		m.set_shader_parameter('mirror_level', 0.0)
		for k in more: m.set_shader_parameter(k, more[k])
		return m
	var deck := ShaderMaterial.new()
	deck.shader = load('res://maps/photoreal/BoatDeck.gdshader')
	var grit: Dictionary = world.Fidelity.scan('concrete_wall_007')
	if not grit.is_empty():
		deck.set_shader_parameter('scan', grit.albedo)
		deck.set_shader_parameter('scan_relief', grit.normal)
	# Before the stern rail, at the door, and along both side decks.
	deck.set_shader_parameter('worn', PackedVector4Array([Vector4(.5, 6.5, 1.1, .75), Vector4(.5, 5.1, .55, .6), Vector4(-1.86, 2.8, .22, 3.2), Vector4(1.86, 2.8, .22, 3.2)]))
	# What stands on the deck, and shuts the light out from under itself: its
	# middle and half its size across and along.
	deck.set_shader_parameter('stood', PackedVector4Array([Vector4(-1.50, 6.40, .35, .215), Vector4(1.86, 5.75, .10, .10), Vector4(-1.62, 5.30, .15, .21), Vector4(1.17, 4.86, .21, .10), Vector4(0, 2.7, 1.45, 1.9), Vector4(0, -5.45, .34, .20)]))
	var glass := ShaderMaterial.new()
	glass.shader = load('res://maps/photoreal/BoatGlass.gdshader')
	return {
		'hull': skin.call('b7b8b0', {'hull': 1.0, 'runs': .9, 'rust': .7, 'dirt': .7, 'gloss': .44, 'drips': 1.0, 'wear': .75}),
		'white': skin.call('b8b9b1', {'runs': 1.0, 'rust': .75, 'dirt': 1.0, 'drips': 2.0, 'wear': 1.0, 'gloss': .29}),
		'bulwark': skin.call('b1b2a9', {'runs': 1.0, 'rust': 1.0, 'dirt': 1.0, 'gloss': .40, 'drips': 1.0, 'inside': 1.0, 'wear': .85}),
		'inner': skin.call('b9b6a8', {'runs': .1, 'rust': 0.0, 'dirt': .5, 'gloss': .55}),
		'trim': skin.call('2f5b8c', {'runs': .5, 'rust': .12, 'gloss': .38, 'wear': .9}),
		'cap': skin.call('b0b1a9', {'runs': .2, 'rust': .3, 'dirt': 1.0, 'gloss': .55, 'wear': 1.1}),
		'winch': skin.call('3d5148', {'gloss': .46, 'runs': .4, 'rust': 1.0, 'dirt': .8, 'wear': 1.4}),
		'deck': deck,
		'steel': skin.call('a9aeb1', {'metal': .92, 'gloss': .34, 'runs': .1, 'rust': .32, 'dirt': .2}),
		'alloy': skin.call('8d9294', {'metal': .75, 'gloss': .48, 'runs': .3, 'rust': .2}),
		'rubber': skin.call('17181a', {'gloss': .82, 'runs': .35, 'rust': 0.0, 'dirt': .3}),
		'plastic': skin.call('24272a', {'gloss': .5, 'runs': .3, 'rust': 0.0}),
		'red': skin.call('a02a1e', {'gloss': .34, 'runs': .4, 'rust': .2}),
		'batten': skin.call('6b5a40', {'gloss': .85, 'rust': 0.0, 'dirt': .8, 'wear': 1.2}),
		'strap': skin.call('b0602a', {'gloss': .8, 'rust': 0.0, 'dirt': .8, 'wear': .6}),
		'brass': skin.call('8a6a34', {'metal': .8, 'gloss': .42, 'rust': .2}),
		'orange': skin.call('c4561c', {'gloss': .5, 'runs': .4, 'rust': 0.0}),
		'blue': skin.call('24578f', {'gloss': .36, 'runs': .35, 'rust': 0.0, 'dirt': .6}),
		'pale': skin.call('bfc3bf', {'gloss': .42, 'runs': .35, 'rust': 0.0, 'dirt': .8, 'wear': .8}),
		'rope': skin.call('b7b19a', {'rope': 1.0, 'runs': 0.0, 'rust': 0.0}),
		'line': skin.call('3f6d58', {'rope': 1.0, 'runs': 0.0, 'rust': 0.0}),
		'silicone': skin.call('5c5f5a', {'gloss': .58, 'runs': .15, 'rust': 0.0, 'dirt': .35, 'wear': .2}),
		'bulb': _bulb(),
		'glass': glass,
	}


static func _bulb() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/LampGlass.gdshader')
	m.set_shader_parameter('light', Color('ffd39a'))
	return m


func to(name: String) -> SurfaceTool:
	if not tools.has(name): tools[name] = Mesher.surface()
	return tools[name]


# --- The hull's lines ------------------------------------------------------------

static func beam(t: float) -> float:
	var s := clampf((t - .52) / .48, 0.0, 1.0)
	return HALF * (1.0 - pow(s, 2.15)) * (1.0 - .04 * (1.0 - t))


static func sheer(t: float) -> float:
	return DECK + .72 + .92 * pow(smoothstep(.42, 1.08, t), 1.7)


static func along(z: float) -> float:
	return (STERN - z) / (STERN - BOW)


## The starboard side at station t, v from the sheer (0) down to the keel (1).
static func side(t: float, v: float) -> Vector3:
	var f := smoothstep(.45, 1.0, t)
	var b := beam(t)
	var top := sheer(t)
	var line := [Vector2(b, top), Vector2(b * (.985 - .13 * f), top - .46), Vector2(b * lerpf(.95, .50, f), .12), Vector2(b * lerpf(.90, .34, f), -.34), Vector2(b * lerpf(.46, .14, f), -.70), Vector2(0, -.84 + .22 * f)]
	var s := clampf(v, 0.0, 1.0) * 5.0
	var i := mini(int(s), 4)
	var q: Vector2 = (line[i] as Vector2).cubic_interpolate(line[i + 1], line[maxi(i - 1, 0)], line[mini(i + 2, 5)], s - i)
	return Vector3(q.x, q.y, lerpf(STERN, BOW, t) + .46 * f * f * f * (top - q.y))


## Half the breadth where the hull meets the still waterline at `z`, with the
## rounded stern corner; the sea's foam and wet band follow this outline.
static func waterline_half(z: float) -> float:
	var t := clampf(along(z), 0.0, 1.0)
	var lo := 0.0
	var hi := 1.0
	for k in 22:
		var mid := (lo + hi) * .5
		if side(t, mid).y > 0.0: lo = mid
		else: hi = mid
	var best := side(t, hi).x
	var edge := best
	if z > STERN - corner:
		var run := z - (STERN - corner)
		edge = beam(0.0) - corner + sqrt(maxf(corner * corner - run * run, 0.0))
	return minf(best, edge)


## Where the side is `down` metres below the sheer.
static func girth(t: float, down: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for k in 14:
		var mid := (lo + hi) * .5
		if sheer(t) - side(t, mid).y < down: lo = mid
		else: hi = mid
	return lo


## The stations round the hull from the stem down the port side (-x), across
## the transom and up to the stem again: [side, t, corner's turn, across].
static func stations(steps := 58) -> Array:
	var out := []
	var last := corner / (STERN - BOW)
	for i in steps: out.append([-1.0, lerpf(1.0, last, i / float(steps - 1)), 0.0, 1.0])
	for k in range(1, 7): out.append([-1.0, 0.0, k / 6.0 * PI * .5, 1.0])
	for k in range(1, 12): out.append([-1.0 if k < 6 else 1.0, 0.0, PI * .5, absf(1.0 - k / 6.0)])
	for k in range(6, 0, -1): out.append([1.0, 0.0, k / 6.0 * PI * .5, 1.0])
	for i in range(steps - 1, -1, -1): out.append([1.0, lerpf(1.0, last, i / float(steps - 1)), 0.0, 1.0])
	return out


static func hull_point(st: Array, v: float) -> Vector3:
	if st[2] <= 0.0:
		var p := side(st[1], v)
		return Vector3(p.x * st[0], p.y, p.z - tuck * (sheer(st[1]) - p.y) * (1.0 - smoothstep(0.0, .20, st[1])))
	var base := side(0.0, v)
	var cut := corner * base.x / maxf(beam(0.0), .01)
	var flat: bool = st[2] > PI * .5 - .001
	return Vector3((base.x - cut * (1.0 - cos(st[2]))) * st[0] * (st[3] if flat else 1.0), base.y, STERN - corner + corner * sin(st[2]) - tuck * (sheer(0.0) - base.y) + (belly * (1.0 - st[3] * st[3]) if flat else 0.0))


## The sheer line as [point, outward way, t], set in from the edge by `inset`;
## `low` takes it down the side, 1 being the deck.
static func rim(inset: float, steps := 58, low := 0.0) -> Array:
	var st := stations(steps)
	var line := PackedVector3Array()
	for s: Array in st: line.append(hull_point(s, girth(s[1], low * (sheer(s[1]) - DECK)) if low > 0.0 else 0.0))
	var out := []
	for i in line.size():
		var way := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var n := Vector3(-way.z, 0, way.x).normalized()
		if n.dot(line[i] - Vector3(0, line[i].y, clampf(line[i].z, -6.0, 5.0))) < 0.0: n = -n
		var p := line[i] - n * inset
		if p.x * float(st[i][0]) < 0.012 and st[i][1] > .5: p.x = 0.012 * float(st[i][0])
		out.append([p, n, st[i][1]])
	return out


# --- Working the meshes ------------------------------------------------------------

## A smooth sheet over rows of points, its faces toward `out` (p -> a way).
## tints: a colour for every point, or empty.
static func sheet(tool: SurfaceTool, rows: Array, out: Callable, tints := []) -> void:
	var wide: int = rows[0].size()
	var normals := []
	for j in rows.size():
		var line := PackedVector3Array()
		for i in wide:
			var a: Vector3 = rows[j][mini(i + 1, wide - 1)] - rows[j][maxi(i - 1, 0)]
			var b: Vector3 = rows[mini(j + 1, rows.size() - 1)][i] - rows[maxi(j - 1, 0)][i]
			var n := a.cross(b)
			var want: Vector3 = out.call(rows[j][i])
			n = n.normalized() if n.length_squared() > 1e-14 else want.normalized()
			line.append(n if n.dot(want) >= 0.0 else -n)
		normals.append(line)
	for j in rows.size() - 1:
		for i in wide - 1:
			var c := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var a: Vector3 = rows[j][i]
			var turn: Vector3 = (rows[j][i + 1] - a).cross(rows[j + 1][i + 1] - a) + (rows[j + 1][i + 1] - a).cross(rows[j + 1][i] - a)
			var n: Vector3 = normals[j][i] + normals[j + 1][i + 1]
			for k: int in ([0, 1, 2, 0, 2, 3] if turn.dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]):
				var at: Vector2i = c[k]
				Mesher._vert(tool, rows[at.y][at.x], normals[at.y][at.x], Vector2(at.x * .1, at.y * .1), tints[at.y][at.x] if not tints.is_empty() else Color.WHITE)


## A section swept along a line of [point, outward way, t]: section points are
## (outward, up) metres, closed.
static func sweep(tool: SurfaceTool, line: Array, section: PackedVector2Array) -> void:
	var rows := []
	var mids := []
	for q: Array in line:
		var ring := PackedVector3Array()
		for k in section.size() + 1:
			var s := section[k % section.size()]
			ring.append(q[0] + q[1] * s.x + Vector3.UP * s.y)
		rows.append(ring)
		mids.append(q[0])
	# Away from the section's own middle.
	var normals := []
	for j in rows.size(): normals.append([])
	for j in rows.size() - 1:
		for i in section.size():
			var c := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var a: Vector3 = rows[j][i]
			var n: Vector3 = (rows[j][i + 1] - a).cross(rows[j + 1][i] - a)
			if n.length_squared() < 1e-16: continue
			n = n.normalized()
			var away: Vector3 = a - mids[j]
			var flip := n.dot(away) < 0.0
			for k: int in ([0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]):
				var at: Vector2i = c[k]
				var s := section[at.x % section.size()]
				var q: Array = line[at.y]
				Mesher._vert(tool, rows[at.y][at.x], (q[1] * s.x + Vector3.UP * s.y * 2.0).normalized(), Vector2(at.y * .1, at.x * .1))
	# Close both ends: a swept moulding or stringer meets its end as a rounded
	# or finished face, never as a cut-open tube over the water at the quarter.
	if line.size() < 2: return
	for end in 2:
		var j := 0 if end == 0 else line.size() - 1
		var axis: Vector3 = (line[1][0] - line[0][0]) if end == 0 else (line[-1][0] - line[-2][0])
		var cap_n: Vector3 = (-axis).normalized() if end == 0 else axis.normalized()
		var centre: Vector3 = line[j][0]
		for i in section.size():
			var a: Vector3 = rows[j][i]
			var b: Vector3 = rows[j][i + 1]
			var turn_n := (a - centre).cross(b - centre)
			for v: Vector3 in ([centre, a, b] if turn_n.dot(cap_n) >= 0.0 else [centre, b, a]):
				Mesher._vert(tool, v, cap_n, Vector2.ZERO)


static func oval(half: Vector2, round_ := 14, square := 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in round_:
		var a := TAU * (k + .5) / round_
		var c := cos(a)
		var s := sin(a)
		out.append(Vector2(signf(c) * pow(absf(c), square) * half.x, signf(s) * pow(absf(s), square) * half.y))
	return out


static func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uv_from := Vector2.ZERO, uv_to := Vector2.ONE) -> void:
	var at := [a, b, c, d]
	var uv := [uv_from, Vector2(uv_to.x, uv_from.y), uv_to, Vector2(uv_from.x, uv_to.y)]
	for k: int in ([0, 1, 2, 0, 2, 3] if (b - a).cross(c - a).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]): Mesher._vert(tool, at[k], n, uv[k])


## A flat wall with holes: `o` its lower corner, `u` and `v` along and up it,
## `n` outward. The wall is `thick`; its inside goes to `inside`.
func panel(name: String, inside: String, o: Vector3, u: Vector3, v: Vector3, size: Vector2, holes: Array, n: Vector3, thick := .045) -> void:
	var xs := [0.0, size.x]
	var ys := [0.0, size.y]
	for h: Rect2 in holes:
		xs.append_array([h.position.x, h.end.x])
		ys.append_array([h.position.y, h.end.y])
	xs.sort()
	ys.sort()
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			if xs[i + 1] - xs[i] < .001 or ys[j + 1] - ys[j] < .001: continue
			var mid := Vector2(xs[i] + xs[i + 1], ys[j] + ys[j + 1]) * .5
			var open := false
			for h: Rect2 in holes: open = open or h.has_point(mid)
			if open: continue
			var c := []
			for k: Vector2 in [Vector2(xs[i], ys[j]), Vector2(xs[i + 1], ys[j]), Vector2(xs[i + 1], ys[j + 1]), Vector2(xs[i], ys[j + 1])]: c.append(o + u * k.x + v * k.y)
			quad(to(name), c[0], c[1], c[2], c[3], n, Vector2(xs[i], ys[j]), Vector2(xs[i + 1], ys[j + 1]))
			quad(to(inside), c[0] - n * thick, c[1] - n * thick, c[2] - n * thick, c[3] - n * thick, -n)
	for h: Rect2 in holes:
		var c := []
		for k: Vector2 in [h.position, Vector2(h.end.x, h.position.y), h.end, Vector2(h.position.x, h.end.y)]: c.append(o + u * k.x + v * k.y)
		var middle: Vector3 = (c[0] + c[2]) * .5
		for k in 4:
			var a: Vector3 = c[k]
			var b: Vector3 = c[(k + 1) % 4]
			var way := middle - (a + b) * .5
			quad(to(name), a, b, b - n * thick, a - n * thick, (way - (b - a).normalized() * way.dot((b - a).normalized())).normalized())


## A rounded ring round an opening, in `name`, `r` thick, standing `off` out.
func frame(name: String, o: Vector3, u: Vector3, v: Vector3, hole: Rect2, n: Vector3, r: float, off: float, corner := .05, grow := 0.0) -> void:
	var path := PackedVector3Array()
	var box := hole.grow(grow)
	for k in 4:
		var mid := Vector2(box.end.x - corner if k in [0, 3] else box.position.x + corner, box.end.y - corner if k < 2 else box.position.y + corner)
		for s in 7:
			var a := (k + s / 6.0) * PI * .5
			var q := mid + Vector2(cos(a), sin(a)) * corner
			path.append(o + u * q.x + v * q.y + n * off)
	path.append(path[0])
	path.append(path[1])
	Mesher.rod(to(name), path, r, 8)


func pane(o: Vector3, u: Vector3, v: Vector3, hole: Rect2, n: Vector3) -> void:
	var c := []
	for k: Vector2 in [hole.position, Vector2(hole.end.x, hole.position.y), hole.end, Vector2(hole.position.x, hole.end.y)]: c.append(o + u * k.x + v * k.y - n * .02)
	quad(to('glass'), c[0], c[1], c[2], c[3], n)


func box(name: String, at: Vector3, size: Vector3, bevel := .012, turn := Basis.IDENTITY) -> void:
	var one := Mesher.surface()
	Mesher.box(one, Vector3.ZERO, size, bevel, 1.0, 2)
	to(name).append_from(one.commit(), 0, Transform3D(turn, at))


func rod(name: String, path: Array, r: float, sides := 12) -> void:
	Mesher.rod(to(name), PackedVector3Array(path), r, sides)
	# Closed at both ends, a little domed.
	for end in 2:
		var tip: Vector3 = path[0] if end == 0 else path[-1]
		var way := (tip - (path[1] if end == 0 else path[-2]) as Vector3).normalized()
		var u := way.cross(Vector3.UP if absf(way.y) < .92 else Vector3.BACK).normalized()
		var v := way.cross(u).normalized()
		for s in sides:
			var a := u * cos(TAU * s / sides) + v * sin(TAU * s / sides)
			var b := u * cos(TAU * (s + 1) / sides) + v * sin(TAU * (s + 1) / sides)
			for q: Array in [[tip + way * r * .25, way], [tip + b * r, (way + b * .5).normalized()], [tip + a * r, (way + a * .5).normalized()]]: Mesher._vert(to(name), q[0], q[1], Vector2.ZERO)


## A rotationally symmetric lathe whose normals are smoothed across the whole
## profile (sheet computes them from the surface), for lamp shades and domes
## seen close from above or below without banding.
func bell(name: String, center: Vector3, profile: Array, sides := 48) -> void:
	var rows := []
	for q: Vector2 in profile:
		var ring := PackedVector3Array()
		for k in sides + 1:
			var a := TAU * k / sides
			ring.append(center + Vector3(cos(a) * q.x, q.y, sin(a) * q.x))
		rows.append(ring)
	sheet(to(name), rows, func(p: Vector3) -> Vector3: return Vector3(p.x - center.x, p.y - center.y + .05, p.z - center.z))


func turned(name: String, at: Vector3, profile: Array, sides := 24, axis := Basis.IDENTITY) -> void:
	Mesher.lathe(to(name), at, PackedVector2Array(profile), sides, axis)


## Points along a smooth line through `knots`, `step` metres apart.
static func bent(knots: Array, step := .04) -> PackedVector3Array:
	var curve := Curve3D.new()
	curve.bake_interval = step
	for i in knots.size():
		var way: Vector3 = (knots[mini(i + 1, knots.size() - 1)] - knots[maxi(i - 1, 0)]) * .20
		curve.add_point(knots[i], -way, way)
	return curve.get_baked_points()


# --- Hull and deck ------------------------------------------------------------------

func _hull(full: bool) -> void:
	var steps := 58 if full else 26
	var down := 26 if full else 14
	var st := stations(steps)
	var rows := []
	var tints := []
	for j in down + 1:
		var row := PackedVector3Array()
		var tint := []
		for s: Array in st:
			var p := hull_point(s, j / float(down))
			row.append(p)
			tint.append(Color(clampf((sheer(s[1]) - p.y) / 2.5, 0.0, 1.0), 1, 1))
		rows.append(row)
		tints.append(tint)
	sheet(to('hull'), rows, func(p: Vector3) -> Vector3: return Vector3(p.x, minf(p.y, 0.0), p.z - clampf(p.z, -5.5, 6.5)), tints)
	# Inside the bulwark, coved into the deck.
	var inside := []
	var inside_tints := []
	var falls := []
	for k in 9: falls.append([WALL + .012 * k / 8.0, k / 8.0])
	for q: Array in falls:
		var row := PackedVector3Array()
		var tint := []
		for r: Array in rim(q[0], steps, minf(q[1], 1.0)):
			# The inner sheet ends just under the deck, straight into it: no
			# rounded cove lip showing above the floor to read as a loose rope
			# or seam lying along the bulwark foot. The deck reaches the wall so
			# the junction is a close seam with its shadow, not an open groove.
			var below := 0.014 if q[1] >= 1.0 else 0.0
			row.append(r[0] + Vector3.DOWN * below)
			tint.append(_under_cap(row[-1], r[2]))
		inside.append(row)
		inside_tints.append(tint)
	sheet(to('bulwark'), inside, func(p: Vector3) -> Vector3: return Vector3(-p.x, .25, clampf(p.z, -5.5, 6.5) - p.z), inside_tints)
	if full: _frames(steps)
	# The breasthook: where the two sides meet inside the stem.
	var post := []
	for k in 7:
		var low := k / 6.0
		var t := 1.0
		while t > .7 and side(t, girth(t, low * (sheer(t) - DECK - .02))).x < WALL + .035: t -= .002
		var p := side(t, girth(t, low * (sheer(t) - DECK - .02)))
		post.append(Vector3(0, p.y, p.z - .02))
	rod('bulwark', post, .055, 14)
	# The capping, and the rubbing strake below the band.
	sweep(to('cap'), rim(WALL * .5, steps), oval(Vector2(.098, .030), 14, .55))
	var strake := []
	for s: Array in st:
		var v := girth(s[1], .47)
		var p := hull_point(s, v)
		strake.append([p, Vector3(p.x, 0, p.z - clampf(p.z, -6.0, STERN - corner)).normalized() if s[2] <= 0.0 else Vector3(s[0] * cos(s[2]), 0, sin(s[2])), s[1]])
	for i in strake.size():
		if st[i][2] > 0.0: continue
		var way: Vector3 = strake[mini(i + 1, strake.size() - 1)][0] - strake[maxi(i - 1, 0)][0]
		var n := Vector3(-way.z, 0, way.x).normalized()
		strake[i][1] = n if n.x * float(st[i][0]) > 0.0 else -n
	sweep(to('rubber'), strake, oval(Vector2(.052, .048), 12, .8))
	# The deck, cambered to its gutters.
	var floor_rows := []
	var floor_tints := []
	for i in steps + 1:
		var t := lerpf(.985, (WALL + .035) / (STERN - BOW), i / float(steps))
		var brim := side(t, girth(t, sheer(t) - DECK))
		var edge := maxf(brim.x - WALL + .026, .012)
		var round_ := brim.z - (STERN - corner)
		if round_ > 0.0: edge = minf(edge, beam(0.0) - corner + sqrt(maxf(pow(corner - WALL + .026, 2.0) - round_ * round_, .0)))
		var row := PackedVector3Array()
		var tint := []
		for k in 17:
			var x := lerpf(-edge, edge, k / 16.0)
			var z := brim.z
			row.append(Vector3(x, DECK - .016 * pow(x / HALF, 2.0), z))
			tint.append(Color(clampf(minf(edge - absf(x) - .035, STERN - WALL - .07 - z), 0.0, 1.0), 1, 1))
		floor_rows.append(row)
		floor_tints.append(tint)
	sheet(to('deck'), floor_rows, func(_p: Vector3) -> Vector3: return Vector3.UP, floor_tints)
	# A continuous 2 cm half-round moulding along the wall's foot, half sunk into
	# the bulwark and the deck, closes the seam all the way round.
	var cove := []
	for r: Array in rim(WALL + .012, steps, 1.0):
		var out: Vector3 = r[1]
		cove.append([r[0] - out * .014 + Vector3.DOWN * .002, out, r[2]])
	sweep(to('bulwark'), cove, oval(Vector2(.020, .020), 12, .85))
	if not full: return
	# Freeing ports through the side at deck level: a drain hole outside, a
	# framed and barred slot inside.
	for z: float in [6.4, 4.9, 3.4, 1.9, .4, -1.1, -2.6]:
		for s: float in [-1.0, 1.0]:
			var t := along(z)
			var p := side(t, girth(t, sheer(t) - DECK - .035))
			var turn := Basis(Vector3.BACK, -PI * .5 * s)
			var at := Vector3(p.x * s, DECK + .035, z)
			turned('plastic', at, [Vector2(.0, .003), Vector2(.034, .003)], 18, turn)
			turned('alloy', at, [Vector2(.034, .000), Vector2(.035, .006), Vector2(.044, .007), Vector2(.048, .000)], 18, turn)
			# The ice box stands before this one.
			if s < 0.0 and z == 6.4: continue
			var foot := _inner(t, .055)
			var up := (_inner(t, .175) - foot).normalized()
			var fore := (_inner(t + .01, .055) - _inner(t - .01, .055)).normalized()
			up = (up - fore * up.dot(fore)).normalized()
			var face := Basis(fore, up, fore.cross(up))
			var middle := (foot + _inner(t, .175)) * .5
			if s < 0.0:
				middle.x = -middle.x
				fore.x = -fore.x
				up.x = -up.x
				face = Basis(fore, up, fore.cross(up))
			var in_ := face.z * (1.0 if face.z.x * s < 0.0 else -1.0)
			# The opening is a dark barred recess: the frame and backing, no
			# small free-standing bars or bolt heads to read as loose pieces.
			box('plastic', middle + in_ * .002, Vector3(.250, .092, .010), .004, face)
			for q: Array in [[Vector3(0, .055, 0), Vector3(.290, .020, .024)], [Vector3(0, -.055, 0), Vector3(.290, .020, .024)], [Vector3(.135, 0, 0), Vector3(.020, .095, .024)], [Vector3(-.135, 0, 0), Vector3(.020, .095, .024)]]: box('alloy', middle + face * q[0] + in_ * .006, q[1], .004, face)


## A point of the bulwark's inner face on the starboard side, `up` over the deck.
static func _inner(t: float, up: float) -> Vector3:
	var low := clampf((sheer(t) - DECK - up) / (sheer(t) - DECK - .045), 0.0, 1.0)
	var here := side(t, girth(t, sheer(t) - DECK - up))
	var way := side(t + .004, girth(t + .004, sheer(t + .004) - DECK - up)) - side(t - .004, girth(t - .004, sheer(t - .004) - DECK - up))
	return here - Vector3(-way.z, 0, way.x).normalized() * (WALL + .012 * low) * signf(-way.z)


## What one climbs back aboard by, over the stern of the older boats.
func _stern_ladder() -> void:
	var z := STERN + belly + .02
	for x: float in [.85, 1.17]:
		var shift := -belly * pow(x / (beam(0.0) - corner), 2.0)
		rod('steel', Array(bent([Vector3(x, 1.45, z + shift - .16), Vector3(x, 1.86, z + shift - .06), Vector3(x, 1.80, z + shift + .09), Vector3(x, 1.3, z + shift + .08), Vector3(x, .25, z + shift - .02)], .06)), .016, 8)
	for k in 5: rod('steel', [Vector3(.85, .40 + k * .25, z - .02 - .05 * (1.0 - k / 4.0)), Vector3(1.17, .40 + k * .25, z - .07 - .05 * (1.0 - k / 4.0))], .013, 8)
	for x: float in [-1.15]: turned('plastic', Vector3(x, .70, z - belly * pow(x / (beam(0.0) - corner), 2.0) - .13), [Vector2(.0, .03), Vector2(.050, .03), Vector2(.052, .055), Vector2(.068, .055), Vector2(.068, .0), Vector2(.0, .0)], 18, Basis(Vector3.RIGHT, PI * .5))


## Metres under the capping, as BoatSkin's `drips` reads them.
static func _under_cap(p: Vector3, t: float) -> Color:
	return Color(clampf((sheer(t) - p.y) / 2.5, 0.0, 1.0), 1, 1)


## What stiffens the bulwark: a stringer moulded in under the capping, and
## frames glassed over from there to the deck, a stride or so apart.
func _frames(steps: int) -> void:
	var beamed := []
	for r: Array in rim(WALL + .014, steps, .17): beamed.append(r)
	sweep(to('bulwark'), beamed, oval(Vector2(.026, .034), 12, .6))
	var levels := []
	for k in 9: levels.append(rim(WALL + .012 * k / 8.0, steps, maxf(k / 8.0, .05)))
	# How far along the rim each point of it stands.
	var run := PackedFloat32Array([0.0])
	for i in range(1, levels[0].size()): run.append(run[-1] + (levels[0][i][0] as Vector3).distance_to(levels[0][i - 1][0]))
	const FACE := [Vector2(-.070, -.004), Vector2(-.056, .004), Vector2(-.045, .018), Vector2(-.037, .031), Vector2(-.022, .038), Vector2(.022, .038), Vector2(.037, .031), Vector2(.045, .018), Vector2(.056, .004), Vector2(.070, -.004)]
	var due := 1.05
	var i := 0
	while due < run[-1] - 1.0:
		while run[i + 1] < due: i += 1
		var f := (due - run[i]) / maxf(run[i + 1] - run[i], .0001)
		due += 1.18
		var rows := []
		var tints := []
		for k in levels.size():
			var a: Array = levels[k][i]
			var b: Array = levels[k][i + 1]
			var at: Vector3 = (a[0] as Vector3).lerp(b[0], f)
			var out: Vector3 = (a[1] as Vector3).lerp(b[1], f).normalized()
			var side_way := Vector3(-out.z, 0, out.x)
			var row := PackedVector3Array()
			var tint := []
			# It spreads where it lands on the deck.
			var foot := 1.0 + .5 * smoothstep(.80, 1.0, k / 8.0)
			for q: Vector2 in FACE:
				row.append(at + side_way * q.x * foot - out * q.y * foot)
				tint.append(_under_cap(at, lerpf(a[2], b[2], f)))
			rows.append(row)
			tints.append(tint)
		var inward: Vector3 = -(levels[4][i][1] as Vector3)
		sheet(to('bulwark'), rows, func(_p: Vector3) -> Vector3: return inward, tints)
		# Its two fastenings, one under the capping and one on the foot, are what
		# the rust runs and the dirt start from.
		for kk: int in [1, 7]:
			var aa: Array = levels[kk][i]
			var bb: Array = levels[kk][i + 1]
			var bat: Vector3 = (aa[0] as Vector3).lerp(bb[0], f)
			var bout: Vector3 = ((aa[1] as Vector3).lerp(bb[1], f)).normalized()
			var bside := Vector3(-bout.z, 0, bout.x)
			var bfoot := 1.0 + .5 * smoothstep(.80, 1.0, kk / 8.0)
			var axis := Basis(bside, -bout, bside.cross(-bout)).orthonormalized()
			turned('alloy', bat - bout * (.038 * bfoot), [Vector2(.0, 0), Vector2(.009, 0), Vector2(.009, .0028), Vector2(.0062, .0058), Vector2(.0, .0064)], 8, axis)


func _rails(full: bool) -> void:
	var line := rim(WALL * .5, 58 if full else 26)
	var top := PackedVector3Array()
	var keep := []
	for q: Array in line:
		if q[2] > .965: continue
		top.append(q[0] + Vector3.UP * RAIL)
		keep.append(q)
	Mesher.rod(to('steel'), top, .019, 22 if full else 6)
	# It is closed round the stem by a pulpit.
	var a: Vector3 = top[0]
	var nose := bent([a, Vector3(a.x * .45, a.y + .06, BOW + .02), Vector3(0, a.y + .08, BOW - .16), Vector3(-a.x * .45, a.y + .06, BOW + .02), Vector3(-a.x, a.y, a.z)], .05)
	Mesher.rod(to('steel'), nose, .019, 12 if full else 6)
	var run := 0.0
	var last: Vector3 = keep[0][0]
	var due := .15
	for q: Array in keep:
		run += last.distance_to(q[0])
		last = q[0]
		if run < due: continue
		due = run + 1.02
		var p: Vector3 = q[0]
		rod('steel', [p + Vector3.UP * .02, p + Vector3.UP * RAIL], .016, 10)
		if full:
			turned('steel', p + Vector3.UP * .026, [Vector2(.044, 0), Vector2(.044, .006), Vector2(.030, .010), Vector2(.021, .022), Vector2(.017, .026)], 16)
			for k in 3:
				var way := Vector3(cos(k * TAU / 3.0 + 1.0), 0, sin(k * TAU / 3.0 + 1.0))
				turned('alloy', p + way * .034 + Vector3.UP * .031, [Vector2(.006, 0), Vector2(.006, .004), Vector2(.0, .005)], 6)


# --- The wheelhouse ------------------------------------------------------------------

## A wheelhouse wall laid in 3-4 overlapping sheets: each stands 1.5-4.5 mm
## proud of the next, so its joint is a shallow physical step edge and shadow,
## never a thin drawn seam line.
func stepped_wall(o: Vector3, u: Vector3, n: Vector3, holes: Array, spans: Array, height: float) -> void:
	var long: float = spans[-1][1]
	panel('white', 'inner', o, u, Vector3.UP, Vector2(long, height), holes, n)
	for q: Array in spans:
		var a: float = q[0]
		var b: float = q[1]
		var d: float = q[2]
		var hs := []
		for h: Rect2 in holes:
			if h.position.x >= a - .001 and h.end.x <= b + .001:
				hs.append(Rect2(h.position.x - a, h.position.y, h.size.x, h.size.y))
		panel('white', 'inner', o + u * a + n * d, u, Vector3.UP, Vector2(b - a, height), hs, n, d + .020)
		# Close each panel's top, foot and side edges back down to the sheet behind.
		var w := to('white')
		quad(w, o + u * a + Vector3.UP * height + n * d, o + u * b + Vector3.UP * height + n * d, o + u * b + Vector3.UP * height, o + u * a + Vector3.UP * height, Vector3.UP)
		quad(w, o + u * a + n * d, o + u * b + n * d, o + u * b, o + u * a, Vector3.DOWN)
		quad(w, o + u * a + n * d, o + u * a + Vector3.UP * height + n * d, o + u * a + Vector3.UP * height, o + u * a, -u)
		quad(w, o + u * b + n * d, o + u * b + Vector3.UP * height + n * d, o + u * b + Vector3.UP * height, o + u * b, u)


## How far the deepest sheet near `u` stands proud of the wall behind it.
static func span_offset(u: float, spans: Array) -> float:
	for q: Array in spans:
		if u >= float(q[0]) - .001 and u <= float(q[1]) + .001: return float(q[2])
	return float(spans[-1][2])


## How far a stripe riding on the proudest adjacent sheet stands at `u`.
static func trim_offset(u: float, spans: Array) -> float:
	var best := 0.0
	for q: Array in spans:
		if u >= float(q[0]) - .002 and u <= float(q[1]) + .002:
			best = maxf(best, float(q[2]))
	return best if best > 0.0 else float(spans[-1][2])


## The four small screws that fix a window frame at its rounded corners; the
## damp runs on the paint start from these real fastenings.
func wall_screw(o: Vector3, u: Vector3, v: Vector3, n: Vector3, h: Rect2, inset := .015) -> void:
	for sx: float in [h.position.x + inset, h.end.x - inset]:
		for sy: float in [h.position.y + inset, h.end.y - inset]:
			turned('alloy', o + u * sx + v * sy + n * .012, [Vector2(.0, 0), Vector2(.0072, 0), Vector2(.0072, .0028), Vector2(.0048, .0052), Vector2(.0, .0056)], 8, Basis(u, n, u.cross(n)).orthonormalized())


func _house(full: bool) -> void:
	var y := DECK
	var c := .09
	var wide := HOUSE_X * 2.0 - c * 2.0
	var long := HOUSE_AFT - HOUSE_FORE - c * 2.0
	var side_spans := [[0.0, .156, .0080], [.156, 1.376, .0022], [1.376, 2.596, .0060], [2.596, long, .0030]]
	var aft_spans := [[0.0, .066, .0070], [.066, 1.066, .0022], [1.066, 1.456, .0075], [1.456, wide, .0032]]
	# Sides.
	for s: float in [-1.0, 1.0]:
		var o := Vector3(HOUSE_X * s, y, HOUSE_AFT - c)
		var u := Vector3(0, 0, -1)
		var holes := [Rect2(.30, 1.24, 1.02, .66), Rect2(1.50, 1.24, 1.02, .66), Rect2(2.70, 1.24, .66, .66)]
		stepped_wall(o, u, Vector3(s, 0, 0), holes, side_spans, HOUSE_H)
		for h: Rect2 in holes:
			pane(o, u, Vector3.UP, h, Vector3(s, 0, 0))
			frame('rubber', o, u, Vector3.UP, h, Vector3(s, 0, 0), .013, .004, .06, .002)
			if full: frame('alloy', o, u, Vector3.UP, h, Vector3(s, 0, 0), .010, .004, .07, .020)
		if full:
			# The slider's middle bar, a rain gutter over the windows, a grab rail.
			box('alloy', o + u * .81 + Vector3(s * -.012, 1.57, 0), Vector3(.022, .66, .035), .004)
			box('alloy', o + u * 2.01 + Vector3(s * -.012, 1.57, 0), Vector3(.022, .66, .035), .004)
			rod('white', [o + u * .2 + Vector3(s * .012, 2.0, 0), o + u * 3.45 + Vector3(s * .012, 2.03, 0)], .012, 8)
			# The sheets meet as shallow panel steps (made above): the paint has
			# no glued-on vertical seam beads. Each window frame is screwed at its
			# four rounded corners.
			for h: Rect2 in holes:
				wall_screw(o, u, Vector3.UP, Vector3(s, 0, 0), h, .015)
			var bar := Vector3(HOUSE_X * s + s * .055, y + 1.08, 0)
			rod('steel', [bar + Vector3(0, 0, 1.2), bar + Vector3(0, 0, 4.25)], .014)
			for z: float in [1.3, 2.7, 4.15]: rod('steel', [bar + Vector3(-s * .06, 0, z), bar + Vector3(0, 0, z)], .011, 8)
			# The blue line along the side.
	# Aft wall: the door and its window, a small light beside it.
	var ao := Vector3(-HOUSE_X + c, y, HOUSE_AFT)
	var door := Rect2(1.52, .09, .74, 1.86)
	var light := Rect2(.18, 1.30, .60, .50)
	stepped_wall(ao, Vector3.RIGHT, Vector3.BACK, [door, light], aft_spans, HOUSE_H)
	pane(ao, Vector3.RIGHT, Vector3.UP, light, Vector3.BACK)
	frame('rubber', ao, Vector3.RIGHT, Vector3.UP, light, Vector3.BACK, .013, .004, .06)
	wall_screw(ao, Vector3.RIGHT, Vector3.UP, Vector3.BACK, light, .018)
	var leaf := ao + Vector3(door.position.x, door.position.y, -.022)
	var pane_hole := Rect2(.15, 1.02, .44, .62)
	panel('pale', 'inner', leaf, Vector3.RIGHT, Vector3.UP, door.size, [pane_hole], Vector3.BACK, .03)
	pane(leaf, Vector3.RIGHT, Vector3.UP, pane_hole, Vector3.BACK)
	frame('rubber', leaf, Vector3.RIGHT, Vector3.UP, pane_hole, Vector3.BACK, .012, .003, .06)
	frame('alloy', ao, Vector3.RIGHT, Vector3.UP, door, Vector3.BACK, .016, .002, .045, .010)
	if full:
		# Its sill, hinges, a lever handle and a hook to hold it open.
		box('steel', ao + Vector3(door.get_center().x, .085, .03), Vector3(.78, .014, .10), .004)
		for h: float in [.38, 1.02, 1.66]:
			rod('steel', [ao + Vector3(door.position.x + .004, h - .045, .014), ao + Vector3(door.position.x + .004, h + .045, .014)], .009, 10)
			box('steel', ao + Vector3(door.position.x - .035, h, .004), Vector3(.06, .07, .005), .002)
		var grip := leaf + Vector3(door.size.x - .07, .98, .0)
		turned('steel', grip, [Vector2(.026, 0), Vector2(.026, .006), Vector2(.012, .010), Vector2(.010, .040), Vector2(.0, .042)], 18, Basis(Vector3.RIGHT, PI * .5))
		rod('steel', Array(bent([grip + Vector3(0, 0, .036), grip + Vector3(-.05, .002, .038), grip + Vector3(-.105, -.006, .032)], .015)), .008, 10)
		box('plastic', grip + Vector3(0, -.10, .002), Vector3(.035, .075, .006), .003)
		# A pressed panel in the lower half of the leaf.
		frame('pale', leaf, Vector3.RIGHT, Vector3.UP, Rect2(.13, .14, .48, .72), Vector3.BACK, .009, -.002, .05)
	# Fore wall and its three screens.
	var fo := Vector3(-HOUSE_X + c, y, HOUSE_FORE)
	var screens := [Rect2(.06, 1.20, .78, .74), Rect2(.97, 1.20, .78, .74), Rect2(1.88, 1.20, .78, .74)]
	panel('white', 'inner', fo, Vector3.RIGHT, Vector3.UP, Vector2(wide, HOUSE_H), screens, Vector3.FORWARD)
	for h: Rect2 in screens:
		pane(fo, Vector3.RIGHT, Vector3.UP, h, Vector3.FORWARD)
		frame('rubber', fo, Vector3.RIGHT, Vector3.UP, h, Vector3.FORWARD, .014, .004, .06, .002)
		if full: rod('plastic', [fo + Vector3(h.position.x + .10, 1.22, -.02), fo + Vector3(h.position.x + .52, 1.62, -.025)], .006, 6)
	# Rounded corners.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var mid := Vector3(sx * (HOUSE_X - c), 0, (HOUSE_AFT - c) if sz > 0.0 else (HOUSE_FORE + c))
			var rows := []
			for h: float in [0.0, .3, .9, HOUSE_H]:
				var row := PackedVector3Array()
				for k in 9:
					var a := k / 8.0 * PI * .5
					row.append(mid + Vector3(sx * cos(a) * c, y + h, sz * sin(a) * c))
				rows.append(row)
			sheet(to('white'), rows, func(p: Vector3) -> Vector3: return Vector3(p.x - mid.x, 0, p.z - mid.z))
	# The blue line, along both sides and round the after corners to the door.
	# It rides on whichever sheet is proudest at each point, so no panel step
	# swallows and cuts the stripe.
	if full:
		for s: float in [-1.0, 1.0]:
			var line := []
			# Side wall, fore to aft, with a point at every sheet step so the
			# stripe always rides the proudest sheet under it.
			for uu: float in [long, 2.596, 1.376, .156, 0.0]:
				var zz := HOUSE_AFT - c - uu
				var ds := trim_offset(uu, side_spans)
				line.append([Vector3(HOUSE_X * s, y + .80, zz) + Vector3(s * ds, 0, 0), Vector3(s, 0, 0)])
			var d_cs := trim_offset(0.0, side_spans)
			var d_ca := trim_offset(wide if s > 0.0 else 0.0, aft_spans)
			for k in 9:
				var a := k / 8.0 * PI * .5
				var out := Vector3(s * cos(a), 0, sin(a))
				var dc := lerpf(d_cs, d_ca, k / 8.0)
				line.append([Vector3(s * (HOUSE_X - c), y + .80, HOUSE_AFT - c) + out * (c + dc), out])
			var xe := -HOUSE_X + c + (door.position.x - .035 if s < 0.0 else door.end.x + .035)
			var ue := xe + (HOUSE_X - c)
			var us: Array = [0.0 if s < 0.0 else wide]
			var u_start: float = us[0]
			for q: Array in aft_spans:
				for uu: float in [float(q[0]), float(q[1])]:
					var between: bool = (s < 0.0 and uu > u_start + .002 and uu < ue - .002) or (s > 0.0 and uu < u_start - .002 and uu > ue + .002)
					if between: us.append(uu)
			us.append(ue)
			us.sort()
			if s > 0.0: us.reverse()
			for uu: float in us:
				var xx := -HOUSE_X + c + uu
				var dd := trim_offset(uu, aft_spans)
				line.append([Vector3(xx, y + .80, HOUSE_AFT) + Vector3(0, 0, dd), Vector3.BACK])
			for k in line.size(): line[k].append(0.0)
			sweep(to('trim'), line, PackedVector2Array([Vector2(-.002, -.0275), Vector2(.0030, -.0265), Vector2(.0030, .0265), Vector2(-.002, .0275)]))
	# Inside: a floor, a ceiling, the console with its wheel and screens, a
	# chair and a bench, so that one looks into a room and not into a box.
	box('inner', Vector3(0, y + .03, 2.7), Vector3(2.8, .06, 3.7), .004)
	box('inner', Vector3(0, y + HOUSE_H - .02, 2.7), Vector3(2.8, .04, 3.7), .004)
	box('inner', Vector3(.35, y + .52, 1.16), Vector3(1.7, .96, .52), .05)
	box('plastic', Vector3(.35, y + 1.04, 1.12), Vector3(1.6, .10, .42), .03, Basis(Vector3.RIGHT, .28))
	if full:
		for x: float in [-.10, .34, .82]: box('plastic', Vector3(x, y + 1.24, 1.02), Vector3(.36, .26, .07), .015, Basis(Vector3.RIGHT, .16))
		var hub := Vector3(.35, y + .98, 1.50)
		var wheel := []
		for k in 26: wheel.append(hub + Basis(Vector3.RIGHT, -.9) * Vector3(cos(k * TAU / 24.0) * .21, 0, sin(k * TAU / 24.0) * .21))
		rod('plastic', wheel, .014, 8)
		for k in 3: rod('steel', [hub, hub + Basis(Vector3.RIGHT, -.9) * Vector3(cos(k * TAU / 3.0) * .21, 0, sin(k * TAU / 3.0) * .21)], .009, 6)
	box('plastic', Vector3(.35, y + .62, 2.15), Vector3(.50, .10, .48), .04)
	box('plastic', Vector3(.35, y + 1.02, 2.40), Vector3(.48, .66, .09), .04, Basis(Vector3.RIGHT, -.10))
	turned('steel', Vector3(.35, y + .06, 2.15), [Vector2(.17, 0), Vector2(.16, .03), Vector2(.045, .05), Vector2(.04, .52)], 16)
	box('blue', Vector3(-1.10, y + .34, 3.1), Vector3(.52, .56, 1.9), .04)
	box('plastic', Vector3(-1.10, y + .66, 3.1), Vector3(.54, .09, 1.92), .035)
	if full: _wall_gear()


## What hangs on the wheelhouse's after side.
func _wall_gear() -> void:
	var wall := Vector3(0, DECK, HOUSE_AFT)
	# A fire extinguisher in its bracket, mounted below the blue stripe so it
	# never hides and breaks the stripe behind it.
	var tank := wall + Vector3(-.02, .24, .085)
	turned('red', tank, [Vector2(.0, 0), Vector2(.058, .004), Vector2(.068, .018), Vector2(.068, .35), Vector2(.058, .395), Vector2(.026, .425), Vector2(.022, .44)], 26)
	turned('plastic', tank + Vector3(0, .44, 0), [Vector2(.022, 0), Vector2(.022, .035), Vector2(.0, .038)], 14)
	box('plastic', tank + Vector3(0, .492, .022), Vector3(.022, .012, .115), .005, Basis(Vector3.RIGHT, .22))
	box('plastic', tank + Vector3(0, .468, .025), Vector3(.022, .010, .105), .004)
	rod('plastic', Array(bent([tank + Vector3(.02, .45, 0), tank + Vector3(.085, .42, .02), tank + Vector3(.092, .24, .03), tank + Vector3(.080, .10, .035)], .02)), .009, 8)
	box('steel', tank + Vector3(0, .27, -.010), Vector3(.150, .024, .150), .006)
	box('steel', tank + Vector3(0, .16, -.076), Vector3(.05, .40, .008), .003)
	# The deck hose, coiled on its hook, and its tap.
	var hook := wall + Vector3(-1.06, .92, .06)
	var lead := [wall + Vector3(-1.32, .55, .085), wall + Vector3(-1.32, .50, .12), wall + Vector3(-1.27, .52, .13), wall + Vector3(-1.16, .56, .115), wall + Vector3(-1.03, .62, .098), hook + Vector3(-.02, -.21, .03), hook + Vector3(.09, -.145, .023), hook + Vector3(.166, -.078, .018)]
	var hose := lead.duplicate()
	for k in 26 * 5:
		var a := k * TAU / 26.0
		hose.append(hook + Vector3(cos(a) * (.185 + .012 * sin(k * .37)), sin(a) * (.225 + .010 * sin(k * .23)) - .06, .018 + .017 * float(k / 26) + .006 * sin(k * .9)))
	rod('blue', Array(bent(hose, .028)), .0125, 10)
	# The free end drops from the bottom of the coil separately, so the spline
	# never knots across the last loop and tears a jagged shard out of the hose.
	var last: Vector3 = hose[-1]
	var drop := [last, hook + Vector3(.198, -.225, .100), hook + Vector3(.190, -.46, .095), hook + Vector3(.172, -.72, .105), hook + Vector3(.185, -.885, .20), hook + Vector3(.30, -.905, .34), hook + Vector3(.47, -.905, .37), hook + Vector3(.62, -.905, .30)]
	rod('blue', Array(bent(drop, .03)), .0125, 10)
	# It ends in a brass nozzle on the deck, and starts at a collar on the tap.
	var end := hook + Vector3(.62, -.905, .30)
	var aim := Basis(Vector3.UP, -.44) * Basis(Vector3.BACK, -PI * .5)
	turned('brass', end, [Vector2(.0, -.02), Vector2(.0165, -.02), Vector2(.0165, .012), Vector2(.0145, .018), Vector2(.0175, .030), Vector2(.0175, .055), Vector2(.0110, .075), Vector2(.0085, .125), Vector2(.0100, .130), Vector2(.0060, .131), Vector2(.0, .110)], 16, aim)
	turned('brass', wall + Vector3(-1.32, .530, .085), [Vector2(.0, 0), Vector2(.0165, 0), Vector2(.0165, .030), Vector2(.0, .031)], 14)
	# A wall plate and a stout J-hook over the coil's top loop, so the hose
	# visibly hangs on it instead of floating against the wall.
	box('steel', wall + Vector3(-1.06, 1.10, .014), Vector3(.09, .12, .020), .005)
	rod('steel', Array(bent([wall + Vector3(-1.06, 1.14, .015), wall + Vector3(-1.06, 1.16, .08), wall + Vector3(-1.06, 1.125, .15), wall + Vector3(-1.06, 1.06, .175), wall + Vector3(-1.06, .995, .16)], .03)), .0075, 10)
	rod('steel', Array(bent([wall + Vector3(-1.24, .99, .025), wall + Vector3(-1.24, 1.005, .085), wall + Vector3(-1.06, 1.01, .115), wall + Vector3(-.88, 1.005, .085), wall + Vector3(-.88, .99, .025)], .045)), .0060, 8)
	rod('steel', [wall + Vector3(-1.32, .06, .03), wall + Vector3(-1.32, .52, .03), wall + Vector3(-1.32, .56, .07)], .013, 10)
	turned('red', wall + Vector3(-1.32, .57, .03), [Vector2(.004, 0), Vector2(.026, .003), Vector2(.026, .010), Vector2(.0, .012)], 12)
	# A socket box with its conduit up to the roof, and a flood lamp.
	box('pale', wall + Vector3(1.22, 1.32, .035), Vector3(.13, .19, .07), .012)
	rod('pale', [wall + Vector3(1.22, 1.41, .022), wall + Vector3(1.22, 2.18, .022)], .010, 8)
	for x: float in [-.62, 1.02]:
		box('plastic', wall + Vector3(x, 2.05, .09), Vector3(.21, .15, .075), .012, Basis(Vector3.RIGHT, -.5))
		box('pale', wall + Vector3(x, 2.034, .126), Vector3(.17, .11, .012), .004, Basis(Vector3.RIGHT, -.5))
		rod('plastic', [wall + Vector3(x, 2.15, .01), wall + Vector3(x, 2.10, .08)], .010, 6)
	# Grab rails either side of the door, a boat hook and a gaff laid up under the eave.
	for x: float in [.02 + .04, .98]:
		rod('steel', Array(bent([wall + Vector3(x, 1.02, .0), wall + Vector3(x, 1.04, .055), wall + Vector3(x, 1.30, .058), wall + Vector3(x, 1.56, .055), wall + Vector3(x, 1.58, .0)], .02)), .012, 10)


func _roof(full: bool) -> void:
	var y := DECK + HOUSE_H
	box('trim', Vector3(0, y + .045, 2.62), Vector3(3.22, .09, 4.44), .034)
	box('white', Vector3(0, y + .100, 2.62), Vector3(3.06, .030, 4.28), .012)
	y += .115
	# The upper helm's radar arch stands on the roof's aft edge, behind the
	# canopy and clear of the ladder opening: two legs and a top beam, with
	# the radar on its shelf, the crosstree and whips, the horn and the
	# steaming light above the canopy.
	var arch_z := 4.70
	var arch_y := 5.92
	for s: float in [-1.0, 1.0]:
		box('steel', Vector3(.56 * s, y + .008, arch_z), Vector3(.13, .016, .12), .006)
		rod('white', [Vector3(.56 * s, y, arch_z), Vector3(.50 * s, arch_y, arch_z)], .045, 14)
	rod('white', [Vector3(-.52, arch_y, arch_z), Vector3(.52, arch_y, arch_z)], .045, 14)
	box('white', Vector3(0, arch_y + .015, arch_z), Vector3(.50, .03, .56), .010)
	# The radar's dome, smooth all over.
	var dome := []
	for q: Vector2 in [Vector2(.14, 0), Vector2(.17, .022), Vector2(.27, .040), Vector2(.305, .060), Vector2(.312, .092), Vector2(.312, .130), Vector2(.306, .160), Vector2(.290, .188), Vector2(.262, .211), Vector2(.222, .229), Vector2(.170, .241), Vector2(.110, .249), Vector2(.050, .253), Vector2(.001, .254)]:
		var ring := PackedVector3Array()
		for k in 45: ring.append(Vector3(cos(k * TAU / 44.0) * q.x, arch_y + .03 + q.y, arch_z + sin(k * TAU / 44.0) * q.x))
		dome.append(ring)
	sheet(to('pale'), dome, func(p: Vector3) -> Vector3: return p - Vector3(0, arch_y + .135, arch_z))
	# The crosstree on two short posts above the dome, with the whip aerials
	# and the steaming light.
	var tree_y := arch_y + .34
	for s: float in [-1.0, 1.0]: rod('white', [Vector3(.45 * s, arch_y + .03, arch_z), Vector3(.45 * s, tree_y, arch_z)], .020, 10)
	rod('white', [Vector3(-.95, tree_y, arch_z), Vector3(.95, tree_y, arch_z)], .020, 12)
	turned('plastic', Vector3(0, tree_y + .02, arch_z), [Vector2(.040, 0), Vector2(.040, .02), Vector2(.032, .025), Vector2(.032, .095), Vector2(.040, .10), Vector2(.036, .12), Vector2(.0, .125)], 18)
	for q: Array in [[-.90, 2.6, .05], [-.70, 2.35, .06], [.70, 2.9, -.04], [.90, 1.9, -.03]]:
		var foot := Vector3(q[0], tree_y + .02, arch_z)
		turned('plastic', foot, [Vector2(.024, 0), Vector2(.024, .05), Vector2(.014, .07), Vector2(.012, .16)], 12)
		for k in 6:
			var ends := []
			for e: float in [k / 6.0, (k + .5) / 6.0, (k + 1.02) / 6.0]: ends.append(foot + Vector3(q[2] * e * e * 3.0, .12 + q[1] * e, .10 * e * e))
			rod('pale', ends, lerpf(.0085, .0026, k / 5.0), 8)
	# The horn on the arch's top beam.
	turned('pale', Vector3(-.32, arch_y + .045, arch_z), [Vector2(.05, 0), Vector2(.045, .02), Vector2(.02, .03), Vector2(.02, .13), Vector2(.085, .15), Vector2(.09, .175), Vector2(.075, .21), Vector2(.0, .225)], 24)
	# A life raft in its canister, strapped to its cradle on the forward roof
	# ahead of the console, lying across her and low enough not to block the view.
	var raft := Vector3(0, y + .328, .86)
	var lie := Basis(Vector3.BACK, -PI * .5)
	turned('pale', raft + Vector3(-.52, 0, 0), [Vector2(.0, 0), Vector2(.13, .006), Vector2(.205, .05), Vector2(.222, .10), Vector2(.222, .49), Vector2(.236, .495), Vector2(.236, .545), Vector2(.222, .55), Vector2(.222, .94), Vector2(.205, .99), Vector2(.13, 1.034), Vector2(.0, 1.04)], 34, lie)
	for x: float in [-.30, .30]:
		box('white', raft + Vector3(x, -.19, 0), Vector3(.06, .12, .44), .012)
		var strap := []
		for k in 21: strap.append(raft + Vector3(x, sin(PI * (k / 20.0)) * .228, cos(PI * (k / 20.0)) * .228))
		rod('plastic', strap, .009, 6)
	# The lamps that draw hairtail and squid at night, on a bar down each side.
	for s: float in [-1.0, 1.0]:
		var bar := Vector3(1.70 * s, y + .30, 0)
		rod('steel', [bar + Vector3(0, 0, .55), bar + Vector3(0, 0, 4.75)], .017, 10)
		for z: float in [.9, 2.7, 4.36]:
			# Each bracket: an arm off the upper helm's side rail and a strut up from the eave.
			rod('steel', [Vector3(1.39 * s, y + .46, z), bar + Vector3(0, 0, z)], .015, 8)
			rod('steel', [Vector3(1.47 * s, y - .02, z), bar + Vector3(0, -.01, z)], .015, 8)
			box('steel', Vector3(1.47 * s, y - .008, z), Vector3(.075, .010, .075), .003)
		for k in 5:
			var z := .92 + k * .86
			var at := bar + Vector3(0, 0, z)
			# A saddle bolted over the bar, its strap down to the shade, an enamel
			# shade, the porcelain socket, and in the clear glass the burner on its
			# two wires.
			turned('alloy', at + Vector3(0, 0, -.022), [Vector2(.0175, 0), Vector2(.026, 0), Vector2(.026, .044), Vector2(.0175, .044)], 16, Basis(Vector3.RIGHT, PI * .5))
			for side_ in [-1.0, 1.0]: box('alloy', at + Vector3(0, -.052, .024 * side_), Vector3(.024, .078, .004), .0015)
			turned('steel', at + Vector3(0, -.040, -.032), [Vector2(.0, 0), Vector2(.006, .001), Vector2(.006, .063), Vector2(.0, .064)], 6, Basis(Vector3.RIGHT, PI * .5))
			turned('pale', at + Vector3(0, -.120, 0), [Vector2(.112, -.030), Vector2(.114, -.027), Vector2(.092, .004), Vector2(.052, .022), Vector2(.034, .026), Vector2(.034, .036), Vector2(.0, .037)], 28)
			turned('pale', at + Vector3(0, -.120, 0), [Vector2(.032, .015), Vector2(.050, .018), Vector2(.090, .001), Vector2(.112, -.030)], 28)
			turned('pale', at + Vector3(0, -.178, 0), [Vector2(.0, 0), Vector2(.026, .0), Vector2(.031, .008), Vector2(.031, .046), Vector2(.026, .072), Vector2(.0, .074)], 18)
			turned('alloy', at + Vector3(0, -.196, 0), [Vector2(.0, 0), Vector2(.021, .0), Vector2(.022, .006), Vector2(.020, .012), Vector2(.022, .018), Vector2(.0, .019)], 16)
			turned('bulb', at + Vector3(0, -.418, 0), [Vector2(.0, 0), Vector2(.020, .002), Vector2(.044, .014), Vector2(.061, .040), Vector2(.066, .076), Vector2(.062, .116), Vector2(.046, .158), Vector2(.029, .190), Vector2(.022, .222), Vector2(.0, .223)], 26)
			turned('pale', at + Vector3(0, -.366, 0), [Vector2(.0, 0), Vector2(.006, .002), Vector2(.012, .012), Vector2(.013, .062), Vector2(.006, .074), Vector2(.0, .076)], 12)
			rod('steel', [at + Vector3(.011, -.200, 0), at + Vector3(.022, -.262, 0), at + Vector3(.022, -.360, 0), at + Vector3(.0, -.370, 0)], .0016, 5)
			rod('steel', [at + Vector3(-.009, -.200, 0), at + Vector3(.0, -.288, 0)], .0016, 5)
			if full:
				# Its lead comes out of the shade and joins the loom on the bar.
				rod('plastic', Array(bent([at + Vector3(-.018 * s, -.088, 0), at + Vector3(-.052 * s, -.070, .05), at + Vector3(-.048 * s, -.020, .11), at + Vector3(-.022 * s, .004, .17)], .03)), .0065, 6)
		if full:
			var loom := []
			for k in 27: loom.append(bar + Vector3(-.020 * s, -.012 - (.022 * absf(sin(k * PI / 3.0)) if k > 0 and k < 26 else 0.0), .62 + k * .155))
			rod('plastic', Array(bent(loom, .06)), .011, 7)
			for k in 7: turned('alloy', bar + Vector3(-.010 * s, -.006, .72 + k * .62), [Vector2(.024, 0), Vector2(.031, 0), Vector2(.031, .010), Vector2(.024, .010)], 14, Basis(Vector3.RIGHT, PI * .5))
	if full:
		# Cable from the lamps along the roof edge and across to the radar arch.
		for s: float in [-1.0, 1.0]: rod('plastic', Array(bent([Vector3(1.70 * s, y + .31, 2.7), Vector3(1.50 * s, y + .06, 2.72), Vector3(1.48 * s, y + .03, 3.2), Vector3(1.48 * s, y + .03, 4.2), Vector3(1.48 * s, y + .03, arch_z), Vector3(1.30 * s, y + .09, arch_z + .02), Vector3(.62 * s, y + .09, arch_z + .02), Vector3(.55 * s, y + .30, arch_z)], .04)), .009, 6)


# --- On deck ---------------------------------------------------------------------

func _deck_gear() -> void:
	# Rod holders, leaning out: four along the stern and three down each
	# quarter. Each stands in a socket bolted to the capping and is clamped to
	# the rail where it passes it.
	for h: Transform3D in holders():
		var foot := -(RAIL - .040) / h.basis.y.y
		turned('steel', h.origin, [Vector2(.0205, foot), Vector2(.0215, foot), Vector2(.0215, .125), Vector2(.026, .135), Vector2(.0275, .145), Vector2(.025, .152), Vector2(.0195, .148), Vector2(.0195, foot + .01)], 22, h.basis)
		turned('rubber', h.origin, [Vector2(.024, .128), Vector2(.030, .135), Vector2(.031, .150), Vector2(.022, .158)], 20, h.basis)
		# The socket: a sleeve round the tube's foot on a plain plate. No loose
		# bolt heads to read as debris from above.
		var stand := h.origin + h.basis.y * foot
		var level := Basis(Vector3(h.basis.z.x, 0, h.basis.z.z).normalized().cross(Vector3.UP) * -1.0, Vector3.UP, Vector3(h.basis.z.x, 0, h.basis.z.z).normalized())
		turned('steel', stand, [Vector2(.0220, -.012), Vector2(.0275, -.012), Vector2(.0265, .040), Vector2(.0245, .045), Vector2(.0215, .045)], 22, h.basis)
		box('steel', Vector3(stand.x, stand.y - .007, stand.z), Vector3(.105, .009, .078), .0035, level)
		# The clamp: a collar on the tube, a collar on the rail, a block between.
		turned('alloy', h.origin, [Vector2(.0215, -.022), Vector2(.0275, -.022), Vector2(.0285, -.016), Vector2(.0285, .016), Vector2(.0275, .022), Vector2(.0215, .022)], 22, h.basis)
		var rail := h.origin + level.z * OFF_RAIL
		turned('alloy', rail, [Vector2(.0190, -.026), Vector2(.0245, -.026), Vector2(.0255, -.020), Vector2(.0255, .020), Vector2(.0245, .026), Vector2(.0190, .026)], 20, Basis(level.y, level.x, -level.z))
		box('alloy', h.origin + level.z * OFF_RAIL * .5, Vector3(.034, .036, .018), .004, level)
	# Cleats on the cap.
	for q: Array in [[6.75, -1], [6.75, 1], [-3.9, -1], [-3.9, 1]]:
		var t := along(q[0])
		var at := Vector3((beam(t) - WALL * .5) * q[1], sheer(t) + .028, q[0])
		for dz: float in [-.045, .045]: turned('steel', at + Vector3(0, 0, dz), [Vector2(.024, 0), Vector2(.015, .012), Vector2(.013, .05)], 12)
		rod('steel', Array(bent([at + Vector3(0, .040, -.13), at + Vector3(0, .055, -.06), at + Vector3(0, .058, 0), at + Vector3(0, .055, .06), at + Vector3(0, .040, .13)], .02)), .012, 10)
	# Hatches over the fish holds: coaming, lid, hinges, sunk ring pulls.
	for z: float in [-1.35, -2.95]:
		box('white', Vector3(0, DECK + .012, z), Vector3(1.30, .055, 1.12), .018)
		box('pale', Vector3(0, DECK + .046, z), Vector3(1.20, .032, 1.02), .014)
		for x: float in [-.38, .38]:
			box('steel', Vector3(x, DECK + .058, z + .49), Vector3(.10, .012, .06), .003)
			var pull := []
			for k in 15: pull.append(Vector3(x + cos(k * TAU / 13.0) * .032, DECK + .066, z - .40 + sin(k * TAU / 13.0) * .032))
			rod('steel', pull, .0045, 6)
	# The stern's own hold: a coaming let into the deck, a rubber seal, and a
	# lid as thick as a hand, hinged aft, with two sunk ring pulls.
	var hold := Vector3(-.25, DECK, 5.55)
	for q: Array in [[Vector3(0, .008, .335), Vector3(.84, .044, .060)], [Vector3(0, .008, -.335), Vector3(.84, .044, .060)], [Vector3(.390, .008, 0), Vector3(.060, .044, .62)], [Vector3(-.390, .008, 0), Vector3(.060, .044, .62)]]: box('cap', hold + q[0], q[1], .010)
	box('rubber', hold + Vector3(0, .002, 0), Vector3(.74, .040, .63), .004)
	box('pale', hold + Vector3(0, .020, 0), Vector3(.700, .052, .590), .012)
	box('pale', hold + Vector3(0, .046, 0), Vector3(.560, .010, .440), .004)
	for x: float in [-.23, .23]:
		for z: float in [.262, .335]: box('steel', hold + Vector3(x, .046 if z < .3 else .031, z), Vector3(.085, .006, .052), .002)
		rod('steel', [hold + Vector3(x - .042, .049, .299), hold + Vector3(x + .042, .049, .299)], .0075, 10)
		turned('plastic', hold + Vector3(x, .0465, -.232), [Vector2(.040, 0), Vector2(.038, .003), Vector2(.030, .003), Vector2(.0, .0005)], 20)
		var pull := []
		for k in 18: pull.append(hold + Vector3(x + cos(k * TAU / 16.0) * .025, .051, -.232 + sin(k * TAU / 16.0) * .025))
		rod('steel', pull, .0042, 6)
	# The ice box, moulded, with a dished lid, latches, rope handles and a bung.
	var ice := Vector3(-1.50, DECK, 6.40)
	# On two battens so that the deck drains under it, and strapped to the wall.
	for z: float in [-.135, .135]: box('batten', ice + Vector3(0, -.004, z), Vector3(.80, .040, .060), .005)
	ice.y += .012
	for x: float in [-.20, .20]:
		var band := [ice + Vector3(x, .02, .222), ice + Vector3(x, .20, .222), ice + Vector3(x, .372, .224), ice + Vector3(x, .400, .240), ice + Vector3(x, .458, .234), ice + Vector3(x, .468, .168), ice + Vector3(x, .4685, -.168), ice + Vector3(x, .458, -.234), ice + Vector3(x, .372, -.226), ice + Vector3(x, .02, -.222)]
		for k in band.size() - 1:
			var a: Vector3 = band[k]
			var b: Vector3 = band[k + 1]
			var way := (b - a).normalized()
			box('strap', (a + b) * .5, Vector3(.034, .0035, a.distance_to(b) + .003), .001, Basis(Vector3.RIGHT, way.cross(Vector3.RIGHT).normalized(), way) if absf(way.x) < .5 else Basis.IDENTITY)
		box('alloy', ice + Vector3(x, .215, .229), Vector3(.050, .058, .012), .003)
	box('blue', ice + Vector3(0, .195, 0), Vector3(.70, .37, .43), .035)
	box('pale', ice + Vector3(0, .415, 0), Vector3(.73, .080, .46), .026)
	box('pale', ice + Vector3(0, .458, 0), Vector3(.60, .014, .33), .006)
	for x: float in [-.06, .06]:
		box('plastic', ice + Vector3(x, .345, .230), Vector3(.045, .115, .018), .007)
		box('plastic', ice + Vector3(x, .402, .240), Vector3(.050, .030, .016), .006)
	for s: float in [-1.0, 1.0]:
		box('blue', ice + Vector3(.36 * s, .30, 0), Vector3(.03, .05, .16), .012)
		rod('rope', Array(bent([ice + Vector3(.372 * s, .30, -.07), ice + Vector3(.392 * s, .23, -.06), ice + Vector3(.398 * s, .195, 0), ice + Vector3(.392 * s, .23, .06), ice + Vector3(.372 * s, .30, .07)], .04)), .008, 8)
	turned('plastic', ice + Vector3(.27, .06, .214), [Vector2(.024, 0), Vector2(.022, .014), Vector2(.0, .016)], 14, Basis(Vector3.RIGHT, PI * .5))
	# A pail with a hand line in it stands by the bulwark.
	var pail := Vector3(1.86, DECK, 5.75)
	turned('orange', pail, [Vector2(.0, .004), Vector2(.112, .004), Vector2(.118, .0), Vector2(.122, .012), Vector2(.148, .22), Vector2(.153, .225), Vector2(.151, .24), Vector2(.160, .30), Vector2(.169, .305), Vector2(.170, .318), Vector2(.160, .322), Vector2(.152, .30), Vector2(.118, .02), Vector2(.0, .02)], 34)
	var bail := []
	for k in 17: bail.append(pail + Vector3(0, .30, 0) + Basis(Vector3.RIGHT, 1.25) * Vector3(cos(PI * k / 16.0) * .166, sin(PI * k / 16.0) * .166, 0))
	rod('steel', bail, .0032, 6)
	# Mooring line flaked down in the quarter, its end made fast.
	# The mooring line is flaked down with both ends tucked under the coil: no
	# loose strand or cut end trails out on the deck.
	_coil('rope', Vector3(1.80, DECK + .012, 6.92), .15, 6, .0105, [], true)
	_coil('line', Vector3(-.72, DECK + .014, -4.75), .22, 5, .013, [Vector3(-.46, DECK + .030, -4.93), Vector3(-.34, DECK + .014, -4.98), Vector3(-.12, DECK + .013, -4.93), Vector3(.10, DECK + .013, -4.80), Vector3(.24, DECK + .013, -4.84), Vector3(.33, DECK + .013, -4.98)])
	# Its end is whipped, and lies where it was dropped.
	rod('rope', [Vector3(.312, DECK + .013, -4.952), Vector3(.332, DECK + .013, -4.984)], .0148, 12)
	# The windlass and bitts forward, and the anchor line over the stem roller.
	var bitt := Vector3(0, DECK, -5.45)
	var across := Basis(Vector3.BACK, -PI * .5)
	# Its bed: a plate on two bearers, bolted through.
	for z: float in [-.17, .17]: box('batten', bitt + Vector3(0, .018, z), Vector3(.86, .044, .085), .006)
	box('winch', bitt + Vector3(0, .046, 0), Vector3(.84, .014, .46), .004)
	for x: float in [-.38, -.12, .14, .38]:
		for z: float in [-.19, .19]:
			turned('steel', bitt + Vector3(x, .053, z), [Vector2(.015, 0), Vector2(.015, .003), Vector2(.0095, .003), Vector2(.0095, .012), Vector2(.0055, .012), Vector2(.0055, .020), Vector2(.0, .021)], 6)
	# Two cast cheeks, drawn in from the foot to the bearing, with a rib each.
	for x: float in [-.20, .20]:
		var cheek := PackedVector2Array([Vector2(-.17, .053), Vector2(.17, .053), Vector2(.17, .080), Vector2(.085, .250), Vector2(.078, .340), Vector2(.055, .390), Vector2(0, .410), Vector2(-.055, .390), Vector2(-.078, .340), Vector2(-.085, .250), Vector2(-.17, .080)])
		for face: float in [-1.0, 1.0]:
			for k in range(1, cheek.size() - 1):
				var tri := [cheek[0], cheek[k], cheek[k + 1]]
				if face > 0.0: tri.reverse()
				for q: Vector2 in tri: Mesher._vert(to('winch'), bitt + Vector3(x + .013 * face, q.y, q.x), Vector3(face, 0, 0), q)
		for k in cheek.size():
			var a := cheek[k]
			var b := cheek[(k + 1) % cheek.size()]
			var n := Vector3(0, -(b - a).x, (b - a).y).normalized()
			quad(to('winch'), bitt + Vector3(x - .013, a.y, a.x), bitt + Vector3(x + .013, a.y, a.x), bitt + Vector3(x + .013, b.y, b.x), bitt + Vector3(x - .013, b.y, b.x), n)
		turned('winch', bitt + Vector3(x - .032, .34, 0), [Vector2(.0, 0), Vector2(.046, .001), Vector2(.052, .008), Vector2(.052, .056), Vector2(.046, .063), Vector2(.0, .064)], 24, across)
		turned('brass', bitt + Vector3(x, .386, 0), [Vector2(.008, 0), Vector2(.008, .014), Vector2(.005, .017), Vector2(.0, .023)], 10)
	turned('steel', bitt + Vector3(-.30, .34, 0), [Vector2(.0, 0), Vector2(.020, .001), Vector2(.021, .72), Vector2(.0, .721)], 18, across)
	# The drum, its flanges, and the brake band round the inner one.
	turned('winch', bitt + Vector3(-.15, .34, 0), [Vector2(.0, 0), Vector2(.128, .001), Vector2(.132, .006), Vector2(.132, .016), Vector2(.126, .021), Vector2(.066, .026), Vector2(.058, .036), Vector2(.058, .264), Vector2(.066, .274), Vector2(.126, .279), Vector2(.132, .284), Vector2(.132, .294), Vector2(.128, .299), Vector2(.0, .300)], 34, across)
	turned('steel', bitt + Vector3(-.171, .34, 0), [Vector2(.119, 0), Vector2(.140, 0), Vector2(.140, .018), Vector2(.119, .018)], 34, across)
	# The warping head outboard, waisted, polished by rope.
	turned('steel', bitt + Vector3(.262, .34, 0), [Vector2(.0, 0), Vector2(.050, .0), Vector2(.076, .006), Vector2(.079, .014), Vector2(.066, .030), Vector2(.050, .055), Vector2(.045, .085), Vector2(.050, .115), Vector2(.068, .140), Vector2(.082, .152), Vector2(.082, .162), Vector2(.070, .168), Vector2(.026, .169), Vector2(.022, .176), Vector2(.0, .178)], 30, across)
	# The gear case on the other end, a flanged motor standing behind it.
	turned('winch', bitt + Vector3(-.395, .30, 0), [Vector2(.0, 0), Vector2(.120, .002), Vector2(.140, .014), Vector2(.140, .060), Vector2(.158, .062), Vector2(.158, .082), Vector2(.140, .084), Vector2(.140, .130), Vector2(.110, .148), Vector2(.0, .150)], 30, across)
	for k in 8: turned('steel', bitt + Vector3(-.336, .30 + cos(k * TAU / 8.0 + .2) * .149, sin(k * TAU / 8.0 + .2) * .149), [Vector2(.0, 0), Vector2(.0065, .0), Vector2(.0065, .031), Vector2(.0, .033)], 6, across)
	box('winch', bitt + Vector3(-.320, .125, 0), Vector3(.130, .15, .17), .012)
	var motor := Basis(Vector3.RIGHT, PI * .5)
	turned('winch', bitt + Vector3(-.320, .20, .120), [Vector2(.0, 0), Vector2(.088, .0), Vector2(.088, .014), Vector2(.072, .018), Vector2(.072, .205), Vector2(.080, .208), Vector2(.080, .245), Vector2(.066, .262), Vector2(.0, .264)], 26, motor)
	for k in 18: box('winch', bitt + Vector3(-.320 + cos(k * TAU / 18.0) * .076, .20 + sin(k * TAU / 18.0) * .076, .232), Vector3(.012, .0045, .170), .0015, Basis(Vector3.BACK, k * TAU / 18.0))
	box('plastic', bitt + Vector3(-.320, .292, .235), Vector3(.070, .045, .090), .008)
	rod('plastic', Array(bent([bitt + Vector3(-.320, .30, .270), bitt + Vector3(-.300, .30, .36), bitt + Vector3(-.28, .12, .42), bitt + Vector3(-.26, .012, .50), bitt + Vector3(-.20, .010, .74), bitt + Vector3(.02, .010, .92)], .04)), .010, 8)
	# The brake's screw and its handwheel.
	rod('steel', [bitt + Vector3(-.162, .43, .02), bitt + Vector3(-.162, .50, .20)], .009, 8)
	var wheel_at := bitt + Vector3(-.162, .505, .212)
	var tilt := Basis(Vector3.RIGHT, 1.20)
	var hoop := []
	for k in 27: hoop.append(wheel_at + tilt * Vector3(cos(k * TAU / 24.0) * .072, 0, sin(k * TAU / 24.0) * .072))
	rod('red', hoop, .0075, 8)
	for k in 3: rod('red', [wheel_at, wheel_at + tilt * Vector3(cos(k * TAU / 3.0) * .072, 0, sin(k * TAU / 3.0) * .072)], .005, 6)
	turned('steel', wheel_at - tilt.y * .012, [Vector2(.0, 0), Vector2(.014, .0), Vector2(.014, .022), Vector2(.0, .024)], 10, tilt)
	var wraps := []
	for k in 24 * 6: wraps.append(bitt + Vector3(-.10 + .20 * k / 144.0, .34 + cos(k * TAU / 24.0) * .078, sin(k * TAU / 24.0) * .078))
	var over := sheer(.985) + .09
	# Slack between the drum and the roller, it hangs in its own curve.
	var drum := bitt + Vector3(.10, .30, -.085)
	for k in range(1, 12):
		var u := k / 12.0
		wraps.append(drum.lerp(Vector3(0, over + .015, BOW - .06), u) + Vector3(.05 * sin(u * PI), -.92 * u * (1.0 - u), 0))
	# Over the stem roller the anchor line hangs slack, sags smoothly out from
	# the bow and dives cleanly under the surface; its end sits well below the
	# waterline but is kept out of the water's mirror by BoatSkin.
	wraps.append_array([Vector3(0, over + .015, BOW - .06), Vector3(0, over - .09, BOW - .24), Vector3(0, 1.22, BOW - .56), Vector3(0, .86, BOW - .90), Vector3(0, .58, BOW - 1.20), Vector3(0, .32, BOW - 1.46), Vector3(0, .10, BOW - 1.64), Vector3(0, -.24, BOW - 1.72), Vector3(0, -.66, BOW - 1.80), Vector3(0, -1.18, BOW - 1.86), Vector3(0, -1.70, BOW - 1.88)])
	rod('rope', Array(bent(wraps, .045)), .014, 12)
	for s: float in [-1.0, 1.0]: box('steel', Vector3(.055 * s, over - .02, BOW + .06), Vector3(.012, .13, .34), .004)
	turned('steel', Vector3(-.05, over - .02, BOW - .06), [Vector2(.036, 0), Vector2(.024, .03), Vector2(.022, .05), Vector2(.024, .07), Vector2(.036, .10)], 18, Basis(Vector3.BACK, -PI * .5))


## Where a holder is clamped: its tube up +Y, its clamp toward +Z (inboard).
static func holders() -> Array:
	var out := []
	var y := DECK + .72 + RAIL
	for x: float in [-1.78, -1.12, 1.18, 1.80]: out.append(Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -.13), Vector3(x, y, STERN - WALL * .5 + OFF_RAIL)))
	for s: float in [-1.0, 1.0]:
		for z: float in [6.1, 4.35, -.6]:
			out.append(Transform3D(Basis(Vector3.UP, -PI * .5 * s) * Basis(Vector3.RIGHT, -.13), Vector3((beam(along(z)) - WALL * .5 + OFF_RAIL) * s, sheer(along(z)) + RAIL, z)))
	return out


## Rope thrown down in a coil, its end optionally led away through `on`. Tuck
## starts the line beneath the first lay and drops the last lay's end into the
## coil under the lap above, so neither cut end shows.
func _coil(name: String, at: Vector3, r: float, turns: int, thick: float, on: Array, tuck := false) -> void:
	var path := []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 100.0) + 77
	for lap in turns:
		var wide := r * rng.randf_range(.82, 1.12)
		var off := Vector3(rng.randfn(0.0, .014), 0, rng.randfn(0.0, .014))
		for k in 20:
			var a := TAU * k / 20.0
			path.append(at + off + Vector3(cos(a) * wide, lap * thick * 1.15 + .004 * sin(a * 2.0 + lap), sin(a) * wide * .86))
	path.append_array(on)
	if tuck and path.size() > 21:
		# Begin directly under the first lay and let the top lay end by dropping
		# into the coil onto the lay below, its cap hidden inside that rope.
		var under_start: Vector3 = path[0] + Vector3(0, -thick * 0.78, 0)
		var under_end: Vector3 = path[path.size() - 21] + Vector3(0, -thick * 0.30, 0)
		path.insert(0, under_start)
		path.append(under_end)
	rod(name, Array(bent(path, .04)), thick, 10)
