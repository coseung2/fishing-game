extends RefCounted
## The steep faces a stream cuts, standing before the terrain where a height
## field cannot: a crag of scanned rock, and an undercut earth bank with a
## hollow at the water and a lip of turf over it.
##
## A face runs along `foot`, points on the water's edge in order, each with its
## outward direction. Its shape is worked out once and kept with the place
## (MapBase.keep); the terrain has to stay behind it.

const Fidelity := preload('res://maps/Fidelity.gd')

## kind -> metres between vertices along and up.
const GRAIN := {'rock': .3, 'soil': .11}


## world: the place. foot: [[Vector2 at, Vector2 out], ...] about half a metre
## apart. high: the face's height at each. Returns its nodes.
static func build(world, name: String, kind: String, foot: Array, high: PackedFloat32Array, back: float, seed_value: int) -> MeshInstance3D:
	var made: Array = world.keep('face_' + name, _shape.bind(kind, foot, high, back, seed_value))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
	var node := MeshInstance3D.new()
	node.name = 'BankFace_' + name
	node.mesh = mesh
	node.material_override = _finish(kind)
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	world.add_child(node)
	return node


static func _finish(kind: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/BankFace.gdshader')
	var body := Fidelity.scan('seaside_rock' if kind == 'rock' else 'brown_mud_03')
	var over := Fidelity.scan('mossy_rock' if kind == 'rock' else 'forest_leaves_03')
	for part in [['body', body], ['over', over]]:
		if part[1].is_empty(): continue
		m.set_shader_parameter(part[0] + '_colour', part[1].albedo)
		m.set_shader_parameter(part[0] + '_relief', part[1].normal)
		m.set_shader_parameter(part[0] + '_arm', part[1].arm)
	if kind == 'rock':
		m.set_shader_parameter('body_tint', Color('d6cfc2'))
		m.set_shader_parameter('body_gain', 1.25)
		m.set_shader_parameter('body_scale', .42)
		m.set_shader_parameter('over_scale', .36)
		m.set_shader_parameter('over_gain', .95)
		m.set_shader_parameter('grown', .46)
	else:
		m.set_shader_parameter('body_tint', Color('d8bc98'))
		m.set_shader_parameter('body_gain', 1.75)
		m.set_shader_parameter('body_scale', .55)
		m.set_shader_parameter('over_scale', .43)
		m.set_shader_parameter('over_gain', 1.0)
		m.set_shader_parameter('grown', .62)
		m.set_shader_parameter('streaks', .25)
	return m


static func _at(line: Array, u: float) -> Array:
	var s := clampf(u, 0.0, 1.0) * (line.size() - 1.001)
	var i := int(s)
	return [line[i][0].lerp(line[i + 1][0], s - i), line[i][1].lerp(line[i + 1][1], s - i).normalized()]


static func _shape(kind: String, foot: Array, high: PackedFloat32Array, back: float, seed_value: int) -> Array:
	var long := 0.0
	for i in range(1, foot.size()): long += foot[i][0].distance_to(foot[i - 1][0])
	var top := 0.0
	for h in high: top = maxf(top, h)
	var grain: float = GRAIN[kind]
	var across := int(long / grain) + 1
	var up := int((top + 1.4) / grain) + 1
	var shelf := int(back / (grain * 2.4)) + 1
	var rows := up + shelf
	var noise := FastNoiseLite.new()
	noise.seed = seed_value + 5
	noise.frequency = .5
	noise.fractal_octaves = 5
	var points := PackedVector3Array()
	var hollow := PackedFloat32Array()
	points.resize(across * rows)
	hollow.resize(across * rows)
	for i in across:
		var u := i / float(across - 1)
		var here := _at(foot, u)
		var at: Vector2 = here[0]
		var way: Vector2 = here[1]
		var hs := u * (high.size() - 1.001)
		var tall := lerpf(high[int(hs)], high[int(hs) + 1], hs - int(hs)) + noise.get_noise_1d(u * long * .7) * (1.9 if kind == 'rock' else .22)
		var along := u * long
		for j in rows:
			var y: float
			var d: float
			if j < up:
				var v := j / float(up - 1)
				y = -1.4 + v * (tall + 1.4)
				var share := clampf(y / maxf(tall, .1), 0.0, 1.0)
				if kind == 'rock':
					# Only what shows between the crag's rocks.
					d = .55 + share * 2.3 + noise.get_noise_2d(along * .7, y * .9) * .7
				else:
					# The hollow: deepest a hand over the water, the lip hanging out.
					var deep := .95 * (.55 + .45 * noise.get_noise_1d(along * .55 + 70.0)) + .25
					deep *= smoothstep(.5, 1.15, tall) * lerpf(.25, 1.0, smoothstep(-.1, .25, noise.get_noise_1d(along * .5 + 90.0)))
					d = .05 + deep * exp(-pow((y - .18) / (.62 if y > .18 else .8), 2.0)) - share * share * .22
					# Slumped in bays, with buttresses of firmer soil between.
					d += noise.get_noise_2d(along * .42, 3.0) * 1.3 * share
					# Here and there it has come down, and a ramp of loose soil
					# runs out into the water instead of a hollow.
					var fallen := smoothstep(-.06, .22, noise.get_noise_1d(along * .62 + 210.0)) * smoothstep(.55, 1.0, tall)
					d = lerpf(d, -1.5 + 1.75 * clampf((y + 1.0) / (tall + 1.0), 0.0, 1.0) + noise.get_noise_2d(along * 2.2, y * 2.0 + 60.0) * .34, fallen)
					d += noise.get_noise_2d(along * 1.6, y * 2.4) * .26 + noise.get_noise_2d(along * 5.0, y * 5.0 + 40.0) * .09
			else:
				# Over the edge and back until the terrain takes over.
				var b := (j - up + 1) / float(shelf)
				var edge := points[(up - 1) * across + i]
				var lip: float = (Vector2(edge.x, edge.z) - at).dot(way)
				d = lerpf(lip, lip + back, b)
				y = edge.y + (.10 * sin(b * PI) + noise.get_noise_2d(along * 1.2, b * 3.0 + 9.0) * .14) - smoothstep(.6, 1.0, b) * .55
			points[j * across + i] = Vector3(at.x + way.x * d, y, at.y + way.y * d)
	# Smooth normals over the grid, and how hidden each point lies.
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var colours := PackedColorArray()
	colours.resize(points.size())
	for j in rows:
		for i in across:
			var c := j * across + i
			var dx := points[j * across + mini(i + 1, across - 1)] - points[j * across + maxi(i - 1, 0)]
			var dy := points[mini(j + 1, rows - 1) * across + i] - points[maxi(j - 1, 0) * across + i]
			normals[c] = dy.cross(dx).normalized()
			if normals[c].dot(Vector3(-foot[mini(int(i / float(across) * foot.size()), foot.size() - 1)][1].x, .8, -foot[mini(int(i / float(across) * foot.size()), foot.size() - 1)][1].y)) < 0.0: normals[c] = -normals[c]
	for j in rows:
		for i in across:
			var c := j * across + i
			var sum := 0.0
			var n := 0
			for step in [2, 5]:
				for q: Vector2i in [Vector2i(step, 0), Vector2i(-step, 0), Vector2i(0, step), Vector2i(0, -step)]:
					var o := clampi(j + q.y, 0, rows - 1) * across + clampi(i + q.x, 0, across - 1)
					if o == c: continue
					var to := points[o] - points[c]
					sum += maxf(0.0, normals[c].dot(to.normalized()))
					n += 1
			colours[c] = Color(clampf(1.0 - 2.1 * sum / maxf(n, 1), .12, 1.0), 0, 0)
	var indices := PackedInt32Array()
	for j in rows - 1:
		for i in across - 1:
			var c := j * across + i
			# Godot's front is clockwise as seen from the water.
			var a := points[c]
			var turn: Vector3 = (points[c + 1] - a).cross(points[c + across] - a)
			if turn.dot(normals[c]) < 0.0: indices.append_array([c, c + 1, c + across, c + 1, c + across + 1, c + across])
			else: indices.append_array([c, c + across, c + 1, c + 1, c + across, c + across + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The crag itself: scanned rocks as large as rooms, one against the next up
## the face, all split and leaning the same way, as one mass would be.
## Returns their poses by kind (ScanCover).
static func crag(foot: Array, high: PackedFloat32Array, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var by := {'moss_a': [], 'grey_a': []}
	var long := 0.0
	for i in range(1, foot.size()): long += foot[i][0].distance_to(foot[i - 1][0])
	# The mass itself: a few rocks many metres across, run into one another.
	var u := long * .10
	while u < long * .92:
		var share := u / long
		var tall: float = high[int(share * (high.size() - 1))]
		var here := _at(foot, share)
		var way: Vector2 = here[1]
		for storey in 3:
			var size := clampf(tall * (.38 if storey == 0 else .30), 1.4, 2.9) * rng.randf_range(.8, 1.15)
			var y := -1.5 if storey == 0 else tall * (rng.randf_range(.22, .36) if storey == 1 else rng.randf_range(.52, .66))
			if storey > 0 and tall < 4.0: continue
			var turn := Basis(Vector3(way.x, 0, way.y), rng.randf_range(-.12, .42)) * Basis(Vector3(-way.y, 0, way.x), rng.randfn(-.10, .10)) * Basis(Vector3.UP, atan2(way.x, way.y) + rng.randf_range(-.9, .9) + (PI if rng.randf() < .5 else 0.0))
			var at: Vector2 = here[0] + way * (size * .82 + storey * 1.0)
			by['grey_a' if rng.randf() < .45 else 'moss_a'].append(Transform3D(turn.scaled_local(Vector3(rng.randf_range(1.2, 1.7), rng.randf_range(1.05, 1.45), rng.randf_range(1.0, 1.4)) * size), Vector3(at.x + (-way.y) * rng.randfn(0.0, .7) * float(storey), y, at.y + way.x * rng.randfn(0.0, .7) * float(storey))))
		u += rng.randf_range(2.4, 4.0)
	# Split blocks wedged in its joints and along its top.
	for i in int(long * 1.5):
		var share := rng.randf_range(.03, .97)
		var tall: float = high[int(share * (high.size() - 1))]
		var here := _at(foot, share)
		var way: Vector2 = here[1]
		var y := rng.randf_range(-.9, maxf(tall - .9, -.5))
		var size := rng.randf_range(.55, 1.5) * clampf(tall / 6.0, .45, 1.0)
		var turn := Basis(Vector3(way.x, 0, way.y), .3 + rng.randfn(0.0, .22)) * Basis(Vector3.UP, rng.randf() * TAU)
		var at: Vector2 = here[0] + way * (size * .9 + .35 + maxf(y, 0.0) * .34 + absf(rng.randfn(0.0, .3)))
		by['moss_a'].append(Transform3D(turn.scaled_local(Vector3(1.0, rng.randf_range(.8, 1.4), rng.randf_range(.8, 1.2)) * size), Vector3(at.x, y, at.y)))
	# Blocks let go by it, lying at its foot.
	for i in 14:
		var here := _at(foot, rng.randf_range(.12, .9))
		var at: Vector2 = here[0] - here[1] * rng.randf_range(-.3, 1.5)
		var spun := Basis(Vector3(rng.randfn(), .5, rng.randfn()).normalized(), rng.randfn(0.0, .5)) * Basis(Vector3.UP, rng.randf() * TAU)
		by['moss_a' if i % 3 else 'grey_a'].append(Transform3D(spun.scaled_local(Vector3.ONE * rng.randf_range(.4, .95)), Vector3(at.x, rng.randf_range(-1.1, -.35), at.y)))
	return by


## Places on a face flat enough to hold soil: [point, normal] of a share of them.
static func ledges(face: MeshInstance3D, share: float, least_y := .6) -> Array:
	return _flat(face.mesh, Transform3D.IDENTITY, share, least_y, .62)


## The same on the crag's rocks. Those inside a neighbour stay hidden in it.
static func crag_ledges(world, rocks: Dictionary, share: float) -> Array:
	var out := []
	var Cover := load('res://maps/photoreal/ScanCover.gd')
	for id: String in rocks:
		var kinds: Array = Cover.forms(world, id)
		for i in rocks[id].size(): out.append_array(_flat(kinds[i % kinds.size()][1], rocks[id][i], share, .5, .86))
	return out


static func _flat(mesh: Mesh, pose: Transform3D, share: float, least_y: float, least_up: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90 + int(pose.origin.x * 100.0)
	var a := mesh.surface_get_arrays(0)
	var out := []
	for i in a[Mesh.ARRAY_VERTEX].size():
		if rng.randf() >= share: continue
		var up: Vector3 = (pose.basis.orthonormalized() * a[Mesh.ARRAY_NORMAL][i]).normalized()
		var at: Vector3 = pose * a[Mesh.ARRAY_VERTEX][i]
		if up.y > least_up and at.y > least_y: out.append([at, up])
	return out


## Roots let go by the bank: from the lip down over the hollow, some into the
## water. Wears bark.
static func roots(world, name: String, foot: Array, high: PackedFloat32Array, count: int, seed_value: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clumps := []
	for k in maxi(3, count / 11): clumps.append(rng.randf_range(.06, .94))
	for k in count:
		var u := clampf(float(clumps[k % clumps.size()]) + rng.randfn(0.0, .022), .02, .98)
		var here := _at(foot, u)
		var way: Vector2 = here[1]
		var side := Vector2(-way.y, way.x)
		var at: Vector2 = here[0] + way * rng.randf_range(.05, .4)
		var tall := high[int(u * (high.size() - 1))]
		var p := Vector3(at.x, tall * rng.randf_range(.66, .95), at.y)
		var thick := rng.randf_range(.012, .028) if rng.randf() < .7 else rng.randf_range(.04, .10)
		var go := Vector3(-way.x * .7 + side.x * rng.randf_range(-.8, .8), rng.randf_range(-.4, .2), -way.y * .7 + side.y * rng.randf_range(-.8, .8)).normalized()
		_root(st, rng, p, go, way, thick, rng.randf_range(.6, 1.3) + thick * 15.0, 2 if thick > .035 else 1)
	var node := MeshInstance3D.new()
	node.name = 'BankRoots_' + name
	node.mesh = st.commit()
	var bark := StandardMaterial3D.new()
	var scan := Fidelity.scan('jolcham_oak_bark_01')
	if not scan.is_empty():
		bark.albedo_texture = scan.albedo
		bark.normal_enabled = true
		bark.normal_texture = scan.normal
	bark.albedo_color = Color('b8a288')
	bark.uv1_triplanar = true
	bark.uv1_world_triplanar = true
	bark.uv1_scale = Vector3.ONE * 1.6
	bark.roughness = .93
	bark.metallic_specular = .15
	node.material_override = bark
	world.add_child(node)
	return node


## One root and those that leave it, each thinner than the last.
static func _root(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, go: Vector3, way: Vector2, thick: float, length: float, forks: int) -> void:
	var line := [p]
	var steps := maxi(4, int(length / .08))
	for s in steps:
		go = (go + Vector3(rng.randfn(0, .2) - way.x * .02, -.13 + rng.randfn(0, .15), rng.randfn(0, .2) - way.y * .02)).normalized()
		p += go * .08
		line.append(p)
		if forks > 0 and s > 1 and rng.randf() < .16:
			var off := (go + Vector3(rng.randfn(0, .7), rng.randfn(-.1, .4), rng.randfn(0, .7))).normalized()
			_root(st, rng, p, off, way, thick * lerpf(.62, .3, s / float(steps)), length * rng.randf_range(.3, .6), forks - 1)
	_tube(st, line, thick)


static func _tube(st: SurfaceTool, line: Array, thick: float) -> void:
	var sides := 7
	var rings := []
	for i in line.size():
		var along: Vector3 = (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < .95 else Vector3.RIGHT).normalized()
		var up := along.cross(side)
		var r := thick * lerpf(1.0, .22, pow(i / float(line.size() - 1), .8))
		var ring := []
		for j in sides: ring.append(side * cos(TAU * j / sides) + up * sin(TAU * j / sides))
		rings.append([line[i], ring, r])
	for i in line.size() - 1:
		for j in sides:
			for c in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
				var ring: Array = rings[i + c[0]]
				var n: Vector3 = ring[1][(j + c[1]) % sides]
				st.set_normal(n)
				st.add_vertex(ring[0] + n * ring[2])
