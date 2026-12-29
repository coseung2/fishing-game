extends "res://tools/CheckedTree.gd"
## CI: (?m)^CATCH_LOG_LAKE_TRIAL: [1-9]\d* checks, 0 failures$
## The lake keeps a catch log named after its save, writes a landed fish to it
## only once the fish's record is kept, shows the log's news after the card's
## own closing line, and opens the log on O with list, requests and fish
## pages. Every save lives in a fresh user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const Requests := preload("res://scripts/records/Requests.gd")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CATCH_LOG_LAKE_FAIL: ", description)


func tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event, true)


func mount(path: String, folder: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = path
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame


func row_of(species_id: String) -> int:
	return CatchLog.catalog_row(lake.f.catalog, species_id)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func exercise(folder: String) -> void:
	var path := folder.path_join("journal.json")
	await mount(path, folder)
	var book = lake.f.catch_log
	check(book != null and book._path == CatchLog.path_for(path) and book._path == folder.path_join("journal.catch-log-v1.json"),
		"the log is named after the save it belongs to")
	check(book != null and book.count() == 0 and not lake.log_panel.visible, "a fresh save starts an empty, hidden log")
	lake.menu("pause")
	check(lake.hint.text.contains("Z 채비 고르기") and lake.hint.text.contains("O 조과 일지"), "the pause help names Z and O")

	# A landed fish is not logged until its record is kept.
	var carp := row_of("crucian_carp")
	check(carp >= 0, "the catalog has the crucian carp")
	var carp_name := str(lake.f.catalog[carp].name)
	lake.menu("play")
	lake.f._spot_place = "sanbit_reservoir"
	lake.f._cast_rig = "float"
	lake.f._cast_bait = "worm"
	lake.f.index = carp
	lake.f.hooked_cm = 24.0
	lake.f._landed_entry = lake.f._catch_entry(carp, 24.0)
	lake.landed(carp, 24.0)
	check(lake.screen == "lift", "the carp is lifted")
	lake.landing._process(2.1)
	check(lake.screen == "result" and book.count() == 0 and not FileAccess.file_exists(book._path),
		"a fish on the card is not logged yet")
	lake.decide("bag")
	check(lake.screen == "play" and book.count() == 1 and FileAccess.file_exists(book._path), "keeping the carp logs it")
	check(str(lake.message.text).begins_with("어망에 담음"), "the card's own line comes first: %s" % lake.message.text)
	check(lake._later_notices.size() == 2 and lake._later_notices[0] == "기록: %s 첫 조과 24.0cm" % carp_name
		and lake._later_notices[1] == "의뢰 완료: 붕어 한 마리 낚기  +2,000원", "the log's news waits behind it: %s" % str(lake._later_notices))
	lake._next_later_notice()
	check(lake._later_notices.size() == 2, "news waits while the card's line shows")
	lake.expire = 0.0
	lake.f.phase = "wait"
	lake._next_later_notice()
	check(lake._later_notices.size() == 2, "news waits while a cast is out, since the HUD shows lines only at rest")
	lake.f.phase = "idle"
	lake._next_later_notice()
	check(lake.message.text == "기록: %s 첫 조과 24.0cm" % carp_name and lake.expire > 0.0, "then the record's line shows")
	lake.expire = 0.0
	lake._next_later_notice()
	check(lake.message.text == "의뢰 완료: 붕어 한 마리 낚기  +2,000원" and lake._later_notices.is_empty(), "then the request's line")

	# Asking again for the same landed fish changes nothing.
	lake.f.log_landed(carp, 24.0)
	check(book.count() == 1, "a kept fish is logged once")

	# O opens the log; arrows turn the list, the requests and each fish.
	tap(KEY_O)
	check(lake.screen == "log" and lake.log_panel.visible and not lake.title.visible, "O opens the log")
	check(lake.log_panel.shown()[0] == "조과 일지: 1종, 총 1마리", "the list page first: %s" % lake.log_panel.shown()[0])
	check(lake.hint.text.contains("1 / 3 쪽"), "three pages: list, requests, one fish")
	# The page says how to leave it, and only what it says works.
	check(lake.log_panel._foot.text.contains("Esc나 Enter로 닫기") and not lake.log_panel._foot.text.contains("클릭"),
		"the foot names the keys that close the log: %s" % lake.log_panel._foot.text)
	click(Vector2(20, root.get_visible_rect().size.y - 20.0))
	check(lake.screen == "log" and lake.log_panel.visible, "a click on the empty edge leaves the log open")
	tap(KEY_LEFT)
	check(lake.log_panel.shown()[0] == "조과 일지: 1종, 총 1마리", "left on the first page stays")
	tap(KEY_RIGHT)
	check(lake.log_panel.shown()[0] == "조과 일지: 의뢰 1/%d 완료" % Requests.LIST.size() and lake.hint.text.contains("2 / 3 쪽"),
		"right turns to the requests")
	check(lake.log_panel.shown().slice(1) == Requests.lines(book, lake.f.catalog), "the requests page lists every request")
	tap(KEY_PAGEDOWN)
	check(lake.log_panel.shown()[0] == "조과 일지: %s" % carp_name and lake.hint.text.contains("3 / 3 쪽"), "then the carp's page")
	check(lake.log_panel.shown().has("개인 최고 24.0cm (산빛 저수지)") and lake.log_panel.shown().has("알아낸 조건"),
		"the fish page shows its record and what was learned: %s" % str(lake.log_panel.shown()))
	tap(KEY_RIGHT)
	check(lake.hint.text.contains("3 / 3 쪽"), "right on the last page stays")
	tap(KEY_ENTER)
	check(lake.screen == "play" and not lake.log_panel.visible, "Enter returns to fishing")
	tap(KEY_O)
	check(lake.screen == "log" and lake.hint.text.contains("1 / 3 쪽"), "reopening starts at the list")
	tap(KEY_ESCAPE)
	check(lake.screen == "play" and not lake.log_panel.visible, "Esc goes back to the water from the log")
	tap(KEY_O)
	await process_frame
	click(lake.log_panel._back.get_global_rect().get_center())
	check(lake.screen == "play" and not lake.log_panel.visible, "the close button goes back to the water too")

	# A fish from the newer collection (catalog row 9 on) reaches the log too.
	var mandarin := row_of("mandarin_fish")
	check(mandarin >= 9, "the mandarin fish lives in the newer collection")
	lake.menu("play")
	lake.f.index = mandarin
	lake.f.hooked_cm = 30.0
	lake.f._landed_entry = lake.f._catch_entry(mandarin, 30.0)
	lake.landed(mandarin, 30.0)
	lake.landing._process(2.1)
	check(lake.screen == "result" and book.count() == 1, "the mandarin on the card is not logged yet")
	lake.decide("bag")
	check(lake.screen == "play" and book.count() == 2 and float(book.best("mandarin_fish").get("cm", 0.0)) == 30.0,
		"keeping the mandarin logs it")
	check(lake._later_notices.size() == 1 and lake._later_notices[0] == "기록: 쏘가리 첫 조과 30.0cm",
		"the mandarin's news waits behind the card's line: %s" % str(lake._later_notices))
	tap(KEY_O)
	check(lake.screen == "log" and lake.hint.text.contains("1 / 4 쪽"), "the log gains the mandarin's page")
	tap(KEY_ENTER)

	lake.free()
	lake = null

	# The log outlives the lake; another save keeps its own.
	await mount(path, folder)
	check(lake.f.catch_log != null and lake.f.catch_log.count() == 2, "the log is read back with its save")
	lake.free()
	lake = null
	await mount(folder.path_join("other.json"), folder)
	check(lake.f.catch_log != null and lake.f.catch_log.count() == 0, "another save starts its own log")
	lake.free()
	lake = null


func run() -> void:
	var folder := "user://catch-log-lake-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		await exercise(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake):
		lake.free()
	print("CATCH_LOG_LAKE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
