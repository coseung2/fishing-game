extends "res://tools/CheckedTree.gd"
## CI: (?m)^COVER_RUN_TRIAL: [1-9]\d* checks, 0 failures$
## Drowned forest (amazon_blackwater.md 4.4): first the pure numbers (three
## species, BIG/TROPHY, 6 m cover_near, 3 s window, 1.2 s grace, slack under
## 60 for 1.0 s, 78 assist ceiling with frozen strain, off by default), then
## the real Technique and FightModel in the Amazon lake: fixed tension 50
## parts the leader near 2.2 s with only leader wear, 80 outlasts the window,
## auto-assist holding survives all six species/rig pairs, releasing both
## loses, far/adult/other fish or the first-fish lesson have no window, and
## the scraping/trunk/lean cues play. Finally 100 simulated fights each for
## weak, middle and strong rigs are printed for three input habits: holding
## the button, letting go near the red tension zone, the same reaction 0.5 s
## late, and hands off for the first 1 s or 2 s of the window before holding
## again, without tuning to a target (no target exists in the spec).
const CoverRun := preload("res://scripts/fishing/CoverRun.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Technique := preload("res://Technique.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var lake
var map
var f
var tree_pt := Vector3.ZERO
var temp_handle: DirAccess


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("COVER_RUN_FAIL: " + name)


func _run() -> void:
	_pure()
	await _open()
	await _real()
	_report_sims()
	lake.queue_free()
	await process_frame
	print("COVER_RUN_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _pure() -> void:
	var run := CoverRun.new()
	_check(CoverRun.COVER_M == 6.0 and CoverRun.WINDOW == 3.0 and CoverRun.GRACE == 1.2 and CoverRun.LOOSE_BELOW == 60.0 and CoverRun.LOCK_S == 1.0 and CoverRun.ASSIST_CEILING == 78.0, "the spec numbers 6, 3, 1.2, 60, 1.0, 78")
	_check(CoverRun.SPECIES == ["peacock_bass", "redtail_catfish", "aimara"], "only the peacock bass, redtail catfish and aimara dive")
	_check(SizeClass.BIG == 2 and SizeClass.TROPHY == 3, "big and trophy size ranks")

	# Off by default and for every other map, species, size or distance.
	_check(not run.begin(false, "peacock_bass", SizeClass.TROPHY, 1.0), "a map without cover_near stays off")
	for id in ["redtail_catfish", "aimara"]:
		_check(run.begin(true, id, SizeClass.BIG, 6.0), "%s at BIG exactly 6 m arms" % id)
	_check(run.begin(true, "peacock_bass", SizeClass.TROPHY, 6.0 + CoverRun.EDGE * 2.0) == false, "past 6 m does not arm")
	_check(not run.begin(true, "peacock_bass", SizeClass.ADULT, 1.0), "an adult is not big enough")
	_check(not run.begin(true, "red_piranha", SizeClass.TROPHY, 1.0) and not run.begin(true, "tambaqui", SizeClass.TROPHY, 1.0), "other species do not dive")
	_check(run.begin(true, "peacock_bass", SizeClass.BIG, 4.0, Vector3(3, 5, 4)), "a big peacock inside 6 m arms")
	_check(is_equal_approx(run.pull.x, .6) and is_equal_approx(run.pull.y, 0.0) and is_equal_approx(run.pull.z, .8), "the pull is unit and horizontal")
	_check(run.active and run.in_grace() and is_equal_approx(run.window_left(), 3.0), "the window starts in grace with 3 s left")
	var start_lean: Vector3 = run.lean()
	_check(start_lean.distance_to(run.pull * CoverRun.LEAN_M * .35) < .001, "the line begins leaning 35% toward the tree")
	run.tick(1.2, 70.0)
	_check(start_lean.length() < run.lean().length() and run.lean().distance_to(run.pull * CoverRun.LEAN_M) < .001, "the lean reaches full by the end of grace")

	# Grace: 1.2 s of tension 50 adds no slack; a full 1.0 s under 60 after it
	# parts the leader at about 2.2 s.
	run.begin(true, "peacock_bass", SizeClass.BIG, 4.0, Vector3(3, 5, 4))
	var t := 0.0
	var early := false
	while t < 2.18:
		early = run.tick(DT, 50.0) or early
		t += DT
	_check(not early and not run.snapped and run.loose < .99, "no part before 2.2 s: loose %.3f" % run.loose)
	var part_at := -1.0
	for i in 30:
		var hit := run.tick(DT, 50.0)
		t += DT
		if hit:
			part_at = t
			break
	_check(run.snapped and part_at >= 2.15 and part_at <= 2.30, "tension 50 parts the leader near 2.2 s: %.3f s" % part_at)
	_check(not run.active and not run.tick(1.0, 20.0), "a snapped run stays snapped and stops ticking")

	# Slack time is counted across the lock window, not only in one stretch.
	run.begin(true, "peacock_bass", SizeClass.TROPHY, 2.0)
	run.tick(1.2, 50.0)
	run.tick(.5, 50.0)
	run.tick(.5, 70.0)
	_check(is_equal_approx(run.loose, .5), "tight time adds no slack: %.2f" % run.loose)
	run.tick(.25, 59.9)
	run.tick(.25, 60.0)
	_check(is_equal_approx(run.loose, .75), "exactly 60 is not slack: %.2f" % run.loose)
	run.tick(.26, 59.0)
	_check(run.snapped, "1.0 s of counted slack parts the leader")

	# Tension above 60 for the whole 3 s survives and closes the window.
	run.begin(true, "aimara", SizeClass.TROPHY, 1.0)
	var snapped := false
	for i in 181:
		snapped = run.tick(DT, 80.0) or snapped
	_check(not snapped and run.survived() and not run.active and is_equal_approx(run.elapsed, 3.0), "tension 80 survives the 3 s window")
	_check(not run.tick(DT, 20.0), "after the window the forest no longer snaps")

	run.begin(true, "aimara", SizeClass.TROPHY, 1.0)
	for i in 180:
		run.tick(DT, 60.0)
	_check(run.survived() and is_equal_approx(run.loose, 0.0), "tension 60 is not loose for the whole window")

	# The auto assist ceiling is 78 during the window and strain is frozen;
	# manual mode and the time after the window keep their own ceiling.
	run.begin(true, "redtail_catfish", SizeClass.BIG, 1.0)
	_check(is_equal_approx(run.assist(96.0, true), 78.0) and is_equal_approx(run.assist(70.0, true), 70.0), "assisted tension is capped at 78 while the window runs")
	_check(is_equal_approx(run.assist(96.0, false), 96.0), "manual mode is not capped")
	_check(run.freezes_strain(true) and not run.freezes_strain(false), "assisted strain is frozen in the window only")
	for i in 180:
		run.tick(DT, 80.0)
	_check(is_equal_approx(run.assist(96.0, true), 96.0) and not run.freezes_strain(true), "after 3 s the ordinary ceiling and strain return")

	run.reset()
	_check(not run.active and not run.snapped and run.elapsed == 0.0 and run.loose == 0.0 and run.distance == INF and run.pull == Vector3.ZERO, "reset clears the run")


func _open() -> void:
	temp_handle = DirAccess.create_temp("cover-trial-XXXXXX")
	var d := temp_handle.get_current_dir()
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = d.path_join("s.json")
	lake.aquarium_save_path = d.path_join("d.json")
	lake._shop_profile_dir = d
	root.add_child(lake)
	for i in 25: await process_frame
	lake.travel("amazon_blackwater")
	await process_frame
	lake.menu("play")
	await process_frame
	lake._landed_once = true
	lake.set_physics_process(false)
	lake.set_process_input(false)
	lake.p.set_physics_process(false)
	f = lake.f
	map = lake.w
	var t: Vector3 = map._trunks[0]
	tree_pt = Vector3(t.x, 0.0, t.z)


func _row(id: String) -> int:
	return f.catalog.find_custom(func(row: Dictionary) -> bool: return str(row.get("species_id", "")) == id)


func _cm_for(id: String, roll: float) -> float:
	return SizeClass.length_for(_row(id), roll)


func _strike(id: String, cm: float, rig: String, line: float, near := true, wire := false, hook := 5) -> bool:
	f.cancel()
	f.cover.reset()
	f.phase = "fight"
	f._spot_place = "amazon_blackwater"
	f._cast_rig = rig
	f.rig = rig
	f.hook_size = hook
	f._cast_loadout = {"bait": "worm", "line": "reinforced_line" if line > 102.0 else "starter_line", "line_strength": line}
	f.index = _row(id)
	f.hooked_cm = cm
	f.tech = Technique.new()
	f.tech.begin(f.catalog[f.index], false)
	f.state = {"fish": f.catalog[f.index], "distance": 10.0, "slack": 0.0, "tension": 37.0,
		"stamina": 100.0, "fish_depth": .8, "bait_depth": .65, "result": ""}
	f.initial = 10.0
	var target_pt := tree_pt + Vector3(1.0, 0.0, 0.0) if near else Vector3(0.0, 0.0, -20.0)
	f.target = target_pt
	f.start = Vector3(target_pt.x, 0.0, target_pt.z - 10.0)
	f.bob = target_pt
	f.hook = target_pt
	f._bank_m = 2.6
	f.wear_slot = -1
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	if wire: f.purse.wire = true
	f.purse.set_wire(wire)
	f.beginner = true
	f.held = false
	f.pulling = false
	f.bail_open = false
	f.struck.emit(30.0)
	return f.cover.active


func _real() -> void:
	_check(map.has_method("cover_near"), "Amazon offers cover_near")
	_check(map.cover_near(tree_pt) < .001, "a cast on a trunk is 0 m away")
	var open_pt := Vector3(0.0, 0.0, -20.0)
	_check(map.cover_near(open_pt) > 6.0, "the open river is farther than 6 m from every trunk: %.2f" % map.cover_near(open_pt))
	var near_pt := tree_pt + Vector3(1.0, 0.0, 0.0)
	_check(map.cover_point(near_pt).distance_to(tree_pt) < .01, "the nearest trunk point is the trunk itself")
	var pull: Vector3 = map.cover_dir(near_pt)
	_check(pull.length() > .99 and absf(pull.y) < .001 and pull.x < -.9, "the pull points horizontally toward the trunk")
	map.cover_cue(near_pt, 1.0, DT)
	var sway_idx: int = map._cover_sway_at
	_check(sway_idx >= 0 and map._trunk_nodes[sway_idx].rotation != map._trunk_rot[sway_idx], "cover_cue sways the nearest trunk")
	map.cover_cue(near_pt, 0.0, DT)
	_check(map._cover_sway_at == -1 and map._trunk_nodes[sway_idx].rotation == map._trunk_rot[sway_idx], "strength 0 restores the trunk exactly")

	# The first-fish teaching keeps the drowned-forest window off, as the
	# teeth rule does; the same strike arms it once the lesson is done.
	var peacock_cm := _cm_for("peacock_bass", .99)
	lake._landed_once = false
	_check(lake.needs_lesson(), "a fresh visit is still in the first-fish lesson")
	var taught_armed := _strike("peacock_bass", peacock_cm, "float", 102.0)
	_check(not taught_armed and not f.cover.active and f.wear_slot == -1, "the drowned-forest window stays off during the first-fish lesson")
	lake._landed_once = true
	_check(not lake.needs_lesson(), "after the lesson the next strike is not held back")

	# 1. Tree within 6 m, trophy peacock, tension fixed at 50: the leader parts
	# near 2.2 s (1.2 s grace + 1.0 s slack) and only the leader wears.
	var slot: int = f.hand_slot()
	_check(_strike("peacock_bass", peacock_cm, "float", 102.0), "a trophy peacock at a trunk arms the window")
	_check(f.cover.distance <= 6.0 and f.cover.pull.length() > .99, "the window records its distance and tree direction")
	var t := 0.0
	var broke_at := -1.0
	while t < 3.0 and f.phase == "fight":
		f.state.tension = 50.0
		f.held = false
		f.pulling = false
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		t += DT
		if f.phase != "fight":
			broke_at = t
			break
	_check(f.cover.snapped and broke_at >= 2.10 and broke_at <= 2.35, "fixed tension 50 parts the leader near 2.2 s: %.3f s" % broke_at)
	_check(str(f.state.get("result", "")) == "leader_break" and not f.state.has("broken_part") and not f.state.has("fray_from"), "the forest break names the leader and clears stale fight marks")
	_check(is_equal_approx(float(f.equipment.rows[slot][2]), 1.0) and is_zero_approx(float(f.equipment.rows[slot][1]))
		and is_zero_approx(float(f.equipment.rows[slot][0])) and is_zero_approx(float(f.equipment.rows[slot][3]))
		and is_zero_approx(float(f.equipment.rows[slot][4])), "full leader wear is saved and other parts are untouched")

	# 2. Fixed tension 80 for more than 3 s survives the whole window.
	_strike("peacock_bass", peacock_cm, "float", 102.0)
	f.beginner = false
	t = 0.0
	while t < 3.1 and f.phase == "fight":
		f.state.tension = 80.0
		f.held = false
		f.pulling = false
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		t += DT
	_check(f.phase == "fight" and not f.cover.snapped and f.cover.survived() and str(f.state.get("result", "")) == "", "tension 80 outlasts the 3 s window: %.2f s" % t)

	# 3. Auto-assist holding through the window survives all six pairs.
	for pair: Array in [["peacock_bass", "float"], ["redtail_catfish", "float"], ["aimara", "float"],
			["peacock_bass", "bottom"], ["redtail_catfish", "bottom"], ["aimara", "bottom"]]:
		var id: String = pair[0]
		var rig: String = pair[1]
		var cm := _cm_for(id, .99)
		var armed := _strike(id, cm, rig, 102.0)
		_check(armed, "%s on %s at a trunk arms" % [id, rig])
		var max_tension := 0.0
		var max_strain := 0.0
		var in_window := false
		t = 0.0
		while t < 3.05 and f.phase == "fight":
			f.held = true
			f.pulling = false
			f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
			if f.cover.active:
				in_window = true
			if t < 3.0 - 1e-5:
				max_tension = maxf(max_tension, float(f.state.get("tension", 0.0)))
				max_strain = maxf(max_strain, f.tech.strain)
			t += DT
		_check(in_window and f.phase == "fight" and not f.cover.snapped and str(f.state.get("result", "")) == ""
			and str(f.state.get("broken_part", "")) == "" and max_tension <= CoverRun.ASSIST_CEILING + .05 and max_strain <= .001,
			"auto-assist hold survives for %s on %s (max tension %.2f, strain %.3f)" % [id, rig, max_tension, max_strain])

	# 4. Hands off both for 3 s parts the leader.
	_strike("peacock_bass", peacock_cm, "float", 102.0)
	t = 0.0
	while t < 3.0 and f.phase == "fight":
		f.held = false
		f.pulling = false
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		t += DT
	_check(f.cover.snapped and not f.state.has("broken_part") and not f.state.has("fray_from"), "hands off both buttons parts the leader by 3 s: %.2f s" % t)

	# 5. Far from the trees, an adult, or another species has no window.
	var far_armed := _strike("peacock_bass", peacock_cm, "float", 102.0, false)
	_check(not far_armed and map.cover_near(f.target) > 6.0, "a cast far from every trunk does not arm")
	var adult_cm := _cm_for("peacock_bass", .65)
	var adult_armed := _strike("peacock_bass", adult_cm, "float", 102.0, true)
	_check(not adult_armed and SizeClass.of(_row("peacock_bass"), adult_cm) == SizeClass.ADULT, "an adult peacock does not arm")
	var other_armed := _strike("red_piranha", _cm_for("red_piranha", .99), "float", 102.0, true)
	_check(not other_armed, "a trophy red piranha does not dive into the trees")

	# Cues: the bark scratch clip plays through the line's own player.
	_strike("peacock_bass", peacock_cm, "float", 102.0)
	lake.audible = true
	lake._next_creak = 0.0
	lake.tackle_news = StringName()
	lake._sing()
	var scrape: AudioStreamWAV = TackleSounds.clip(TackleSounds.SCRAPE)
	_check(scrape != null and scrape.resource_name == "scrape" and lake.tackle_news == TackleSounds.SCRAPE
		and lake.creak_audio.stream != null and lake.creak_audio.stream.resource_name == "scrape",
		"the bark scrape sounds while the window runs")
	lake.audible = false


## The HUD marks the tension bar's danger zone from 82% of the line limit
## (Hud.DANGER). The novice lets go just before it, at 80%, and presses again
## once the bar has eased to 62%. The delayed hand reads the bar 0.5 s late
## (30 ticks at 60 Hz). These are input habits only; rule numbers are unchanged.
const NOVICE_RELEASE := .80
const NOVICE_RESUME := .62
const REACTION_TICKS := 30

func _simulate(label: String, rig: String, line: float, hook: int, wire := false, policy := "hold") -> void:
	var trials := 100
	var survived := 0
	var bank := 0
	var snapped := 0
	var other_break := 0
	var timeout := 0
	var total_t := 0.0
	for i in trials:
		_strike("peacock_bass", _cm_for("peacock_bass", .99), rig, line, true, wire, hook)
		var t := 0.0
		var holding := true
		var seen: Array[float] = []
		while t < 45.0 and f.phase == "fight":
			if policy in ["pause_1s", "pause_2s"]:
				f.held = t >= (1.0 if policy == "pause_1s" else 2.0)
			elif policy == "hold":
				f.held = true
			else:
				var ratio: float = float(f.state.get("tension", 0.0)) / maxf(f.line_limit(), 1.0)
				if policy == "red_late":
					seen.append(ratio)
					if seen.size() > REACTION_TICKS:
						ratio = seen[0]
						seen.pop_front()
				if ratio >= NOVICE_RELEASE:
					holding = false
				elif ratio <= NOVICE_RESUME:
					holding = true
				f.held = holding
			f.pulling = false
			f.bail_open = false
			f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
			t += DT
			if f.cover.snapped:
				break
		total_t += t
		if not f.cover.snapped:
			survived += 1
		if f.cover.snapped:
			snapped += 1
		elif f.phase == "land" or str(f.state.get("result", "")) == "caught":
			bank += 1
		elif str(f.state.get("result", "")) in ["line_break", "slack_lost"]:
			other_break += 1
		else:
			timeout += 1
	print("COVER_SIM %-6s %-9s line=%.0f hook=%d rig=%-6s: escape %d/100, bank %d/100, tree_snap %d, other_break %d, timeout %d, avg %.1fs"
		% [label, policy, line, hook, rig, survived, bank, snapped, other_break, timeout, total_t / float(trials)])
	_check(snapped + bank + other_break + timeout == 100, "%s %s simulation counts all 100 fights" % [label, policy])


func _report_sims() -> void:
	# The current ladder has two lines (102, 108) and hook sizes; wire does
	# not stop the forest rule. These three sets are the weak, middle and
	# best-equipped float rod available now, not invented tiers. Each set is
	# run with the buttons held, with the near-red release habit, with the
	# same habit reacting 0.5 s late, and with the hands off for the first 1 or
	# 2 seconds of the window before holding again.
	for policy in ["hold", "red_guard", "red_late", "pause_1s", "pause_2s"]:
		_simulate("weak", "float", 102.0, 5, false, policy)
		_simulate("mid", "float", 108.0, 7, false, policy)
		_simulate("strong", "float", 108.0, 12, true, policy)
