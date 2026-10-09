extends SceneTree
var game: Node
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures.append(label)


func run() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_new_game()
	await process_frame
	game.telemetry_source_override = "world_acceptance"
	var map: Dictionary = game.world_tilemap.get_map_data()
	var land: Node = game.current_region_map
	check(land.is_ready(), "region detector ready")
	check(game.world_tilemap.ground_layer.get_cell_atlas_coords(Vector2i(28,65)) == Vector2i(1,2), "path interiors use sand texture after repeated setup")
	var server := preload("res://scripts/server/ServerCollision.gd").new()
	check(server.setup(game.world_tilemap.map_path), "server loads same map")
	# The previous radius test let the four corners of water tiles be walkable.
	for x in range(40,48):
		var water_pos := Vector2(x*32+1, 68*32+1)
		check(land.is_water(water_pos) and server.is_water(water_pos), "water corner blocked x=%d" % x)
	var tree: Array = map["blocked_cells"][0]
	var tree_pos := Vector2(tree[0]*32+16,tree[1]*32+16)
	check(not land.is_walkable(tree_pos) and not server.is_walkable(tree_pos), "tree collision matches server")
	var initial: Vector2 = game.player_pos
	var event := InputEventKey.new()
	event.keycode = KEY_D
	event.pressed = true
	Input.parse_input_event(event)
	var deadline := Time.get_ticks_msec()+6000
	while game.player_pos.x < 45*32 and Time.get_ticks_msec() < deadline:
		await process_frame
	event = InputEventKey.new()
	event.keycode = KEY_D
	event.pressed = false
	Input.parse_input_event(event)
	check(game.player_pos.x-initial.x > 500, "walk from spawn onto lake pier using D")
	var ctx: Dictionary = game.get_free_fishing_context()
	check(ctx.get("habitat", "") == "lake" and ctx.get("habitats", []) == ["lake"], "pier context selects lake species only")
	game.begin_cast_charge(Vector2(700,450))
	check(game.phase == 1, "mouse cast starts from real shore without legacy hotspot")
	game.set_view(0)
	game.phase = 0
	var capture_dir: String = game._user_arg_value("--snapshot-dir")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(capture_dir)
	for label in ["spawn","lake_pier","forest_pond","sea_pier","river_bridge"]:
		var anchor: Array = map["navigation_anchors"][label]
		game.player_pos = Vector2(anchor[0]*32+16,anchor[1]*32+16)
		game.player_move_dir = Vector2.RIGHT
		await process_frame
		if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
			await game.save_visual_snapshot(capture_dir,label+".png")
		if label == "sea_pier":
			check(game.get_free_fishing_context().get("habitat") == "sea", "sea pier offers sea species")
	print("HARBOR_WORLD_CHECK_OK" if failures.is_empty() else "HARBOR_WORLD_CHECK_FAILED " + "; ".join(failures))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
