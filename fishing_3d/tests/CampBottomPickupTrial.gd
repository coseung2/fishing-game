extends "res://tools/CheckedTree.gd"
## CI: (?m)^CAMP_BOTTOM_PICKUP: [1-9]\d* checks, 0 failures$
## Two real rods on the actual Camp/Lake route. Seed the fish's existing story
## to isolate the pickup/wind transition, not catalog or bite-wait odds.
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const Catch := preload("res://scripts/data/SanbitCatchProfile.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0
var g
var carp := -1

func _initialize() -> void: run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CAMP_BOTTOM_PICKUP FAIL: " + what)

func advance_hand(seconds: float) -> void:
	for i in ceili(seconds / STEP):
		g.f.tick(STEP, g.p, g.gear.tip.global_position, g.w)
		g.gear.update_gear(g.f, STEP)

func prepare_wait() -> void:
	var f = g.f
	f.cancel()
	f.set_rig("bottom")
	f._cast_rig = "bottom"
	f._spot_place = "sanbit_reservoir"
	f.start = g.p.eye.global_position
	f.target = f.start + Vector3(0, -f.start.y, -12)
	f.bob = f.target
	f.cast_from = f.start
	f.stance = g.p.position
	f.bail_open = false
	f.held = false
	f.index = carp
	f.coming = 0.0
	for turn in 400:
		f.story = FloatBite.of("crucian_carp", Catch.nominal_cm_for(carp), f.target, 0, turn, "sanbit_reservoir")
		if f.story.ends == FloatBite.TAKE and f.story.bottom_drops(): break
	check(f.story.ends == FloatBite.TAKE and f.story.bottom_drops(), "seeded real reverse story")
	f.phase = "wait"
	f.timer = -.02

func run() -> void:
	var keep := DirAccess.create_temp("camp-bottom-pickup-XXXXXX")
	var dir := keep.get_current_dir()
	g = load("res://Lake.tscn").instantiate()
	g.save_path = dir.path_join("s.json")
	g.aquarium_save_path = dir.path_join("d.json")
	g._shop_profile_dir = dir
	root.add_child(g)
	await process_frame
	g.menu("play")
	g.p.position = Vector3(0, g.p.position.y, 24.5)
	for i in 20: await physics_frame
	g.set_process(false)
	g.set_physics_process(false)
	for i in g.f.catalog.size():
		if g.f.catalog[i].get("species_id") == "crucian_carp": carp = i
	check(carp >= 0, "crucian exists")
	var camp = g.camp
	prepare_wait()
	camp.press(0)
	check(camp.laid(0) and camp.hand == -1, "first rod actually laid on dry stand")
	if not camp.laid(0):
		quit(1)
		return
	camp.tick(.03)
	camp.tick(.7)
	check(camp.casts[0].phase == "bite" and camp.casts[0].drops and camp.casts[0].tug() < 0.0, "laid reverse take and slack")
	var original_story = camp.casts[0].kept.story
	camp.press(1)
	check(camp.hand == 1, "second rod in hand while first bites")
	prepare_wait()
	advance_hand(.04)
	check(g.f.phase == "bite" and g.f.slack_bite(), "second reverse take starts slack")
	g.f.click(true, g.p, g.w)
	advance_hand(.96)
	check(g.f.phase == "fight" and g.f.taken_up >= 1.0, "actual second rod wounds taut and hooks")
	g.f.cancel()
	# Taking the first rod must not inherit the second rod's completed take-up.
	camp.press(0)
	check(camp.hand == 0 and g.f.story == original_story and g.f.drops, "same laid fish restored")
	check(g.f.phase == "bite" and g.f.slack_bite() and is_zero_approx(g.f.taken_up), "fresh slack cannot inherit the other rod's winding: %.3f" % g.f.taken_up)
	g.f.click(true, g.p, g.w)
	advance_hand(.72)
	g.f.click(false, g.p, g.w)
	var partial: float = g.f.taken_up
	check(g.f.phase == "bite" and partial > .75 and partial < .9, "first rod winds only part: %s %.3f" % [g.f.phase, partial])
	if g.f.phase == "bite":
		camp.press(0)
		check(camp.laid(0), "partly wound rod can be laid again")
		camp.tick(.7)
		camp.press(1)
		check(camp.hand == 1, "switch away from partly wound rod")
		camp.press(0)
		check(camp.hand == 0 and g.f.phase == "bite" and is_equal_approx(g.f.taken_up, partial), "the same partial winding survives re-lay and pickup: %.3f" % g.f.taken_up)
		g.f.click(true, g.p, g.w)
		advance_hand(.06)
		check(g.f.phase == "bite" and g.f.taken_up > partial and g.f.taken_up < 1.0, "continued winding is not an immediate strike")
		# Little is left to wind, so this comes sooner after the pickup than a
		# strike would count: it must hook all the same.
		advance_hand(.25)
		check(g.f.phase == "fight", "continuing the crank hooks when taut: " + g.f.phase)
		# Once a new cast has been laid out, a new fish starts a new slack state.
		prepare_wait()
		camp.press(0)
		check(camp.laid(0), "new cast laid")
		camp.tick(.03)
		camp.tick(.7)
		camp.press(0)
		check(g.f.phase == "bite" and g.f.slack_bite() and is_zero_approx(g.f.taken_up), "new laid take resets winding")
	print("CAMP_BOTTOM_PICKUP: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
