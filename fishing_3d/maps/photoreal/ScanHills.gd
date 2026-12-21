extends RefCounted
## Eroded, wooded hill country round a place (photoreal tier): the height
## grid from tools/scenery/hills_bake.py, joined to the edge of the place's
## own ground, with solid scanned trees planted out to `trees_to` metres.

const Fidelity := preload('res://maps/Fidelity.gd')

static func ready(name: String) -> bool:
	return FileAccess.file_exists(Fidelity.DIR + name + '_dem.json') and FileAccess.file_exists(Fidelity.DIR + name + '_dem.bin')


## edge: half the side of the place's own square ground, whose height(x, z)
## the hills meet along its border.
static func build(world, name: String, edge: float, sink := 0.0, trees_to := 470.0, seed_value := 7) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fidelity.DIR + name + '_dem.json'))
	var raw := FileAccess.get_file_as_bytes(Fidelity.DIR + name + '_dem.bin')
	var n := int(meta.grid)
	var cell := float(meta.cell_m)
	var mid := (n - 1) * .5
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		var z := (j - mid) * cell
		for i in n:
			var x := (i - mid) * cell
			var h := raw.decode_u16((j * n + i) * 2) * .1 - sink
			var out := Vector2(maxf(absf(x) - edge, 0.0), maxf(absf(z) - edge, 0.0)).length()
			if out < 90.0:
				var rim: float = world.height(clampf(x, -edge, edge), clampf(z, -edge, edge))
				h = lerpf(rim + out * .16, maxf(h, rim * .8), smoothstep(0.0, 90.0, out))
			if maxf(absf(x), absf(z)) < edge - .5: h -= minf(9.0, (edge - maxf(absf(x), absf(z))) * 1.4)
			hs[j * n + i] = h
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	pos.resize(n * n)
	nrm.resize(n * n)
	for j in n:
		for i in n:
			var k := j * n + i
			pos[k] = Vector3((i - mid) * cell, hs[k], (j - mid) * cell)
			var dx := (hs[j * n + mini(i + 1, n - 1)] - hs[j * n + maxi(i - 1, 0)]) / (2.0 * cell)
			var dz := (hs[mini(j + 1, n - 1) * n + i] - hs[maxi(j - 1, 0) * n + i]) / (2.0 * cell)
			nrm[k] = Vector3(-dx, 1, -dz).normalized()
	var mat := ShaderMaterial.new()
	mat.shader = load('res://maps/photoreal/ForestHill.gdshader')
	mat.set_shader_parameter('litter', Fidelity.scan('forest_leaves_02').albedo)
	mat.set_shader_parameter('trees_end', trees_to)
	# In pieces, so the hills behind the eye are not drawn.
	var chunk := 96
	for cj in range(0, n - 1, chunk):
		for ci in range(0, n - 1, chunk):
			var w := mini(chunk, n - 1 - ci) + 1
			var d := mini(chunk, n - 1 - cj) + 1
			var p := PackedVector3Array()
			var q := PackedVector3Array()
			var idx := PackedInt32Array()
			for j in d:
				p.append_array(pos.slice((cj + j) * n + ci, (cj + j) * n + ci + w))
				q.append_array(nrm.slice((cj + j) * n + ci, (cj + j) * n + ci + w))
			for j in d - 1:
				for i in w - 1:
					var wx := absf((ci + i + .5 - mid) * cell)
					var wz := absf((cj + j + .5 - mid) * cell)
					if maxf(wx, wz) < edge - 9.0: continue
					var a := j * w + i
					idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
			if idx.is_empty(): continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = p
			arrays[Mesh.ARRAY_NORMAL] = q
			arrays[Mesh.ARRAY_INDEX] = idx
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var land := MeshInstance3D.new()
			land.mesh = mesh
			land.material_override = mat
			land.name = 'ScanHill_%d_%d' % [ci / chunk, cj / chunk]
			land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(land)
	world.view_far = maxf(world.view_far, mid * cell * 1.45)
	_wood(world, hs, n, cell, edge, trees_to, seed_value)


static func _wood(world, hs: PackedFloat32Array, n: int, cell: float, edge: float, reach: float, seed_value: int) -> void:
	var trees = load('res://maps/photoreal/ScanTrees.gd')
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var stand := FastNoiseLite.new()
	stand.seed = seed_value
	stand.frequency = .011
	var mid := (n - 1) * .5
	var poses := {}
	for id in trees.KINDS: poses[id] = []
	var at := Vector2(-reach, -reach)
	while at.y < reach:
		# Closer together on the slopes that face the water, sparser beyond.
		var step := 5.2 if at.length() < 300.0 else 7.4
		var x := at.x + rng.randf_range(-.5, .5) * step
		var z := at.y + rng.randf_range(-.5, .5) * step
		at.x += step
		if at.x > reach: at = Vector2(-reach, at.y + 5.8)
		if maxf(absf(x), absf(z)) < edge + .5 or Vector2(x, z).length() > reach: continue
		var gx := x / cell + mid
		var gz := z / cell + mid
		var i := int(gx)
		var j := int(gz)
		var u := gx - i
		var v := gz - j
		var h := lerpf(lerpf(hs[j * n + i], hs[j * n + i + 1], u), lerpf(hs[(j + 1) * n + i], hs[(j + 1) * n + i + 1], u), v)
		var leafy := stand.get_noise_2d(x, z) + rng.randf_range(-.28, .28) - (h - 70.0) * .0022
		var id := 'broad_a' if leafy > .2 else ('broad_b' if leafy > .1 else ('fir_a' if leafy < -.22 else ('fir_b' if leafy < -.12 else ('pine_a' if rng.randf() < .6 else 'pine_b'))))
		var tall := rng.randf_range(8.0, 12.5) if id.begins_with('broad') else rng.randf_range(10.0, 19.0)
		poses[id].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(.9, 1.2), 1, rng.randf_range(.9, 1.2)) * tall), Vector3(x, h - .4, z)))
	trees.plant_far(world, poses, {'broad_a': .7, 'broad_b': .6})
