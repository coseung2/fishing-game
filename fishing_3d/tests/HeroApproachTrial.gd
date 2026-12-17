extends SceneTree
## CI: Hero approach: 5 round trips, 5 casts, 0 failures

var lake
var walker: CharacterBody3D
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _key_w(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	lake = preload("res://Lake.tscn").instantiate()
	lake.save_path = "user://hero-approach-test-%s.json" % Time.get_ticks_usec()
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process_input(false)
	lake.f.toggle_bail()
	walker = lake.p
	_check_art()
	var route := [Vector2(3.6, 42.0), Vector2(0.0, 38.8), Vector2(0.0, 35.9),
			Vector2(0.0, 38.8), Vector2(3.6, 42.0), Vector2(6.4, 42.0)]
	for pass_index in 5:
		walker.position = Vector3(6.4, 0.72, 42)
		walker.velocity = Vector3.ZERO
		for j in 18:
			await physics_frame
			walker.step(1.0 / 60.0, true)
		for i in route.size():
			var target: Vector2 = route[i]
			if not await _walk(target):
				_check(false, "Walk %d, leg %d to %s blocked at %s" %
						[pass_index + 1, i + 1, target, walker.position])
				quit(1)
				return
			if i == 2:
				_cast()
		print("Hero approach round trip %d/5" % (pass_index + 1))
	print("Hero approach: 5 round trips, 5 casts, %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _walk(target: Vector2) -> bool:
	_key_w(true)
	for i in 320:
		await physics_frame
		var delta := target - Vector2(walker.position.x, walker.position.z)
		if delta.length() <= 0.17:
			_key_w(false)
			walker.velocity = Vector3.ZERO
			return walker.is_on_floor()
		walker.rotation.y = atan2(-delta.x, -delta.y)
		walker.step(1.0 / 60.0, true)
	_key_w(false)
	return false


func _cast() -> void:
	walker.rotation.y = 0.0
	var fishing = lake.f
	fishing.click(true, walker, lake.w)
	fishing.tick(0.7, walker)
	fishing.click(false, walker, lake.w)
	_check(fishing.phase == "flight" and lake.w.height(fishing.target.x, fishing.target.z) < -0.12,
			"The normal dock cast did not reach open water")
	fishing.cancel()


func _check_art() -> void:
	var group := lake.w.get_node_or_null("HeroApproach") as Node3D
	_check(group != null, "Missing approach group")
	if group == null:
		return
	var meshes := group.find_children("*", "MeshInstance3D", true, false)
	_check(meshes.size() == 5, "Approach surface budget")
	_check(group.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"Cosmetic approach created collision")
	_check(group.find_children("*", "Light3D", true, false).is_empty(),
			"Cosmetic approach added a light")
	var triangles := 0
	for part: MeshInstance3D in meshes:
		_check(part.layers == 1 and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Approach changed reflection layers or added shadow casters")
		var material := part.material_override as StandardMaterial3D
		_check(material != null and material.albedo_texture != null and material.normal_texture != null
				and material.roughness_texture != null, "Missing existing PBR maps: %s" % part.name)
		for s in part.mesh.get_surface_count():
			var attr := part.mesh.surface_get_arrays(s)
			var count: int = attr[Mesh.ARRAY_INDEX].size() if attr[Mesh.ARRAY_INDEX] else 0
			triangles += floori(float(count if count > 0 else attr[Mesh.ARRAY_VERTEX].size()) / 3.0)
	_check(triangles == 180, "Expected 180 approach triangles; found %d" % triangles)
	var path := group.get_node_or_null("WeatheredGravel") as MeshInstance3D
	_check(path != null, "Missing WeatheredGravel")
	if path != null:
		# Mesh positions are authored in lake-local metres; include both
		# assembly transforms so a future reposition cannot avoid this test.
		var bounds: AABB = (group.transform * path.transform) * path.get_aabb()
		_check(bounds.position.z >= 39.06 and bounds.position.z <= 39.08,
				"Gravel must end on the yard clear of the first deck plank")
		_check(bounds.end.x >= 4.40 and bounds.end.x <= 4.44
				and bounds.position.z <= 42.0 and bounds.end.z >= 42.0,
				"Gravel must start outside the west threshold at z=42")
		var attrs := path.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = attrs[Mesh.ARRAY_VERTEX]
		var landfall := 0
		var west := INF
		var east := -INF
		for vertex in points:
			var point := group.transform * (path.transform * vertex)
			if absf(point.z - 39.07) < 0.02:
				landfall += 1
				west = minf(west, point.x)
				east = maxf(east, point.x)
		_check(landfall >= 7 and west >= -1.5 and east <= 1.5 and west < 0 and east > 0,
				"Gravel landfall must span the centre of the dock width")
		var gravel := path.material_override as StandardMaterial3D
		var colors: PackedColorArray = attrs[Mesh.ARRAY_COLOR]
		var faint := 0
		var core := 0
		for color in colors:
			faint += int(color.a <= 0.01)
			core += int(color.a >= 0.6)
		_check(gravel != null and gravel.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
				and faint > 0 and core > 0, "Missing local gravel feathering")
	print("Hero approach: %d meshes, %d triangles" % [meshes.size(), triangles])
