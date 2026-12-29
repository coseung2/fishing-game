extends RefCounted
## The boto, the Amazon's pink river dolphin, as one mesh: a slender beak with
## its mouth line, the round melon, the neck's crease, a low long ridge along
## the back, paddle flippers and flukes. Head at z 0, tail toward +z; COLOR.r
## is how far up the back a point lies, COLOR.b marks the fins. The skin and
## the rolling swim are AmazonBoto.gdshader's.

## Beak tip to the flukes' tips.
const LONG := 2.41
const SIDES := 28
## z, half width, height above and below the middle line, the middle line.
const BODY := [
	[.00, .007, .006, .007, -.047], [.04, .020, .016, .019, -.045], [.18, .027, .024, .030, -.038],
	[.32, .037, .033, .043, -.030], [.39, .062, .062, .058, -.022], [.45, .104, .136, .080, -.006],
	[.54, .137, .172, .108, 0.0], [.65, .151, .163, .128, 0.0], [.745, .142, .146, .128, 0.0],
	[.83, .168, .172, .152, 0.0], [1.02, .196, .196, .176, 0.0], [1.22, .190, .194, .170, 0.0],
	[1.45, .160, .174, .146, .004], [1.68, .110, .134, .110, .010], [1.90, .068, .090, .074, .016],
	[2.06, .042, .058, .046, .020], [2.18, .034, .034, .030, .022], [2.30, .016, .010, .010, .022]]

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh != null: return _mesh
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	_hull(points, colours, indices)
	for side: float in [-1.0, 1.0]: _flipper(points, colours, indices, side)
	_flukes(points, colours, indices)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, indices.size(), 3):
		var a: Vector3 = points[indices[i]]
		# Godot's front faces run clockwise.
		var n: Vector3 = (points[indices[i + 2]] - a).cross(points[indices[i + 1]] - a)
		for k in 3: normals[indices[i + k]] += n
	for i in normals.size(): normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh


## Loops of `around` points joined in order; each is closed on itself. The
## loops' first and last close over their middles.
static func _skin(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, loops: Array) -> void:
	var first := points.size()
	var around: int = loops[0].size()
	for loop: Array in loops:
		for v: Array in loop:
			points.append(v[0])
			colours.append(v[1])
	for j in loops.size() - 1:
		var mid := Vector3.ZERO
		for v: Array in loops[j]: mid += v[0] / around
		for v: Array in loops[j + 1]: mid += v[0] / around
		mid *= .5
		for i in around:
			var a := first + j * around + i
			var b := first + j * around + (i + 1) % around
			var c := b + around
			var d := a + around
			_face(points, indices, a, b, c, mid)
			_face(points, indices, a, c, d, mid)
	for end: int in [0, loops.size() - 1]:
		var centre := Vector3.ZERO
		var tint := Color.BLACK
		for v: Array in loops[end]:
			centre += v[0] / around
			tint += v[1] / around
		var inner := Vector3.ZERO
		for v: Array in loops[1 if end == 0 else end - 1]: inner += v[0] / around
		var hub := points.size()
		points.append(centre)
		colours.append(tint)
		for i in around:
			_face(points, indices, hub, first + end * around + i, first + end * around + (i + 1) % around, inner)


## A triangle wound to face away from `inside`.
static func _face(points: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int, inside: Vector3) -> void:
	var front: Vector3 = (points[c] - points[a]).cross(points[b] - points[a])
	var out: Vector3 = (points[a] + points[b] + points[c]) / 3.0 - inside
	if front.dot(out) < 0.0:
		indices.append_array([a, c, b])
	else:
		indices.append_array([a, b, c])


static func _hull(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array) -> void:
	var loops := []
	for k in BODY.size() - 1:
		var steps := maxi(1, ceili((BODY[k + 1][0] - BODY[k][0]) / .042))
		for j in steps:
			loops.append(_loop(_at(k, j / float(steps))))
	loops.append(_loop(_at(BODY.size() - 2, 1.0)))
	_skin(points, colours, indices, loops)


## The body's section between stations k and k+1, eased through its neighbours.
static func _at(k: int, t: float) -> Array:
	var a: Array = BODY[maxi(k - 1, 0)]
	var b: Array = BODY[k]
	var c: Array = BODY[k + 1]
	var d: Array = BODY[mini(k + 2, BODY.size() - 1)]
	var out := [lerpf(b[0], c[0], t)]
	for i in range(1, 5):
		var eased := cubic_interpolate(float(b[i]), float(c[i]), float(a[i]), float(d[i]), t)
		out.append(maxf(eased, .004) if i < 4 else eased)
	return out


static func _loop(s: Array) -> Array:
	var z: float = s[0]
	var out := []
	for i in SIDES:
		var a := TAU * i / SIDES
		var up := sin(a)
		var p := Vector3(cos(a) * float(s[1]), float(s[4]) + up * float(s[2] if up > 0.0 else s[3]), z)
		# The low long ridge that does a dolphin's fin.
		p.y += .066 * exp(-pow((z - 1.36) / .27, 2.0)) * exp(-pow(angle_difference(a, PI * .5) / .2, 2.0))
		# The mouth, a groove along each side of the beak; the neck's crease.
		var lip := exp(-pow(minf(absf(angle_difference(a, -.3)), absf(angle_difference(a, PI + .3))) / .16, 2.0))
		var pinch := 1.0 - .24 * lip * (1.0 - smoothstep(.34, .42, z)) - .055 * exp(-pow((z - .755) / .022, 2.0))
		p.x *= pinch
		p.y = float(s[4]) + (p.y - float(s[4])) * pinch
		out.append([p, Color(clampf(.5 + .62 * up, 0.0, 1.0), 0, 0)])
	return out


## A flat blade through `cuts` of [leading point, trailing point, half
## thickness], thickness along `thick`.
static func _blade(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, cuts: Array, thick: Vector3, up: float) -> void:
	var loops := []
	for cut: Array in cuts:
		var lead: Vector3 = cut[0]
		var trail: Vector3 = cut[1]
		var loop := []
		for i in 14:
			var a := TAU * i / 14.0
			# Blunt before, thin behind.
			var along := .5 - .5 * cos(a)
			var swell: float = sin(a) * float(cut[2]) * (1.25 - along * .8)
			loop.append([lead.lerp(trail, along) + thick * swell, Color(up, 0, 1)])
		loops.append(loop)
	_skin(points, colours, indices, loops)


static func _flipper(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, side: float) -> void:
	var root := Vector3(side * .118, -.088, .75)
	var out := Vector3(side * .84, -.5, .2).normalized()
	var thick := out.cross(Vector3.BACK).normalized()
	var cuts := []
	for c: Array in [[0.0, 0.0, .17, .030], [.07, .006, .21, .024], [.15, .032, .245, .019], [.23, .075, .268, .015],
			[.30, .135, .272, .011], [.345, .195, .265, .007], [.362, .236, .255, .003]]:
		var at: Vector3 = root + out * float(c[0])
		cuts.append([at + Vector3(0, 0, c[1]), at + Vector3(0, 0, c[2]), c[3]])
	_blade(points, colours, indices, cuts, thick, .55)


static func _flukes(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array) -> void:
	var cuts := []
	# x, leading z, trailing z, half thickness: notched behind, tips swept back.
	for c: Array in [[.34, 2.405, 2.41, .002], [.29, 2.33, 2.41, .006], [.21, 2.255, 2.40, .010], [.11, 2.19, 2.385, .015],
			[.045, 2.16, 2.36, .020], [0.0, 2.15, 2.325, .024]]:
		cuts.append([Vector3(-float(c[0]), .022, c[1]), Vector3(-float(c[0]), .022, c[2]), c[3]])
	for i in range(cuts.size() - 2, -1, -1):
		var c: Array = cuts[i]
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		cuts.append([Vector3(-a.x, a.y, a.z), Vector3(-b.x, b.y, b.z), c[2]])
	_blade(points, colours, indices, cuts, Vector3.UP, .8)
