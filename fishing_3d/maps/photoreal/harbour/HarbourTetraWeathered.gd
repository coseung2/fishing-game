extends RefCounted
## Optional visual-only replacement for the Solbaram armour unit.
## Called from HarbourTetra.batch_variants before its legacy paths.
## No geometry placement, physics, camera-dependent variant or world RNG changes.
const MODEL := "res://assets/photoreal/boulders/harbour_tetrapod_weathered.glb"
const WEATHER_SHADER := preload("res://maps/photoreal/harbour/HarbourTetraWeathered.gdshader")
const CHUNK := 17.0
const NEAR := 30.0
const MID := 65.0
const NAMES := ["near", "mid", "far"]
const PARAMS := ["base_color", "seed_value", "detail_mix", "detail_albedo", "detail_normal", "detail_arm"]

## Stable local structural hash (centimetre position, existing colour-group seed).
## Independent of camera, current LOD, movement and creation order.
static func variant_for(pose: Transform3D, seed_value: int) -> int:
	var p := pose.origin
	var h := (roundi(p.x * 100.0) * 73856093) ^ (roundi(p.y * 100.0) * 19349663) ^ (roundi(p.z * 100.0) * 83492791) ^ (seed_value * 2654435761)
	return posmod(h, 3)

static func _mesh_key(variant: int, lod: String) -> String:
	return "weathered_%d_%s" % [variant, lod]

## ResourceLoader is used only after existence check; don't leave a partially
## installed replacement in the view. Mesh children are identity-transformed
## (verified by isolated import), since legacy batching consumes mesh resources.
static func load_meshes() -> Dictionary:
	if not ResourceLoader.exists(MODEL):
		return {}
	var packed := ResourceLoader.load(MODEL) as PackedScene
	if packed == null:
		return {}
	var scene := packed.instantiate()
	var out: Dictionary = {}
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var instance := n as MeshInstance3D
		if instance == null or instance.mesh == null:
			continue
		var raw: Node = instance
		var identity := true
		while raw != null:
			if raw is Node3D and not (raw as Node3D).transform.is_equal_approx(Transform3D.IDENTITY):
				identity = false
			if raw == scene:
				break
			raw = raw.get_parent()
		if identity:
			out[String(instance.name)] = instance.mesh
	scene.free()
	for v in 3:
		for lod in NAMES:
			if not out.has(_mesh_key(v, lod)):
				return {}
	return out

static func _weather_material(original: ShaderMaterial) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WEATHER_SHADER
	for key in PARAMS:
		var value: Variant = original.get_shader_parameter(key)
		if value != null:
			mat.set_shader_parameter(key, value)
	return mat

## Uses original passed poses, colour style values, label prefix and no colliders.
## Returns false BEFORE adding children when assets/materials unavailable, so
## caller can keep the existing procedural + previous GLB fallback.
static func batch_if_available(world: Node, poses: Array, tint_material: ShaderMaterial, seed_value: int, label: String) -> bool:
	var meshes := load_meshes()
	if meshes.is_empty() or tint_material == null:
		return false
	if poses.is_empty():
		return true
	var mat := _weather_material(tint_material)
	var groups: Dictionary = {}
	var styles: Array[Color] = []
	# Consume legacy group RNG exactly as HarbourTetra.batch_variants does:
	# discarded shape draw, then three style draws. Keep existing tint variation.
	var rng := RandomNumberGenerator.new()
	rng.seed = 919372 + seed_value * 2317
	for i in poses.size():
		rng.randi_range(0, 3)
		styles.append(Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
		var pose: Transform3D = poses[i]
		var shape := variant_for(pose, seed_value)
		# Low armour at the water line keeps an intact support limb: the broken
		# leg variant left one arm reaching out with nothing beneath it.
		if pose.origin.y < .8 and shape == 2:
			shape = 0
		var c := Vector3i(shape, floori(pose.origin.x / CHUNK), floori(pose.origin.z / CHUNK))
		if not groups.has(c):
			groups[c] = []
		groups[c].append(i)
	for c: Vector3i in groups:
		var ids: Array = groups[c]
		var source_poses: Array[Transform3D] = []
		var source_styles: Array[Color] = []
		for original_index in ids:
			source_poses.append(poses[original_index])
			source_styles.append(styles[original_index])
		# All LODs use the same conservative union AABB. Visibility-range origin
		# and beacon-layer intersection cannot drift across decimated meshes.
		var common_box := AABB()
		var have_box := false
		for pose in source_poses:
			for lod in NAMES:
				var lod_mesh := meshes[_mesh_key(c.x, lod)] as Mesh
				var box := pose * lod_mesh.get_aabb()
				common_box = common_box.merge(box) if have_box else box
				have_box = true
		for lod in NAMES:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[_mesh_key(c.x, lod)]
			mm.instance_count = ids.size()
			mm.custom_aabb = common_box
			for k in ids.size():
				mm.set_instance_transform(k, source_poses[k])
				mm.set_instance_custom_data(k, source_styles[k])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = mat
			node.name = "%s_weathered_%d_%d_%d_%s" % [label, c.x, c.y, c.z, lod]
			node.visibility_range_begin = 0.0 if lod == "near" else (NEAR if lod == "mid" else MID)
			node.visibility_range_end = NEAR if lod == "near" else (MID if lod == "mid" else 0.0)
			# Existing beacon and debug tools can find original placement data.
			node.set_meta("source_poses", source_poses.duplicate())
			node.set_meta("source_indices", ids.duplicate())
			node.set_meta("source_custom", source_styles.duplicate())
			node.set_meta("source_base", label)
			node.set_meta("source_seed", seed_value)
			node.set_meta("tetra_variant", c.x)
			world.add_child(node)
	return true
