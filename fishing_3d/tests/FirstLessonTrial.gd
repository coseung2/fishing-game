extends SceneTree
## CI: (?m)^FIRST_LESSON_TRIAL: [1-9]\d* checks, 0 failures$
## The first fishing lesson: until a first fish, one key and a few words on the
## play screen say the next thing to do, following the bail and the line. No
## other help says the same beside it. It is gone once a fish is landed, and a
## player who already has a fish in the bag, the tank or the catch log never
## sees it. Every save lives in a fresh user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const FirstLesson := preload("res://scripts/fishing/FirstLesson.gd")
const FONT := preload("res://Gowun.ttf")
const MOUSE := ["icon:mouse_left"]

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
	# One cast from start to finish: the key to press, and what it does.
	var walk := [["idle", false, ["V"], "릴 풀기"], ["idle", true, MOUSE, "떼서 던지기"], ["charge", true, MOUSE, "떼면 던지기"],
		["flight", true, ["V"], "릴 잠그기"], ["wait", true, ["V"], "릴 잠그기"], ["wait", false, MOUSE, "들어가면 챔질"],
		["bite", false, MOUSE, "챔질"], ["fight", false, MOUSE, "감기"]]
	for at in walk:
		var here := "%s with the bail %s" % [at[0], "open" if at[1] else "closed"]
		var cue := FirstLesson.cue(at[0], at[1])
		check(cue.size() == 2 and cue[0] == at[2] and str(cue[1]).contains(at[3]), "%s: %s" % [here, cue])
		for touch in [false, true]:
			for lure in [false, true]:
				for rises in [false, true]:
					var said: Array = FirstLesson.cue(at[0], at[1], touch, lure, rises)
					var word: String = said[1]
					check(said[0].size() == 1 and word.length() <= 18 and not word.contains(".") and not word.contains("/5"), "one key and a few words: %s" % [said])
					check(FONT.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= 240.0, "no band across the screen: %s" % word)
					check(not touch or said[0][0] in ["화면", "icon:reel"], "a touch player is shown no key or mouse: %s" % [said])
	check(FirstLesson.cue("bite", false) != FirstLesson.cue("wait", false), "the bite has its own words")
	check(str(FirstLesson.cue("bite", false, false, false, true)[1]).contains("다 올라오면"), "a float that rises is struck once it has risen")
	check(str(FirstLesson.cue("wait", false, false, true)[1]).contains("감다가"), "a lure is wound, not watched")
	check(str(FirstLesson.cue("fight", false)[1]).contains("붉어지면"), "the fight says when to let go")
	for phase in ["", "retrieve", "lift", "result"]:
		check(FirstLesson.cue(phase, false).is_empty(), "nothing to press for '%s'" % phase)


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
	return at.lesson.words()


## The keys the guide at the right lists now.
func listed(at: Node) -> Array:
	return at.chrome.guide.now_lines().map(func(line: Array) -> Array: return line[0])


func lake_checks(folder: String) -> void:
	lake = open_lake(folder)
	await process_frame
	check(lake.needs_lesson(), "a fresh profile gets the lesson")
	check(lake.screen == "intro" and shown(lake) == "", "the title screen shows no lesson")
	lake.menu("play")
	lake.pointer.mode = "drag"
	lake._stand(lake.w.reset_point())
	check(shown(lake) == "릴 풀기" and lake.lesson.line[0] == ["V"], "play starts with the reel: %s" % shown(lake))
	check(not ["V"] in listed(lake) and ["Z"] in listed(lake), "the key guide does not say V again: %s" % [listed(lake)])
	lake._show_pointer_help()
	check(not lake.pointer_help.visible, "the help on dragging and casting stays away beside the lesson")
	# What a screen reader gets: the name, a live region, and the key in words.
	var word: Label = lake.lesson._word
	check(word.accessibility_name == "처음 낚시 안내" and int(word.accessibility_live) == int(DisplayServer.LIVE_POLITE) and word.accessibility_description == "V, 릴 풀기", "the cue is read out: %s" % word.accessibility_description)
	lake.f.bail_open = true
	check(shown(lake).contains("던지기"), "an open bail moves to the cast: %s" % shown(lake))
	check(word.accessibility_description.begins_with("왼쪽 버튼, "), "a picture is read out as its button: %s" % word.accessibility_description)
	lake.p.position = lake.w.reset_point().position + Vector3(0, 0, 60)
	check(lake.w.shore(lake.p.position.x, lake.p.position.z) > 6 and shown(lake) == "물가로 돌아가기" and lake.lesson.line[0] == ["R"], "too far back for a cast, the way to the water: %s" % shown(lake))
	lake._stand(lake.w.reset_point())
	lake.f.phase = "wait"
	lake.f.bail_open = false
	check(shown(lake).contains("들어가면 챔질"), "a closed bail after the splash waits for the bite: %s" % shown(lake))
	var waiting := listed(lake)
	lake.f.phase = "bite"
	check(shown(lake) == "톡 눌러 챔질" and listed(lake) == waiting, "the bite says strike, and the guide does not change: %s" % shown(lake))
	lake.pointer.mode = "locked"
	check(shown(lake) == "챔질", "a captured mouse strikes as it is pressed: %s" % shown(lake))
	lake._pointer_touch = true
	check(shown(lake) == "톡 눌러 챔질" and lake.lesson.line[0] == ["화면"], "a touch player strikes on the screen: %s" % shown(lake))
	lake._pointer_touch = false
	lake.f.phase = "idle"
	# As wide as its words, in the middle, clear of the power ring under it.
	await process_frame
	shown(lake)
	var canvas: Vector2 = root.get_visible_rect().size
	lake.lesson.place(canvas, false, lake.sign_prompt)
	var at: Rect2 = lake.lesson.get_rect()
	check(at.size.x < canvas.x * .3 and absf(at.get_center().x - canvas.x * .5) <= 1.0 and at.end.y <= canvas.y - 142.0, "a small cue, low in the middle: %s" % at)
	lake.screen = "pause"
	check(shown(lake) == "", "the pause screen hides the lesson")
	lake.screen = "play"
	# The running game refreshes the cue by itself, without shown()'s help.
	lake.lesson.say([])
	lake.set_process(true)
	await process_frame
	await process_frame
	lake.set_process(false)
	check(lake.lesson.visible and lake.lesson.words() == "릴 풀기", "the game's own frame puts the lesson back: %s" % lake.lesson.words())

	# A real lift ends the lesson before anything is kept.
	lake.f.index = 3
	lake.f.hooked_cm = 22.0
	lake.f.target = Vector3(0, 0, 17)
	lake.f.bob = lake.f.target
	lake.landed(3, 22.0)
	check(not lake.needs_lesson() and lake.lesson_cue().is_empty() and not lake.lesson.visible, "a landed fish ends the lesson")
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
