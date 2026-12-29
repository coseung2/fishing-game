extends "res://tools/CheckedTree.gd"
## CI: (?m)^Bait notebook: [1-9]\d* checks, 0 failures$
## After importing: godot --headless --audio-driver Dummy --path fishing_3d --script tests/BaitNotebookTrial.gd
## Inject key/mouse events at the root viewport, known catch sizes at the landed signal,
## not at the journal, to exercise the real card, failed save, disposition and reload.

const LAKE := preload("res://Lake.tscn")
const SHRIMP := "새우 미끼: 지렁이보다 큰 물고기를 노려요"
const WORM := "지렁이 미끼: 무엇이든 무난하게 물어요"
const GOLDEN_COUNT := 9
const GOLDEN_CHECKS := 67
const GOLDEN_AFFINITIES := [[2, 2, 1, 1, 1, 2, 2, 1, 2], [2, 2, 2, 1, 1, 2, 1, 2, 2]]
const BAITS := ["worm", "shrimp", "minnow", "lure"]
var lake: Node
var checks := 0
var capacity_sales := 0
var failures := 0
var species_count := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BAIT_BOOK_FAIL: ", description)

func key(code: Key, down: bool, repeat := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	root.push_input(event, true)

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = Vector2(root.size) * 0.5
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)

func enter() -> void:
	if lake.screen in ["book", "bag"]:
		tap(KEY_ENTER)
	else:
		mouse(true)
		mouse(false)
	check(lake.screen == "play" and lake.f.phase == "idle" and not lake.f.held, "enter without casting")

func mount(path: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = path
	root.add_child(lake)
	# All of it bought: this is about using it (buying is PurseTrial).
	lake.f.purse.bait = {"shrimp": 99, "paste": 99, "maggot": 99, "corn": 99, "minnow": 20}
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	species_count = lake.f.catalog.size()
	await process_frame

func raw_page_size() -> int:
	return lake.fish_book.PAGE

func page_size() -> int:
	var size := raw_page_size()
	return size if size > 0 else species_count

func current_page() -> int:
	return int(lake.fish_book.page) if raw_page_size() > 0 else 0

func page_missing_rows() -> int:
	var known := {}
	for rec in lake.catch_view():
		known[int(rec.get("id", -1))] = true
	var page := current_page()
	var size := page_size()
	var start := page * size
	var end := mini(start + size, species_count)
	var missing := 0
	for i in range(start, end):
		if not known.has(i):
			missing += 1
	return missing

func check_bait() -> void:
	# Guard the assumptions behind the copy against catalog changes.
	var tickets := []
	for bait in lake.f.baits:
		var row := []
		for species in lake.f.catalog:
			row.append(2 if bait in species.baits else 1)
		tickets.append(row)
	var golden_ok: bool = tickets.size() == lake.f.baits.size() \
		and tickets[0].slice(0, GOLDEN_COUNT) == GOLDEN_AFFINITIES[0] \
		and tickets[1].slice(0, GOLDEN_COUNT) == GOLDEN_AFFINITIES[1]
	var new_ok: bool = tickets.size() == lake.f.baits.size() and tickets[0].size() == species_count and tickets[1].size() == species_count
	var seen_ids := {}
	for i in range(mini(GOLDEN_COUNT, species_count)):
		seen_ids[lake.f.catalog[i].species_id] = true
	for i in range(GOLDEN_COUNT, species_count):
		if not new_ok:
			break
		var species: Variant = lake.f.catalog[i]
		var row: Dictionary = species if species is Dictionary else {}
		var baits: Variant = row.get("baits")
		var nominal: Variant = row.get("nominal_cm")
		var density: Variant = row.get("grams_per_cm3")
		var sid: Variant = row.get("species_id")
		if not (sid is String) or String(sid) == "" or seen_ids.has(sid):
			new_ok = false
			break
		seen_ids[sid] = true
		if not (baits is Array) or baits.is_empty() or typeof(row.get("name")) != TYPE_STRING or String(row.get("name")) == "":
			new_ok = false
			break
		if not (nominal is float) or not is_finite(nominal) or nominal <= 0.0 or nominal != floorf(nominal) \
			or not (density is float) or not is_finite(density) or density <= 0.0:
			new_ok = false
			break
		var unique := {}
		for bait in baits:
			if not (bait is String) or not (String(bait) in BAITS) or unique.has(bait):
				new_ok = false
				break
			unique[bait] = true
		if not new_ok or tickets[0][i] != (2 if "worm" in baits else 1) or tickets[1][i] != (2 if "shrimp" in baits else 1):
			new_ok = false
	check(lake.f.baits == ["worm", "shrimp", "paste", "maggot", "corn"] and golden_ok and new_ok, "catalog bait affinities")
	tap(KEY_B)
	check(lake.screen == "intro" and lake.f.bait == 0, "intro does not switch bait")
	enter()
	var before_open: int = lake.f.bait
	tap(KEY_B)
	check(lake.screen == "gear" and lake.f.bait == before_open and lake.tackle_bench.picked == 6, "B opens the bait cell without changing the bait")
	var shrimps: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "shrimp")
	check(shrimps >= 0 and lake.tackle_bench.choose_index(shrimps) and lake.f.bait == 1, "a picked bait changes once")
	lake.expire = 1.0
	var echo := InputEventKey.new()
	echo.keycode = KEY_B
	echo.physical_keycode = KEY_B
	echo.pressed = true
	echo.echo = true
	root.push_input(echo, true)
	check(lake.f.bait == 1 and lake.tackle_bench.picked == 6, "echo ignored")
	tap(KEY_B)
	check(lake.screen == "play" and lake.f.bait == 1 and lake.expire == 1.0, "B again goes back to the water and says nothing")
	tap(KEY_V)
	mouse(true)
	tap(KEY_B)
	check(lake.f.phase == "charge" and lake.f.bait == 1 and lake.expire == 1.0, "charge ignores B")
	tap(KEY_Q)
	mouse(false)
	# Past the reservoir's own three (BaitsTrial) and round to the worm.
	var before_pick: String = lake.message.text
	tap(KEY_B)
	for id: String in ["paste", "maggot", "corn", "worm"]:
		var at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == id)
		lake.tackle_bench.choose_index(at)
	lake.tackle_bench.closed.emit()
	check(lake.f.phase == "idle" and lake.f.bait == 0, "worm chosen leaves the rod idle on the worm")
	check(lake.message.text == before_pick, "worm chosen without a water message: " + lake.message.text)
	check(lake.records.is_empty() and not FileAccess.file_exists(lake.save_path), "bait creates no record")

func book(discovered: int) -> void:
	tap(KEY_J)
	check(lake.screen == "book" and lake.f.phase == "idle" and lake.fish_book.visible, "J opens notebook from idle")
	check(lake.fish_book.summary() == "%d종 중 %d종 발견     트로피 0마리" % [species_count, discovered], "unique species: %d" % discovered)
	check(species_count > 0 and lake.fish_book.page_text().count("미발견") == page_missing_rows(), "undiscovered rows")
	tap(KEY_B)
	check(lake.screen == "book" and lake.f.bait == 0, "book ignores B")
	enter()

func result(id: int, cm: float) -> void:
	lake.f.index = id
	lake.f.hooked_cm = cm
	lake.f.target = Vector3(0, 0, 17)
	lake.f.bob = lake.f.target
	lake.f.landed.emit(id, cm)
	lake.landing._process(2.1)
	check(lake.screen == "result" and lake.card.visible and lake.pending.get("id") == id, "live result card")

func exercise(path: String) -> void:
	check_bait()
	book(0)
	result(1, 39.2)
	tap(KEY_1)
	check(lake.records.size() == 1 and lake.records[0].place == "bag", "first caught species")
	book(1)
	result(1, 47.3)
	tap(KEY_3)
	check(lake.records.size() == 2 and lake.tank.get_child_count() == 4, "same species stocked")
	book(1)
	result(4, 36.6)
	tap(KEY_2)
	check(lake.screen == "release" and lake.records.size() == 3 and lake.records[2].place == "release", "recorded release")
	lake.landing._process(1.2)
	book(2)
	result(0, 7.7)
	tap(KEY_3)
	check(lake.records.size() == 4 and lake.tank.get_child_count() == 5, "new tank-only species")
	book(3)

	var digest := FileAccess.get_sha256(path)
	result(2, 41.2)
	var blocked := DirAccess.make_dir_absolute(path + ".tmp") == OK
	check(blocked, "block only this disposable journal's staging file")
	if not blocked:
		return
	tap(KEY_1)
	check(lake.screen == "result" and lake.card.can_release_unrecorded and lake.records.size() == 4, "failed save remains pending")
	tap(KEY_J)
	check(lake.screen == "result" and lake.pending.get("id") == 2, "J cannot bypass a decision")
	tap(KEY_X)
	tap(KEY_Y)
	check(lake.screen == "release" and lake.pending.is_empty(), "explicit unrecorded release")
	lake.landing._process(1.2)
	check(DirAccess.remove_absolute(path + ".tmp") == OK, "remove trial obstruction")
	book(3)
	check(FileAccess.get_sha256(path) == digest and lake.records.size() == 4, "failed / unrecorded catch excluded")

	lake.free()
	await mount(path)
	check(lake.records.size() == 4 and lake.tank.get_child_count() == 5, "reload from disk")
	enter()
	tap(KEY_J)
	check(lake.screen == "book" and lake.fish_book.summary() == "%d종 중 3종 발견     트로피 0마리" % species_count, "reload discovery")
	check(lake.fish_book.page_text().contains("최고 47.3 cm") and lake.fish_book.page_text().contains("송어/연어") and not lake.fish_book.page_text().contains("메기"), "longest, released and absent species")
	enter()
	tap(KEY_I)
	check(lake.screen == "bag" and lake.bag_page.note.text == "1 / 100", "I remains bag-only")
	check(lake.bag_page.page_text().contains("잉어     39.2 cm") and not lake.bag_page.page_text().contains("47.3 cm"), "the bag leaves out the stocked catch")
	check(FileAccess.get_sha256(path) == digest, "viewing leaves the save untouched")
	if species_count > GOLDEN_COUNT:
		await exercise_new_species(path)

func species_height(id: int) -> float:
	var species: Variant = lake.f.catalog[id]
	var nominal: Variant = species.get("nominal_cm") if species is Dictionary else null
	if nominal is float and is_finite(nominal) and nominal > 0.0 and nominal == floorf(nominal):
		return snappedf(float(nominal), .1)
	return 0.0

func new_species_row(id: int) -> String:
	var species: Variant = lake.f.catalog[id]
	if not (species is Dictionary) or typeof(species.get("name")) != TYPE_STRING:
		return ""
	return "%02d     %s" % [id + 1, String(species.name)]

func show_new_species_page(id: int, name: String, cm: float) -> bool:
	var size := page_size()
	if size <= 0:
		return false
	var target_page := id / size
	tap(KEY_J)
	for _page in range(target_page):
		tap(KEY_PAGEDOWN)
	return lake.screen == "book" and current_page() == target_page \
		and name != "" and lake.fish_book.page_text().contains(name) and lake.fish_book.page_text().contains("최고 %.1f cm" % cm)

func exercise_new_species(path: String) -> void:
	enter()
	var discovered := 3
	var expected_records := 4
	for id in range(GOLDEN_COUNT, species_count):
		# The catalogue coverage fixture records more than 100 successive
		# species. Sell the existing live inventory instead of bypassing
		# the new capacity guard; prior discovery/records must stay unchanged.
		if lake.f.purse.keepnet.size()>=lake.f.purse.KEEPNET_CAPACITY:
			var before_count:int=lake.catch_view().size()
			var sold:Dictionary=lake.f.purse.sell_all(lake.f.catalog)
			capacity_sales+=1
			check(sold.count>0 and lake.f.purse.keepnet.is_empty() and lake.catch_view().size()==before_count,"sale frees bag space without altering discoveries")
		var cm := species_height(id)
		result(id, cm)
		tap(KEY_1)
		expected_records += 1
		# Row 9+ goes to the separate v2 history; the book reads both.
		check(lake.screen == "play" and lake.catch_view().size() == expected_records
			and int(lake.catch_view().back().get("id", -1)) == id and lake.catch_view().back().get("place") == "bag"
			and lake.records.size() == 4,
			"new species recorded %d" % id)
		discovered += 1
		book(discovered)
		var row_name := new_species_row(id)
		check(show_new_species_page(id, row_name, cm), "new species row shown %d" % id)
		enter()
	lake.free()
	await mount(path)
	check(lake.catch_view().size() == expected_records and lake.tank.get_child_count() == 5, "new species reload from disk")
	var digest := FileAccess.get_sha256(path) + FileAccess.get_sha256(path.get_basename() + ".collection-v2.json")
	enter()
	tap(KEY_J)
	check(lake.screen == "book" and lake.fish_book.summary() == "%d종 중 %d종 발견     트로피 0마리" % [species_count, discovered], "new species reload discovery")
	var size := page_size()
	for id in range(GOLDEN_COUNT, species_count):
		var target_page := id / size if size > 0 else 0
		while current_page() < target_page:
			tap(KEY_PAGEDOWN)
		check(size > 0 and current_page() == target_page and lake.fish_book.page_text().contains(new_species_row(id)), "new species persisted row %d" % id)
	check(size > 0 and lake.fish_book.page_text().count("미발견") == page_missing_rows(), "new species undiscovered rows")
	enter()
	check(FileAccess.get_sha256(path) + FileAccess.get_sha256(path.get_basename() + ".collection-v2.json") == digest, "new species viewing returns to play")

func run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var folder := "user://bait-book-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	var path := folder.path_join("journal.json")
	await mount(path)
	await exercise(path)
	lake.free()
	for file in [path, path + ".bak"]:
		check(DirAccess.remove_absolute(file) == OK, "remove trial journal file")
	for suffix in ["", ".bak"]:
		var extended: String = path.get_basename() + ".collection-v2.json" + suffix
		if FileAccess.file_exists(extended): DirAccess.remove_absolute(extended)
		var purse: String = path.get_basename() + ".purse-v1.json" + suffix
		if FileAccess.file_exists(purse): DirAccess.remove_absolute(purse)
		var household: String = path.get_basename() + ".reservoir-v1.json" + suffix
		if FileAccess.file_exists(household): DirAccess.remove_absolute(household)
		var market: String = path.get_basename() + ".market-v1.json" + suffix
		if FileAccess.file_exists(market): DirAccess.remove_absolute(market)
	check(DirAccess.remove_absolute(folder) == OK, "remove trial directory")
	var extra := species_count - GOLDEN_COUNT
	var expected_checks: int = GOLDEN_CHECKS + (10 * extra + 7 if extra > 0 else 0) + capacity_sales
	if checks != expected_checks:
		failures += 1
		printerr("BAIT_BOOK_FAIL: incomplete exercise %d != %d" % [checks, expected_checks])
	print("Bait notebook: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
