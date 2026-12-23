extends RefCounted
## Rock out at sea: the islands off the south coast, pale cliffs under a dark
## evergreen crown, and a bare reef head (여) of jointed granite that the swell
## breaks on.


## One island as mesh arrays: a ridge of a few summits `long` metres from end
## to end, `high` at its top, broken off sheer at the sea.
static func island(long: float, high: float, seed_value: int, sheer := .30, summits := 5) -> Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.0
	noise.fractal_octaves = 5
	const ROUND := 220
	const RINGS := 40
	var tops := []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	# The highest stands off the middle; a lone summit has a long shoulder.
	var chief := rng.randi() % maxi(summits, 1)
	for k in summits:
		var along := lerpf(-.62, .62, k / float(summits - 1)) if summits > 1 else -.16
		tops.append(Vector4(along + rng.randf_range(-.5, .5) / maxf(summits, 3.0) * .6, rng.randf_range(-.14, .14), 1.0 if k == chief else rng.randf_range(.30, .74), minf(rng.randf_range(1.2, 2.1) / maxf(summits, 3.0), .55)))
	if summits == 1: tops.append(Vector4(.42, .05, .38, .34))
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
			# Gullies down the slopes, and the crowns of the pines along the top.
			var clear := 1.0 - smoothstep(.93, 1.0, s)
			y += (.045 * noise.get_noise_2d(q.x * 17.0 + 80.0, q.y * 6.0) + 6.0 / high * noise.get_noise_2d(q.x * long * .012, q.y * long * .008)) * clear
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
			var rock := Color(.175, .172, .162) * (.80 + .45 * noise.get_noise_3d(p.x * .012, p.y * .22, p.z * .012)) * (.62 + .38 * smoothstep(1.0, 9.0, p.y))
			var leaf := Color(.050, .078, .040) * (.80 + .7 * noise.get_noise_3d(p.x * .09, p.y * .02, p.z * .09))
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


## How far the rock reaches from `middle` at the waterline, in 48 directions
## from +x round by +z: where the sea breaks on it.
static func foot(meshes: Array, poses: Array, middle: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(48)
	out.fill(4.0)
	for k in meshes.size():
		var points: PackedVector3Array = (meshes[k] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for pose: Transform3D in poses[k]:
			for i in range(0, points.size(), 3):
				var p := pose * points[i] - middle
				if absf(p.y) > .45: continue
				var bin := int(fposmod(atan2(p.z, p.x) / TAU, 1.0) * 48.0) % 48
				out[bin] = maxf(out[bin], Vector2(p.x, p.z).length())
	return out


## The blocks of a bare reef head (여): [which of two scanned rocks, pose]. The
## granite is split by one set of joints, so its blocks all lie much the same
## way, dipping together, and the sea has carried off those it could: a tall
## head and a lower one with a gut between them, ledges awash all round.
static func blocks(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := []
	var dip := Basis(Vector3(.8, 0, .6).normalized(), .19)
	# Where, how high its middle stands, how long, how many, how scattered.
	for tier: Array in [
			[Vector2(.4, 0), -.7, 8.6, 13, Vector2(7.0, 4.6), 3.4], [Vector2(2.4, .3), 1.9, 9.4, 6, Vector2(2.5, 1.8), .4],
			[Vector2(2.7, .3), 4.1, 7.6, 5, Vector2(1.5, 1.2), .2], [Vector2(-5.0, 1.2), .9, 7.0, 5, Vector2(1.6, 1.8), .3],
			[Vector2(.6, 0), -.62, 3.0, 26, Vector2(8.4, 6.0), 6.6]]:
		for i: int in tier[3]:
			var a: float = TAU * (i + rng.randf() * .8) / tier[3]
			var far := lerpf(tier[5] / maxf(tier[4].x, .1), 1.0, sqrt(rng.randf()))
			var at: Vector2 = tier[0] + Vector2(cos(a) * tier[4].x, sin(a) * tier[4].y) * far
			var size: float = tier[2] * rng.randf_range(.72, 1.18)
			var turn := dip * Basis(Vector3.UP, .5 + PI * float(rng.randi() % 2) + rng.randfn(0.0, .22) + (PI * .5 if rng.randf() < .22 else 0.0)) * Basis(Vector3.RIGHT, rng.randfn(0.0, .16) + (PI * .5 if rng.randf() < .05 else 0.0))
			out.append([rng.randi() % 2, Transform3D(turn.scaled(Vector3(rng.randf_range(.9, 1.2), rng.randf_range(1.0, 1.5), 1.0) * size), Vector3(at.x, tier[1] + rng.randf_range(-.5, .5), at.y))])
	return out
