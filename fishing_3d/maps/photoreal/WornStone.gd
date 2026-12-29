extends RefCounted
## River rock ground smooth by floods: a block broken along a few joints whose
## corners the water has taken off. One closed mesh about a metre across its
## half-width, seeded, for a batch.
const Fidelity := preload('res://maps/Fidelity.gd')


static var _of := {}


## One of the six a place's boulders are drawn from; small for the bed's litter.
## Made once and shared: dress it with material_override, never on the mesh.
static func of(k: int, small := false) -> ArrayMesh:
	var key := Vector2i(k, int(small))
	if not _of.has(key): _of[key] = mesh(300 + k, 4.0 + k * .8, 14 if small else 24, 8 if small else 14)
	return _of[key]


## How a stone lies: no two of a size, some of them half buried slabs and some
## stood up, whatever flat pose it was asked for in.
static func lie(xf: Transform3D) -> Transform3D:
	var h := fposmod(sin(xf.origin.x * 12.9898 + xf.origin.z * 78.233) * 43758.5453, 1.0)
	var own := fposmod(h * 57.31, 1.0)
	var big := lerpf(.62, 1.15, h) + 1.1 * pow(own, 7.0)
	var up := lerpf(1.15, 2.0, fposmod(h * 13.7, 1.0))
	var b := xf.basis.scaled(Vector3(big, big * up, big))
	# Sunk by what it gained, less a little.
	return Transform3D(b, xf.origin - Vector3.UP * (b.y.length() - xf.basis.y.length()) * .55)


## corner: how sharp what is left of the edges is (3 a cobble, 9 a fresh block).
static func mesh(seed_value: int, corner := 6.0, round := 22, rings := 13) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = .9
	noise.fractal_octaves = 3
	# Faces all the way round, each its own distance off: what bounds the block.
	var faces: Array[Vector3] = []
	for y: float in [-1.0, 1.0]: faces.append(Vector3(rng.randf_range(-.22, .22), y, rng.randf_range(-.22, .22)).normalized() / rng.randf_range(.72, .95))
	var turn := rng.randf() * TAU
	for k in 6:
		var a := turn + TAU * (k + rng.randf_range(-.3, .3)) / 6.0
		faces.append(Vector3(cos(a), rng.randf_range(-.35, .45), sin(a)).normalized() / rng.randf_range(.72, 1.12))
	for k in 3:
		faces.append(Vector3(rng.randf_range(-1, 1), rng.randf_range(.3, 1), rng.randf_range(-1, 1)).normalized() / rng.randf_range(.86, 1.05))
	var at := func(way: Vector3) -> Vector3:
		var sum := 0.0
		for f in faces: sum += pow(maxf(way.dot(f), 0.0), corner)
		var r := pow(maxf(sum, .0001), -1.0 / corner)
		return way * r * (1.0 + .10 * noise.get_noise_3dv(way * 1.3) + .035 * noise.get_noise_3dv(way * 5.0))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for j in rings + 1:
		for i in round + 1:
			var way := Vector3.UP.rotated(Vector3.RIGHT, clampf(PI * j / rings, .0004, PI - .0004)).rotated(Vector3.UP, TAU * (i % round) / round)
			var p: Vector3 = at.call(way)
			var east := way.cross(Vector3.UP).normalized()
			var north := east.cross(way)
			var n: Vector3 = (at.call((way + east * .05).normalized()) - at.call((way - east * .05).normalized())).cross(
				at.call((way + north * .05).normalized()) - at.call((way - north * .05).normalized())).normalized()
			verts.append(p)
			normals.append(n if n.dot(way) > 0.0 else -n)
			uvs.append(Vector2(i / float(round), j / float(rings)))
	var row := round + 1
	for j in rings:
		for i in round:
			var k := j * row + i
			if j > 0: index.append_array([k, k + 1, k + row])
			if j < rings - 1: index.append_array([k + 1, k + row + 1, k + row])
	# Wound to face outwards whichever way the rings ran.
	var a0 := verts[index[0]]
	var out := (verts[index[2]] - a0).cross(verts[index[1]] - a0)
	if out.dot(a0) < 0.0:
		for t in range(0, index.size(), 3):
			var swap := index[t + 1]
			index[t + 1] = index[t + 2]
			index[t + 2] = swap
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out_mesh


## Casimbu's river rock in the tint its place asks for.
static func river(tint: Color) -> Material:
	var m := finish(tint.lerp(Color('f4dfc6'), .88), .6, .8, .05)
	if m is ShaderMaterial: m.set_shader_parameter('lap', .012)
	return m


## Its scan, wet near the water, under a wood rather than open sky.
static func finish(tint: Color, scale := .46, canopy := .8, wet_height := .30) -> Material:
	var m: Material = Fidelity.wet_scan_material('seaside_rock', scale, tint, 0.0, wet_height, .42, .25)
	if m is ShaderMaterial: m.set_shader_parameter('canopy', canopy)
	if m == null:
		# No scans in a headless run.
		m = StandardMaterial3D.new()
		m.albedo_color = tint
	return m
