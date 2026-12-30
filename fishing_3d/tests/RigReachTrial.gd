extends "res://tools/CheckedTree.gd"
## CI: (?m)^RIG_REACH_TRIAL: [1-9]\d* checks, 0 failures$
## Each rig flies as far as its row of RigShape says where rigs are told apart,
## the weight sinks before anything bites, on every map.
const Shape := preload("res://scripts/fishing/RigShape.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0
var g


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("RIG_REACH: " + what)


func run() -> void:
	var keep := DirAccess.create_temp("reach-XXXXXX")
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
	var f = g.f
	f._aim_place = ""
	for rig in Shape.RIGS:
		f.rig = rig
		for step in 14: check(is_equal_approx(f.reach_here(step * .1), f.reach_of(step * .1)), "%s in a trial's own water is as before" % rig)
	for place: String in load("res://maps/MapCatalog.gd").ids():
		f._aim_place = place
		check(Shape.told_apart(place), place + " tells the rigs apart")
		f.rig = "float"
		check(is_equal_approx(f.reach_here(1.0), 20.0 if place in Shape.SALT else 15.0), "a float's reach at " + place)
		f.rig = "bottom"
		check(is_equal_approx(f.reach_here(1.0), 40.0), "a weight's reach at " + place)

	var way := _clear_way()
	for one in [["float", 1.0], ["float", .3], ["bottom", 1.0], ["bottom", 1.3], ["lure", 1.0]]:
		_cast(one[0], one[1], way)
		var said := "%s at %d%%" % [one[0], one[1] * 100]
		var want := Shape.reach(one[0], one[1])
		var went := Vector2(f.target.x - f.start.x, f.target.z - f.start.z).length()
		check(f.phase == "flight", said + " is thrown")
		check(absf(went - want) < 1.0, "%s goes %.1f m, not %.1f" % [said, want, went])
		check(f.air_s() < 3.6 and went / f.air_s() < 17.0, "%s is neither slow nor shot out: %.2f s" % [said, f.air_s()])
		var weighed: bool = one[0] == "bottom"
		check(f.sunk == (0.0 if weighed else 1.0), said + " starts on top")
		while f.phase == "flight": _tick()
		if not weighed: continue
		check(f.timer < -f.sink_s(), "the wait has room for the sinking")
		var took := 0.0
		while f.sunk < 1.0 and took < 20.0:
			_tick()
			took += STEP
			check(f.phase == "wait", "nothing bites a weight still going down")
		check(absf(took - f.cast_depth_m / Shape.SINKS) < .1, "%.1f m of water takes %.1f s" % [f.cast_depth_m, took])
	print("RIG_REACH_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _tick() -> void: g.f.tick(STEP, g.p, g.gear.tip.global_position, g.w)


func _cast(rig: String, power: float, way: Array) -> void:
	var f = g.f
	f.cancel()
	f.rig = rig
	f.bail_open = true
	f.power_cast = power > 1.0
	g.p.global_position = way[0]
	g.p.rotation.y = way[1]
	g.p.eye.global_position = way[0] + Vector3.UP * 1.6
	f.click(true, g.p, g.w)
	f.power = power
	f.click(false, g.p, g.w)


## A bank with open water in front for the longest cast.
func _clear_way() -> Array:
	var best := [g.p.global_position, 0.0]
	var most := 0
	for x in range(-44, 45, 2):
		for z in range(-44, 45, 2):
			var stands: float = g.w.height(x, z)
			if stands < .15 or stands > .9: continue
			for k in 16:
				var turn := TAU * k / 16
				var dir := Basis(Vector3.UP, turn) * Vector3.FORWARD
				var open := 0
				for far in range(2, 56):
					var at := Vector3(x, 0, z) + dir * far
					if g.w.height(at.x, at.z) > -.2 or g.w.cast_blocked(at): break
					open = far
				if open > most:
					most = open
					best = [Vector3(x, stands, z), turn]
	print("RIG_REACH: %d m of open water" % most)
	return best
