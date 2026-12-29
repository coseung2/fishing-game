extends "res://tools/CheckedTree.gd"
## CI: (?m)^TROLLING_TRIAL: [1-9]\d* checks, 0 failures$
## Trolling on the open sea (Troll, Camp, OpenSea's stern holder): the speed
## window, the running depth and the line paid out behind the stern; the
## bites per minute at a feeding boil's edge, through its middle and in open
## water, counted over days of the real boil plan; and on the lake a lure rod
## set in the stern holder, driven, taken on a bite (she drops to a slow way)
## and struck into the usual fight. Numbers reached (knots, metres, bites a
## minute) are printed. No save file of a player is read; the trials run in a
## fresh user folder.

const LAKE := preload("res://Lake.tscn")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Troll := preload("res://scripts/fishing/Troll.gd")
const Boils := preload("res://scripts/fishing/Boils.gd")
const Helm := preload("res://scripts/fishing/Helm.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
const LaidCast := preload("res://scripts/fishing/LaidCast.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TROLLING_FAIL: ", what)


func run() -> void:
	window_numbers()
	await measured_bites()
	await lake_checks()
	print("TROLLING_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# --- Speed window, depth, line out ----------------------------------------------

func window_numbers() -> void:
	for k in [0.0, 1.0, 2.0, 9.0, 10.0, 14.0]:
		check(Troll.speed_share(k) == 0.0, "nothing takes at %.1f kn" % k)
	for k in [4.0, 5.5, 7.0]:
		check(absf(Troll.speed_share(k) - 1.0) < 1e-6, "the best window at %.1f kn" % k)
	var s3 := Troll.speed_share(3.0)
	var s35 := Troll.speed_share(3.5)
	var s8 := Troll.speed_share(8.0)
	var s85 := Troll.speed_share(8.5)
	check(s3 > .05 and s3 < .95 and s35 > s3 and s35 < 1.0, "smooth between 2 and 4 kn: %.2f, %.2f" % [s3, s35])
	check(s8 > .05 and s8 < .95 and s85 > 0.0 and s85 < s8, "smooth between 7 and 9 kn: %.2f, %.2f" % [s8, s85])
	# Take rates: none outside, most inside, in open water and at a boil's edge.
	var open_calm := {}
	var open_rate := Troll.take_rate(5.5, Vector2(9999, 9999), open_calm) * 60.0
	check(absf(open_rate - .5) < 1e-6, "open water takes about half a minute: %.2f/min" % open_rate)
	check(Troll.take_rate(2.0, Vector2.ZERO, open_calm) == 0.0 and Troll.take_rate(9.0, Vector2.ZERO, open_calm) == 0.0, "no takes at 2 or 9 knots")
	check(Troll.take_rate(3.0, Vector2.ZERO, open_calm) < Troll.take_rate(5.0, Vector2.ZERO, open_calm), "a slow troll takes less than the best")
	# Running depth: 3 to 8 m, shallower the faster she goes.
	check(absf(Troll.depth_at(1.0) - 8.0) < 1e-6 and absf(Troll.depth_at(2.0) - 8.0) < 1e-6, "8 m at 2 knots and below")
	check(absf(Troll.depth_at(9.0) - 3.0) < 1e-6 and absf(Troll.depth_at(14.0) - 3.0) < 1e-6, "3 m at 9 knots and above")
	var d4 := Troll.depth_at(4.0)
	var d55 := Troll.depth_at(5.5)
	var d7 := Troll.depth_at(7.0)
	check(d4 > d55 and d55 > d7 and d7 >= 3.0 and d4 <= 8.0, "shallower the faster: 4 kn %.2f m, 5.5 kn %.2f m, 7 kn %.2f m" % [d4, d55, d7])
	# Line out: 20 to 40 m behind the stern, more the faster she runs.
	check(absf(Troll.line_at(2.0) - 20.0) < 1e-6 and absf(Troll.line_at(14.0) - 40.0) < 1e-6, "20 m at 2 kn to 40 m at 14 kn")
	var l55 := Troll.line_at(5.5)
	check(l55 > 20.0 and l55 < 40.0 and Troll.line_at(7.0) > l55 and Troll.line_at(10.0) > Troll.line_at(7.0), "line pays out with speed: 5.5 kn %.1f m, 7 kn %.1f m" % [l55, Troll.line_at(7.0)])
	# A trailing lure: no line while stopped, 20 to 40 m once driving.
	var tr := Troll.new()
	tr.begin(Vector2(100, -50), Vector2(0, -1))
	for i in 30: tr.step(1.0 / 30.0, Vector2(100, -50), Vector2(0, -1), 0.0)
	check(tr.out == 0.0, "stopped, no line runs out yet")
	for i in 30 * 20:
		var t := i / 30.0
		tr.step(1.0 / 30.0, Vector2(100, -50) + Vector2(0, -1) * (5.5 * Helm.KNOT * t), Vector2(0, -1), 5.5)
	check(tr.out >= 20.0 and tr.out <= 40.0 and absf(tr.out - l55) < .05, "driving at 5.5 kn the line runs out to %.1f m" % tr.out)
	check(absf(tr.at.distance_to(Vector2(100, -50) + Vector2(0, -1) * 5.5 * Helm.KNOT * (599.0 / 30.0)) - (Troll.STERN + tr.out)) < .3, "the lure trails behind the stern")
	check(absf(tr.depth - d55) < 1e-6, "and runs %.2f m deep" % tr.depth)
	for speed in [3.0, 10.0, 14.0]:
		var one := Troll.new()
		one.begin(Vector2.ZERO, Vector2(0, -1))
		var low := INF
		var high := -INF
		for i in 30 * 20:
			one.step(1.0 / 30.0, Vector2(0, -1) * speed * Helm.KNOT * (i / 30.0), Vector2(0, -1), speed)
			if i > 30:
				low = minf(low, one.out)
				high = maxf(high, one.out)
		check(absf(one.out - Troll.line_at(speed)) < .05 and low >= 0.0 and high <= 40.0001, "at %.0f kn the line runs to %.1f m, always within 40 m" % [speed, one.out])
	print("TROLL window: speed share at 2/3/4/5.5/7/8/9 kn = %.2f/%.2f/%.2f/%.2f/%.2f/%.2f/%.2f; depth 8.0-3.0 m (4 kn %.2f, 7 kn %.2f); line 20-40 m (5.5 kn %.1f, 7 kn %.1f)" % [
		Troll.speed_share(2.0), Troll.speed_share(3.0), Troll.speed_share(4.0), Troll.speed_share(5.5), Troll.speed_share(7.0), Troll.speed_share(8.0), Troll.speed_share(9.0), d4, d7, l55, Troll.line_at(7.0)])


# --- Bites per minute: edge, middle, open water, following the birds ------------

func measured_bites() -> void:
	var map: Node3D = MapCatalog.create("open_sea")
	root.add_child(map)
	await process_frame
	var boils: Array = Boils.plan(map, 5)
	var feeding: Dictionary = {}
	for one: Dictionary in boils:
		var st: Dictionary = Boils.state(one, one.find + one.feed * .5)
		if st.stage == Boils.FEEDING:
			feeding = st
			break
	check(not feeding.is_empty(), "a plan day has a feeding boil")
	var open_rate := Troll.take_rate(5.5, Vector2(9999, 9999), {}) * 60.0
	var mid_rate := Troll.take_rate(5.5, feeding.at, feeding) * 60.0
	var edge5 := Troll.take_rate(5.5, feeding.at + Vector2(1, 0) * (float(feeding.wide) + 5.0), feeding) * 60.0
	var edge10 := Troll.take_rate(5.5, feeding.at + Vector2(0, 1) * (float(feeding.wide) + 10.0), feeding) * 60.0
	var edge15 := Troll.take_rate(5.5, feeding.at + Vector2(-1, 0) * (float(feeding.wide) + 15.0), feeding) * 60.0
	var near3 := Troll.take_rate(5.5, feeding.at + Vector2(0, -1) * (float(feeding.wide) + 3.0), feeding) * 60.0
	var far25 := Troll.take_rate(5.5, feeding.at + Vector2(0, 1) * (float(feeding.wide) + 25.0), feeding) * 60.0
	check(mid_rate == 0.0, "in the middle of the feeding fish nothing takes: %.2f/min" % mid_rate)
	check(absf(edge5 - edge10) < 1e-6 and absf(edge15 - edge10) < 1e-6, "the edge band 5 to 15 m all bites alike")
	check(absf(edge10 - open_rate * Troll.EDGE_MULT) < .01 and edge10 > 3.0 * open_rate, "the edge bites %.1f times open water: %.2f/min" % [Troll.EDGE_MULT, edge10])
	check(near3 < edge10 and far25 < edge10 and far25 > open_rate, "just outside the edge and out past the band lie between")
	# A school out of reach (calm or far) takes as open water.
	var calm_rate := Troll.take_rate(5.5, Vector2(0, 0), {"stage": Boils.CALM}) * 60.0
	check(absf(calm_rate - open_rate) < 1e-6, "calm water is open water")
	# Crossing the middle puts a feeding school down early.
	var copy: Dictionary = {}
	for one: Dictionary in boils:
		var st: Dictionary = Boils.state(one, one.find + 10.0)
		if st.stage == Boils.FEEDING:
			copy = one.duplicate(true)
			break
	check(not copy.is_empty(), "a feeding boil starts in the plan")
	var at_start: Dictionary = Boils.state(copy, copy.find + 10.0)
	check(Troll.spook(at_start.at, at_start) > 0.0, "the middle of a feeding school is spooked by the boat")
	check(Troll.spook(feeding.at + Vector2(0, 1) * (float(feeding.wide) + 10.0), feeding) == 0.0, "passing its edge leaves it feeding")
	var one_cut: Dictionary = copy.duplicate(true)
	var now_cut: Dictionary = Boils.state(one_cut, one_cut.find + 10.0)
	now_cut["one"] = one_cut
	var left_before := float(now_cut.left)
	var sponge := Boils.new()
	sponge.now = now_cut
	sponge.spooked(Troll.SPOOK)
	var ended_stage: int = Boils.state(one_cut, one_cut.find + one_cut.feed - 1.0).stage
	var uncut_stage: int = Boils.state(copy, copy.find + copy.feed - 1.0).stage
	check(absf(float(one_cut.cut) - minf(Troll.SPOOK, left_before)) < 1e-6, "crossing cuts the feed by %.0f s" % float(one_cut.cut))
	check(ended_stage == Boils.SUNK and uncut_stage == Boils.FEEDING, "the school is down before its time")
	# Instance cooldown: once per pass, again on a later pass.
	var crosser := Troll.new()
	crosser.begin(Vector2.ZERO, Vector2(0, -1))
	crosser.rng.seed = 1
	check(crosser.cross(.1, feeding.at, feeding) > 0.0, "a pass through the middle cuts once")
	check(crosser.cross(.1, feeding.at, feeding) == 0.0, "not again on the next step")
	for i in 120: crosser.cross(.1, Vector2(9999, 9999), {})
	check(crosser.cross(.1, feeding.at, feeding) > 0.0, "and again on a later pass")
	# Measured over 8 whole plan days: anywhere in open water against following
	# the birds to the edge of every school that stands up.
	var days := 8
	var total_s := 0
	var rng_open := RandomNumberGenerator.new()
	var rng_follow := RandomNumberGenerator.new()
	rng_open.seed = 20261224
	rng_follow.seed = 20261225
	var open_bites := 0
	var follow_bites := 0
	var open_expected := 0.0
	var follow_expected := 0.0
	var edge_bites_expected := 0.0
	for day in range(11, 11 + days):
		var plan: Array = Boils.plan(map, day)
		var cursor := 0
		for t in range(0, int(Boils.DAY)):
			total_s += 1
			while cursor < plan.size():
				var one: Dictionary = plan[cursor]
				var end: float = float(one.start) + float(one.find) + float(one.feed) - float(one.cut) + float(one.sink)
				if t > end: cursor += 1
				else: break
			var sea: Dictionary = {}
			if cursor < plan.size():
				var one: Dictionary = plan[cursor]
				var since: float = float(t) - float(one.start)
				if since >= 0.0:
					sea = Boils.state(one, since)
					if sea.stage == Boils.CALM: sea = {}
			var r_open := Troll.take_rate(5.5, Vector2(9999, 9999), {})
			open_expected += r_open
			if rng_open.randf() < r_open: open_bites += 1
			var r_follow := r_open
			if not sea.is_empty():
				var boat: Vector2 = sea.at + Vector2(1, 0) * (float(sea.wide) + 10.0)
				r_follow = Troll.take_rate(5.5, boat, sea)
			follow_expected += r_follow
			if rng_follow.randf() < r_follow: follow_bites += 1
	var minutes := total_s / 60.0
	var open_min := open_bites / minutes
	var follow_min := follow_bites / minutes
	var ratio := follow_bites / float(maxi(1, open_bites))
	var want_ratio := follow_expected / open_expected
	check(open_min > .35 and open_min < .65, "open water bites about half a minute: %.2f/min (%d in %.0f min)" % [open_min, open_bites, minutes])
	check(follow_min > 1.1 and follow_min < 1.9, "following the birds bites %.2f/min (%d in %.0f min)" % [follow_min, follow_bites, minutes])
	check(ratio > 2.5 and ratio < 3.5, "following the birds takes %.2f times as much as anywhere" % ratio)
	check(want_ratio > 2.85 and want_ratio < 3.15, "the make is about three times: %.2f" % want_ratio)
	check(Troll.SPECIES.size() == 8, "eight kinds of hunter take a trolling lure")
	print("TROLL bites per minute: open water %.2f (measured %.2f), boil edge feeding %.2f, middle %.2f (and %0.f s cut), following the birds designed %.2f (measured %.2f), ratio %.2f (designed %.2f)" % [
		open_rate, open_min, edge10, mid_rate, float(one_cut.cut), follow_expected / minutes, follow_min, ratio, want_ratio])
	map.queue_free()
	await process_frame


# --- On the lake: the stern holder, driving, a take, the fight ---------------

func push_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	root.push_input(e, true)


func tap(code: Key) -> void:
	push_key(code, true)
	push_key(code, false)


func hold(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(root.size) * .5
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func tick(lake: Node) -> void:
	await physics_frame
	lake._physics_process(DT)


## A seed whose first roll picks a row in `wanted` (species ids) from `odds`.
func pick_seed(odds: Array, catalog: Array, wanted: Array) -> int:
	var total := 0.0
	for w in odds: total += maxf(0.0, float(w))
	for n in range(1, 5000):
		var r := RandomNumberGenerator.new()
		r.seed = n
		var roll := r.randf() * total
		for i in odds.size():
			roll -= maxf(0.0, float(odds[i]))
			if roll < 0.0:
				if str(catalog[i].species_id) in wanted: return n
				break
	return 0


func lake_checks() -> void:
	var lake: Node = LAKE.instantiate()
	root.add_child(lake)
	await process_frame
	lake.set_physics_process(false)
	check(lake.travel("open_sea"), "the lake travels to the boat")
	var w: Node3D = lake.w
	mouse(true)
	mouse(false)
	check(lake.screen == "play" and lake.f.phase == "idle", "play begins at her berth")
	# The fly rods on the stern are the same rail the stand goes beside: the
	# holder is on deck inside the stern rail, clear of the lamps and gear.
	var holder: Transform3D = w.troll_holder(0)
	check(holder.origin.y > w.DECK - .02 and holder.origin.y < w.DECK + .12, "the stern holder is on the deck: y %.2f" % holder.origin.y)
	check(holder.origin.z > 5.8 and holder.origin.z < w.STERN_Z and absf(holder.origin.x) < w.HALF_BEAM, "the stern holder is inside the stern rail: (%s)" % str(holder.origin))
	check((-holder.basis.z).normalized().is_equal_approx(Vector3(0, 0, 1)), "a rod in it points aft over the stern")
	check(w.troll_holder(1).origin.x < w.troll_holder(0).origin.x and holder.origin.x - w.troll_holder(2).origin.x > .8, "the slots stand apart along the stern")
	# A lure rod in hand goes into the stern holder on Z (rig 'lure').
	check(lake.f.set_rig("lure") and lake.f.casts_lure(), "the lure rig is chosen on the open sea")
	lake.f.bail_open = true
	lake.camp.press(lake.camp.hand)
	check(lake.camp.trolls[0] != null and lake.camp.laid(0) and lake.camp.hand == -1, "the lure rod goes into the stern holder, hands free")
	check(lake.camp.casts[0] is LaidCast and lake.camp.casts[0].dragged, "a trolling rod is a LaidCast dragging its lure")
	# Fixed dice for the drive below: no stray take before the one we force.
	lake.camp.trolls[0].rng.seed = 20261224
	var stand: Node3D = lake.camp.stands[0]
	check(stand.visible and stand.global_transform.origin.distance_to(w.troll_holder(0).origin) < .03, "its stand stands in the stern holder")
	check(lake._trolling_slot(0) and not lake._helm_lines_blocked(), "a trolling line does not hold the throttle")
	# The angler climbs to the helm and drives: the line pays out astern, the
	# stand turns with the deck, the lure keeps its place in the sea.
	lake.p.position = w.helm_ladder_at()
	lake.p.velocity = Vector3.ZERO
	tap(KEY_E)
	check(lake._helm_up, "the angler climbs to the helm with the lure rod trolling")
	w.helm.throttle = .45
	w.helm.speed = 2.8
	hold(KEY_D, true)
	for i in 360:
		await tick(lake)
	hold(KEY_D, false)
	var cast = lake.camp.casts[0]
	var tr = lake.camp.trolls[0]
	check(w.helm.yaw < -.05 and absf(w.helm.turn_rate) > 0.0, "she turns as she drives: %.1f deg" % rad_to_deg(w.helm.yaw))
	check(w.helm.speed_knots() >= 4.0 and w.helm.speed_knots() <= 7.0, "she holds a good trolling speed: %.1f kn" % w.helm.speed_knots())
	check(tr.out >= 20.0 and tr.out <= 40.0 and absf(tr.out - Troll.line_at(w.helm.speed_knots())) < 1.0, "the line pays out to %.1f m while she drives" % tr.out)
	check(stand.global_transform.origin.distance_to(w.troll_holder(0).origin) < .05, "the stand turns with the deck in the stern holder")
	var lure_abs: Vector2 = Vector2(cast.bob.x, cast.bob.z) + w.helm.pos
	check(lure_abs.distance_to(tr.at) < .02, "the lure's mark lies where the sea says")
	check(absf(tr.at.distance_to(w.boat_at()) - (Troll.STERN + tr.out)) < .2, "the lure trails %.1f m behind her middle" % tr.at.distance_to(w.boat_at()))
	check(absf(tr.depth - Troll.depth_at(w.helm.speed_knots())) < 1e-6 and tr.depth > 3.0 and tr.depth < 8.0, "it runs %.2f m deep at that speed" % tr.depth)
	var gear = stand.get_meta("gear")
	check(gear.lure.visible and not gear._float.visible, "the rod shows a lure, not a float")
	check(absf(cast.tug()) < .01, "no take: the rod stands unbothered")
	print("TROLL sea: %.1f kn, line %.1f m, lure %.1f m behind the stern, depth %.2f m, stand turned %.1f deg" % [w.helm.speed_knots(), tr.out, tr.at.distance_to(w.boat_at()), tr.depth, rad_to_deg(w.helm.yaw)])
	# A take: the rod bends hard and holds, and the drag answers; and the
	# kinds that take are only the eight hunters.
	var odds: Array = lake.camp._troll_odds()
	var seen := {}
	var target_rows := {}
	var total_odds := 0.0
	for i in odds.size():
		if float(odds[i]) <= 0.0: continue
		var id := str(lake.f.catalog[i].species_id)
		target_rows[id] = i
		total_odds += float(odds[i])
	check(total_odds > 0.0 and target_rows.size() >= 5, "the place's weights give the trolling lure its hunters: %d kinds" % target_rows.size())
	for id: String in target_rows:
		check(id in Troll.SPECIES, "only a hunter takes the troll: %s" % id)
	var f0 = lake.f
	for id: String in ["samchi", "bangeo", "busiri", "jaetbangeo", "mansaegi", "gadarangeo", "chamdarangeo", "dotsaechi"]:
		var row_found := false
		for i in f0.catalog.size():
			if str(f0.catalog[i].species_id) == id:
				row_found = id in Troll.SPECIES and "lure" in f0.catalog[i].baits
		check(row_found, "trolling target in the catalog on a lure: %s" % id)
	check(lake.camp._troll_bite(0), "a fish takes the trolling lure")
	check(cast.phase == "bite" and str(lake.f.catalog[cast.kept.index].species_id) in Troll.SPECIES, "a hunter is on: %s" % str(lake.f.catalog[cast.kept.index].species_id))
	check(cast.tug() >= .84 and cast.tug() <= 1.0, "the rod on its stand bends hard: tug %.2f" % cast.tug())
	check(lake.camp.rang == [0, TackleSounds.DRAG], "the drag answers: %s" % str(lake.camp.rang))
	await tick(lake)
	check(cast.phase == "bite" and cast.tug() >= .7, "the rod stays bent while it holds")
	check(stand.get_meta("bell").visible and lake.camp.rang == [0, TackleSounds.BELL], "the fitted bell on the stand answers the take: %s" % str(lake.camp.rang))
	# While the take lasts, the rod's number on the hotbar glows, even from the
	# helm looking ahead; no words are shown.
	lake.chrome._show_hotbar()
	check(lake.camp.trolling_bite(0) and lake.chrome.hot_state(0) == "laid", "the trolling rod stays on the hotbar from the helm")
	check(lake.chrome._hot_slots[0].disc.modulate.r > 1.5, "its number glows during the take: %s" % str(lake.chrome._hot_slots[0].disc.modulate))
	# Late: the fish shakes the lure and goes; the lure trails on as before.
	tr.rng.seed = 777
	for i in 140:
		lake.camp.tick(.05)
	check(cast.phase == "wait" and not cast.kept.get("robbed", false), "late, it is gone and the lure trails on")
	check(lake.camp.trolls[0] != null and lake.camp.laid(0) and stand.visible, "the rod keeps trolling after a miss")
	lake.chrome._show_hotbar()
	check(not lake.camp.trolling_bite(0) and lake.chrome._hot_slots[0].disc.modulate.is_equal_approx(Color.WHITE) and lake.chrome._hot_slots[0].holder.scale == Vector2.ONE, "the hotbar settles after the miss")
	# The rod is taken straight from the helm: no E first, though the stern
	# holder is beyond arm's reach. The angler comes down to the ladder foot,
	# she drops to a slow way and the ordinary fight begins.
	check(lake.camp._troll_bite(0), "another take")
	var bite_idx: int = cast.kept.index
	var before_kn: float = w.helm.speed_knots()
	check(not lake.camp.in_reach(0), "the stern holder is out of arm's reach from the helm")
	check(lake._helm_up, "the angler is still at the helm when the number key is pressed")
	lake.camp.press(0)
	check(lake.camp.hand == 0 and lake.camp.trolls[0] == null and lake.camp.laid_count() == 0, "the rod is taken up from the stern holder straight from the helm")
	check(not lake._helm_up and lake.p.global_position.distance_to(w.helm_ladder_at()) < .05, "taking it brings the angler down to the ladder foot")
	check(lake.f.phase == "bite" and lake.f.index == bite_idx and lake.f.spin == null and lake.f.story == null, "the fish is on the rod in hand")
	check(lake.f.rig == "lure" and lake.f._cast_rig == "lure", "it fights as a lure fish")
	check(w.helm.throttle <= Helm.LOW_LEVER + 1e-6, "the lever drops to a slow way: %.2f" % w.helm.throttle)
	for i in 120:
		await tick(lake)
	check(w.helm.speed_knots() < before_kn and w.helm.speed_knots() < 3.0, "she drops to a slow way while the fish holds: %.1f kn from %.1f kn" % [w.helm.speed_knots(), before_kn])
	check(lake.f.phase == "bite" and absf(lake.f.cast_depth_m) < 1e-9, "still on the fish, no float depth shown")
	# The rod comes back with the same open bail. The first held press
	# closes it, but the fresh press alone sets the hook.
	var f = lake.f
	check(f.bail_open and not f.held, "the taken trolling rod keeps its open bail")
	lake.pointer.mode = "locked"
	mouse(true)
	for i in 3: await tick(lake)
	check(f.phase == "bite" and f.index == bite_idx and not f.bail_open and not f.held
		and not f.tech.winding, "first LMB only latches the trolling bite")
	mouse(false)
	mouse(true)
	check(f.phase == "fight" and f.index == bite_idx and f.hooked_cm > 0.0, "striking leads to the usual fight: %s %.1f cm" % [str(f.catalog[f.index].name), f.hooked_cm])
	mouse(false)
	check(f.line_limit() > 0.0 and is_equal_approx(float(f._fight_data().line_strength), float(f._cast_loadout.line_strength)), "the line and hook decide the fight as ever: limit %.1f" % f.line_limit())
	check(f.Hooks.LEADER.size() == 5, "no new wire leader or tooth rule: the five leaders stand")
	# Two trolling rods stand apart on the stern.
	f.cancel()
	f.set_rig("lure")
	f.bail_open = true
	check(lake.camp.hand == 0, "rod one is in hand with a lure rig")
	lake.camp.press(1)
	check(lake.camp.trolls[0] != null and lake.camp.hand == 1, "the first lure rod goes to the stern holder")
	lake.camp.press(1)
	check(lake.camp.trolls[1] != null and lake.camp.hand == -1, "the second lure rod goes to the next spot along the stern")
	check(lake.camp.stands[1].global_transform.origin.x < w.troll_holder(0).origin.x - .3, "the two stands stand apart")
	# --- The great flock's rule reaches trolling too (docs 4.2 and 7.2) ----
	# The lure's own water (Boils.now, at the moment of the take) is its boil
	# condition; outside a great flock the two great kinds cannot take, at a
	# great flock's feeding edge they do, and a great-flock amberjack keeps
	# its full length through the strike.
	var fl = lake.f
	var tr0 = lake.camp.trolls[0]
	var cast0 = lake.camp.casts[0]
	var row_of := {}
	for i in fl.catalog.size(): row_of[str(fl.catalog[i].species_id)] = i
	var great_ids := ["chamdarangeo", "dotsaechi"]
	var boil := {"stage": Boils.FEEDING, "at": tr0.at + Vector2(120.0, 0.0), "way": Vector2(1, 0), "wide": 6.5, "great": true, "pace": .6, "since": 0.0, "left": 60.0}
	# (1) Far outside a great flock, and at a small ordinary flock's edge.
	fl.boils.now = boil.duplicate()
	var odds_off: Array = lake.camp._troll_odds(0)
	check(lake.camp.troll_boil(0).get("boil") == "great off", "far off the great flock the trailing lure's water is plain: %s" % str(lake.camp.troll_boil(0)))
	check(float(odds_off[row_of["chamdarangeo"]]) == 0.0 and float(odds_off[row_of["dotsaechi"]]) == 0.0, "no great flock, no big tuna or sailfish on the troll: %.2f, %.2f" % [odds_off[row_of["chamdarangeo"]], odds_off[row_of["dotsaechi"]]])
	boil["at"] = tr0.at - Vector2(1, 0) * (6.5 + 2.0)
	boil["great"] = false
	fl.boils.now = boil.duplicate()
	var odds_small: Array = lake.camp._troll_odds(0)
	check(float(odds_small[row_of["chamdarangeo"]]) == 0.0 and float(odds_small[row_of["dotsaechi"]]) == 0.0, "a small flock's edge does not bring them either: %.2f, %.2f" % [odds_small[row_of["chamdarangeo"]], odds_small[row_of["dotsaechi"]]])
	# (2) Great flock's feeding edge: both come, and a take draws one.
	boil["at"] = tr0.at - Vector2(1, 0) * (6.5 + 3.0)
	boil["great"] = true
	fl.boils.now = boil.duplicate()
	var edge_sea: Dictionary = lake.camp.troll_boil(0)
	check(edge_sea.get("boil") == "great front", "a lure at the great flock's front edge meets it: %s" % str(edge_sea))
	var odds_edge: Array = lake.camp._troll_odds(0)
	check(float(odds_edge[row_of["chamdarangeo"]]) > 0.0 and float(odds_edge[row_of["dotsaechi"]]) > 0.0, "at a great flock's feeding edge both are on the troll: %.3f, %.3f" % [odds_edge[row_of["chamdarangeo"]], odds_edge[row_of["dotsaechi"]]])
	var great_seed := pick_seed(odds_edge, fl.catalog, great_ids)
	tr0.rng.seed = great_seed
	check(great_seed > 0 and lake.camp._troll_bite(0), "a take comes at the great flock's edge")
	check(str(fl.catalog[cast0.kept.index].species_id) in great_ids, "the take is one of the great flock's own: %s" % str(fl.catalog[cast0.kept.index].species_id))
	check(str(cast0.kept.get("troll_boil", {}).get("boil", "")) == "great front", "the take keeps the water it came from: %s" % str(cast0.kept.get("troll_boil", {})))
	# Let the lure trail again for the amberjack below.
	cast0.phase = "wait"
	cast0.timer = 0.0
	cast0.drops = false
	cast0.kept["phase"] = "wait"
	cast0.kept["drops"] = false
	lake.camp._told[0]["drag"] = 0.0
	# (3) A big amberjack taken under the great flock is not cut down.
	var odds_great: Array = lake.camp._troll_odds(0)
	check(float(odds_great[row_of["busiri"]]) > 0.0, "amberjack is on the trolling lure at the great flock's edge")
	var busiri_seed := pick_seed(odds_great, fl.catalog, ["busiri"])
	tr0.rng.seed = busiri_seed
	check(busiri_seed > 0 and lake.camp._troll_bite(0) and str(fl.catalog[cast0.kept.index].species_id) == "busiri", "the take is an amberjack: %s" % str(fl.catalog[cast0.kept.index].species_id))
	lake.camp.press(0)
	check(lake.camp.hand == 0 and fl.phase == "bite" and str(fl.catalog[fl.index].species_id) == "busiri", "the amberjack is on the rod in hand, taken from the stern holder")
	check(str(fl.troll_boil.get("boil", "")) == "great front", "the rod in hand remembers the water it took in: %s" % str(fl.troll_boil))
	# A stale cast's conditions (which would cut a metre-long fish) must not be read.
	fl.spot_conditions = {"boil": "front"}
	var bus_idx: int = fl.index
	var size_seed := 0
	for n in range(1, 5000):
		seed(n)
		if SizeClass.length_for(bus_idx, randf()) >= 105.0:
			size_seed = n
			break
	check(size_seed > 0, "a roll gives a metre-long amberjack")
	seed(size_seed)
	var expected_roll := randf()
	seed(size_seed)
	check(fl.bail_open and not fl.held, "the amberjack's rod also keeps its open bail")
	mouse(true)
	mouse(false)
	check(fl.phase == "bite" and fl.index == bus_idx and not fl.bail_open and not fl.held
		and str(fl.troll_boil.get("boil", "")) == "great front" and randf() == expected_roll,
		"first latch preserves the exact amberjack bite, boil and size RNG")
	seed(size_seed) # The check itself read one draw; the latch did not.
	mouse(true)
	check(fl.phase == "fight" and fl.hooked_cm >= 100.0, "the great flock's amberjack keeps its full length: %.1f cm" % fl.hooked_cm)
	mouse(false)
	check(Boils.grown("busiri", fl.hooked_cm, {"boil": "front"}) < 100.0, "the same fish outside a great flock would have been cut to %.1f cm" % Boils.grown("busiri", fl.hooked_cm, {"boil": "front"}))
	lake.queue_free()
	await process_frame
