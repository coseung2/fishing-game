extends SceneTree
## CI: (?m)^FIRST_LESSON_TRIAL: [1-9]\d* checks, 0 failures$
## The first fishing lesson: until a first fish, one line on the play screen
## says the next thing to do, in five numbered steps that follow the bail
## and the line. It is gone once a fish is landed, and a player who already
## has a fish in the bag, the tank or the catch log never sees it. Every save
## lives in a fresh user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const FirstLesson := preload("res://scripts/fishing/FirstLesson.gd")
const FONT := preload("res://Gowun.ttf")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRST_LESSON_FAIL: ", description)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func line_checks() -> void:
	# One cast from start to finish walks the steps in order.
	var walk := [["idle", false, 1], ["idle", true, 2], ["charge", true, 2], ["flight", true, 3],
		["wait", true, 3], ["wait", false, 4], ["bite", false, 4], ["fight", false, 5]]
	var last := 0
	for at in walk:
		var step := FirstLesson.step(at[0], at[1])
		check(step == at[2], "%s with the bail %s is step %d: %d" % [at[0], "open" if at[1] else "closed", at[2], step])
		check(step >= last, "the steps never go back during one cast: %s" % at[0])
		last = step
		for touch in [false, true]:
			var said := FirstLesson.line(at[0], at[1], touch)
			check(said.begins_with("처음 낚시 %d/5" % at[2]), "the line is numbered: %s" % said)
			var wide := FONT.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 36
			check(wide <= 1040.0, "the line fits its box: %d px for %s" % [wide, said])
	check(FirstLesson.line("idle", false, false).contains("V 키"), "a mouse player opens the bail with V")
	check(not FirstLesson.line("idle", false, true).contains("V 키"), "a touch player is not told about keys")
	check(FirstLesson.line("bite", false, false).contains("왼쪽 버튼") and FirstLesson.line("bite", false, true).contains("화면"),
		"the strike names the left button or the screen")
	check(FirstLesson.line("bite", false, false) != FirstLesson.line("wait", false, false), "the bite has its own line")
	check(FirstLesson.line("fight", false, false).contains("파단 위험"), "the fight says when to let go")
	for phase in ["", "lift", "result"]:
		check(FirstLesson.step(phase, false) == 0 and FirstLesson.line(phase, false, false) == "", "no line for '%s'" % phase)


func open_lake(folder: String) -> Node:
	var made: Node = LAKE.instantiate()
	made.save_path = folder.path_join("catch.json")
	made.aquarium_save_path = folder.path_join("decor.json")
	made._shop_profile_dir = folder
	root.add_child(made)
	made.set_process(false)
	made.set_physics_process(false)
	made.landing.set_process(false)
	return made


func shown(at: Node) -> String:
	at._refresh_lesson()
	return at.lesson.text if at.lesson.visible else ""


func lake_checks(folder: String) -> void:
	lake = open_lake(folder)
	await process_frame
	check(lake.needs_lesson(), "a fresh profile gets the lesson")
	check(lake.screen == "intro" and shown(lake) == "", "the title screen shows no lesson")
	lake.screen = "play"
	check(shown(lake).begins_with("처음 낚시 1/5"), "play starts at the first step: %s" % shown(lake))
	lake.f.bail_open = true
	check(shown(lake).begins_with("처음 낚시 2/5"), "an open bail moves to the cast: %s" % shown(lake))
	lake.f.phase = "wait"
	lake.f.bail_open = false
	check(shown(lake).begins_with("처음 낚시 4/5"), "a closed bail after the splash waits for the bite: %s" % shown(lake))
	lake.f.phase = "bite"
	lake._pointer_touch = true
	check(shown(lake).contains("화면을 눌러 챔질"), "a touch player strikes on the screen: %s" % shown(lake))
	lake._pointer_touch = false
	lake.f.phase = "idle"
	lake.screen = "pause"
	check(shown(lake) == "", "the pause screen hides the lesson")
	lake.screen = "play"
	# The running game refreshes the line by itself, without shown()'s help.
	lake.lesson.text = ""
	lake.lesson.visible = false
	lake.set_process(true)
	await process_frame
	await process_frame
	lake.set_process(false)
	check(lake.lesson.visible and lake.lesson.text.begins_with("처음 낚시 1/5"), "the game's own frame puts the lesson back: %s" % lake.lesson.text)

	# A real lift ends the lesson before anything is kept.
	lake.f.index = 3
	lake.f.hooked_cm = 22.0
	lake.f.target = Vector3(0, 0, 17)
	lake.f.bob = lake.f.target
	lake.landed(3, 22.0)
	check(not lake.needs_lesson() and lake.lesson_text() == "" and not lake.lesson.visible, "a landed fish ends the lesson")
	lake.landing._process(2.1)
	lake.decide("bag")
	check(lake.catch_view().size() == 1, "the first fish is kept")
	lake.free()
	lake = null

	# A returning player with a kept fish never sees it.
	lake = open_lake(folder)
	await process_frame
	lake.screen = "play"
	check(not lake.needs_lesson() and shown(lake) == "", "a fish in the bag means no lesson")
	lake.free()
	lake = null


func released_checks(folder: String) -> void:
	# A fish that was only let go is still in the catch log.
	lake = open_lake(folder)
	await process_frame
	lake.screen = "play"
	check(lake.catch_view().is_empty() and lake.needs_lesson(), "a second fresh profile gets the lesson")
	if lake.f.catch_log == null:
		check(false, "the catch log is on")
	else:
		var row: Dictionary = lake.f.catalog[4]
		var seen: Dictionary = lake.f.catch_log.add({"species": str(row.species_id), "name": str(row.name), "cm": 20.0, "place": "release"})
		check(seen.error == OK, "the released fish is logged")
		check(lake.catch_view().is_empty() and not lake.needs_lesson() and shown(lake) == "", "a released fish in the log means no lesson")
	lake.free()
	lake = null


func fresh_folder() -> String:
	var folder := "user://first-lesson-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
		return ""
	return folder


func done_with(folder: String) -> void:
	remove_tree(folder)
	check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")


func run() -> void:
	line_checks()
	var folder := fresh_folder()
	if folder != "":
		await lake_checks(folder)
		done_with(folder)
	folder = fresh_folder()
	if folder != "":
		await released_checks(folder)
		done_with(folder)
	if is_instance_valid(lake):
		lake.free()
	print("FIRST_LESSON_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
