extends SceneTree
## Real engine input events through casting, fighting, management, and save/load.
## Automated evidence; this does not label itself as a human playtest.
var game: Node
var failures: Array[String] = []
var capture_dir := ""


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok:
		failures.append(description)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	event = InputEventKey.new()
	event.keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame


func mouse(pressed: bool, point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame


func capture(name: String) -> void:
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await game.save_visual_snapshot(capture_dir, name + ".png")


func wait_phase(target: int, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while game.phase != target and Time.get_ticks_msec() < deadline:
		await process_frame
	return game.phase == target


func run() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	capture_dir = game._user_arg_value("--snapshot-dir")
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	game.start_new_game()
	game.telemetry_source_override = "engine_input_acceptance"
	check(game.current_region_map != null and game.current_region_map.is_ready(), "new game initializes live map collision and shoreline fishing")
	check(game.is_walkable(game.player_pos), "new game starts on walkable land")
	check(game.fishing_audio.calm.playing, "music stream is playing")
	check(game.fishing_audio.calm.stream.get_length() >= 20, "full length music asset loaded")
	seed(61003)
	# Keep the game clock/render loop running. Only relocate to a known fishing point.
	for round_index in 3:
		game.view_mode = 0
		game.player_pos = Vector2(game.fishing_spots[1]["pos"])
		await mouse(true, Vector2(683, 450))
		check(game.phase == 1, "mouse hold enters aiming, round %d" % round_index)
		await create_timer(0.72).timeout
		check(game.cast_power > 0.4, "visible cast power follows charge controller")
		if round_index == 0:
			await capture("01_charging")
		await mouse(false, Vector2(683, 450))
		check(game.phase == 2, "release begins animated cast")
		if round_index == 0:
			await create_timer(0.2).timeout
			await capture("02_cast_motion")
		if not await wait_phase(3, 5):
			check(false, "cast reaches water")
			break
		check(int(game.fishing_audio.cue_counts.get("cast", 0)) > 0, "cast sound reached audio player")
		if not await wait_phase(4, 18):
			check(false, "fish bites after waiting")
			break
		if round_index == 2:
			check(await wait_phase(0, 3), "ignored bite ends with missed hookset")
			check(game.completed_sessions[0].get("fail_reason") == "missed_hookset", "failure has accurate reason")
			continue
		await key(KEY_F)
		check(game.phase == 5, "hook input enters fight")
		await key(KEY_2)
		check(game.view_mode == 0, "fight cannot continue behind management screen")
		var deadline := Time.get_ticks_msec() + 60000
		var held := false
		while game.phase == 5 and Time.get_ticks_msec() < deadline:
			var state: Dictionary = game.current_fishing
			var should_reel := float(state.get("tension", 0)) < 86.0
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(683 + float(state.get("fish_side", 0)) * 437, 290)
			motion.relative = Vector2(1, 1)
			Input.parse_input_event(motion)
			if held != should_reel:
				held = should_reel
				await mouse(held, motion.position)
			await process_frame
			if round_index == 0 and float(state.get("fight_duration", 0)) > 2.0 and float(state.get("fight_duration", 0)) < 2.1:
				await capture("03_live_fight")
		check(game.phase == 6, "fish is exhausted and ready for landing")
		if game.phase != 6:
			break
		await create_timer(1.5).timeout
		# Release from the fight, then click again to land.
		await mouse(false, Vector2(683, 450))
		await mouse(true, Vector2(683, 450))
		await mouse(false, Vector2(683, 450))
		check(game.bag.size() == 1, "landed fish is in bag")
		check(not game.fishing_input._reeling, "reel gesture reset after landing")
		await key(KEY_2)
		await process_frame
		var exhibit: Button = game.aquarium_actions[0]
		var center := exhibit.get_global_rect().get_center()
		await mouse(true, center)
		await mouse(false, center)
		check(game.aquarium.size() == round_index + 1 and game.bag.is_empty(), "click exhibits the caught fish")
		await capture("04_exhibit_%d" % round_index)
		root.gui_release_focus()
		game.set_view(0)
	game.phase = 0
	game.current_fishing = {}
	game.set_view(1)
	game.gold = 500.0
	game._update_ui()
	await process_frame
	var old_limit: int = game.tank_limit
	var cost: int = game.tank_expansion_cost()
	var before_gold: float = game.gold
	var center: Vector2 = game.aquarium_actions[2].get_global_rect().get_center()
	await mouse(true, center)
	await mouse(false, center)
	check(game.tank_limit == old_limit + 4, "click expands exhibition capacity")
	check(absf(game.gold - (before_gold - cost)) < 2.0, "expansion charges the displayed price exactly once")
	game.save_game()
	game.tank_limit = 4
	check(game.load_game() and game.tank_limit == old_limit + 4 and game.aquarium.size() == 2, "reload restores fish and expanded capacity")
	game.set_view(1)
	await capture("05_management_restored")
	await key(KEY_F10)
	check(game.fishing_audio.muted and game.fishing_audio.calm.volume_db <= -59, "mute silences playing music")
	await key(KEY_F10)
	check(not game.fishing_audio.muted, "mute can be reversed")
	print("CLIENT_ACCEPTANCE_OK" if failures.is_empty() else "CLIENT_ACCEPTANCE_FAILED: " + "; ".join(failures))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
