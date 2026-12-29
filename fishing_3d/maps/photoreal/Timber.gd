extends RefCounted
## Built things in wood, stone and clay, each worked into one mesh per finish:
## bevelled boards and blocks, round poles that taper and bend, and the curved
## tiled roof and frame of a small Korean pavilion.

const Mesher := preload('res://assets/AquariumMeshes.gd')
const Fidelity := preload('res://maps/Fidelity.gd')


## A scan laid by the mesh's own metres, so its grain follows each board.
static func finish(scan: String, scale: float, tint: Color, rough := 1.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = Fidelity.scan_material(scan, scale, tint)
	if m == null:
		m = StandardMaterial3D.new()
		m.albedo_color = tint
		return m
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(scale, scale, scale)
	m.roughness = rough
	return m


static func put(world: Node3D, tool: SurfaceTool, mat: Material, at := Transform3D.IDENTITY, far := 0.0) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = Mesher.finish(tool)
	o.material_override = mat
	o.transform = at
	o.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	if far > 0.0: o.visibility_range_end = far
	world.add_child(o)
	return o


## A bevelled piece turned by `pose`.
static func piece(tool: SurfaceTool, pose: Transform3D, size: Vector3, bevel: float) -> void:
	var one := Held.new()
	one.arrays = _cut_box(size, bevel)
	tool.append_from(one, 0, pose)


## Arrays handed to SurfaceTool.append_from as they stand. A mesh made by the
## renderer has to be asked for them back, which waits.
class Held extends Mesh:
	var arrays: Array
	func _get_surface_count() -> int: return 1
	func _surface_get_arrays(_surface: int) -> Array: return arrays
	func _surface_get_primitive_type(_surface: int) -> int: return Mesh.PRIMITIVE_TRIANGLES


## Pieces already cut, by size and bevel: the same few come up over and over.
static var _cut := {}
static var _cut_lock := Mutex.new()


static func _cut_box(size: Vector3, bevel: float) -> Array:
	var key := [size, bevel]
	_cut_lock.lock()
	var found: Array = _cut.get(key, [])
	_cut_lock.unlock()
	if not found.is_empty(): return found
	var one := Mesher.surface()
	Mesher.box(one, Vector3.ZERO, size, bevel, 1.0, 2)
	found = one.commit_to_arrays()
	# As the renderer handed them back: it keeps a normal in two 16-bit numbers.
	var normals: PackedVector3Array = found[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		var packed := (normals[i].octahedron_encode() * 65535.0).floor()
		normals[i] = Vector3.octahedron_decode(packed / 65535.0)
	found[Mesh.ARRAY_NORMAL] = normals
	_cut_lock.lock()
	if _cut.size() >= 256: _cut.clear()
	_cut[key] = found
	_cut_lock.unlock()
	return found


## A pole along `path` as cut from a young tree: thicker at its foot, a little
## crooked, with knots; its ends sawn. U runs round it and V along, in metres.
static func pole(tool: SurfaceTool, path: PackedVector3Array, from: float, to: float, seed_value: int, sides := 12, crooked := .6) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = .9
	var rows := []
	var run := 0.0
	var steps := maxi(4, int(_long(path) / .12))
	var last := path[0]
	for i in steps + 1:
		var t := i / float(steps)
		var p := _along(path, t)
		var way := (_along(path, minf(t + .02, 1.0)) - _along(path, maxf(t - .02, 0.0))).normalized()
		var u := way.cross(Vector3.UP if absf(way.y) < .92 else Vector3.BACK).normalized()
		var v := way.cross(u).normalized()
		run += p.distance_to(last)
		last = p
		var r := lerpf(from, to, t) * (1.0 + noise.get_noise_1d(run * 2.0) * .12)
		p += (u * noise.get_noise_2d(run * .7, 9.0) + v * noise.get_noise_2d(run * .7, 40.0)) * from * crooked
		var ring := []
		for s in sides + 1:
			var a := TAU * s / sides
			var n := u * cos(a) + v * sin(a)
			var knot := 1.0 + maxf(0.0, noise.get_noise_3d(cos(a) * 1.4, sin(a) * 1.4, run * 2.6) - .3) * .5
			ring.append([p + n * r * knot, n, Vector2(a / TAU * TAU * from, run)])
		rows.append(ring)
	for i in rows.size() - 1:
		for s in sides:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var c: Array = rows[i + k.y][s + k.x]
				Mesher._vert(tool, c[0], c[1], c[2])
	for end in [0, rows.size() - 1]:
		var way: Vector3 = (rows[end][0][0] - rows[1 if end == 0 else end - 1][0][0]).normalized()
		var mid := Vector3.ZERO
		for s in sides: mid += rows[end][s][0] / sides
		for s in sides:
			var a: Vector3 = rows[end][s][0]
			var b: Vector3 = rows[end][s + 1][0]
			for p: Vector3 in ([mid, b, a] if end == 0 else [mid, a, b]): Mesher._vert(tool, p, way, Vector2(p.x - mid.x, p.z - mid.z + p.y - mid.y))


static func _long(path: PackedVector3Array) -> float:
	var long := 0.0
	for i in range(1, path.size()): long += path[i].distance_to(path[i - 1])
	return long


static func _along(path: PackedVector3Array, t: float) -> Vector3:
	var s := clampf(t, 0.0, 1.0) * (path.size() - 1)
	var i := mini(int(s), path.size() - 2)
	return path[i].lerp(path[i + 1], s - i)


## An outcrop of rock with a broad worn top to stand on: `size` is its full
## width, height and depth, `flat` how much of it is level.
static func outcrop(size: Vector3, seed_value: int, flat := .72) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = .55
	noise.fractal_octaves = 5
	const ROUND := 120
	const RINGS := 46
	var rows := []
	for j in RINGS + 1:
		var t := j / float(RINGS)
		var ring := []
		for i in ROUND + 1:
			var a := TAU * (i % ROUND) / ROUND
			var way := Vector3(cos(a), 0, sin(a))
			# Not round: broken off along a few joints, each its own way.
			var reach := 1.0
			for k in 7:
				var joint := TAU * (k + .4 * sin(k * 5.3 + seed_value)) / 7.0
				var c := cos(a - joint)
				if c > .2: reach = minf(reach, (.86 + .12 * sin(k * 9.1 + seed_value)) / c)
			var r: float
			var y: float
			if t < .45:
				r = reach * flat * t / .45
				y = 1.0
			else:
				# Down the side by ledges.
				var s := (t - .45) / .55
				var steps := s * 3.0 + noise.get_noise_2d(a * 1.2, 7.0) * .5
				var tread := (floorf(steps) + smoothstep(.55, 1.0, fposmod(steps, 1.0))) / 3.0
				y = 1.0 - clampf(lerpf(s, tread, .55), 0.0, 1.0) * 1.0
				r = reach * lerpf(flat, 1.12, pow(s, .8))
			var p := Vector3(way.x * r * size.x * .5, y * size.y, way.z * r * size.z * .5)
			var rough := noise.get_noise_3dv(p * 1.6)
			var fine := noise.get_noise_3dv(p * 6.0 + Vector3(40, 0, 0))
			var side := smoothstep(.40, .56, t)
			p += way * (rough * .30 + fine * .07) * side
			p.y += (rough * .05 + fine * .018) * (1.0 - side) + (rough * .16) * side
			ring.append(p)
		rows.append(ring)
	return skin(rows, true)


## One smooth sheet over a grid of points; `closed` when its columns meet.
static func skin(rows: Array, closed := false, turned := false) -> ArrayMesh:
	return _mesh(_skin_arrays(rows, closed, turned))


static func _skin_arrays(rows: Array, closed := false, turned := false) -> Array:
	var wide: int = rows[0].size()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in rows.size():
		for i in wide:
			points.append(rows[j][i])
			uvs.append(Vector2(i / float(wide - 1), j / float(rows.size() - 1)))
			var left: Vector3 = rows[j][(wide - 2 if i == 0 else i - 1) if closed else maxi(i - 1, 0)]
			var right: Vector3 = rows[j][(1 if i == wide - 1 else i + 1) if closed else mini(i + 1, wide - 1)]
			var n := (right - left).cross(rows[mini(j + 1, rows.size() - 1)][i] - rows[maxi(j - 1, 0)][i])
			if n.length_squared() < 1e-12: n = Vector3.UP
			normals.append(n.normalized())
	var up := 0.0
	for n in normals: up += n.y
	if (up < 0.0) != turned:
		for i in normals.size(): normals[i] = -normals[i]
	for j in rows.size() - 1:
		for i in wide - 1:
			var c := j * wide + i
			var a := points[c]
			var turn := (points[c + 1] - a).cross(points[c + wide + 1] - a) + (points[c + wide + 1] - a).cross(points[c + wide] - a)
			if turn.dot(normals[c] + normals[c + wide + 1]) < 0.0: indices.append_array([c, c + 1, c + wide + 1, c, c + wide + 1, c + wide])
			else: indices.append_array([c, c + wide + 1, c + 1, c, c + wide, c + wide + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## What Mesher.finish() draws, as arrays to keep.
static func done(tool: SurfaceTool) -> Array:
	tool.index()
	tool.generate_tangents()
	return tool.commit_to_arrays()


## A kept mesh stood in the place, as put() stands a new one.
static func stand(world: Node3D, arrays: Array, mat: Material, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = _mesh(arrays)
	o.material_override = mat
	o.transform = at
	o.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	world.add_child(o)
	return o


## A low wall or step of dressed stone: courses of blocks, each its own length,
## with worn edges and open joints. `size` is the whole, standing on `at`.
static func masonry(tool: SurfaceTool, at: Vector3, size: Vector3, course: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rows := maxi(1, roundi(size.y / course))
	var levels := [0.0]
	for j in rows: levels.append(levels[j] + rng.randf_range(.72, 1.28))
	for j in rows:
		var low: float = levels[j] / levels[rows] * size.y
		var tall: float = (levels[j + 1] - levels[j]) / levels[rows] * size.y
		for turn in 2:
			for side: float in [-1.0, 1.0]:
				var b := Basis(Vector3.UP, turn * PI * .5)
				var long := size.x if turn == 0 else size.z - .56
				var off := (size.z if turn == 0 else size.x) * .5 - .14
				var run := -long * .5
				while run < long * .5 - .02:
					var wide := minf(rng.randf_range(.30, .95), long * .5 - run)
					if long * .5 - run - wide < .25: wide = long * .5 - run
					var lean := Basis(Vector3.UP, rng.randfn(0.0, .008)) * Basis(Vector3.RIGHT, rng.randfn(0.0, .006))
					piece(tool, Transform3D(b * lean, at + b * Vector3(run + wide * .5, low + tall * .5, side * (off + rng.randfn(0.0, .016)))), Vector3(wide - .016, tall - .014, .28), rng.randf_range(.022, .05))
					run += wide
	# Paving on top.
	var x := -size.x * .5 + .28
	while x < size.x * .5 - .3:
		var wide := minf(rng.randf_range(.5, .8), size.x * .5 - .28 - x)
		var z := -size.z * .5 + .28
		while z < size.z * .5 - .3:
			var deep := minf(rng.randf_range(.6, 1.1), size.z * .5 - .28 - z)
			piece(tool, Transform3D(Basis(), at + Vector3(x + wide * .5, size.y - .06 + rng.randfn(0.0, .003), z + deep * .5)), Vector3(wide - .012, .12, deep - .012), .016)
			z += deep
		x += wide


# --- The pavilion ---------------------------------------------------------------

## Height of its roof over the eaves' middle, `u` along the eave from corner to
## corner (-1 to 1) and `v` down from the peak (0 to 1): hollow like a hung
## cloth, its corners lifted.
static func _roof(u: float, v: float, rise: float) -> float:
	return rise * pow(1.0 - v, 1.45) + .30 * pow(absf(u), 3.0) * v * v


## A square pavilion (사모정): four posts on footing stones, tie beams, rafters
## showing under deep eaves, a railing round a boarded floor, and a tiled roof
## with hip ridges and a finial. `floor_y` is the boards' top.
static func pavilion(world: Node3D, at: Vector3, floor_y: float, half: float, eave: float) -> void:
	var wood := finish('rough_wood', .55, Color('a5846a'), .9)
	var boards := finish('weathered_brown_planks', .5, Color('b29a84'), .85)
	var clay: Material = Fidelity.scan_material('seaside_rock', .8, Color('b9c4d0'))
	var stone: Material = Fidelity.scan_material('seaside_rock', .5, Color('ffffff'))
	var lining: Material = Fidelity.scan_material('weathered_brown_planks', .5, Color('8d7762'))
	var skins := {'wood': wood, 'boards': boards, 'clay': clay, 'stone': stone, 'lining': lining}
	var pose := Transform3D(Basis(), at)
	var y := floor_y - at.y
	for one: Array in world.keep('pavilion', func() -> Array: return _pavilion_shapes(y, half, eave)):
		stand(world, one[1], skins[one[0]], pose)


## Every mesh of the pavilion as [finish, arrays], in the order they stand.
static func _pavilion_shapes(y: float, half: float, eave: float) -> Array:
	var made := []
	var frame := Mesher.surface()
	var footing := Mesher.surface()
	const POST := 2.45
	for px: float in [-half, half]:
		for pz: float in [-half, half]:
			Mesher.lathe(footing, Vector3(px, y - .06, pz), PackedVector2Array([Vector2(.225, 0), Vector2(.222, .09), Vector2(.20, .125), Vector2(.14, .13)]), 24)
			pole(frame, PackedVector3Array([Vector3(px, y + .10, pz), Vector3(px, y + POST, pz)]), .150, .132, int(px * 7.0 + pz * 13.0) + 60, 28, .12)
			# The bracket under the beams' crossing.
			for turn in 2:
				var arm := Basis(Vector3.UP, turn * PI * .5)
				piece(frame, Transform3D(arm, Vector3(px, y + POST - .30, pz)), Vector3(.62, .13, .11), .025)
				piece(frame, Transform3D(arm, Vector3(px, y + POST - .17, pz)), Vector3(.86, .12, .11), .025)
	# Tie beams, the plate the rafters rest on, and crossing beams overhead.
	for side: float in [-1.0, 1.0]:
		for turn in 2:
			var b := Basis(Vector3.UP, turn * PI * .5)
			piece(frame, Transform3D(b, b * Vector3(0, y + POST - .42, side * half)), Vector3(half * 2.0, .20, .12), .02)
			Mesher.rod(frame, PackedVector3Array([b * Vector3(-half - .45, y + POST + .04, side * half), b * Vector3(half + .45, y + POST + .04, side * half)]), .10, 16)
			# Railing: a low seat rail on turned stiles, open at the steps.
			if turn == 1 and side < 0.0: continue
			piece(frame, Transform3D(b, b * Vector3(0, y + .44, side * (half + .05))), Vector3(half * 2.0 - .2, .055, .13), .018)
			piece(frame, Transform3D(b, b * Vector3(0, y + .13, side * (half + .05))), Vector3(half * 2.0 - .2, .05, .06), .012)
			for i in 11: piece(frame, Transform3D(b, b * Vector3(lerpf(-half + .28, half - .28, i / 10.0), y + .28, side * (half + .05))), Vector3(.042, .28, .042), .01)
	for d: float in [-.6, .6]: piece(frame, Transform3D(Basis(Vector3.UP, PI * .5), Vector3(d, y + POST + .18, 0)), Vector3(half * 2.0 + .3, .20, .15), .025)
	# Floor boards, each its own width and a hair out of line.
	var floor_tool := Mesher.surface()
	var x := -half - .12
	var k := 0
	while x < half + .1:
		var wide := .19 + .05 * sin(k * 2.7)
		piece(floor_tool, Transform3D(Basis(Vector3.UP, sin(k * 4.1) * .0016), Vector3(x + wide * .5, y - .022 + sin(k * 7.7) * .0025, 0)), Vector3(wide - .007, .045, half * 2.0 + .24), .006)
		x += wide
		k += 1
	# Rafters fanning to the corners, under the roof's own curve.
	const RISE := 1.75
	var base := y + POST + .22
	var rafters := Mesher.surface()
	for turn in 4:
		var b := Basis(Vector3.UP, turn * PI * .5)
		for i in 21:
			var beside := lerpf(-.93, .93, i / 20.0) * eave
			var path := PackedVector3Array()
			for step in 6:
				var z := lerpf(maxf(absf(beside) + .05, eave * .22), eave * .97, step / 5.0)
				path.append(b * Vector3(beside, base + _roof(beside / z, z / eave, RISE) - .145, z))
			Mesher.rod(rafters, path, .045, 10)
		# The hip rafter they die against.
		var hip_beam := PackedVector3Array()
		for step in 7:
			var z := lerpf(.12, 1.0, step / 6.0) * eave
			hip_beam.append(b * Vector3(z, base + _roof(1.0, z / eave, RISE) - .17, z))
		Mesher.rod(rafters, hip_beam, .075, 12)
	made.append(['wood', done(frame)])
	made.append(['wood', done(rafters)])
	made.append(['boards', done(floor_tool)])
	made.append(['stone', done(footing)])
	# The roof: rows of round tiles running down between hollow ones, in courses.
	for turn in 4:
		var b := Basis(Vector3.UP, turn * PI * .5)
		var top := []
		var under := []
		const DOWN := 66
		const ACROSS := 208
		for j in DOWN + 1:
			var v := lerpf(.02, 1.0, j / float(DOWN))
			var row := []
			for i in ACROSS + 1:
				var u := i / float(ACROSS) * 2.0 - 1.0
				var across := u * v * eave
				var rib := cos(across / .235 * TAU)
				var bump := .042 * sqrt(maxf(0.0, rib)) - .020 * maxf(0.0, -rib)
				var course := fposmod(v * eave * 1.18 / .27, 1.0)
				row.append(b * Vector3(across, base + _roof(u, v, RISE) + bump + course * .014, v * eave))
			top.append(row)
		for j in 13:
			var v := lerpf(.05, 1.0, j / 12.0)
			var row := []
			for i in 33:
				var u := i / 32.0 * 2.0 - 1.0
				row.append(b * Vector3(u * v * eave, base + _roof(u, v, RISE) - .085, v * eave))
			under.append(row)
		made.append(['clay', _skin_arrays(top)])
		made.append(['lining', _skin_arrays(under, false, true)])
	# Ends of the tiles along the eaves, the edge board, hips and finial.
	var clay_tool := Mesher.surface()
	var edge := Mesher.surface()
	for turn in 4:
		var b := Basis(Vector3.UP, turn * PI * .5)
		var i := -int(eave / .235)
		while i * .235 <= eave:
			var u := i * .235 / eave
			var end := b * Vector3(u * eave, base + _roof(u, 1.0, RISE) + .012, eave - .02)
			Mesher.lathe(clay_tool, end, PackedVector2Array([Vector2(.043, 0), Vector2(.044, .022), Vector2(.038, .030), Vector2(.030, .024), Vector2(.012, .028), Vector2(.001, .028)]), 14, b * Basis(Vector3.RIGHT, PI * .5))
			i += 1
		var lip := PackedVector3Array()
		var hip := []
		for s in 25:
			var u := s / 24.0 * 2.0 - 1.0
			lip.append(b * Vector3(u * eave * .985, base + _roof(u, 1.0, RISE) - .06, eave * .985))
			hip.append(b * Vector3(s / 24.0 * eave * 1.01, base + _roof(1.0, s / 24.0, RISE), s / 24.0 * eave * 1.01))
		Mesher.rod(edge, lip, .042, 8)
		# A hip ridge: flat tiles stacked and a round one along the top.
		var way := b * Vector3(1, 0, -1).normalized()
		var ridge := []
		for p: Vector3 in hip:
			var profile := []
			for q: Vector2 in [Vector2(-.12, -.03), Vector2(-.115, .05), Vector2(-.09, .055), Vector2(-.088, .10), Vector2(-.066, .105), Vector2(-.055, .15), Vector2(0, .172), Vector2(.055, .15), Vector2(.066, .105), Vector2(.088, .10), Vector2(.09, .055), Vector2(.115, .05), Vector2(.12, -.03)]:
				profile.append(p + way * q.x + Vector3.UP * q.y)
			ridge.append(profile)
		made.append(['clay', _skin_arrays(ridge)])
		# Its end is closed with an upright tile.
		piece(clay_tool, Transform3D(b * Basis(Vector3.UP, PI * .25), hip[24] + Vector3.UP * .06), Vector3(.24, .24, .035), .015)
	Mesher.lathe(clay_tool, Vector3(0, base + RISE - .06, 0), PackedVector2Array([Vector2(.34, 0), Vector2(.33, .10), Vector2(.22, .16), Vector2(.15, .22), Vector2(.20, .30), Vector2(.235, .40), Vector2(.20, .50), Vector2(.10, .57), Vector2(.085, .62), Vector2(.12, .68), Vector2(.105, .76), Vector2(.03, .84), Vector2(.001, .86)]), 28)
	made.append(['clay', done(clay_tool)])
	made.append(['wood', done(edge)])
	return made
