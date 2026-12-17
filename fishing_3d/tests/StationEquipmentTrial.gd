extends "res://tests/DirectFightTrial.gd"
## CI: (?m)^Station equipment: 4 mounts, 1510 triangles, west door and counter, no writes$
## Stock Lake, injected native input, 60 Hz. Geometry and sight rays, not rendered pixels.
## Only run through the disposable Linux copy used by ci/godot_web_gate.py.

# Triangle count, palette count and independently calculated world bounds (metres).
const PARTS := {
	"rescue_paddle": [308, 6, Vector3(5.948, 1.306, 39.133), Vector3(6.172, 2.740, 39.236)],
	"hanging_scale": [696, 5, Vector3(6.530, 1.93069, 39.133), Vector3(6.830, 2.504, 39.232)],
	"split_ring_pliers": [204, 4, Vector3(7.09249, 2.04668, 39.133), Vector3(7.22751, 2.3115, 39.201)],
	"measuring_board": [302, 5, Vector3(6.370, 1.5775, 39.133), Vector3(7.470, 1.7425, 39.232)],
}


func _triangle_count(part: MeshInstance3D, spec: Array) -> int:
	var mesh := part.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return -1
	var arrays := mesh.surface_get_arrays(0)
	if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array
			and arrays[Mesh.ARRAY_COLOR] is PackedColorArray and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array):
		return -1
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if points.is_empty() or normals.size() != points.size() or colors.size() != points.size():
		return -1
	if indices.is_empty() or indices.size() % 3 != 0:
		return -1
	var palette := {}
	var bounds := AABB(part.to_global(points[0]), Vector3.ZERO)
	for i in points.size():
		var color := colors[i]
		var vertex := part.to_global(points[i])
		if not vertex.is_finite() or not normals[i].is_finite() or absf(normals[i].length() - 1.0) > 0.002:
			return -1
		if color.a != 1.0 or not Vector3(color.r, color.g, color.b).is_finite():
			return -1
		palette[color.to_rgba32()] = true
		bounds = bounds.expand(vertex)
	for index in indices:
		if index < 0 or index >= points.size():
			return -1
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		if (b - a).cross(c - a).length() < 0.000002:
			return -1
	if (palette.size() != spec[1] or bounds.position.distance_to(spec[2]) >= 0.0005
			or bounds.end.distance_to(spec[3]) >= 0.0005):
		return -1
	return floori(float(indices.size()) / 3.0)


func _equipment() -> bool:
	var group := lake.w.get_node_or_null("StationEquipment") as Node3D
	if not _need(group != null and group.get_class() == "Node3D" and group.get_child_count(true) == PARTS.size(),
			"one scenery group, four direct children"):
		return false
	var eye: Camera3D = lake.p.eye
	var shared: StandardMaterial3D
	var triangles := 0
	for id: String in PARTS:
		var part := group.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not _need(part != null and part.get_child_count(true) == 0 and part.is_visible_in_tree()
				and part.layers == 1 and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				and part.visibility_range_end == 18.0 and part.material_overlay == null, id + " static leaf"):
			return false
		var mat := part.material_override as StandardMaterial3D
		if not _need(mat != null and (shared == null or mat == shared) and mat.next_pass == null
				and mat.vertex_color_use_as_albedo and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
				and mat.albedo_color.a == 1.0 and is_equal_approx(mat.roughness, 0.58), id + " shared opaque paint"):
			return false
		shared = mat
		var count := _triangle_count(part, PARTS[id])
		if not _need(count == PARTS[id][0], id + " indexed geometry, palette and wall fit"):
			return false
		triangles += count
		# Look through each mount from the real standing eye. No earlier collider
		# (including a new tool body) may replace the north wall at z=39.135.
		var target := part.global_position
		var query := PhysicsRayQueryParameters3D.create(eye.global_position, target + Vector3.FORWARD * 0.05)
		query.exclude = [lake.p.get_rid()]
		var hit := eye.get_world_3d().direct_space_state.intersect_ray(query)
		if not _need((-eye.global_basis.z).dot(eye.global_position.direction_to(target)) > 0.84
				and hit.get("collider") is StaticBody3D and hit.collider.get_parent() == lake.w
				and absf(hit.position.z - 39.135) < 0.002 and hit.normal.z > 0.99, id + " wall sight line"):
			return false
	return _need(triangles == 1510 and triangles <= 2000, "mesh budget")


func _walk_in() -> bool:
	await physics_frame
	_button(LEFT, true)
	_button(LEFT, false)
	_tap(KEY_R)
	await _ticks(39)
	if not _need(lake.screen == "play" and _xz(lake.p.position).distance_to(Vector2(0, 36)) < 0.02
			and lake.p.is_on_floor(), "ordinary R start on dock"):
		return false
	_key(KEY_S, true, true)
	await _ticks(54)
	_key(KEY_S, false, true)
	await _ticks(18)
	_key(KEY_D, true, true)
	_key(KEY_S, true, true)
	await _ticks(90)
	_key(KEY_S, false, true)
	_key(KEY_D, false, true)
	await _ticks(18)
	var outside: Vector3 = lake.p.position
	if not _need(outside.x > 3.0 and outside.x < 3.7 and absf(outside.z - 42.0) < 0.4
			and lake.p.is_on_floor() and not lake._can_open_shop(), "approach from west"):
		return false
	_key(KEY_D, true, true)
	await _ticks(80)
	_key(KEY_D, false, true)
	await _ticks(18)
	if not _need(lake.p.is_on_floor() and lake.p.position.x > 6.3 and lake.p.eye.current, "cross west door"):
		return false
	if not _equipment():
		return false
	_tap(KEY_E)
	if not _need(lake.screen == "play" and not lake._can_open_shop(), "tools are scenery, not the counter"):
		return false
	for _i in 3:
		_turn(PI / (6.0 * 0.0024))
	await _ticks(2)
	if not _need(lake._can_open_shop(), "face actual counter"):
		return false
	_tap(KEY_E)
	var shop: Node = lake.station_shop
	if not _need(lake.screen == "shop" and shop._backdrop.visible and shop._access_reason == "unowned"
			and shop._line_buy.disabled and shop._shrimp_buy.disabled and lake._shop_wallet == null
			and not lake._can_offer_catch_reward(), "unowned visit, no purchase or reward"):
		return false
	_tap(KEY_ESCAPE)
	if not _need(lake.screen == "pause" and not shop._backdrop.visible, "neutral pause"):
		return false
	_tap(KEY_ENTER)
	await _ticks(2)
	return _need(lake.screen == "play" and not lake.pointer.down and lake.f.phase == "idle"
		and not lake.f.held and lake.pending.is_empty() and lake.records.is_empty(), "return without casting")


func _initialize() -> void:
	_station_run.call_deferred()


func _station_run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040601 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or not home.get_file().begins_with("fishing-gate-")
			or data != home.path_join("data") or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		quit(2)
		return
	var folder := DirAccess.create_temp("station-gear-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null:
		quit(2)
		return
	folder.include_hidden = true
	if not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("catch.json")
	lake.aquarium_save_path = path.path_join("decor.json")
	lake._shop_profile_dir = path
	root.add_child(lake)
	var passed: bool = await _walk_in()
	for code in [KEY_S, KEY_D]:
		_key(code, false, true)
	lake.free()
	var empty := folder.get_files().is_empty() and folder.get_directories().is_empty()
	folder = null
	if not empty or DirAccess.remove_absolute(path) != OK or not passed or not fault.is_empty():
		quit(1)
		return
	print("Station equipment: 4 mounts, 1510 triangles, west door and counter, no writes")
	quit(0)
