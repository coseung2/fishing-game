extends "res://tools/CheckedTree.gd"
## CI: (?m)^FLOAT_BITE_SHAPES_TRIAL: [1-9]\d* checks, 0 failures$
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const PLACE := "sanbit_reservoir"
var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FLOAT_BITE_SHAPES_FAIL: ", description)
func same(a, b) -> bool:
	if a.style != b.style or a.lead != b.lead or a.ends != b.ends or a.knocks != b.knocks or a.hold() != b.hold(): return false
	for t in [-2.1, -.3, 0.0, .5, 1.5, 2.0, 3.3]:
		if a.moved(t) != b.moved(t) or a.tug(t) != b.tug(t): return false
	return true
func _run() -> void:
	check(FloatBite.BOTTOM_DROP_CHANCES == {
		"crucian_carp": .25, "nuchi": .15, "pseudogobio_esocinus": .15,
		"hemibarbus_longirostris": .15, "dongjagae": .12,
		"misgurnus_anguillicaudatus": .12, "misgurnus_mizolepis": .12,
		"mid_latitude_carp": .07, "mid_latitude_catfish": .05,
	}, "approved conditional estimates")
	for id in ["salchi", "beodeulmaechi", "sarcocheilichthys_variegatus_wakiyae", "tridentiger_brevispinis"]:
		for roll in [.05, .95]:
			check(FloatBite.style_of(id, 25.0, roll, PLACE) == FloatBite.PECK, id)
	for id in ["pseudogobio_esocinus", "misgurnus_anguillicaudatus", "misgurnus_mizolepis"]:
		check(FloatBite.style_of(id, 12.0, .1, PLACE) == FloatBite.PECK and FloatBite.style_of(id, 12.0, .9, PLACE) == FloatBite.DRAG, id)
	check(FloatBite.style_of("dongjagae", 12.0, .1, PLACE) == FloatBite.DRAG, "small bullhead drags")
	check(FloatBite.style_of("nuchi", 25.0, .1, PLACE) == FloatBite.DRAG and FloatBite.style_of("nuchi", 25.0, .9, PLACE) == FloatBite.LIFT, "nuchi mainly drag")
	check(FloatBite.style_of("dongjagae", 12.0, .1) == FloatBite.PECK, "legacy small bullhead")
	var ids: Array = FloatBite.BOTTOM_DROP_CHANCES.keys() + ["salchi", "mid_latitude_bass", "mid_latitude_trout_or_salmon", "mandarin_fish", "beodeulmaechi", "sarcocheilichthys_variegatus_wakiyae", "tridentiger_brevispinis"]
	var styles: Dictionary = {}
	for id in ids:
		var eligible := 0
		var drops := 0
		for i in range(512):
			var pos := Vector3(i * .017, 0, i * .031)
			var a = FloatBite.of(id, 25.0, pos, 0, i, PLACE)
			var b = FloatBite.of(id, 25.0, pos, 0, i, PLACE)
			check(same(a, b) and a.bottom_drops() == b.bottom_drops(), "deterministic")
			styles[a.style] = true
			for knock in a.knocks:
				var limits: Array = FloatBite.SHAPED_KNOCKS[a.style]
				check(absf(knock.rise) >= float(limits[0]) - .000001 and absf(knock.rise) <= float(limits[1]) + .000001, "real-sized knock")
			if a.style == FloatBite.LIFT:
				var peak: float = a.moved(1.5).y
				check(peak >= .05 - .000001 and peak <= .07 + .000001 and is_equal_approx(peak, a.moved(2.1).y), "lift and pause")
			if a.style == FloatBite.PECK:
				check(not a.bottom_drops(), "peck never drops")
			elif a.ends == FloatBite.TAKE:
				eligible += 1
				drops += int(a.bottom_drops())
			else:
				check(not a.bottom_drops(), "only a take can drop")
			if i < 12:
				var next_pos := pos + Vector3(.2, 0, .1)
				var n = a.next(next_pos)
				var expected = FloatBite.of(id, 25.0, next_pos, 1, i, PLACE)
				check(same(n, expected) and n.bottom_drops() == expected.bottom_drops(), "next preserves place")
				var old = FloatBite.of(id, 25.0, pos, 0, i)
				var away = FloatBite.of(id, 25.0, pos, 0, i, "a trial's own water")
				check(same(old, away), "where rigs are not told apart exactly default")
				if old.style == FloatBite.LIFT: check(is_equal_approx(old.moved(1.5).y, .13), "legacy lift height")
		var chance := float(FloatBite.BOTTOM_DROP_CHANCES.get(id, 0.0))
		if chance > 0.0:
			check(eligible > 40 and drops > 0 and drops < eligible and absf(float(drops) / maxf(1, eligible) - chance) < .12, "estimated eligible proportion %s" % id)
		else:
			check(drops == 0, "species no drop-back %s" % id)
		print("BOTTOM_DROP %s eligible=%d drops=%d expected=%.2f" % [id, eligible, drops, chance])
	check(styles.size() == 4, "all four styles covered")
	print("FLOAT_BITE_SHAPES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
