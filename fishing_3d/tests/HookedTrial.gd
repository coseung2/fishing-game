extends "res://tools/CheckedTree.gd"
## CI: (?m)^HOOKED_TRIAL: \d+ checks, 0 failures$
## Winding and biting are not yes or no: a slack line is wound up first, a fish
## takes a bait on its way in, and one nobody struck may still be on the hook
## long after, in the hand and on the stand.
## Headless: --script tests/HookedTrial.gd
const Hooked := preload("res://scripts/fishing/Hooked.gd")
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const LaidCast := preload("res://scripts/fishing/LaidCast.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0
var g


func _initialize() -> void:
	_run_all.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("HOOKED_TRIAL: " + what)


func _step(seconds: float) -> void:
	for i in roundi(seconds / DT): g.f.tick(DT, g.p, g.gear.tip.global_position, g.w)


## A float or a weight lying out in open water, its fish a while off.
func _out(rig: String, away := 12.0) -> void:
	var f = g.f
	f.cancel()
	f.set_rig(rig)
	f._cast_rig = rig
	f._spot_place = g.map_id
	f.start = g.p.eye.global_position
	var dir: Vector3 = -g.p.global_basis.z
	var at: Vector3 = f.start + dir * away
	while g.w.height(at.x, at.z) > -.4: at += dir
	f.target = Vector3(at.x, 0, at.z)
	f.bob = f.target
	f.cast_from = f.start
	f._tug_cast_m = Vector2(at.x - f.start.x, at.z - f.start.z).length()
	f._native_hand_cast = true
	f.phase = "wait"
	f.sunk = 1.0
	f.bail_open = false
	f.robbed = false
	f.index = 0
	f.timer = -60.0
	f.coming = 0.0
	f._checked_cling = true
	f.story = FloatBite.of("crucian_carp", 25.0, f.target, 0, 1, g.map_id)
	f.story.ends = FloatBite.TAKE


func _run_all() -> void:
	var dir := "user://hooked-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	g = load("res://Lake.tscn").instantiate()
	g.save_path = dir + "/save.json"
	g.aquarium_save_path = dir + "/tank.json"
	g._shop_profile_dir = dir
	root.add_child(g)
	await process_frame
	await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	g.set_audio(false)
	g.screen = "play"
	var f = g.f
	f.by_chance = false
	f.home = null
	if f.catch_log != null: f.catch_log = null # Not the first lesson.

	# A slack line first: the rig stays where it lies until the line is tight.
	for rig: String in ["float", "bottom"]:
		_out(rig)
		f.loose_line = f.LOOSE_WEIGHT if f.weighed() else f.LOOSE_FLOAT
		var lay: Vector3 = f.target
		f.click(true, g.p, g.w)
		_step(.4)
		check(f.phase == "wait" and f.taking_in() and f.target == lay, "%s: the slack comes in first" % rig)
		f.click(false, g.p, g.w)
		var left: float = f.loose_line
		_step(.2)
		check(f.phase == "wait" and f.loose_line > left - .05 and not f.robbed, "%s: let go, it stays there" % rig)
		f.click(true, g.p, g.w)
		_step(2.0)
		check(f.phase == "retrieve", "%s: a tight line moves the rig: %s" % [rig, f.phase])
		f.click(false, g.p, g.w)
		check(f.phase == "wait" and not f.robbed and f.story != null and f.target.distance_to(lay) > .1, "%s: let go, it fishes on from nearer" % rig)

	# A fish due while the bait comes in takes it, or shies and comes again.
	var took := 0
	var shied := 0
	for i in 60:
		_out("float", 14.0)
		f._hold_dice.seed = 900 + i
		f.story.style = FloatBite.SNATCH if i % 2 else FloatBite.LIFT
		f.timer = -.5
		f.click(true, g.p, g.w)
		check(f.phase == "retrieve", "winding begins")
		_step(.7)
		if f.phase == "fight": took += 1
		elif f.phase == "retrieve" and f._saved_wait < -1.0 and not f.robbed: shied += 1
		f.click(false, g.p, g.w)
	check(took > 15 and shied > 8 and took + shied == 60, "a moving bait is taken or let be: %d and %d" % [took, shied])

	# Nobody strikes.
	var ways := {"held": 0, "again": 0, "bare": 0}
	for i in 200:
		_out("bottom" if i % 2 else "float")
		f._hold_dice.seed = 40 + i
		f.phase = "bite"
		f.timer = f.strike_window().y - .02
		_step(.1)
		if f.on_the_hook(): ways.held += 1
		elif f.robbed: ways.bare += 1
		elif f.phase == "wait" and f.story != null: ways.again += 1
	check(ways.held > 40 and ways.again > 25 and ways.bare > 35 and ways.held + ways.again + ways.bare == 200, "a missed bite ends in three ways: %s" % ways)

	# On the hook it stays, quiet between its tugs, and is there to be struck.
	for rig: String in ["float", "bottom"]:
		_out(rig)
		f.phase = "bite"
		f.timer = 300.0
		f.held_from = 5.0
		f.held_for = 3000.0
		f.held_own = .37
		f.drops = false
		var most := 0.0
		var still := 0
		for i in 60 * 40:
			f.tick(DT, g.p, g.gear.tip.global_position, g.w)
			most = maxf(most, f.held_tug())
			if f.held_tug() == 0.0: still += 1
		check(f.on_the_hook() and most > .3 and still > 60 * 25, "%s: it lies there and tugs now and then: %.2f, still %d" % [rig, most, still])
		f.click(true, g.p, g.w)
		check(f.phase == "fight" and f.held_from < 0.0, "%s: found late, it is on: %s" % [rig, f.phase])
		f.click(false, g.p, g.w)
	_out("float")
	f.phase = "bite"
	f.timer = 50.0
	f.held_from = 5.0
	f.held_for = 45.0
	_step(.2)
	check(f.phase == "wait" and f.robbed, "the hook does not hold for ever")

	# The same for a rod on its stand.
	var seen := {"held": 0, "again": 0, "bare": 0}
	for i in 160:
		_out("bottom")
		var kept := {}
		for key in g.camp.OF_THE_ROD: kept[key] = f.get(key)
		kept.phase = "bite"
		kept.timer = LaidCast.HOLDS - .01
		var dice := RandomNumberGenerator.new()
		dice.seed = i
		kept["_hold_dice"] = dice
		var cast = LaidCast.of(kept)
		cast.tick(.05)
		if cast.on_the_hook():
			seen.held += 1
			if seen.held == 1:
				cast.kept.held_for = 4000.0
				for k in 60 * 600: cast.tick(DT)
				check(cast.on_the_hook(), "ten minutes later it is still on")
				check(cast.give().held_from >= 0.0, "and goes into the hand with the rod")
		elif cast.kept.get("robbed", false): seen.bare += 1
		elif cast.phase == "wait": seen.again += 1
	check(seen.held > 50 and seen.again > 10 and seen.bare > 10, "on the stand too: %s" % seen)
	# Laid down with the fish already on: it goes on tugging as it did.
	_out("bottom")
	f.phase = "bite"
	f.timer = 40.0
	f.held_from = 25.0
	f.held_for = 900.0
	f.held_own = .3
	var was: float = f.held_tug()
	var laid: bool = g.camp._lay(0)
	check(laid, "a rod with a fish on can be laid down")
	if laid:
		var there = g.camp.casts[0]
		check(there.on_the_hook() and is_equal_approx(there._held_tug(), was)
			and is_equal_approx(there.timer - float(there.kept.held_from), 15.0), "and the fish does not start anew")

	# The sea's stout float never leaves the water, whatever bites; the others may.
	for sea in [true, false]:
		var top := -1.0
		for style in [FloatBite.LIFT, FloatBite.DRAG, FloatBite.SNATCH]:
			_out("float")
			f._spot_place = "jeju_rocks" if sea else "sanbit_reservoir"
			f.story.style = style
			for k in 200:
				f.timer = -3.0 + k * .04
				f._ride(g.w)
				top = maxf(top, f.bob.y)
		check(top < .02 if sea else top > .06, "the float rises %.3f m at its highest, sea %s" % [top, sea])

	# The long pole goes over a rail, never through a wall.
	var feet: Vector3 = g.p.global_position
	var out_at: Vector3 = feet - g.p.global_basis.z * 3.0
	var wall := StaticBody3D.new()
	var side := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 1, 3) * Vector3(1, 1, .1)
	side.shape = box
	wall.add_child(side)
	g.w.add_child(wall)
	wall.global_basis = g.p.global_basis
	wall.collision_layer = 1
	wall.global_position = feet - g.p.global_basis.z * 2.0 + Vector3.UP * .5
	await physics_frame
	await physics_frame
	check(f._pole_clear(feet, out_at, g.p), "a rail a metre high is no hindrance")
	wall.global_position.y = feet.y + 1.4
	await physics_frame
	await physics_frame
	check(not f._pole_clear(feet, out_at, g.p), "a wall as high as the hands is")
	check(f._pole_clear(feet, feet - g.p.global_basis.z * 1.5, g.p), "the short net keeps its own rules")
	wall.free()

	var half := 0
	for i in 400: half += int(Hooked.holds_for((i + .5) / 400.0) > Hooked.HALF_S)
	check(half > 190 and half < 230, "half are still on after a quarter of an hour: %d of 400" % half)
	print("HOOKED_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
