extends SceneTree

# godot --headless --audio-driver Dummy --script tests/SpecimenTrial.gd
const Specimen := preload("res://Specimen.gd")
const MODELS := {1: "common-carp", 2: "amur-catfish", 3: "japanese-seabass", 4: "rainbow-trout"}
const TROUT_SPECULAR := 0.35
const STOCK_SPECULAR := 0.5
const MAX_GLB_BYTES := 1_048_576
const MAX_TRIANGLES := 16_000
const HOOK := Vector3(0.47, 0, 0)
var failures := 0
var missing_seabass := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _spawn(parent: Node3D, slot: int) -> Specimen:
	var fish := Specimen.new()
	parent.add_child(fish)
	fish.setup(slot)
	return fish


func _run() -> void:
	# Only run the missing control in a clean, isolated project copy with
	# the whole slot-3 import absent, never on the normal game checkout.
	missing_seabass = OS.get_cmdline_user_args().has("--expect-missing-seabass")
	_check(ResourceLoader.exists("res://assets/fish/japanese-seabass.glb", "PackedScene")
			!= missing_seabass, "Unexpected availability of the exact slot-3 rig")
	var tank := Node3D.new()
	var camera := Camera3D.new()
	root.add_child(tank)
	root.add_child(camera)
	camera.position = Vector3(4, 3, 5)
	camera.rotation = Vector3(0.1, 0.7, 0)

	for slot in MODELS:
		if slot != 3 or not missing_seabass:
			await _check_rig(slot, tank, camera)
	_check_mixed_school(tank)

	var fish := _spawn(tank, 1)
	for slot in ([0, 3] if missing_seabass else [0]):
		fish.setup(slot)
		_check(fish.mesh != null and fish.get_child_count() == 0, "Profile %d" % slot)
		var material := fish.material_override as ShaderMaterial
		_check(material != null and material.get_shader_parameter("skin_tex") != null,
				"Profile %d has no skin" % slot)
		fish.motion(11.0, 0.16)
		_check(material != null and material.get_shader_parameter("rate") == 11.0,
				"Profile %d motion" % slot)
		fish.setup(4)
		_check(fish.mesh == null and fish.material_override == null, "Stale profile")
		_check(fish.get_child_count() == 1, "Expected exactly one rig")

	tank.queue_free()
	camera.queue_free()
	await process_frame
	if missing_seabass:
		print("Specimen missing seabass control: 3 rig slots, 2 profiles, %d failures" % failures)
	else:
		print("Specimen trial: 4 rig slots, 1 profile, %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _check_rig(slot: int, tank: Node3D, camera: Camera3D) -> void:
	var file := FileAccess.open("res://assets/fish/%s.glb" % MODELS[slot], FileAccess.READ)
	_check(file != null and file.get_length() <= MAX_GLB_BYTES, "Asset budget in slot %d" % slot)
	var fish := _spawn(tank, slot)
	var other := _spawn(tank, slot)
	var parts := fish.find_children("*", "MeshInstance3D", true, false)
	_check(parts.size() == 1 and fish.mesh == null, "Expected a rig in slot %d" % slot)
	if parts.size() != 1:
		fish.free()
		other.free()
		return
	var part := parts[0] as MeshInstance3D
	var skeleton := part.get_node(part.skeleton) as Skeleton3D
	var anim := fish.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var peer := other.find_child("AnimationPlayer", true, false) as AnimationPlayer
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	peer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var peer_time := peer.current_animation_position
	var peer_speed := peer.speed_scale
	_check(str(part.name) == MODELS[slot] + "_skinned", "Incorrect species in slot %d" % slot)
	_check(part.layers == 2 and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Rig visible in mirror or casting shadows")
	_check(part.mesh.get_surface_count() == 3, "Expected skin, fins and eyes")
	var index_count := 0
	for surface in part.mesh.get_surface_count():
		index_count += part.mesh.surface_get_array_index_len(surface)
	_check(index_count > 0 and index_count <= 3 * MAX_TRIANGLES, "LOD0 triangle budget")
	if slot == 3:
		var fin := part.mesh.surface_get_material(1) as StandardMaterial3D
		_check(skeleton.get_bone_count() == 15 and index_count == 3 * 13922,
				"Slot 3 authored skeleton or topology changed")
		_check(fin != null and fin.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
				and part.get_surface_override_material(1) == null
				and fin.albedo_texture != null and fin.albedo_texture.get_size() == Vector2(256, 200),
				"Slot 3 lost its original opaque fin surface")
	var skin := part.mesh.surface_get_material(0) as StandardMaterial3D
	_check(skin != null and skin.albedo_texture != null and skin.normal_texture != null,
			"Missing skin maps")
	var eye := part.mesh.surface_get_material(2) as StandardMaterial3D
	_check(eye != null and eye.vertex_color_use_as_albedo, "Eye shading lost its iris colours")
	_check_cornea(slot, part, other, eye)
	var size := part.get_aabb().size.x
	_check(is_equal_approx(size * part.global_basis.x.length(), 1.0), "Wrong base length")

	# Independent of the adapter constants: locate the +X lip in imported
	# skin vertices and evaluate its actual bind matrix and head pose.
	var attrs := part.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = attrs[Mesh.ARRAY_VERTEX]
	var lip := 0
	for index in verts.size():
		if verts[index].x > verts[lip].x:
			lip = index
	var bind: int = attrs[Mesh.ARRAY_BONES][lip * 4]
	var head := skeleton.find_bone(part.skin.get_bind_name(bind))
	var caudal := skeleton.find_bone("caudal")
	var vertex := part.skin.get_bind_pose(bind) * verts[lip]
	_check(head >= 0 and caudal >= 0 and attrs[Mesh.ARRAY_WEIGHTS][lip * 4] > 0.999,
			"Invalid rig or lip weights")

	# Fight, reparent for inspection, and release back into world space.
	for state in [[14.0, 0.16, &"Swim", 0.64], [4.0, 0.038, &"Hover", 1.25],
			[11.0, 0.16, &"Swim", 0.64]]:
		var parent := camera if state[2] == &"Hover" else tank
		if fish.get_parent() != parent:
			fish.reparent(parent)
		fish.scale = Vector3.ONE * state[3]
		fish.motion(state[0], state[1])
		anim.advance(0.2)
		_check(anim.current_animation == state[2], "Unexpected clip for slot %d" % slot)
		_check(anim.get_animation(state[2]).loop_mode == Animation.LOOP_LINEAR, "Not looping")
		_check(is_equal_approx(size * part.global_basis.x.length(), state[3]), "Scale applied twice")
		_check(is_equal_approx(anim.speed_scale * TAU / anim.current_animation_length, state[0]),
				"Unexpected swimming cadence")
		var start := Vector3.ZERO
		var bend := 0.0
		for quarter in 4:
			anim.seek(anim.current_animation_length * quarter / 4.0, true)
			await process_frame
			var point := skeleton.get_bone_global_pose(head) * vertex
			var lip_local := fish.to_local(part.to_global(point))
			_check(lip_local.distance_to(HOOK) < 0.0001,
					"Detached lip (%d, %s, %d): %s" % [slot, state[2], quarter, lip_local])
			var tail := skeleton.get_bone_global_pose(caudal).origin
			if quarter == 0:
				start = tail
			bend = maxf(bend, tail.distance_to(start))
		_check(bend > 0.001, "No tail movement for slot %d" % slot)
		_check(peer.current_animation == &"Swim" and peer.current_animation_position == peer_time
				and peer.speed_scale == peer_speed,
				"Animation leaked to tank mate")

	fish.setup(slot)
	_check(not is_instance_valid(anim) and fish.get_child_count() == 1, "Stale animator")
	fish.queue_free()
	other.queue_free()
	await process_frame
	_check(not is_instance_valid(fish) and not is_instance_valid(peer), "Actor leak")


func _check_cornea(slot: int, part: MeshInstance3D, peer: Node3D, eye: StandardMaterial3D) -> void:
	var peer_parts := peer.find_children("*", "MeshInstance3D", true, false)
	_check(peer_parts.size() == 1, "Missing peer rig")
	if peer_parts.size() != 1 or eye == null:
		return
	var peer_part := peer_parts[0] as MeshInstance3D
	_check(part.get_surface_override_material(0) == null and
			part.get_surface_override_material(1) == null, "Fish skin/fins must stay imported")
	_check(eye == peer_part.mesh.surface_get_material(2) and not eye.vertex_color_is_srgb
			and is_equal_approx(eye.metallic_specular, STOCK_SPECULAR),
			"Shared base eye material was mutated")
	var corrected := part.get_surface_override_material(2) as ShaderMaterial
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_check(part.get_surface_override_material(2) == null, "Non-Compatibility eye override")
		return
	_check(corrected != null, "Compatibility eye is missing the colour-space correction")
	if corrected == null:
		return
	_check(corrected.shader == preload("res://Cornea.gdshader"), "Incorrect cornea shader")
	_check(corrected == peer_part.get_surface_override_material(2), "Cornea shader not reused")
	_check(is_equal_approx(corrected.get_shader_parameter("eye_roughness"), eye.roughness)
			and is_equal_approx(corrected.get_shader_parameter("eye_metallic"), eye.metallic),
			"Cornea roughness or metallic factor changed")
	var wanted := TROUT_SPECULAR if slot == 4 else STOCK_SPECULAR
	_check(is_equal_approx(corrected.get_shader_parameter("eye_specular"), wanted),
			"Cornea specular differs from the approved value for slot %d" % slot)

	_check_unsupported_cornea(part, eye)


func _check_mixed_school(tank: Node3D) -> void:
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var members: Array[Specimen] = []
	var shared_trout_eye: ShaderMaterial
	# Staging art must not advance the RNG used for the next actual catch.
	seed(43119)
	var next_roll := randi()
	seed(43119)
	for slot in [4, 0, 2, 3, 1, 4]:
		var fish := _spawn(tank, slot)
		members.append(fish)
		if slot not in MODELS or (slot == 3 and missing_seabass):
			var legacy := fish.material_override as ShaderMaterial
			var texture := legacy.get_shader_parameter("skin_tex") as Texture2D if legacy != null else null
			_check(fish.mesh != null and fish.get_child_count() == 0 and texture != null
					and texture.resource_path == "res://catch/fish%d.webp" % slot,
					"Mixed school changed the original profile for slot %d" % slot)
			continue
		var part := fish.find_child("*_skinned", true, false) as MeshInstance3D
		_check(part != null and str(part.name) == MODELS[slot] + "_skinned",
				"Mixed school selected the wrong rig for slot %d" % slot)
		if part == null:
			continue
		var actual := part.get_surface_override_material(2) as ShaderMaterial
		if not compatibility:
			_check(part.get_surface_override_material(2) == null, "Mixed school overrode a non-Compatibility eye")
			continue
		var wanted := TROUT_SPECULAR if slot == 4 else STOCK_SPECULAR
		_check(actual != null and is_equal_approx(actual.get_shader_parameter("eye_specular"), wanted),
				"Mixed cornea cache used the wrong factor for slot %d" % slot)
		if slot == 4 and actual != null:
			if shared_trout_eye == null:
				shared_trout_eye = actual
			else:
				_check(shared_trout_eye == actual, "The two trout did not share the same immutable override")
	_check(randi() == next_roll, "Fish setup changed the shared gameplay RNG")
	for fish in members:
		fish.free()


func _check_unsupported_cornea(part: MeshInstance3D, eye: StandardMaterial3D) -> void:
	var adapter := Specimen.new()
	var probe := MeshInstance3D.new()
	var test_mesh := part.mesh.duplicate() as Mesh
	probe.mesh = test_mesh
	var normal := Image.create_empty(1, 1, false, Image.FORMAT_RGB8)
	normal.fill(Color(0.5, 0.5, 1.0))
	for feature in ["alpha", "non-back cull", "normal map"]:
		var candidate := eye.duplicate() as StandardMaterial3D
		match feature:
			"alpha":
				candidate.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			"non-back cull":
				candidate.cull_mode = BaseMaterial3D.CULL_DISABLED
			"normal map":
				candidate.normal_enabled = true
				candidate.normal_texture = ImageTexture.create_from_image(normal)
		test_mesh.surface_set_material(2, candidate)
		probe.set_surface_override_material(2, null)
		adapter._apply_compatibility_cornea(probe)
		_check(probe.get_surface_override_material(2) == null,
				"Unsupported cornea must stay imported: %s" % feature)
		_check(test_mesh.surface_get_material(2) == candidate
				and part.mesh.surface_get_material(2) == eye,
				"Material probing must not mutate the imported mesh: %s" % feature)
	adapter.free()
	probe.free()
