extends RefCounted
## Birds a place puts on its own flocks in place of MapBase.flock()'s gull:
## the black kite of the kite bend and the lake below Fuji (KiteSoar.gdshader)
## and the Casimbu's macaws. Only what is drawn changes; the flight paths, the
## numbers and the motion stream are the flock's own.

const Macaws := preload('res://assets/photoreal/amazon_blackwater/life/NegroBirds.gd')
const MacawFeather := preload('res://assets/photoreal/amazon_blackwater/life/RiverFeather.gdshader')
## Tip to tip 1.8 m, bill to tail 0.71; -z is ahead.
const KITE_HALF := .9

static var _kite: ArrayMesh


## Puts `mesh` under `mat` on the flock that draws with `node`, `size` times
## its own.
static func wear(world, node: MultiMeshInstance3D, mesh: ArrayMesh, mat: Material, size: float) -> void:
	for flight: Dictionary in world._flocks:
		if flight.node != node: continue
		node.multimesh.mesh = mesh
		node.material_override = mat
		flight.size = size


static func kites(world, node: MultiMeshInstance3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load('res://maps/photoreal/KiteSoar.gdshader')
	wear(world, node, kite(), mat, 1.35)


## The Amazon's scarlet macaw, quieter under this sky.
static func macaws(world, node: MultiMeshInstance3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = MacawFeather
	mat.set_shader_parameter('half_span', .478)
	mat.set_shader_parameter('beat', 4.65)
	mat.set_shader_parameter('muted', 1.0)
	wear(world, node, Macaws.make_macaw(), mat, 1.15)


## The black kite: long broad wings ending in five spread fingers, a long tail
## shallowly forked. COLOR.r says what a point belongs to (0 body, .5 wing,
## 1 tail); the plumage is KiteSoar.gdshader's.
static func kite() -> ArrayMesh:
	if _kite != null: return _kite
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	# Body: [z, half width, half height, middle's height].
	var body := []
	for s: Array in [[-.305, .002, .002, -.004], [-.288, .011, .015, .004], [-.262, .020, .024, .012], [-.228, .040, .043, .016], [-.19, .042, .044, .012],
			[-.145, .046, .049, .004], [-.075, .064, .068, -.004], [.0, .066, .068, -.006], [.075, .052, .050, .0], [.14, .031, .028, .008], [.18, .012, .008, .010]]:
		var loop := []
		for i in 12:
			var a := TAU * i / 12.0
			loop.append(Vector3(cos(a) * s[1], s[3] + sin(a) * s[2], s[0]))
		body.append(loop)
	_skin(points, colours, indices, body, 0.0)
	for side: float in [-1.0, 1.0]:
		# The arm and hand: [out, leading z, trailing z, half thickness, height].
		var arm := []
		for c: Array in [[.035, -.112, .100, .020, .008], [.13, -.138, .128, .017, .020], [.27, -.166, .134, .012, .034], [.40, -.184, .126, .010, .040],
				[.51, -.166, .122, .008, .040], [.60, -.142, .116, .006, .038], [.665, -.122, .112, .005, .036]]:
			arm.append(_section(Vector3(side * c[0], c[4], c[1]), Vector3(side * c[0], c[4], c[2]), c[3]))
		_skin(points, colours, indices, arm, .5)
		# The five fingers: root's leading z, then the middle and the tip [out, z].
		for f: Array in [[-.122, .775, -.135, .875, -.140], [-.075, .800, -.086, .915, -.078], [-.028, .800, -.034, .905, -.012],
				[.019, .780, .022, .862, .050], [.064, .740, .074, .795, .100]]:
			var finger := [_section(Vector3(side * .645, .036, f[0]), Vector3(side * .645, .036, float(f[0]) + .048), .004),
				_section(Vector3(side * f[1], .036, float(f[2]) - .017), Vector3(side * f[1], .036, float(f[2]) + .017), .003),
				_section(Vector3(side * f[3], .036, float(f[4]) - .002), Vector3(side * f[3], .036, float(f[4]) + .002), .001)]
			_skin(points, colours, indices, finger, .5)
	# The tail, cut across: its sides run out to the two points of the fork.
	var tail := []
	for x: float in [-.108, -.085, -.055, -.025, 0.0, .025, .055, .085, .108]:
		var out := absf(x)
		var lead := .115 + maxf(out - .042, 0.0) / .066 * .27
		var trail := .378 + .040 * pow(out / .108, 1.4)
		tail.append(_section(Vector3(x, .012, lead), Vector3(x, .012, trail), .006 if out < .1 else .001))
	_skin(points, colours, indices, tail, 1.0)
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
	_kite = ArrayMesh.new()
	_kite.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _kite


## An aerofoil from its leading point to its trailing one: eight round.
static func _section(lead: Vector3, trail: Vector3, thick: float) -> Array:
	var loop := []
	for i in 8:
		var a := TAU * i / 8.0
		var along := .5 - .5 * cos(a)
		var p := lead.lerp(trail, along)
		p.y += sin(a) * thick * (1.3 - along * .9) + .012 * sin(PI * along)
		loop.append(p)
	return loop


## Loops of points joined in order into one closed skin, its two ends capped.
static func _skin(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, loops: Array, part: float) -> void:
	var first := points.size()
	var around: int = loops[0].size()
	for loop: Array in loops:
		for p: Vector3 in loop:
			points.append(p)
			colours.append(Color(part, 0, 0))
	for j in loops.size() - 1:
		for i in around:
			# Inside is halfway to the other face right here: a quill is bent more
			# than it is thick, and its middle as a whole lies outside it.
			var mid := Vector3.ZERO
			for loop: Array in [loops[j], loops[j + 1]]:
				for k: int in [i, i + 1, around - i, around - i - 1]: mid += loop[k % around] / 8.0
			var a := first + j * around + i
			var b := first + j * around + (i + 1) % around
			_face(points, indices, a, b, b + around, mid)
			_face(points, indices, a, b + around, a + around, mid)
	for end: int in [0, loops.size() - 1]:
		var centre := Vector3.ZERO
		for p: Vector3 in loops[end]: centre += p / around
		var inner := Vector3.ZERO
		for p: Vector3 in loops[1 if end == 0 else end - 1]: inner += p / around
		var hub := points.size()
		points.append(centre)
		colours.append(Color(part, 0, 0))
		for i in around:
			_face(points, indices, hub, first + end * around + i, first + end * around + (i + 1) % around, inner)


## A triangle wound to face away from `inside`.
static func _face(points: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int, inside: Vector3) -> void:
	var front: Vector3 = (points[c] - points[a]).cross(points[b] - points[a])
	var out: Vector3 = (points[a] + points[b] + points[c]) / 3.0 - inside
	if front.dot(out) < 0.0:
		indices.append_array(PackedInt32Array([a, c, b]))
	else:
		indices.append_array(PackedInt32Array([a, b, c]))
