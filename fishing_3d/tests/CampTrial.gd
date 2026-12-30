extends "res://tools/CheckedTree.gd"
## CI: (?m)^Camp: \d+ checks, 0 failures$
## Three rods on stands, the stool and the number keys (Camp.gd), through the
## game's own input.
var checks := 0
var failures := 0
var g


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + what)


func steps(n: int) -> void:
	for i in n: await physics_frame


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
	await physics_frame


func left(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = Vector2(root.size) * .5
	e.global_position = e.position
	root.push_input(e, true)


func cast(yaw: float) -> bool:
	g.p.rotation.y = yaw
	g.f.bail_open = true
	g.f.click(true, g.p, g.w)
	g.f.power = .72 # 19 m out
	g.f.click(false, g.p, g.w)
	if g.f.phase != "flight": return false
	g.f.timer = g.f.FLIGHT_S - .02
	await steps(3)
	if g.f.phase != "wait": return false
	g.f.timer = -60.0
	return true


## While the hands carry rods about, every line starts at the tip of a rod in sight.
func carried_together(camp, what: String) -> void:
	var apart := 0.0
	var unseen := 0
	var unheld := 0
	var fewest := 9
	var ticks := 0
	var leap := 0.0
	var stood := []
	while (g.f.hands_full > 0.0 or not camp._moves.is_empty()) and ticks < 300:
		await physics_frame
		ticks += 1
		var lines := 0
		var starts := []
		if not camp._moves.is_empty() and not g.gear.hands.right.is_visible_in_tree(): unheld += 1
		for gear in [g.gear] + camp.kits.map(func(kit): return kit.get_meta("gear")):
			if not gear.line.is_visible_in_tree(): continue
			lines += 1
			starts.append(gear.tip.global_position)
			if not gear.pieces[11].is_visible_in_tree(): unseen += 1
			var near := INF
			# Not get_faces(): that keeps the shape it was first asked for.
			for v in gear.line.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: near = minf(near, gear.line.to_global(v).distance_to(gear.pieces[11].to_global(Vector3(0, .09, 0))))
			apart = maxf(apart, near)
		fewest = mini(fewest, lines)
		# No line begins where none did a moment ago.
		if not stood.is_empty():
			for at: Vector3 in starts: leap = maxf(leap, stood.map(func(was: Vector3) -> float: return was.distance_to(at)).min())
		stood = starts
	check(ticks > 15 and unseen == 0 and unheld == 0 and apart < .03 and fewest == 3, "%s: line and rod go together: %.3f m apart, %d without a rod, %d without a hand, %d lines, %d ticks" % [what, apart, unseen, unheld, fewest, ticks])
	check(leap < .25, "%s: no line leaps from one rod to another: %.2f m in a tick" % [what, leap])
	print("CARRIED %s leap %.2f apart %.3f unseen %d lines %d ticks %d" % [what, leap, apart, unseen, fewest, ticks])


func run() -> void:
	g = load("res://Lake.tscn").instantiate()
	var save := "user://camp-trial-%d" % Time.get_ticks_usec()
	g.save_path = save + ".json"
	g.aquarium_save_path = save + "-tank.json"
	root.add_child(g)
	# A new angler sets out at dawn (FirstOutingTrial); this one at nine, among day fish.
	g.clock.start_outing("day")
	g._sync_bite_conditions()
	await steps(3)
	g.menu("play")
	g.pointer.mode = "drag"
	g.p.position = Vector3(0, g.p.position.y, 24.5)
	await steps(20)
	var camp = g.camp
	check(camp.hand == 0 and g.gear.rod.visible, "starts with rod 1 in the hand")

	# Each rod cast its own way, with its own rig, and laid down.
	check(await cast(-.35), "rod 1 is cast")
	var target: Vector3 = g.f.target
	await key(KEY_1)
	check(camp.hand == -1 and camp.laid(0) and not g.gear.rod.visible, "its number lays rod 1 down")
	check(g.f.phase == "idle", "the hands are free")
	g.f.click(true, g.p, g.w)
	g.f.cancel()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(root.size) * .5
	root.push_input(press, true)
	await physics_frame
	check(g.f.phase == "idle", "bare hands cast nothing")
	press = press.duplicate()
	press.pressed = false
	root.push_input(press, true)
	await key(KEY_2)
	check(camp.hand == 1 and g.gear.rod.visible, "2 takes out the second rod")
	g.f.set_rig("bottom")
	check(await cast(0.0), "rod 2 is cast while 1 lies out")
	await key(KEY_3)
	check(camp.hand == 2 and camp.laid(1), "taking 3 lays 2 down by itself")
	g.f.set_rig("lure")
	check(await cast(.35) and g.f.spin != null, "a lure is thrown")
	await key(KEY_3)
	check(not camp.laid(2) and g.f.spin == null, "a lure is wound in, not left on a stand")
	await key(KEY_3)
	g.f.set_rig("float")
	check(await cast(.35), "rod 3 is cast")
	await key(KEY_3)
	check(camp.laid_count() == 3 and camp.hand == -1, "three rods lie out")
	check(camp.casts.all(func(cast): return cast.bail_open), "each laid rod keeps the bail it cast with")
	for a in 3:
		var stand: Node3D = camp.stands[a]
		check(stand.is_visible_in_tree() and stand.get_meta("gear").bob.visible, "rod %d has its float out" % (a + 1))
		# The stand is turned and leans with the bank; the float is out where
		# the cast fell all the same, upright, and the line runs to it.
		var gear = stand.get_meta("gear")
		var fell: Vector3 = camp.casts[a].bob
		var floats: Vector3 = gear.bob.global_position
		# The bottom rig has no float: its weight went down to the bed there.
		var weighed: bool = a == 1
		check(gear._float.visible != weighed and gear._weight.visible == weighed, "rod %d carries a float or a weight, by its rig" % (a + 1))
		var rests: float = g.w.height(fell.x, fell.z) + .02 if weighed else fell.y
		check(Vector2(floats.x - fell.x, floats.z - fell.z).length() < .01 and absf(floats.y - rests) < (.05 if weighed else .4), "rod %d's float lies where it was cast: %s, not %s" % [a + 1, floats, fell])
		if not weighed: check(gear.bob.global_basis.is_equal_approx(Basis.IDENTITY), "rod %d's float stands upright" % (a + 1))
		var ends := [INF, INF]
		for v in gear.line.mesh.get_faces():
			var at: Vector3 = gear.line.to_global(v)
			ends = [minf(ends[0], at.distance_to(gear.tip.global_position)), minf(ends[1], at.distance_to(floats))]
		check(gear.line.visible and ends[0] < .05 and ends[1] < .05, "rod %d's line runs from its tip to its float: %.2f %.2f" % [a + 1, ends[0], ends[1]])
		check(stand.global_position.y > .06, "stand %d is on dry ground" % (a + 1))
		for b in a: check(stand.global_position.distance_to(camp.stands[b].global_position) >= camp.APART, "stands %d and %d are apart" % [a + 1, b + 1])

	# Seen going to and fro: each line hangs from the tip of a rod that is seen.
	camp.shows_moves = true
	for said: Array in [[KEY_1, "up"], [KEY_2, "over"], [KEY_2, "down"], [KEY_3, "up"], [KEY_3, "down"]]:
		await key(said[0])
		await carried_together(camp, "rod %s, %s" % [said[0] - KEY_0, said[1]])
	camp.shows_moves = false
	check(camp.laid_count() == 3 and camp.hand == -1, "and all three lie out again")
	for a in 3: check(camp.kits[a].get_meta("gear").rod.is_visible_in_tree(), "rod %d is seen on its stand" % (a + 1))

	# After dark every rod out carries a chemical light on its tip and its
	# float, the one in the hand too; by day none does.
	var kept_minute: float = g.clock.minute
	for hour in ['night', 'day']:
		g.clock.start_outing(hour)
		for i in 3: await process_frame
		var lit: Array = []
		for gear in [g.gear] + camp.stands.map(func(at): return at.get_meta('gear')):
			lit.append(gear._tip_light.visible)
			lit.append(gear._float_light.visible)
		check(lit.size() == 8 and lit.all(func(on): return on == (hour == 'night')), 'the rods are lit by night only: %s %s' % [hour, lit])
	g.clock.set_minute(kept_minute)

	# Sitting: the feet stay, the eye comes down, a step gets up again.
	var stood: Vector3 = g.p.position
	await key(KEY_4)
	await steps(50)
	check(camp.seated() and g.p.eye.position.y < 1.3, "4 sits down")
	check(g.p.position.distance_to(stood) < .05, "sitting stays in place")

	# A bite nobody comes for costs nothing.
	camp.casts[1].timer = -.001
	await steps(2)
	camp.casts[1].drops = false
	check(camp.casts[1].phase == "bite" and g.chrome.hot_state(1) == "laid", "rod 2 has a bite, and the hotbar says nothing of it")
	await steps(12)
	check(camp.rang == [1, &"bell"] and not g.message.text.contains("입질이 왔"), "its bell rings, without a word: %s %s" % [camp.rang, g.message.text])
	# One left alone may hook itself (HookedTrial): this one does not.
	var dice := RandomNumberGenerator.new()
	var roll := 0.0
	while roll < .95:
		dice.seed += 1
		var state := dice.state
		roll = dice.randf()
		dice.state = state
	camp.casts[1].kept["_hold_dice"] = dice
	camp.casts[1].timer = 99.0
	await steps(2)
	check(camp.casts[1].phase == "wait" and camp.casts[1].timer < 0.0, "a missed bite goes on fishing")
	# Each rod tells only as well as what is fitted to it.
	for fitted in [["none", []], ["alarm", [2, &"beep"]], ["wireless", [2, &"beep"]]]:
		camp.casts[2].kept.alarm = fitted[0]
		camp.casts[2].phase = "bite"
		camp.casts[2].timer = 0.0
		camp.casts[2].drops = false
		camp.rang = []
		await steps(30)
		check(camp.rang == fitted[1], "%s: %s" % [fitted[0], camp.rang])
	# A lit stand must fade to off, and must not keep a stale glow on reuse.
	var lamp = camp.stands[2].get_meta('alarm')
	var glow: OmniLight3D = lamp.get_meta('glow')
	camp.casts[2].drops = false
	camp._told[2].lamp = 0.2
	camp._tell(2, 0.0, 0.0)
	check(glow.visible and is_equal_approx(glow.light_energy, 0.072), 'the light follows its remaining time')
	camp._tell(2, 0.0, 0.3)
	check(not glow.visible and is_zero_approx(glow.light_energy), 'the last fade step switches the light off')
	camp._tell(2, 0.0, 0.1)
	check(not glow.visible, 'the lamp stays off while the line is still')
	# A fish going away draws the line tight and the tip down; one coming in
	# lets the line fall and the tip spring back.
	var gear = camp.stands[2].get_meta("gear")
	for coming in [false, true]:
		camp.casts[2].phase = "bite"
		camp.casts[2].drops = coming
		camp.casts[2].timer = .02
		await steps(26)
		if coming: check(gear.slack > .6 and gear.nod < .02 and camp.casts[2].bob.y > .05, "the line falls slack: %.2f %.2f" % [gear.slack, gear.nod])
		else: check(gear.slack < .05 and gear.nod > .25, "the line is drawn tight: %.2f %.2f" % [gear.slack, gear.nod])
	var kinds := {}
	for bite in 40: kinds[g.f.LaidCast.drops_back(target, 3, bite)] = true
	check(kinds.size() == 2, "both ways of biting come")
	camp.casts[2].drops = false
	camp.casts[2].phase = "wait"
	camp.casts[2].timer = -60.0
	camp.casts[0].timer = -.001
	await steps(2)
	await key(KEY_1)
	check(camp.hand == 0 and g.f.phase == "bite" and g.f.timer < .2, "1 takes up the biting rod in time")
	check(g.f.target.is_equal_approx(target), "with its own line")
	var struck: int = g.f.index
	check(g.f.bail_open and not g.f.held, "the taken-up rod keeps its open bail and neutral input")
	# In captured play the first physical press closes that rod's bail only.
	# The fish is still on the bite clock, and the other rods remain unchanged.
	g.pointer.mode = "locked"
	left(true)
	await steps(5)
	check(g.f.phase == "bite" and not g.f.bail_open and not g.f.held and not g.f.tech.winding
		and g.f.index == struck and g.f.target.is_equal_approx(target),
		"first held LMB only locks the bail on its own biting rod")
	check(camp.laid(1) and camp.laid(2) and camp.casts[1].bail_open and camp.casts[2].bail_open,
		"closing the rod in the hand does not alter the other rods' bails")
	left(false)
	# Its story may be one of a fish that is struck only once it has the bait.
	g.f.timer = maxf(g.f.timer, g.f.strike_window().x + .05)
	left(true)
	check(g.f.phase == "fight" and str(g.f.state.fish.species_id) == str(g.f.catalog[struck].species_id), "and strikes its fish")
	left(false)
	await key(KEY_2)
	check(camp.hand == 0 and g.f.phase == "fight" and camp.laid(1), "no swapping in a fight")
	await steps(5)
	check(camp.seated() and camp.laid_count() == 2, "seated, with the others still out")
	g.f.cancel()
	await key(KEY_4)
	check(not camp.seated() and not g.p.seated, "4 gets up")

	# Too far to reach, then back; each rod keeps its rig.
	await key(KEY_1)
	check(camp.hand == -1 and not camp.laid(0), "a rod with no line out is put away")
	g.p.position = Vector3(0, g.p.position.y, 33.0)
	await steps(3)
	await key(KEY_2)
	check(camp.hand == -1 and camp.laid(1), "a far rod is not taken up")
	g.p.position = Vector3(0, g.p.position.y, 24.5)
	await steps(3)
	await key(KEY_2)
	check(camp.hand == 1 and g.f.phase == "wait" and g.f.rig == "bottom", "rod 2 comes back with its own rig")
	check(g.f.bail_open and not g.f.held and camp.casts[2].bail_open, "later swap restores that rod's own open bail")
	check(camp.casts[2].kept.rig == "float", "rod 3 keeps its float")
	await key(KEY_X)
	check(g.screen == "gear" and g.tackle_bench.picked == 7 and g.f.alarm == "bell", "X opens the alarm cell while the line is out and changes nothing")
	var alarm_at: int = g.tackle_bench.options().find_custom(func(one): return one.id == "alarm")
	check(alarm_at >= 0 and not g.tackle_bench.choose_index(alarm_at) and g.f.alarm == "bell", "and the alarm cannot be changed while waiting")
	await key(KEY_X)
	check(g.screen == "play" and g.f.alarm == "bell", "the same X goes back to the water")

	var lit: bool = g.p.torch.on
	await key(KEY_5)
	check(g.p.torch.on != lit, "5 is the torch")
	await key(KEY_5)

	g.press_slot(3)
	check(camp.seated(), "sits again")
	check(g.travel("solgae_bend"), "travels")
	check(camp.laid_count() == 0 and not camp.seated() and camp.hand == 1 and g.f.phase == "idle", "leaving gathers everything")
	# With the hands idle, X's alarm page changes only the rod in the hand.
	await key(KEY_X)
	check(g.screen == "gear" and g.tackle_bench.picked == 7, "X opens the alarm cell")
	var far_at: int = g.tackle_bench.options().find_custom(func(one): return one.id == "alarm")
	check(far_at >= 0 and g.tackle_bench.choose_index(far_at), "the alarm cell picks another alarm")
	await key(KEY_X)
	check(g.screen == "play" and g.f.alarm == "alarm" and camp.casts[2].kept.alarm == "wireless", "X fits it to the rod in the hand alone")
	await school_swap()
	for path in [g.save_path, g.aquarium_save_path]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Camp: %d checks, %d failures" % [checks, failures])
	g.queue_free()
	await process_frame
	quit(int(failures > 0))


func river_cast(yaw: float, power: float) -> bool:
	g.p.rotation.y = yaw
	var f = g.f
	f.set_rig("float")
	f.bail_open = true
	f.click(true, g.p, g.w)
	f.power = power
	f.click(false, g.p, g.w)
	if f.phase != "flight": return false
	f.tick(f.RELEASE_S + f.air_s() + .01, g.p, null, g.w)
	return f.phase == "wait"


## A fresh single rod with the original tell() tables is the control. Compare
## weights before rounding, the actual draw, the wait and the next RNG value.
func compare_school(label: String) -> void:
	var f = g.f
	var ref = load("res://Angling.gd").new()
	for field in ["catalog", "species_weights", "schools", "bite_conditions", "_spot_place",
			"_cast_rig", "_cast_bait", "hook_size", "chum_read", "catch_log", "gathered"]:
		ref.set(field, f.get(field))
	ref.spot_conditions = f.spot_conditions.duplicate()
	ref.spot_conditions.erase("local_school")
	if ref.schools.tell(ref._bite_traits, f.target.x, f.target.z, f.bite_conditions.time):
		ref.spot_conditions.local_school = "here"
	check(ref.spot_conditions == f.spot_conditions, label + " school presence")
	var bait: String = f._cast_bait
	var rig: String = f._cast_rig
	check(f._species_odds(bait, rig, true) == ref._species_odds(bait, rig, true), label + " exact odds")
	var differences := 0
	for i in 256:
		seed(i)
		var expected := draw(ref)
		seed(i)
		if draw(f) != expected: differences += 1
	print("CAMP_SCHOOL ", label, " ", f.target, " differences=", differences, "/256")
	check(differences == 0, label + " seeded draws")
	ref.free()


func draw(f) -> Array:
	var wait: float = f._bite_wait_seconds()
	var row: int = f._draw_species(f._cast_bait, f._cast_rig)
	return [row, wait * (1.0 + f.HOOK_WAIT * (1.0 - f.suits_hook)), randi()]


func school_swap() -> void:
	var f = g.f
	g.clock.start_outing("day")
	g._sync_bite_conditions()
	await steps(10)
	f.schools.settle(g.w, f.catalog, f.species_weights, 100)
	check(river_cast(-1.1, .72), "A lands among Solgae fish")
	if f.phase != "wait": return
	check(f.spot_conditions.has("local_school"), "A has residents")
	var first: Vector3 = f.target
	var fish: int = f.index
	compare_school("A")
	await key(KEY_1)
	check(g.camp.laid(1) and g.camp.hand == 0, "A on stand")
	if not g.camp.laid(1): return
	check(river_cast(-2.97, .88), "B lands downstream")
	if f.phase != "wait": return
	check(f.spot_conditions.has("local_school") and f.target.distance_to(first) > 8.0, "distinct B school")
	compare_school("B")
	var laid = g.camp.casts[1]
	laid.timer = -.001
	g.camp.tick(.01)
	check(laid.phase == "bite" and laid.kept.index == fish and f.phase == "wait", "A bites while B waits")
	await key(KEY_2)
	check(g.camp.laid(0) and f.phase == "bite" and f.index == fish and f.target == first, "A's bite restored")
	compare_school("A restored")
	f.cancel()
	check(river_cast(-2.97, .88), "cancel and recast downstream")
	compare_school("recast")
	var wait: float = f.timer
	var pending = f.story
	f.reel_up(false, true)
	f.bob = first
	check(f._settle_at_water(g.w) and f.timer == wait and f.story == pending, "moved float keeps pending bite")
	compare_school("moved")
	f.cancel()
	# Cast during the morning migration and retrieve after the schools arrive.
	g.clock.set_minute(425.0)
	g._sync_bite_conditions()
	check(river_cast(-1.1, .72), "cast during migration")
	var before: Dictionary = f._school_traits
	var waiting: int = f.index
	await key(KEY_2)
	check(g.camp.laid(1) and f._school_traits.is_empty(), "idle hands have no school")
	g.clock.start_outing("day")
	g._sync_bite_conditions()
	await key(KEY_2)
	check(f.phase == "wait" and f.index == waiting, "pickup keeps the waiting fish")
	check(f._school_traits != before, "school moved while the rod was laid")
	compare_school("after migration")
	f.cancel()
	f.schools.forget({})
	check(river_cast(-1.1, .72), "cast into empty water")
	check(not f.spot_conditions.has("local_school"), "no residents")
	compare_school("empty")
