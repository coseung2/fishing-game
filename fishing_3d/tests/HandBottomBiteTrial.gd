extends "res://tools/CheckedTree.gd"
## CI: (?m)^HAND_BOTTOM_BITE: [1-9]\d* checks, 0 failures$
## A bottom rig in the hand (Angling, Tackle): no float at any moment, a fish
## that comes in leaves slack, and winding that slack up sets the hook.
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const Catch := preload("res://scripts/data/SanbitCatchProfile.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0
var g


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("HAND_BOTTOM_BITE: " + what)


func run() -> void:
	var keep := DirAccess.create_temp("bottom-XXXXXX")
	var dir := keep.get_current_dir()
	g = load("res://Lake.tscn").instantiate()
	g.save_path = dir.path_join("s.json")
	g.aquarium_save_path = dir.path_join("d.json")
	g._shop_profile_dir = dir
	root.add_child(g)
	await process_frame
	g.menu("play")
	await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	var carp := -1
	for i in g.f.catalog.size():
		if g.f.catalog[i].get("species_id") == "crucian_carp": carp = i
	check(carp >= 0, "the crucian is in the catalog")

	# Off with it: the tip is pulled down and a press strikes at once.
	_bite(carp, false)
	_run(.8, false)
	var pulled: float = g.gear.nod
	check(pulled > g.gear.TAUT_TIP + .08, "a fish going off pulls the tip down: %.2f" % pulled)
	g.f.click(true, g.p, g.w)
	check(g.f.phase == "fight", "and one press hooks it")

	# In with it: the tip stands up, the line hangs, a short press loses nothing.
	_bite(carp, true)
	_run(.9, false)
	check(g.gear.nod < .03 and g.gear.slack > .6, "a fish coming in lets tip and line go: %.2f %.2f" % [g.gear.nod, g.gear.slack])
	g.f.click(true, g.p, g.w)
	_run(.3, true)
	g.f.click(false, g.p, g.w)
	check(g.f.phase == "bite" and g.f.taken_up > .2 and g.f.taken_up < .5, "a short press winds a little: %s %.2f" % [g.f.phase, g.f.taken_up])
	_run(.2, false)
	var kept: float = g.f.taken_up
	g.f.click(true, g.p, g.w)
	_run(.4, true)
	check(g.f.phase == "bite" and g.f.taken_up > kept, "the next goes on from there")
	_run(.4, true)
	check(g.f.phase == "fight", "the line coming tight hooks it: " + g.f.phase)

	# Left alone it goes in the end, or is on the hook by itself (HookedTrial).
	_bite(carp, true)
	_run(g.f.strike_window().y + .3, false)
	check(g.f.on_the_hook() or g.f.phase == "wait", "left alone it is gone or on by itself: " + g.f.phase)
	print("HAND_BOTTOM_BITE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


## A bottom rig out with this fish just taking, one that comes in or goes off.
func _bite(fish: int, comes_in: bool) -> void:
	var f = g.f
	f.cancel()
	f.set_rig("bottom")
	f._cast_rig = "bottom"
	f._spot_place = "sanbit_reservoir"
	f.start = g.p.eye.global_position
	f.target = f.start + Vector3(0, -f.start.y, -12)
	f.cast_from = f.start
	f.bail_open = false
	f.held = false
	f.index = fish
	f.coming = 0.0
	for turn in 400:
		f.story = FloatBite.of("crucian_carp", Catch.nominal_cm_for(fish), f.target, 0, turn, "sanbit_reservoir")
		if f.story.ends == FloatBite.TAKE and f.story.bottom_drops() == comes_in: break
	f.phase = "wait"
	f.timer = -STEP * .5
	_run(STEP, false)
	check(f.phase == "bite" and f.drops == comes_in, "it takes, %s" % ("coming in" if comes_in else "going off"))


func _run(seconds: float, _wound: bool) -> void:
	for i in ceili(seconds / STEP):
		g.f.tick(STEP, g.p, g.gear.tip.global_position, g.w)
		g.gear.update_gear(g.f, STEP)
		if g.f.phase in ["wait", "bite"]: check(not g.gear._float.visible and g.gear._weight.visible, "a weight and no float")
