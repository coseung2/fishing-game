extends "res://tools/CheckedTree.gd"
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
const Land := preload("res://tests/Land.gd")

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
		["flight", true, MOUSE, "착수 때 잠김"], ["wait", true, MOUSE, "잠그고 떼기"], ["wait", false, MOUSE, "들어가면 챔질"],
		["bite", true, MOUSE, "뗐다 챔질"], ["bite", false, MOUSE, "챔질"], ["fight", true, MOUSE, "다시 감기"], ["fight", false, MOUSE, "감기"], ["flight", false, MOUSE, "챔질"]]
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
	for touch in [false, true]:
		var weighed: Array = [FirstLesson.cue("flight", false, touch, false, false, "챔질", false, true), FirstLesson.cue("wait", false, touch, false, false, "챔질", false, true), FirstLesson.cue("bite", false, touch, false, false, "챔질", false, true, true)]
		for said in weighed:
			check(not str(said[1]).contains("찌") and str(said[1]).length() <= 18, "a bottom rig is told of no float: %s" % [said])
			check(FONT.get_string_size(said[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= 240.0, "no band across the screen: %s" % [said])
		check(str(weighed[2][1]).contains("늘어진 줄"), "slack is wound up first")
	check(str(FirstLesson.cue("wait", false, false, true)[1]).contains("감다가"), "a closed lure is wound, not watched")
	check(str(FirstLesson.cue("wait", true, false, true)[1]).contains("뗐다 다시 감기"), "open lure needs a release before a new crank")
	check(str(FirstLesson.cue("bite", true, false, true)[1]).contains("뗐다 챔질"), "an open lure bite says latch and release before striking")
	check(str(FirstLesson.cue("bite", false, false, true)[1]).contains("챔질"), "a closed lure bite says strike, not keep cranking")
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

## Inspect the experienced-player guide while preserving the real lesson's
## duplicate-key suppression. No game/solver state changes during the read.
func guide_caption(at:Node,keys:Array)->String:
	var cue:Array=at.lesson.line.duplicate(true)
	at.lesson.say([])
	var words:=""
	for line in at.chrome.guide.now_lines():
		if line[0]==keys: words=str(line[1])
	at.lesson.say(cue)
	return words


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


## Exercise the actual viewport input and live lesson cue, not a second copy
## of the control rules. The deterministic wait clock is shortened as in the
## existing SpinningBailTrial; the cast, latch, reel and strike are real.
func input_key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)

func input_left(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = Vector2(640, 360)
	e.global_position = e.position
	root.push_input(e, true)

func ticks(count: int) -> void:
	for i in count: await physics_frame

func until_phase(phase: String, limit: int) -> bool:
	for i in limit:
		await physics_frame
		if lake.screen != "play": return false
		if lake.f.phase == phase: return true
	return false

func actual_cast() -> bool:
	input_key(KEY_R)
	await ticks(20)
	if not lake.f.bail_open: input_key(KEY_V)
	lake.f._bite_traits = {}
	lake.f.ground.clear()
	lake.f.schools.stations.clear()
	seed(309)
	input_left(true)
	await ticks(52)
	input_left(false)
	return lake.f.phase == "flight" and lake.f.bail_open

func actual_contract(folder: String) -> void:
	lake = open_lake(folder)
	await process_frame
	lake.f.species_weights = [1,1,1,1,1,1,1,1,1]
	lake.set_physics_process(true)
	input_key(KEY_ENTER)
	var f = lake.f
	check(shown(lake) == "릴 풀기", "actual closed idle cue")
	input_key(KEY_V)
	check(f.bail_open and shown(lake).contains("던지기"), "actual V opens for cast")
	var cast_ok: bool = await actual_cast()
	check(cast_ok, "actual float cast, open bail")
	if cast_ok:
		check(shown(lake).contains("착수 때 잠김") and lake.lesson.line[0] == MOUSE, "flight says LMB latch at splash, not V")
		check(guide_caption(lake,MOUSE)=="착수 때 잠김" and guide_caption(lake,["V"]).is_empty() and guide_caption(lake,["Q"])=="투척 취소","guide describes the actual air latch / cancel")
		input_key(KEY_V)
		check(f.bail_open and f.phase == "flight", "V cannot change a flight")
		input_left(true)
		check(f._latch_at_splash and f.bail_open, "air contact queues latch only")
		var splash_ok: bool = await until_phase("wait",150)
		check(splash_ok and not f.bail_open and not f.held and shown(lake).contains("들어가면 챔질"), "air hold closes at splash, waiting cue")
		check(guide_caption(lake,MOUSE).contains("누르고 감기") and guide_caption(lake,["Q"])=="끝까지 거두기","closed float guide describes held winding vs full Q retrieval")
		await ticks(12)
		check(f.phase == "wait" and not f.held and not f.tech.winding, "same air hold does not pay out a false crank")
		input_left(false)
		f.loose_line = 0.0 # HookedTrial winds up what the throw left slack.
		input_left(true)
		# Not for long: the float fell just past the end of the jetty.
		await ticks(10)
		check(f.phase == "retrieve" and f.held, "released and new closed press winds")
		check(shown(lake) == "누르고 감기 · Q 회수", "manual crank displays its one-line cue")
		check(guide_caption(lake,MOUSE)=="누르고 감기" and guide_caption(lake,["Q"])=="끝까지 거두기","manual retrieve guide describes actual hold and full gather")
		input_left(false)
		check(f.phase == "wait" and shown(lake).contains("들어가면 챔질"), "settled float restores the normal bite cue")
		input_key(KEY_Q)
		check(f.phase == "retrieve" and not f._manual_wind and shown(lake) == "", "automatic Q gather has no manual cue")
		check(guide_caption(lake,MOUSE).is_empty() and guide_caption(lake,["Q"]).is_empty(),"automatic gather advertises no extra crank")
		check(await until_phase("idle",250), "Q restores idle")
	else:
		input_left(false)
		f.cancel()
	cast_ok = await actual_cast()
	check(cast_ok and await until_phase("wait",150), "actual second cast, no air latch")
	if f.phase == "wait":
		check(f.bail_open and shown(lake).contains("잠그고 떼기") and lake.lesson.line[0] == MOUSE, "open float says latch then release")
		check(guide_caption(lake,MOUSE)=="잠그고 떼기" and guide_caption(lake,["Q"])=="끝까지 거두기","open float guide first click only latches, Q full gather")
		Land.bite_soon(f)
		check(await until_phase("bite",120), "actual open bite")
		if f.phase == "bite":
			Land.strike_ready(f, .02)
			check(shown(lake).contains("뗐다 챔질"), "open bite describes latch and new strike")
			check(guide_caption(lake,MOUSE)=="잠그고 뗐다 챔질","open bite guide needs fresh strike after latch")
			input_left(true)
			await ticks(8)
			check(f.phase == "bite" and not f.bail_open and not f.held and shown(lake).contains("챔질"), "first bite press closes only, closed cue strikes")
			input_left(false)
			input_left(true)
			await ticks(4)
			check(f.phase == "fight" and f.held and f.tech.winding and shown(lake).contains("붉어지면"), "new closed hold strikes and winds")
			check(guide_caption(lake,MOUSE)=="누르고 감기" and guide_caption(lake,["Q 길게"])=="줄 끊기" and guide_caption(lake,["Q"]).is_empty(),"live fight guide holds to wind; only long Q cuts")
			input_left(false)
			input_key(KEY_V)
			check(f.bail_open and shown(lake).contains("뗐다 다시 감기"), "open fight cue")
			check(guide_caption(lake,MOUSE)=="잠그고 뗐다 다시 감기" and guide_caption(lake,["Shift","icon:mouse_left"])=="잠근 뒤 빨리 감기","open fight guide distinguishes the latch from later winding")
			input_left(true)
			await ticks(8)
			check(not f.bail_open and not f.held and not f.tech.winding, "first fight hold only closes")
			input_left(false)
			input_left(true)
			await ticks(4)
			check(f.held and f.tech.winding, "next closed hold winds")
			input_left(false)
			lake._reset_hand()
			f.cancel()
			check(await until_phase("idle",250), "controller cleanup recovers from actual fight")
	# A real early strike cannot settle the robbed hook back into a waiting
	# float. It stays in manual retrieve when released; the cue must say how
	# to resume or use explicit Q. The lift timing is the same fixture as
	# StrikeTrial; the cast, bite and both button gestures are actual.
	if f.phase != "idle": f.cancel()
	cast_ok = await actual_cast()
	check(cast_ok and await until_phase("wait",150), "actual cast for early lift bite")
	if f.phase == "wait":
		if f.bail_open: input_key(KEY_V)
		Land.bite_soon(f)
		check(await until_phase("bite",120), "actual early lift bite")
		if f.phase == "bite":
			f.story.style = f.FloatBite.LIFT
			f.timer = 0.0
			check(f.timer < f.strike_window().x, "before the actual lift strike window")
			input_left(true)
			check(f.phase == "retrieve" and f._manual_wind and not f._can_settle, "early strike enters manual retrieve only")
			input_left(false)
			var stopped: Vector3 = f.bob
			await ticks(18)
			check(f.phase == "retrieve" and not f.held and stopped.is_equal_approx(f.bob), "early strike stops without automatic reel")
			check(shown(lake) == "누르고 감기 · Q 회수" and lake.lesson.line[0] == MOUSE, "stopped closed manual cue offers fresh hold and Q")
			check(FONT.get_string_size(shown(lake), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= 240.0, "manual cue is one short line")
			lake._pointer_touch = true
			check(shown(lake) == "누르고 감기" and lake.lesson.line[0] == ["화면"], "touch manual cue uses screen, not a keyboard shortcut")
			lake._pointer_touch = false
			input_key(KEY_V)
			check(f.bail_open and shown(lake).contains("잠그고 뗐다"), "open manual retrieve requires a latch and release first")
			check(guide_caption(lake,MOUSE)=="잠그고 뗐다 다시 감기" and guide_caption(lake,["Q"])=="끝까지 거두기","open manual retrieve guide follows actual latch and Q")
			input_left(true)
			await ticks(6)
			check(not f.bail_open and not f.held and stopped.is_equal_approx(f.bob), "first manual retrieve press only closes")
			input_left(false)
			input_left(true)
			await ticks(12)
			check(f._manual_wind and f.held and stopped.distance_to(f.bob) > .05, "new hold really resumes the retrieve")
			input_left(false)
			input_key(KEY_Q)
			check(f.phase == "retrieve" and not f._manual_wind and shown(lake) == "", "explicit Q becomes automatic and hides manual cue")
			check(await until_phase("idle",250), "Q brings the early strike back to idle")

	# A real lure cast in the stream, with the same viewport gestures.
	if f.phase != "idle": f.cancel()
	check(lake.travel("solgae_bend"), "stream opens for lure")
	lake.menu("play")
	check(f.set_rig("lure"), "lure equipped")
	cast_ok = await actual_cast()
	check(cast_ok and f.casts_lure() and shown(lake).contains("착수 때 잠김"), "lure flight gives air latch cue")
	if cast_ok and await until_phase("wait",150) and f.spin != null:
		check(f.bail_open and shown(lake).contains("뗐다 다시 감기"), "actual open lure cue")
		check(guide_caption(lake,MOUSE)=="잠그고 뗐다 다시 감기" and guide_caption(lake,["Q"])=="채비 거두기","actual lure guide keeps its ordinary Q and latch")
		input_left(true)
		await ticks(20)
		check(not f.bail_open and not f.held and shown(lake).contains("감다가"), "first lure hold only closes, closed lure cue")
		check(guide_caption(lake,MOUSE)=="누르고 감기","closed lure guide offers a fresh hold, not a one-tap automatic reel")
		input_left(false)
		input_left(true)
		await ticks(6)
		check(f.held, "new lure hold winds")
		input_left(false)
		input_key(KEY_Q)
		check(await until_phase("idle",250), "lure Q recovers")
	else:
		check(false, "lure reaches wait")
		input_left(false)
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
	root.size = Vector2i(1280, 720)
	line_checks()
	var folder := fresh_folder()
	if folder != "":
		await lake_checks(folder)
		done_with(folder)
	folder = fresh_folder()
	if folder != "":
		await released_checks(folder)
		done_with(folder)
	folder = fresh_folder()
	if folder != "":
		await actual_contract(folder)
		done_with(folder)
	if is_instance_valid(lake):
		lake.free()
	print("FIRST_LESSON_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
