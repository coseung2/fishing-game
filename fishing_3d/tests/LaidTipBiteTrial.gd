extends "res://tools/CheckedTree.gd"
## CI: (?m)^LAID_TIP_BITE_TRIAL: [1-9]\d* checks, 0 failures$
## Actual Camp._tell/LaidCast path, no renderer or audio device required.
const Camp := preload("res://Camp.gd")
const LaidCast := preload("res://scripts/fishing/LaidCast.gd")
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const TipBite := preload("res://scripts/fishing/TipBite.gd")
const BiteAlarm := preload("res://assets/BiteAlarm.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
class SilentGame extends RefCounted:
	var audible := false
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("LAID_TIP_BITE_FAIL: ", msg)

func make_cast(story, place: String, rig: String) -> RefCounted:
	return LaidCast.of({"phase": "wait", "timer": -3.0, "target": Vector3(0, -1.5, 8),
		"bob": Vector3(0, -1.5, 8), "start": Vector3.ZERO, "power": .5,
		"bail_open": false, "drops": false, "story": story, "_spot_place": place,
		"_cast_rig": rig, "rig": "float", "alarm": BiteAlarm.BELL, "index": 0})

func tell(camp, cast, t: float, dt: float) -> bool:
	cast.timer = t
	camp.rang = []
	camp._tell(0, cast.tug(), dt)
	return camp.rang == [0, TackleSounds.BELL]

func run() -> void:
	var story = FloatBite.new()
	story.style = FloatBite.DRAG
	for t in [-2.1, -1.3, -.8, -.35]:
		story.knocks.append({"from": t, "to": t + .12, "rise": .05, "side": .01})
	var cast = make_cast(story, "sanbit_reservoir", "bottom")
	check(cast.bottom_weight(), "cast rig not subsequent UI rig determines the kind")
	var camp = Camp.new()
	camp.add_child(camp._pocket)
	camp.game = SilentGame.new()
	var stand := Node3D.new()
	var audio := AudioStreamPlayer3D.new()
	stand.add_child(audio)
	stand.set_meta("bell_sound", audio)
	camp.add_child(stand)
	camp.stands[0] = stand
	camp.casts[0] = cast
	camp._told[0] = {"pulling": false, "line": 0.0, "lamp": 0.0, "brightness": -1.0}
	check(tell(camp, cast, -2.09, .02), "occasional first knock rings")
	check(not tell(camp, cast, -2.07, .02), "no duplicate during same knock")
	check(not tell(camp, cast, -1.29, .02), "second knock silent")
	check(not tell(camp, cast, -.79, .02), "third knock silent")
	check(tell(camp, cast, -.34, .02), "fourth knock rings")
	check(not tell(camp, cast, -.2, .02), "quiet gap silent")
	cast.timer = -.01
	check(cast.tick(.02) and cast.phase == "bite", "actual story clock takes the bait")
	check(cast.bob.y == -1.5, "weight point is not animated as a surface float")
	check(cast.tug() == TipBite.pull(story, cast.timer, cast.drops), "held and laid share same pull function")
	var rings := 0
	for i in 120:
		rings += int(tell(camp, cast, .6 + i * .02, .02))
	check(rings >= 4 and rings <= 7, "committed tear produces repeated bounded rings: %d" % rings)
	cast.drops = true
	check(cast.tug() < 0.0, "reverse pulls have signed slack")
	var shaken := 0
	for i in 60: shaken += int(tell(camp, cast, .02 + i * .02, .02))
	check(shaken == 1, "a fish coming in shakes the bell once, then the line hangs: %d" % shaken)
	check(cast.give().drops and cast.give().story == story, "pickup preserves drop and story")
	# The existing alarm wheel can signal reverse line travel, but a negative
	# pull must not subtract from the accumulated travel or ring the bell.
	var alarm := Node3D.new()
	var glass := StandardMaterial3D.new()
	var glow := OmniLight3D.new()
	alarm.add_child(glow)
	alarm.set_meta("glass", glass)
	alarm.set_meta("glow", glow)
	stand.add_child(alarm)
	stand.set_meta("alarm", alarm)
	stand.set_meta("beeper", audio)
	cast.kept.alarm = BiteAlarm.ALARM
	camp._told[0].line = 0.0
	camp.rang = []
	camp._tell(0, -.7, .2)
	check(camp._told[0].line > 0.0 and camp._told[0].line < BiteAlarm.PER_BEEP and camp.rang.is_empty(), "reverse wheel travel is positive and slower")
	for i in 10: camp._tell(0, -.7, .2)
	check(camp.rang == [0, TackleSounds.BEEP] and glow.visible, "reverse can trigger fitted wheel alarm")
	cast.kept.alarm = BiteAlarm.NONE
	camp.rang = []
	camp._tell(0, .9, 1.0)
	check(camp.rang.is_empty(), "unfitted weight rod stays silent")
	cast.kept.alarm = BiteAlarm.BELL

	# Exercise a real seeded LIFT take with the new eligible drop table.
	var reverse_story = null
	for seed in 256:
		var candidate = FloatBite.of("crucian_carp", 25.0, Vector3(0, 0, 8), 0, seed, "sanbit_reservoir")
		if candidate.style == FloatBite.LIFT and candidate.bottom_drops():
			reverse_story = candidate
			break
	check(reverse_story != null, "find an eligible seeded reverse LIFT take")
	if reverse_story != null:
		var reverse = make_cast(reverse_story, "sanbit_reservoir", "bottom")
		reverse.timer = -.01
		check(reverse.tick(.02) and reverse.drops, "actual laid clock selects reverse from the story")
		reverse.timer = .18
		check(reverse.tug() > TipBite.NIBBLE_MAX, "brief load before the drop-back")
		reverse.timer = .6
		check(reverse.tug() < 0.0 and not TipBite.can_strike(reverse_story, .6, reverse.drops, false), "actual reverse is slack and cannot strike")
		check(TipBite.can_strike(reverse_story, .6, reverse.drops, true), "reeling taut restores existing strike eligibility")
	# STRIP is processed by the actual LaidCast state machine, not faked take.
	story.ends = FloatBite.STRIP
	cast.phase = "wait"
	cast.timer = -.01
	check(not cast.tick(.02) and cast.kept.robbed and cast.tug() == 0.0, "stolen bait cannot invent a take")
	story.ends = FloatBite.TAKE
	for pair in [["mist_valley", "bottom"], ["sanbit_reservoir", "float"], ["sanbit_reservoir", "lure"]]:
		var old = make_cast(story, pair[0], pair[1])
		check(not old.bottom_weight(), "legacy place or different rig is not weight")
		old.phase = "bite"
		old.timer = .3
		var taps: Array = story.knocks.map(func(k: Dictionary) -> float: return k.from)
		check(old.tug() == LaidCast.tug_at(old.phase, old.timer, old.drops, taps), "unchanged old tug")
		old.tick(.1)
		check(not is_equal_approx(old.bob.y, -1.5), "unchanged float bob")
	# The direct bell test above records a ring without actually playing sound.
	print("LAID_TIP_BITE_RINGS %d / 2.4 s" % rings)
	camp.free()
	print("LAID_TIP_BITE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
