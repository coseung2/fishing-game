extends SceneTree
## CI: (?m)^Bait notebook: 64 checks, 0 failures$
## After importing: godot --headless --audio-driver Dummy --path fishing_3d --script tests/BaitNotebookTrial.gd
## Inject key/mouse events at the root viewport, known catch sizes at the landed signal,
## not at the journal, to exercise the real card, failed save, disposition and reload.

const LAKE := preload("res://Lake.tscn")
const SHRIMP := "새우 미끼: 지렁이보다 메기와 가물치가 나올 비중이 높아요"
const WORM := "지렁이 미끼: 새우보다 쉬리와 송사리가 나올 비중이 높아요"
var lake: Node
var checks := 0
var failures := 0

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
	mouse(true)
	mouse(false)
	check(lake.screen == "play" and lake.f.phase == "idle" and not lake.f.held, "enter without casting")

func mount(path: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = path
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame

func check_bait() -> void:
	# Guard the assumptions behind the copy against catalog changes.
	var tickets := []
	for bait in lake.f.baits:
		var row := []
		for species in lake.f.catalog:
			row.append(2 if bait in species.baits else 1)
		tickets.append(row)
	check(lake.f.baits == ["worm", "shrimp"] and tickets == [[2, 2, 1, 1, 1, 2, 2, 1, 2], [2, 2, 2, 1, 1, 2, 1, 2, 2]], "catalog bait affinities")
	tap(KEY_B)
	check(lake.screen == "intro" and lake.f.bait == 0, "intro does not switch bait")
	enter()
	key(KEY_B, true)
	check(lake.f.bait == 1 and lake.message.text == SHRIMP and lake.hud.visible and lake.expire > 0, "shrimp feedback")
	lake.expire = 1.0
	key(KEY_B, true, true)
	key(KEY_B, false)
	check(lake.f.bait == 1 and lake.message.text == SHRIMP and lake.expire == 1.0, "echo/up ignored")
	tap(KEY_V)
	mouse(true)
	tap(KEY_B)
	check(lake.f.phase == "charge" and lake.f.bait == 1 and lake.expire == 1.0, "charge ignores B")
	tap(KEY_Q)
	mouse(false)
	tap(KEY_B)
	check(lake.f.phase == "idle" and lake.f.bait == 0 and lake.message.text == WORM and lake.expire > 0, "worm feedback")
	check(lake.records.is_empty() and not FileAccess.file_exists(lake.save_path), "bait creates no record")

func book(discovered: int) -> void:
	tap(KEY_J)
	check(lake.screen == "book" and lake.f.phase == "idle" and lake.status.visible and lake.title.text == "어류 도감", "J opens notebook from idle")
	check(lake.status.text == "산빛 저수지     /     9종 중 %d종 발견     /     트로피 0마리" % discovered, "unique species: %d" % discovered)
	check(lake.hint.text.count("미발견") == 9 - discovered, "undiscovered rows")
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
	check(lake.screen == "book" and lake.status.text == "산빛 저수지     /     9종 중 3종 발견     /     트로피 0마리", "reload discovery")
	check(lake.hint.text.contains("최고 47.3 cm") and lake.hint.text.contains("송어/연어") and not lake.hint.text.contains("메기"), "longest, released and absent species")
	enter()
	tap(KEY_I)
	check(lake.screen == "bag" and lake.title.text == "보관함    1마리" and lake.status.text == "물빛 산책     /     산빛 저수지", "I remains bag-only")
	check(lake.hint.text.contains("잉어     1마리     최대 39.2 cm") and not lake.hint.text.contains("47.3 cm"), "bag maximum excludes stocked catch")
	check(FileAccess.get_sha256(path) == digest, "viewing leaves the save untouched")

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
	check(DirAccess.remove_absolute(folder) == OK, "remove trial directory")
	if checks != 64:
		failures += 1
		printerr("BAIT_BOOK_FAIL: incomplete exercise")
	print("Bait notebook: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
