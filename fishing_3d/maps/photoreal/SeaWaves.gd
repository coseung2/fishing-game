extends RefCounted
## The open sea's waves and the sheet they are drawn on (SeaWaterReal.gdshader).

const N := 256
const WAVES := 72


## One tile of wind sea as half-float pixels: the surface's slope along x and z
## in standard deviations and the square of the two together, whose mean the
## mipmaps keep. The waves run along +x, more or less, the short ones more
## loosely, from four to thirty-two to the tile, and every octave of them is
## as steep as the next, as on a real sea.
static func tile() -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 340317
	var sx := PackedFloat32Array()
	var sz := PackedFloat32Array()
	sx.resize(N * N)
	sz.resize(N * N)
	var ci := PackedFloat32Array()
	var si := PackedFloat32Array()
	ci.resize(N)
	si.resize(N)
	for w in WAVES:
		var many := 4.0 * pow(8.0, (w + rng.randf()) / float(WAVES))
		var way := rng.randfn(0.0, 0.72 + .40 * w / WAVES)
		var kx := roundi(many * cos(way))
		var kz := roundi(many * sin(way))
		if kx == 0 and kz == 0: kx = 4
		var dir := Vector2(kx, kz).normalized()
		var phase := rng.randf() * TAU
		for i in N:
			ci[i] = cos(TAU * kx * i / N + phase)
			si[i] = sin(TAU * kx * i / N + phase)
		for j in N:
			var cj := cos(TAU * kz * j / N)
			var sj := sin(TAU * kz * j / N)
			var at := j * N
			for i in N:
				var d := ci[i] * cj - si[i] * sj
				sx[at + i] += dir.x * d
				sz[at + i] += dir.y * d
	var power := 0.0
	for k in sx.size(): power += sx[k] * sx[k] + sz[k] * sz[k]
	var unit := 1.0 / sqrt(power / sx.size())
	var out := PackedFloat32Array()
	out.resize(N * N * 4)
	for k in sx.size():
		var x := sx[k] * unit
		var z := sz[k] * unit
		out[k * 4] = x
		out[k * 4 + 1] = z
		out[k * 4 + 2] = x * x + z * z
		out[k * 4 + 3] = 1.0
	# Halves, not bytes: a glint a hand wide close by would show the steps.
	var image := Image.create_from_data(N, N, false, Image.FORMAT_RGBAF, out.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	return image.get_data()


static func texture(pixels: PackedByteArray) -> ImageTexture:
	var image := Image.create_from_data(N, N, false, Image.FORMAT_RGBAH, pixels)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A round sheet to the horizon, its cells a third of a metre round the boat
## and growing with distance, so the swell bends it smoothly where it is seen.
static func sheet(far: float) -> ArrayMesh:
	const ROUND := 256
	var radii := PackedFloat32Array([0.0])
	while radii[-1] < far: radii.append(radii[-1] + maxf(.34, radii[-1] * .034))
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for r in radii:
		for i in ROUND + 1:
			var a := TAU * (i % ROUND) / ROUND
			points.append(Vector3(cos(a) * r, 0, sin(a) * r))
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var indices := PackedInt32Array()
	for j in radii.size() - 1:
		for i in ROUND:
			var c := j * (ROUND + 1) + i
			indices.append_array([c, c + ROUND + 1, c + ROUND + 2, c, c + ROUND + 2, c + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The swell lifts it.
	mesh.custom_aabb = AABB(Vector3(-far, -2, -far), Vector3(far * 2.0, 4, far * 2.0))
	return mesh
