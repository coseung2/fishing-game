extends RefCounted
## Solgae's exposed roots, on the bank and the terrace. A ring is written once
## and the old six triangle corners per side index it. The seeded branching,
## centreline, thickness and taper are BankFace's original geometry.
const BankFace := preload('res://maps/photoreal/BankFace.gd')
const Fidelity := preload('res://maps/Fidelity.gd')
# This is a fixed map-layout detail budget, not a camera-dependent LOD: keep
# thick roots and everything near the authored trails at the original 7 sides.
# Thin roots across the bank get 4 sides only if their entire centreline is
# conservatively outside the trail margin. Players can still roam off trail.
const TRAIL_MARGIN := 18.0
const THIN_ROOT := .045

class Layout:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	func mesh_arrays() -> Array:
		var result := []
		result.resize(Mesh.ARRAY_MAX)
		result[Mesh.ARRAY_VERTEX] = points
		result[Mesh.ARRAY_NORMAL] = normals
		result[Mesh.ARRAY_INDEX] = indices
		return result

static func arrays(world, foot: Array, high: PackedFloat32Array, count: int, seed_value: int, reduce := true) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var layout := Layout.new()
	var clumps := []
	for k in maxi(3, count / 11): clumps.append(rng.randf_range(.06, .94))
	for k in count:
		var u := clampf(float(clumps[k % clumps.size()]) + rng.randfn(0.0, .022), .02, .98)
		var here := BankFace._at(foot, u)
		var way: Vector2 = here[1]
		var side := Vector2(-way.y, way.x)
		var at: Vector2 = here[0] + way * rng.randf_range(.05, .4)
		var tall := high[int(u * (high.size() - 1))]
		var p := Vector3(at.x, tall * rng.randf_range(.66, .95), at.y)
		var thick := rng.randf_range(.010, .026) if rng.randf() < .66 else rng.randf_range(.045, .12)
		var go := Vector3(-way.x * .7 + side.x * rng.randf_range(-.8, .8), rng.randf_range(-.4, .2), -way.y * .7 + side.y * rng.randf_range(-.8, .8)).normalized()
		_root(world, layout, rng, p, go, way, thick, rng.randf_range(.6, 1.3) + thick * 15.0, 2 if thick > .035 else 1, reduce)
	return layout.mesh_arrays()

static func roots(world, name: String, foot: Array, high: PackedFloat32Array, count: int, seed_value: int) -> MeshInstance3D:
	var made := arrays(world, foot, high, count, seed_value)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
	var node := MeshInstance3D.new()
	node.name = 'BankRoots_' + name
	node.mesh = mesh
	var bark := StandardMaterial3D.new()
	var scan := Fidelity.scan('jolcham_oak_bark_01')
	if not scan.is_empty():
		bark.albedo_texture = scan.albedo
		bark.normal_enabled = true
		bark.normal_texture = scan.normal
	bark.albedo_color = Color('dccbb4')
	bark.uv1_triplanar = true
	bark.uv1_world_triplanar = true
	bark.uv1_scale = Vector3.ONE * 1.6
	bark.roughness = .93
	bark.metallic_specular = .15
	node.material_override = bark
	world.add_child(node)
	return node

static func _root(world, layout: Layout, rng: RandomNumberGenerator, p: Vector3, go: Vector3, way: Vector2, thick: float, length: float, forks: int, reduce: bool) -> void:
	var line := [p]
	var steps := maxi(4, int(length / .08))
	for s in steps:
		go = (go + Vector3(rng.randfn(0, .2) - way.x * .02, -.13 + rng.randfn(0, .15), rng.randfn(0, .2) - way.y * .02)).normalized()
		p += go * .08
		line.append(p)
		if forks > 0 and s > 1 and rng.randf() < .16:
			var off := (go + Vector3(rng.randfn(0, .7), rng.randfn(-.1, .4), rng.randfn(0, .7))).normalized()
			_root(world, layout, rng, p, off, way, thick * lerpf(.62, .3, s / float(steps)), length * rng.randf_range(.3, .6), forks - 1, reduce)
	var start: Vector3 = line[0]
	var sides := 7
	# The centreline has at most steps * .08m length. The trail distance is
	# 1-Lipschitz, so this subtraction also protects the far end of a root.
	if reduce and thick <= THIN_ROOT and world.trail(start.x, start.z, 0.0) - steps * .08 - thick > TRAIL_MARGIN:
		sides = 4
	_tube(layout, line, thick, sides)

static func _tube(layout: Layout, line: Array, thick: float, sides: int) -> void:
	var first := layout.points.size()
	for i in line.size():
		var along: Vector3 = (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < .95 else Vector3.RIGHT).normalized()
		var up := along.cross(side)
		var r := thick * lerpf(1.0, .22, pow(i / float(line.size() - 1), .8))
		for j in sides:
			var n := side * cos(TAU * j / sides) + up * sin(TAU * j / sides)
			layout.points.append(line[i] + n * r)
			layout.normals.append(n)
	for i in line.size() - 1:
		var a := first + i * sides
		var b := a + sides
		for j in sides:
			var next := (j + 1) % sides
			# Match BankFace._tube's triangle order and winding exactly.
			layout.indices.append(a + j)
			layout.indices.append(a + next)
			layout.indices.append(b + j)
			layout.indices.append(b + j)
			layout.indices.append(a + next)
			layout.indices.append(b + next)
