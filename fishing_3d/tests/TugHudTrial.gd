extends SceneTree
## CI: (?m)^TUG_HUD_TRIAL: [1-9]\d* checks, 0 failures$
## CI: (?m)^TUG_HUD tug/lesson .+ OK$
## CI: (?m)^TUG_HUD tug/after .+ OK$
## CI: (?m)^TUG_HUD plain/lesson .+ OK$
## CI: (?m)^TUG_HUD plain/after .+ OK$
## What the play screen draws at a bite and in the fight, with the tug fight
## (Angling.tug_mode) on and off, during the first lesson and after it. Each
## bite is struck by a real left click on the lake. Read from Hud.drawn (the
## ring, arrow, check mark, lesson cards, mouse and words), the conditions
## pill, the lesson line and the tug gauge (TugGauge):
##   tug    no ring, arrow, check or cards at the bite or in the fight, in the
##          lesson too; the fight shows the bottom gauge with its two named
##          limit marks (줄, 바늘), and no conditions pill; the lesson line
##          gives the keys only during the lesson.
##   plain  as before the tug fight existed: the ring at the bite and in the
##          fight, the cards, mouse and words only during the lesson, the
##          pill stays, and no tug gauge.
## Saves go to a temporary folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const TugFight := preload("res://scripts/fishing/TugFight.gd")

var checks := 0
var failures := 0
var lake: Node
var mask := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TUG_HUD_FAIL: ", description)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _button(down: bool) -> void:
	var e := InputEventMouseButton.new()
	mask = (mask | MOUSE_BUTTON_MASK_LEFT) if down else (mask & ~MOUSE_BUTTON_MASK_LEFT)
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = mask
	e.pressed = down
	e.position = Vector2(root.size) * 0.5
	e.global_position = e.position
	root.push_input(e, true)


func _flag(drawn: Dictionary, key: String) -> int:
	return int(bool(drawn.get(key, false)))


## A bite in front of the angler, struck by a real click, then a moment of the
## fight. Returns whether every check of this stage held.
func _stage(tug: bool, teach: bool) -> bool:
	var label: String = ("tug/" if tug else "plain/") + ("lesson" if teach else "after")
	var before := failures
	lake.f.tug_mode = tug
	lake._landed_once = not teach
	lake.menu("play")
	lake.pointer.mode = "drag"
	await _frames(4)
	check(lake.needs_lesson() == teach, label + ": the lesson is " + ("on" if teach else "over"))
	lake.f.index = 4
	lake.f.phase = "bite"
	lake.f.timer = 0.4
	lake.f.start = lake.p.eye.global_position
	lake.f.target = lake.f.start - lake.p.basis.z * 14.0
	lake.f.bob = lake.f.target
	await _frames(6)
	var bite: Dictionary = lake.hud.drawn.duplicate()
	var bite_line: String = lake.lesson.text if lake.lesson.visible else ""
	check(bite.get("phase", "") == "bite", label + ": the HUD drew the bite")
	_button(true)
	await _frames(2)
	_button(false)
	for _i in 30:
		await process_frame
		if lake.f.phase == "fight":
			break
	check(lake.f.phase == "fight", label + ": a click sets the hook")
	check((lake.f.tug != null) == tug, label + ": the tug fight runs only in tug mode")
	await _frames(8)
	var fight: Dictionary = lake.hud.drawn.duplicate()
	var fight_line: String = lake.lesson.text if lake.lesson.visible else ""
	var pill: bool = lake.hud.conditions_label.visible
	var gauge: Node = lake.f._tug_gauge
	var gauge_on: bool = gauge != null and gauge.panel.visible
	var marks: Dictionary = gauge.marks.duplicate() if gauge_on else {}
	check(fight.get("phase", "") == "fight", label + ": the HUD drew the fight")
	check(bool(bite.get("lesson", false)) == teach and bool(fight.get("lesson", false)) == teach,
		label + ": the HUD knows whether the lesson runs")
	check((not bite_line.is_empty()) == teach and (not fight_line.is_empty()) == teach,
		label + ": a lesson line only while the lesson runs")
	if tug:
		for key in ["ring", "ring_mouse", "words", "cards", "arrow", "check"]:
			check(not bool(bite.get(key, true)), "%s: no %s at the bite" % [label, key])
			check(not bool(fight.get(key, true)), "%s: no %s in the fight" % [label, key])
		check(bool(bite.get("tug", false)) and bool(fight.get("tug", false)), label + ": the HUD left the tug's bite and fight out")
		check(gauge_on, label + ": the bottom gauge shows the fight")
		check(not pill, label + ": no conditions pill in the fight")
		var tug_fight: TugFight = lake.f.tug
		var near: String = tug_fight.weakest() if tug_fight != null else "?"
		check(marks.has("line") and marks.has("hook") and str(marks["line"][1]) == "줄" and str(marks["hook"][1]) == "바늘",
			label + ": the gauge names both limit marks (%s)" % [marks])
		check(marks.has(near) and float(marks[near][0]) > 0.0, label + ": the nearer limit (%s) is marked on the bar" % near)
		if teach:
			check(fight_line.contains("휠") and fight_line.length() <= 64,
				label + ": the lesson line gives the keys, shortly (%d letters)" % fight_line.length())
	else:
		check(bool(bite.get("ring", false)) and bool(fight.get("ring", false)), label + ": the ring at the bite and in the fight")
		for key in ["ring_mouse", "words", "cards"]:
			check(bool(bite.get(key, not teach)) == teach, "%s: %s at the bite only in the lesson" % [label, key])
		for key in ["ring_mouse", "cards"]:
			check(bool(fight.get(key, not teach)) == teach, "%s: %s in the fight only in the lesson" % [label, key])
		check(not bool(bite.get("tug", true)) and not bool(fight.get("tug", true)), label + ": nothing left out")
		check(not gauge_on, label + ": no tug gauge")
		check(pill, label + ": the conditions pill stays in the fight")
	lake.f.cancel()
	await _frames(4)
	check(lake.f.phase == "idle" and lake.hud.conditions_label.visible, label + ": the pill is back after the fight")
	check(gauge == null or not gauge.panel.visible, label + ": the tug gauge goes with the fight")
	var ok := failures == before
	print("TUG_HUD %s bite: ring=%d mouse=%d words=%d cards=%d | fight: ring=%d arrow=%d check=%d cards=%d mouse=%d gauge=%d marks=%s pill=%d lesson_line=%d | %s" % [
		label, _flag(bite, "ring"), _flag(bite, "ring_mouse"), _flag(bite, "words"), _flag(bite, "cards"),
		_flag(fight, "ring"), _flag(fight, "arrow"), _flag(fight, "check"), _flag(fight, "cards"), _flag(fight, "ring_mouse"),
		int(gauge_on), "/".join(PackedStringArray(marks.keys())) if not marks.is_empty() else "-", int(pill), int(not fight_line.is_empty()),
		"OK" if ok else "FAILED"])
	return ok


func _run() -> void:
	var folder := DirAccess.create_temp("tug-hud-" + Crypto.new().generate_random_bytes(12).hex_encode())
	if folder == null:
		check(false, "temporary folder")
	else:
		var path := folder.get_current_dir()
		lake = LAKE.instantiate()
		lake.save_path = path.path_join("save.json")
		lake.aquarium_save_path = path.path_join("decor.json")
		lake._shop_profile_dir = path
		root.add_child(lake)
		await _frames(12)
		for tug in [true, false]:
			for teach in [true, false]:
				await _stage(tug, teach)
		lake.f.tug_mode = false
		lake.free()
	print("TUG_HUD_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
