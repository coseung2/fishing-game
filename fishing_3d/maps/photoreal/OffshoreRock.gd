extends RefCounted
## Rock out at sea: the islands off the south coast, pale cliffs under a dark
## evergreen crown, and a bare reef head (여) of jointed granite that the swell
## breaks on.


## One island as mesh arrays: a ridge of a few summits `long` metres from end
## to end, `high` at its top, broken off sheer at the sea.
static func island(long: float, high: float, seed_value: int, sheer := .30) -> Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.0
	noise.fractal_octaves = 5
	const ROUND := 220
	const RINGS := 40
	var tops := []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	for k in 5: tops.append(Vector4(lerpf(-.70, .70, k / 4.0) + rng.randf_range(-.10, .10), rng.randf_range(-.12, .12), rng.randf_range(.34, 1.0) * (1.0 - .35 * absf(k / 2.0 - 1.0)), rng.randf_range(.20, .42)))
	var points := PackedVector3Array()
	var coast := PackedFloat32Array()
	for j in RINGS + 1:
		var s := 1.0 - pow(1.0 - j / float(RINGS), 1.9)
		for i in ROUND + 1:
			var a := TAU * (i % ROUND) / ROUND
			var way := Vector2(cos(a), sin(a))
			# Coves and heads.
			var reach := .80 + .34 * noise.get_noise_2dv(way * 1.7) + .16 * noise.get_noise_2dv(way * 5.0) + .07 * noise.get_noise_2dv(way * 15.0)
			var q := way * reach * s
			var h := 0.0
			for t: Vector4 in tops: h = maxf(h, t.z * exp(-(pow((q.x - t.x) / t.w, 2.0) + pow((q.y - t.y) / .55, 2.0)) * .8))
			h += .13 * noise.get_noise_2d(q.x * 3.0 + 40.0, q.y * 2.0) + .05 * noise.get_noise_2d(q.x * 11.0, q.y * 7.0 + 9.0)
			# Falls away to a brink, and from there straight down.
			var brink := sheer * (.55 + .8 * absf(noise.get_noise_2dv(way * 2.3 + Vector2(5, 5))) + .25 * noise.get_noise_2dv(way * 11.0))
			var y := lerpf(brink, 0.0, smoothstep(.93, 1.0, s)) if s > .93 else lerpf(maxf(h, brink * .9), brink, smoothstep(.55, .93, s))
			y += .018 * noise.get_noise_2d(q.x * 46.0, q.y * 30.0) * (1.0 - smoothstep(.93, 1.0, s))
			points.append(Vector3(q.x * long * .5, y * high - 3.0 * float(j == RINGS), q.y * long * .5 * .46))
			coast.append(s)
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var wide := ROUND + 1
	for j in RINGS + 1:
		for i in wide:
			var n := (points[j * wide + (i + 1 if i < ROUND else 1)] - points[j * wide + (i - 1 if i > 0 else ROUND - 1)]).cross(points[mini(j + 1, RINGS) * wide + i] - points[maxi(j - 1, 0) * wide + i])
			n = n.normalized() if n.length_squared() > 1e-9 else Vector3.UP
			if n.y < 0.0: n = -n
			var p := points[j * wide + i]
			var rough := noise.get_noise_3d(p.x * .035, p.y * .06, p.z * .035)
			var green := smoothstep(.50, .74, n.y + .30 * rough) * smoothstep(.10, .22, p.y / high + .06 * rough)
			var rock := Color(.31, .305, .285) * (.80 + .45 * noise.get_noise_3d(p.x * .012, p.y * .22, p.z * .012)) * (.62 + .38 * smoothstep(1.0, 9.0, p.y))
			var leaf := Color(.070, .105, .052) * (.80 + .7 * noise.get_noise_3d(p.x * .09, p.y * .02, p.z * .09))
			normals.append(n)
			var c := rock.lerp(leaf, green)
			c.a = 1.0
			colours.append(c)
	var indices := PackedInt32Array()
	for j in RINGS:
		for i in ROUND:
			var c := j * wide + i
			for t: Array in [[c, c + 1, c + wide + 1], [c, c + wide + 1, c + wide]]:
				var up := (points[t[1]] - points[t[0]]).cross(points[t[2]] - points[t[0]]).dot(normals[t[0]] + normals[t[1]] + normals[t[2]])
				indices.append_array(t if up < 0.0 else [t[0], t[2], t[1]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func cloth() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = .08
	return m


## The reef head round (0, 0), as mesh arrays: granite heads with a gut between
## them and low ledges round both. It is split along two sets of upright joints
## and one that lies nearly level, and every block has worn back by its own
## amount; `step` is the size of its cells in metres.
static func reef(step: float, seed_value: int) -> Array:
	var broad := FastNoiseLite.new()
	broad.seed = seed_value
	broad.frequency = .11
	broad.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = seed_value + 5
	fine.frequency = .55
	fine.fractal_octaves = 4
	fine.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	const HALF_X := 15.0
	const HALF_Z := 11.5
	var nx := int(HALF_X * 2.0 / step)
	var nz := int(HALF_Z * 2.0 / step)
	var points := PackedVector3Array()
	for j in nz + 1:
		for i in nx + 1:
			var x := -HALF_X + i * step
			var z := -HALF_Z + j * step
			var h := head(x, z, broad)
			# Blocks along the joints: each stands a little proud or low.
			var u := x * .82 + z * .57 + broad.get_noise_2d(x * 1.4, z * 1.4) * 1.6
			var v := -x * .50 + z * .87 + broad.get_noise_2d(x * 1.4 + 60.0, z * 1.4) * 1.6
			var above := smoothstep(-1.0, 1.5, h)
			for q: Vector3 in [Vector3(2.7, 1.9, 1.35), Vector3(1.15, .85, .55)]:
				var cu := u / q.x
				var cv := v / q.y
				var own := _chance(floorf(cu), floorf(cv), q.x)
				h += (own - .55) * q.z * above
				# The crack between it and the next.
				var gap := minf(.5 - absf(fposmod(cu, 1.0) - .5), (.5 - absf(fposmod(cv, 1.0) - .5)) * q.y / q.x)
				h -= q.z * .55 * (1.0 - smoothstep(0.0, .10, gap)) * above
			h += (fine.get_noise_2d(x, z) - .2) * .42 * above + fine.get_noise_2d(x * 3.3, z * 3.3) * .10
			# Level joints: it rises in worn steps, more on some heads than others.
			var tread := 1.25 + .4 * broad.get_noise_2d(x * .6, z * .6)
			var s := (h + .35 * broad.get_noise_2d(x * 2.0, z * 2.0)) / tread
			h = lerpf(h, (floorf(s) + smoothstep(.35, .95, fposmod(s, 1.0))) * tread, .62 * above)
			# The faces lean and are undercut here and there.
			var push := Vector2(fine.get_noise_3d(x * .8, h * 1.1, z * .8), fine.get_noise_3d(x * .8 + 30.0, h * 1.1, z * .8)) * .34 * above
			points.append(Vector3(x + push.x, h, z + push.y))
	var wide := nx + 1
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var indices := PackedInt32Array()
	for j in nz:
		for i in nx:
			var c := j * wide + i
			if maxf(maxf(points[c].y, points[c + 1].y), maxf(points[c + wide].y, points[c + wide + 1].y)) < -3.4: continue
			var near := absf(points[c].y - points[c + wide + 1].y) < absf(points[c + 1].y - points[c + wide].y)
			for t: Array in ([[c, c + 1, c + wide + 1], [c, c + wide + 1, c + wide]] if near else [[c, c + 1, c + wide], [c + 1, c + wide + 1, c + wide]]):
				var n := (points[t[2]] - points[t[0]]).cross(points[t[1]] - points[t[0]])
				indices.append_array(t)
				for k: int in t: normals[k] += n
	for k in normals.size(): normals[k] = normals[k].normalized() if normals[k].length_squared() > 1e-10 else Vector3.UP
	var colours := PackedColorArray()
	colours.resize(points.size())
	colours.fill(Color.WHITE)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _chance(i: float, j: float, salt: float) -> float:
	return fposmod(sin(i * 127.1 + j * 311.7 + salt * 74.7) * 43758.5453, 1.0)


## How high the granite stands on the whole at a point of the reef head.
static func head(x: float, z: float, noise: FastNoiseLite) -> float:
	var p := Vector2(x, z) + Vector2(noise.get_noise_2d(x * 1.6, z * 1.6), noise.get_noise_2d(x * 1.6 + 50.0, z * 1.6)) * 3.6
	var best := -4.0
	# Middle, half widths, turn, height, how blunt.
	for h: Array in [[Vector2(2.6, .4), Vector2(5.6, 3.9), .5, 9.4, 1.5], [Vector2(-5.6, 2.0), Vector2(3.4, 4.2), -.3, 6.2, 1.4], [Vector2(8.0, -3.4), Vector2(2.6, 2.0), .9, 3.4, 1.7], [Vector2(-1.0, 5.8), Vector2(6.0, 2.6), .15, 2.0, 2.4], [Vector2(-2.6, -4.8), Vector2(4.0, 2.1), -.6, 1.7, 2.4], [Vector2(-10.2, -1.6), Vector2(1.9, 1.5), .2, 1.3, 1.8]]:
		var out: float = ((p - h[0]).rotated(h[2]) / h[1]).length()
		best = maxf(best, h[3] * (1.0 - pow(out, h[4])) - .3 - 2.2 * maxf(0.0, out - 1.0))
	return best
