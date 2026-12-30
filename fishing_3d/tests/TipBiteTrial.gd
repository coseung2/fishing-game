extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIP_BITE_TRIAL: [1-9]\d* checks, 0 failures$
## Real FloatBite stories, signed tip translation, and extra strike gate.
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const TipBite := preload("res://scripts/fishing/TipBite.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TIP_BITE_FAIL: ", description)

func _run() -> void:
	var curves: Dictionary = {}
	for style in [FloatBite.LIFT, FloatBite.DRAG, FloatBite.SNATCH, FloatBite.PECK]:
		var story = FloatBite.new()
		story.style = style
		story.knocks.append({"from": -2.1, "to": -1.94, "rise": .05, "side": .01})
		story.knocks.append({"from": -.72, "to": -.26, "rise": -.06, "side": -.04})
		var nibble := 0.0
		var least_take := 1.0
		var take_samples := PackedStringArray()
		for i in range(-260, 401):
			var at := float(i) * .01
			var pull := TipBite.pull(story, at)
			var drop := TipBite.pull(story, at, true)
			check(pull >= -1.0 and pull <= 1.0 and drop >= -1.0 and drop <= 1.0, "signed bounded")
			check(pull == TipBite.pull(story, at) and drop == TipBite.pull(story, at, true), "deterministic")
			if at < 0.0:
				nibble = maxf(nibble, pull)
				check(drop == pull, "drop choice does not affect knocks")
			elif at >= .50 and at <= 1.15:
				least_take = minf(least_take, pull)
				check(drop < 0.0, "drop-back slack after brief load")
				if i % 5 == 0: take_samples.append("%.4f" % pull)
		check(nibble > 0.0 and nibble <= TipBite.NIBBLE_MAX and least_take > nibble * 3.0, "%s tentative vs committed" % style)
		check(TipBite.pull(story, -1.5) == 0.0, "quiet gap between uneven knocks")
		var signature := ",".join(take_samples)
		check(not curves.has(signature), "distinct committed curve for %s" % style)
		curves[signature] = true
		check(not TipBite.can_strike(story, -.5, false, true), "no strike during nibble")
		check(not TipBite.can_strike(story, .6, true, false), "drop-back needs taut line")
		check(TipBite.can_strike(story, .6, true, true), "reel slack out")
		check(TipBite.can_strike(story, .6, false, false), "normal take keeps existing gate")
		check(TipBite.knock_bell(story, -2.11, -2.09), "selected knock bell")
		check(not TipBite.knock_bell(story, -.73, -.71), "other knock quiet")
		check(not TipBite.knock_bell(story, -2.09, -2.08), "no duplicate within knock")
		for ending in [FloatBite.STRIP, FloatBite.LEAVE]:
			story.ends = ending
			check(TipBite.pull(story, .6) == 0.0 and not TipBite.can_strike(story, .6, false, true), "no take for abandoned story")
		print("TIP_BITE_STYLE %s nibble=%.4f take_min=%.4f ratio=%.2f" % [style, nibble, least_take, least_take / nibble])
	check(curves.size() == 4, "four committed profiles")
	check(TipBite.pull(null, 1.0) == 0.0 and not TipBite.can_strike(null, 1.0, false, true), "no story no invented take")
	check(absf(TipBite.sway(.6)) <= .0151 and is_equal_approx(TipBite.sway(.6), TipBite.sway(3.0)), "ambient repeats independently")
	# Geometric calibration of the present Tackle segment pitch, not a screen
	# measurement. Keep the pulse at 1–2 cm before damping/rod-angle effects.
	for peak in [.22 * TipBite.NIBBLE_SCALE, TipBite.NIBBLE_MAX]:
		var metres := 0.0
		for i in 12:
			var shape := pow(i / 11.0, 1.85)
			metres += .18 * (sin((.085 + .34 * peak) * shape) - sin(.085 * shape))
		check(metres >= .01 and metres <= .02, "current rod peak geometric calibration")
		print("TIP_BITE_GEOMETRY peak=%.4f displacement_m=%.5f" % [peak, metres])
	print("TIP_BITE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
