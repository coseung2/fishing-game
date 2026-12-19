extends "res://tests/CastLineTrial.gd"
## CI: (?m)^Rod guide thread: 15 checks, 0 failures, no writes$
## Exact Lake/Compatibility source; native injected controls, not a pixel or device test.
## Run after import in isolated CI HOME with --headless --audio-driver Dummy --script tests/RodGuideThreadTrial.gd

const GUIDES := [2, 4, 6, 8, 10, 11]
var thread: MeshInstance3D

func _initialize() -> void:
	_run_thread.call_deferred()

func _guide_attached() -> bool:
	if not is_instance_valid(thread) or not thread.is_visible_in_tree() or thread.mesh == null or thread.mesh.get_surface_count() != 1:
		return false
	var gear = lake.gear
	var expected := PackedVector3Array([gear.rod.to_global(Vector3(0, -.041, -.303))])
	for i in GUIDES:
		var eyes: Array[MeshInstance3D] = []
		for child in gear.pieces[i].get_children():
			if child is MeshInstance3D and child.mesh is TorusMesh:
				eyes.append(child)
		if eyes.size() != 1:
			return false
		expected.append(eyes[0].global_position)
	expected.append(gear.tip.global_position)
	var arrays := thread.mesh.surface_get_arrays(0)
	if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() != (expected.size() - 1) * SIDES * 6:
		return false
	for i in expected.size():
		var centre := Vector3.ZERO
		for j in SIDES:
			var vi := (i * SIDES + j) * 6 if i + 1 < expected.size() else ((i - 1) * SIDES + j) * 6 + 4
			var point := thread.to_global(vertices[vi])
			if not point.is_finite() or absf(point.distance_to(expected[i]) - .00125) > TOL:
				return false
			centre += point
		if (centre / SIDES).distance_to(expected[i]) > TOL:
			return false
	return true

func _arrow(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_LEFT
	event.physical_keycode = KEY_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _run_thread() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if DisplayServer.get_name() != "headless" or Engine.get_version_info().hex != 0x040601 or Engine.physics_ticks_per_second != 60 \
			or not home.is_absolute_path() or data != home.path_join("data") or not OS.get_user_data_dir().begins_with(data + "/") \
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot"):
		printerr("Use the isolated CI copy and Godot 4.6.1 at 60 Hz.")
		quit(2)
		return
	var folder := DirAccess.create_temp("sanbit-guide-thread-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null:
		quit(2)
		return
	var path := folder.get_current_dir()
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("journal.json")
	lake.aquarium_save_path = path.path_join("decor.json")
	lake._shop_profile_dir = path
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process(false)
	lake.landing.set_process(false)
	await process_frame
	mouse(true)
	mouse(false)
	key(KEY_R)
	await tick()
	var f = lake.f
	var gear = lake.gear
	var line: MeshInstance3D = gear.line
	thread = gear.rod.get_node_or_null("GuideThread") as MeshInstance3D
	check(is_instance_valid(thread) and thread.get_parent() == gear.rod and thread.layers == 2
		and thread.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and thread.material_override == line.material_override,
		"one stock-layer child, matched filament material, no shadow")
	check(f.phase == "idle" and not line.visible and _guide_attached(), "rest: attached to spool, all six eyes and stock tip")
	if is_instance_valid(thread):
		key(KEY_V)
		seed(92146)
		mouse(true)
		for i in 39: await tick()
		check(f.phase == "charge" and not line.visible and _guide_attached(), "charge: thread stays on all moving eyes with no free span")
		mouse(false)
		gear.update_gear(f)
		var start: Vector3 = f.start
		var end: Vector3 = f.target
		var heading := ((end - start) * Vector3(1, 0, 1)).normalized()
		check(f.phase == "flight" and f.timer == 0.0 and not line.visible and _guide_attached(), "first release frame: no backward free span and guide line stays joined")
		var flight_frames := 0
		var any_bend := false
		var joined := true
		var arc := true
		var free_joined := true
		for i in 44:
			await tick()
			if f.phase != "flight": break
			flight_frames += 1
			var t := minf(f.timer / .64, 1.0)
			arc = arc and f.bob.is_equal_approx(start.lerp(end, t) + Vector3.UP * 3.5 * sin(PI * t))
			any_bend = any_bend or gear.tip.position.y < -.05
			joined = joined and _guide_attached()
			if line.visible:
				free_joined = free_joined and (mesh_bow(line, gear.tip.global_position, f.bob, heading) >= 0.0 if line.mesh is ImmediateMesh \
					else straight_joins(line, gear.tip.global_position, f.bob))
			if i == 7:
				var pose: Transform3D = gear.rod.transform
				var clock: float = f.timer
				key(KEY_ESCAPE)
				for j in 3: await tick()
				check(lake.screen == "pause" and f.timer == clock and not thread.is_visible_in_tree()
					and gear.rod.transform.is_equal_approx(pose), "pause hides inherited thread without advancing accepted cast")
				key(KEY_ENTER)
				check(lake.screen == "play" and f.timer == clock and _guide_attached()
					and gear.rod.transform.is_equal_approx(pose), "resume keeps the same attachment")
		check(joined and any_bend and flight_frames == 38, "all 38 air updates remain joined including bent eyelets")
		check(arc and free_joined, "unchanged stock arc and floating-end joins")
		check(f.phase == "wait" and _guide_attached() and straight_joins(line, gear.tip.global_position, end)
			and lake.ring_at.is_equal_approx(end), "same splash and straight legacy waiting span")
		key(KEY_V)
		for i in 345:
			if f.phase != "wait": break
			await tick()
		check(f.phase == "bite" and _guide_attached(), "normal untouched bite")
		mouse(true)
		var fight_join := true
		for i in 6:
			await tick()
			fight_join = fight_join and f.phase == "fight" and _guide_attached() and gear.tip.position.y < -.05
		check(fight_join, "actual fight bent guides stay joined without altering the tip")
		key(KEY_Q)
		mouse(false)
		await tick()
		check(f.phase == "idle" and not line.visible and _guide_attached(), "cancel returns to the same neutral thread")
		key(KEY_R)
		_arrow(true)
		for i in 99: await tick()
		_arrow(false)
		key(KEY_V)
		var splash: Vector3 = lake.ring_at
		mouse(true)
		await tick()
		check(f.phase == "charge" and not line.visible and _guide_attached(), "land-facing charge still only shows rod thread")
		mouse(false)
		await tick()
		check(f.phase == "idle" and _guide_attached() and not line.visible and not gear.bob.visible and lake.ring_at == splash,
			"actual dry release is declined; no free span, float or splash")
	check(lake.records.is_empty() and folder.get_files().is_empty() and folder.get_directories().is_empty(), "no record or profile written")
	lake.free()
	folder = null
	if DirAccess.remove_absolute(path) != OK or checks != 15: failures += 1
	print("Rod guide thread: %d checks, %d failures, no writes" % [checks, failures])
	quit(0 if failures == 0 else 1)
