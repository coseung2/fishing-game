extends SceneTree
var game: Node
var failures: Array[String] = []
var captures := ""


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	if not ok:
		failures.append(text)


func click(button: Button) -> void:
	await process_frame
	var p := button.get_global_rect().get_center()
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func capture(label: String) -> void:
	if captures != "" and DisplayServer.get_name() != "headless":
		await game.save_visual_snapshot(captures,label+".png")


func run() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_new_game()
	game.set_process(false)
	game.gold = 1000
	game.telemetry_source_override = "management_acceptance"
	captures = game._user_arg_value("--snapshot-dir")
	if captures != "":
		DirAccess.make_dir_recursive_absolute(captures)
	for index in [1,3,4]:
		var fish: Dictionary = game.fish_catalog[index].duplicate(true)
		fish["individual_id"] = "ledger_test_%d" % index
		fish["size"] = 26 + index
		fish["habitat"] = "lake"
		fish["dir"] = 1.0
		game.bag.append(game.ensure_fish_individual_fields(fish))
	game.set_view(1)
	game._update_ui()
	await click(game.aquarium_manage_button)
	var ledger: Control = game.aquarium_ledger
	check(ledger.visible, "management button opens ledger")
	await capture("01_bag")
	await click(ledger.rows.get_child(1))
	check(ledger.selected_id == "ledger_test_3", "click selects individual second fish")
	await click(ledger.primary)
	check(game.aquarium.size() == 1 and game.aquarium[0]["individual_id"] == "ledger_test_3", "only selected fish exhibited")
	check(game.bag.size() == 2, "unselected fish remain in bag")
	await click(ledger.tab_buttons[1])
	await capture("02_exhibit")
	await click(ledger.primary)
	check(game.aquarium.is_empty() and game.bag.size() == 3, "selected exhibit returns to bag")
	check(game.income_per_second() == 0.0, "empty aquarium produces no ticket revenue")
	await click(ledger.tab_buttons[0])
	var sale_id: String = ledger.selected_id
	var sale_value: int = ledger._selected_fish().get("value",0)
	var before: float = game.gold
	await click(ledger.secondary)
	check(is_equal_approx(game.gold,before+sale_value) and game.bag.size() == 2, "individual sale charges correct amount")
	check(ledger.selected_id != sale_id, "selection recovers after sale")
	await click(ledger.primary)
	var base_income: float = game.income_per_second()
	await click(ledger.tab_buttons[2])
	await capture("03_decor_shop")
	before = game.gold
	await click(ledger.primary)
	check(game.owned_decor_ids().has("plant_narrow") and game.gold == before-80, "decor purchase saved into existing profile once")
	check(ledger.primary.disabled, "owned decor cannot be purchased twice")
	check(game.income_per_second() > base_income, "installed decor raises actual income")
	var before_demand: float = game.visitors_per_minute()
	await click(ledger.ticket)
	check(game.ticket_price == 3 and game.visitors_per_minute() < before_demand, "higher ticket price lowers visitor demand")
	game.save_game()
	game.ticket_price = 1
	game._aquarium_manager.load_from_save({})
	check(game.load_game() and game.ticket_price == 3 and game.owned_decor_ids().has("plant_narrow"), "ticket and decoration survive reload")
	ledger.close_ledger()
	game.set_view(1)
	game._update_ui()
	game._update_asset_sprites()
	game.queue_redraw()
	await capture("04_decor_installed")
	game.aquarium.clear()
	for index in 24:
		var fish: Dictionary = game.bag[0].duplicate(true)
		fish["individual_id"] = "capacity_%d" % index
		game.aquarium.append(fish)
	game.tank_limit = 24
	game._update_asset_sprites()
	var visible_count := 0
	for sprite in game.aquarium_fish_sprites:
		visible_count += int(sprite.visible)
	check(visible_count == 24, "all 24 exhibition fish use raster sprites")
	print("AQUARIUM_MANAGEMENT_CHECK_OK" if failures.is_empty() else "AQUARIUM_MANAGEMENT_CHECK_FAILED " + "; ".join(failures))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
