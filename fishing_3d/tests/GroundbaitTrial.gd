extends "res://tools/CheckedTree.gd"
## CI: (?m)^Groundbait: [1-9]\d* checks, 0 failures$
## Chummed water at Sanbit (Groundbait): feeding, cap, fade, reach, six spots,
## wait times for bottom and float rigs, laid-rod retry, lure silence, other
## places and clearing on travel. No real save is touched.
const Groundbait := preload("res://scripts/fishing/Groundbait.gd")
const LaidCast := preload("res://scripts/fishing/LaidCast.gd")
const Camp := preload("res://Camp.gd")
const FAKE_WORLD := """extends RefCounted
var place_id := "sanbit_reservoir"
var rises := []
func shore(_x: float, z: float) -> float:
	return -z
func height(_x: float, _z: float) -> float:
	return -2.0
func cast_blocked(_p: Vector3) -> bool:
	return false
"""
const FAKE_ANGLER := """extends Node3D
var eye := Node3D.new()
func _init() -> void:
	eye.position = Vector3(0, 1.6, 0)
	add_child(eye)
"""

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("GROUNDBAIT_FAIL: " + name)


func _run() -> void:
	_units()
	_cast_wait()
	_laid()
	await _lake()
	print("Groundbait: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _units() -> void:
	var g := Groundbait.new()
	_check(Groundbait.PLACES == ["sanbit_reservoir"], "works at Sanbit only")
	_check(g.gathered(Vector3.ZERO) == 0.0 and g.strongest().is_empty(), "starts empty")
	g.feed(Vector3(10, 0, 20))
	_check(g.spots.size() == 1 and is_equal_approx(float(g.spots[0][1]), .22), "first landing makes a .22 spot")
	_check((g.spots[0][0] as Vector2).is_equal_approx(Vector2(10, 20)), "at the landing point")
	g.feed(Vector3(12, 0, 20))
	_check(g.spots.size() == 1 and is_equal_approx(float(g.spots[0][1]), .44), "a nearby landing adds .22")
	_check((g.spots[0][0] as Vector2).is_equal_approx(Vector2(10.6, 20)), "and moves the spot 30% toward it")
	g.feed(Vector3(60, 0, 20))
	_check(g.spots.size() == 2, "a far landing makes another spot")
	for i in 6: g.feed(Vector3(10.6, 0, 20))
	_check(is_equal_approx(float(g.spots[0][1]), 1.0), "strength stops at 1")
	_check(is_equal_approx(g.gathered(Vector3(10.6, 0, 20)), 1.0), "full strength gathers fully at the spot")
	_check(is_equal_approx(g.gathered(Vector3(12.6, 0, 20)), 1.0), "full within 2 m")
	_check(is_equal_approx(g.gathered(Vector3(14.1, 0, 20)), .5), "halfway between 2 and 5 m")
	_check(g.gathered(Vector3(14.1, 0, 20)) > 0.0 and g.gathered(Vector3(14.2, 0, 20)) < .5, "distance fades smoothly")
	_check(g.gathered(Vector3(14.1, 0, 20)) == g.gathered(Vector3(14.1, 99, 20)), "distance is on the water plane")
	_check(is_equal_approx(g.gathered(Vector3(10.6, 0, 20) + Vector3(5, 0, 0)), 0.0), "none at 5 m")
	g.landed(Vector3(10.6, 0, 20))
	_check(is_equal_approx(float(g.spots[0][1]), 1.0), "a landed fish keeps the cap")
	var land := Groundbait.new()
	land.feed(Vector3(11.6, 0, 20))
	land.landed(Vector3(12, 0, 20))
	_check(land.spots.size() == 1 and is_equal_approx(float(land.spots[0][1]), .32), "a landed fish adds .1 to the spot there")
	land.landed(Vector3(100, 0, 0))
	_check(land.spots.size() == 1, "a fish far from any spot adds nothing")
	for i in 6: land.feed(Vector3(11.6, 0, 20))
	land.landed(Vector3(11.6, 0, 20))
	_check(is_equal_approx(float(land.spots[0][1]), 1.0), "a landed fish keeps the cap")
	# Fade: half after five minutes, gone below .02.
	var f := Groundbait.new()
	f.feed(Vector3.ZERO)
	f.tick(300.0)
	_check(is_equal_approx(float(f.spots[0][1]), .11), "strength halves after five minutes")
	f.tick(1200.0)
	_check(f.spots.is_empty(), "a spot below .02 is removed")
	var edge := Groundbait.new()
	edge.feed(Vector3.ZERO)
	edge.spots[0][1] = .0199
	edge.tick(0.0)
	_check(edge.spots.is_empty(), "a spot already below .02 is removed")
	# Six spots: a seventh drops the weakest.
	var six := Groundbait.new()
	for x in [0, 10, 20, 30, 40, 50]: six.feed(Vector3(x, 0, 0))
	six.feed(Vector3(10, 0, 0)) # second one grows to .44
	_check(six.spots.size() == 6 and is_equal_approx(float(six.spots[1][1]), .44), "six spots are kept")
	six.feed(Vector3(60, 0, 0))
	_check(six.spots.size() == 6, "a seventh spot stays at six")
	var xs: Array = []
	for spot in six.spots: xs.append((spot[0] as Vector2).x)
	_check(not xs.has(0.0) and xs.has(10.0) and xs.has(60.0), "the weakest spot is dropped, not the strongest")
	# Every spot counts: a weak spot close by still gathers when a strong one is far.
	var two := Groundbait.new()
	two.feed(Vector3(0, 0, 0))
	for i in 5: two.feed(Vector3(20, 0, 0))
	_check(is_equal_approx(two.gathered(Vector3(0, 0, 0)), .22), "a weak spot close by gathers even with a strong one far away")
	_check(is_equal_approx(two.gathered(Vector3(20, 0, 0)), 1.0), "the strongest spot gathers fully")
	_check(is_equal_approx(two.gathered(Vector3(1, 0, 0)), .22), "the weak spot fades within 2 m at full strength")
	six.clear()
	_check(six.spots.is_empty() and six.gathered(Vector3.ZERO) == 0.0, "clear empties the ground")
	_check("gathered" in Camp.OF_THE_ROD, "a laid rod keeps its gathered value")


func _cast(actor, angler, world, seed_value: int) -> void:
	actor.cancel()
	actor.bail_open = true
	actor.click(true, angler, world)
	actor.power = .5
	actor.click(false, angler, world)
	seed(seed_value)
	actor.tick(actor.FLIGHT_S, angler, null, world)
	# What a weight takes to sink comes on top of the wait that is measured here.
	if actor.weighed(): actor.timer += actor.sink_s()


func _in_range(value: float, low: float, high: float) -> bool:
	return value >= low - .00001 and value <= high + .00001


func _cast_wait() -> void:
	var script := GDScript.new()
	script.source_code = FAKE_WORLD
	_check(script.reload() == OK, "fake world compiles")
	var world: Object = script.new()
	script = GDScript.new()
	script.source_code = FAKE_ANGLER
	_check(script.reload() == OK, "fake angler compiles")
	var angler: Node3D = script.new()
	root.add_child(angler)
	angler.position = Vector3(0, 0, 5)
	angler.rotation.y = PI
	var actor = load("res://Angling.gd").new()
	root.add_child(actor)
	actor.species_weights = []
	actor.bite_conditions = {"time": "day"}

	# Sanbit bottom rig: 20-48 s before chumming and by day (x1.3, x1.6 for empty water), 0.4x when full.
	actor.set_rig("bottom")
	# Stations are empty here, so water with no school is waited on 1.6x longer.
	var empty: float = actor.EMPTY_WATER
	var bottom_low := INF
	var bottom_high := -INF
	for i in 24:
		actor.ground.clear()
		_cast(actor, angler, world, 3000 + i)
		var wait: float = -actor.timer
		_check(actor.phase == "wait" and actor.gathered == 0.0, "bottom landing at Sanbit reads no gather yet")
		_check(is_equal_approx(float(actor.ground.strongest()[1]), .22), "a bait landing feeds the spot .22")
		_check(_in_range(wait, 20.0 * 1.3 * empty, 48.0 * 1.3 * empty), "bottom wait with no gather by day is 41.6-99.84 s: %.3f" % wait)
		bottom_low = minf(bottom_low, wait)
		bottom_high = maxf(bottom_high, wait)
	_check(bottom_high - bottom_low > 5.0, "bottom wait uses the whole range")
	actor.ground.clear()
	seed(4000)
	var want_bottom := -randf_range(20.0, 48.0) * (1.0 - .6 * 0.0) * 1.3 * empty
	seed(4000)
	_cast(actor, angler, world, 4000)
	_check(is_equal_approx(actor.timer, want_bottom), "bottom wait is one draw of randf_range(20, 48) by day")
	for i in 24:
		actor.cancel()
		actor.bail_open = true
		actor.click(true, angler, world)
		actor.power = .5
		actor.click(false, angler, world)
		for n in 5: actor.ground.feed(actor.target)
		seed(5000 + i)
		actor.tick(actor.FLIGHT_S, angler, null, world)
		var wait: float = -actor.timer - actor.sink_s()
		_check(actor.phase == "wait" and is_equal_approx(actor.gathered, 1.0), "full gather is read before feeding")
		_check(_in_range(wait, 20.0 * 1.3 * .4 * empty, 48.0 * 1.3 * .4 * empty), "bottom wait with full gather by day is 16.64-39.94 s: %.3f" % wait)
	seed(4100)
	var want_full := -randf_range(20.0, 48.0) * (1.0 - .6 * 1.0) * 1.3 * empty
	seed(4100)
	actor.cancel()
	actor.bail_open = true
	actor.click(true, angler, world)
	actor.power = .5
	actor.click(false, angler, world)
	for n in 5: actor.ground.feed(actor.target)
	actor.tick(actor.FLIGHT_S, angler, null, world)
	_check(is_equal_approx(actor.timer + actor.sink_s(), want_full), "full gather scales the same single draw by .4 and day by 1.3")
	_check(is_equal_approx(float(actor.ground.strongest()[1]), 1.0), "feeding the same spot after landing keeps it capped")
	# Other hours scale the bottom wait by their own factor.
	for hour in ["dawn", "dusk", "night"]:
		var factor: float = {"dawn": 1.0, "dusk": .9, "night": .7}[hour]
		actor.bite_conditions["time"] = hour
		for i in 8:
			actor.ground.clear()
			_cast(actor, angler, world, 4200 + i)
			var wait: float = -actor.timer
			_check(_in_range(wait, 20.0 * factor * empty, 48.0 * factor * empty), "bottom wait at %s is %.1f-%.1f s: %.3f" % [hour, 20.0 * factor * empty, 48.0 * factor * empty, wait])
	actor.bite_conditions["time"] = "day"

	# Sanbit float rig: 11-34 s with no gather, shorter with gather, 1.6x for empty water.
	actor.cancel()
	actor.set_rig("float")
	var float_low := INF
	var float_high := -INF
	for i in 24:
		actor.ground.clear()
		_cast(actor, angler, world, 6000 + i)
		var wait: float = -actor.timer
		_check(actor.phase == "wait" and actor.gathered == 0.0, "float landing at Sanbit reads no gather yet")
		_check(_in_range(wait, 11.0 * empty, 34.0 * empty), "float wait with no gather is 17.6-54.4 s: %.3f" % wait)
		float_low = minf(float_low, wait)
		float_high = maxf(float_high, wait)
	_check(float_high - float_low > 1.5, "float wait uses the whole range")
	for i in 12:
		actor.cancel()
		actor.bail_open = true
		actor.click(true, angler, world)
		actor.power = .5
		actor.click(false, angler, world)
		for n in 5: actor.ground.feed(actor.target)
		seed(7000 + i)
		actor.tick(actor.FLIGHT_S, angler, null, world)
		var wait: float = -actor.timer
		_check(actor.phase == "wait" and is_equal_approx(actor.gathered, 1.0), "float reads the full gather")
		_check(_in_range(wait, 11.0 * .65 * empty, 34.0 * .65 * empty), "float wait with full gather shrinks by .65: %.3f" % wait)

	# Lure: never feeds and never reads.
	actor.cancel()
	actor.set_rig("lure")
	_cast(actor, angler, world, 8000)
	var target: Vector3 = actor.target
	actor.cancel()
	actor.ground.clear()
	for n in 2: actor.ground.feed(target)
	var before := float(actor.ground.strongest()[1])
	_check(is_equal_approx(before, .44), "lure fixture spot is ready")
	_cast(actor, angler, world, 8001)
	_check(actor.phase == "wait" and actor.gathered == 0.0, "a lure reads no gather")
	_check(is_equal_approx(float(actor.ground.strongest()[1]), before), "a lure does not feed the spot")
	actor.cancel()
	actor.ground.clear()
	_cast(actor, angler, world, 8002)
	_check(actor.ground.spots.is_empty(), "a lure on empty water feeds nothing")

	# Another place: no feed, no gather, the old wait at any hour.
	actor.cancel()
	actor.set_rig("bottom")
	world.set("place_id", "mist_valley")
	actor.bite_conditions["time"] = "night"
	for i in 8:
		actor.ground.clear()
		_cast(actor, angler, world, 9000 + i)
		_check(actor.phase == "wait" and actor.gathered == 0.0, "other places read no gather")
		_check(_in_range(-actor.timer, 11.0, 34.0), "other places wait 11-34 s: %.3f" % -actor.timer)
		_check(actor.ground.spots.is_empty(), "other places are never fed")
	actor.cancel()
	actor.set_rig("float")
	_cast(actor, angler, world, 9100)
	_check(_in_range(-actor.timer, 11.0, 34.0), "other places keep the float wait too")
	actor.free()
	angler.free()


## A laid rod's fish that turns away comes back within the range, sooner over
## gathered water; a take nobody comes for leaves a bare hook and no more bites.
func _laid() -> void:
	const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
	for gathered in [null, 0.0, 1.0]:
		var low := INF
		var high := -INF
		for i in 100:
			var kept := {"phase": "wait", "timer": -.01, "target": Vector3(i, 0, 3), "coming": 0.0,
				"start": Vector3.ZERO, "bob": Vector3.ZERO, "power": 0.0, "bail_open": false, "drops": false}
			if gathered != null: kept["gathered"] = gathered
			var story = FloatBite.of("crucian_carp", 24.0, kept.target)
			story.ends = FloatBite.LEAVE
			kept["story"] = story
			var cast = LaidCast.of(kept)
			seed(10000 + i)
			cast.tick(.02)
			var wait: float = -cast.timer - kept.story.lead
			var scale := 1.0 - .5 * (0.0 if gathered == null else float(gathered))
			_check(cast.phase == "wait" and not kept.get("robbed", false) and kept.story != story
				and _in_range(wait, LaidCast.AGAIN.x * scale, LaidCast.AGAIN.y * scale),
				"laid rod return range %s: %.3f" % [str(gathered), wait])
			low = minf(low, wait)
			high = maxf(high, wait)
		_check(high - low > 1.0, "laid rod return uses the whole range %s" % str(gathered))
	var missed := {"phase": "bite", "timer": LaidCast.HOLDS + .01, "target": Vector3.ZERO,
		"start": Vector3.ZERO, "bob": Vector3.ZERO, "power": 0.0, "bail_open": false, "drops": false}
	var bare = LaidCast.of(missed)
	bare.tick(.02)
	_check(missed.get("robbed", false) and bare.phase == "wait" and bare.timer < -1.0e5, "a take nobody comes for bares the hook")


func _lake() -> void:
	var g = load("res://Lake.tscn").instantiate()
	var save := "user://groundbait-trial-%d" % Time.get_ticks_usec()
	g.save_path = save + ".json"
	g.aquarium_save_path = save + "-tank.json"
	root.add_child(g)
	await physics_frame
	await physics_frame
	g.f.ground.feed(Vector3(0, 0, 20))
	g.menu("play")
	g.pointer.mode = "drag"
	await physics_frame
	var before := float(g.f.ground.strongest()[1])
	for i in 30: await physics_frame
	var after := float(g.f.ground.strongest()[1])
	_check(after < before and after > before * .99, "Lake ticks the ground every physics frame")
	_check(g.travel("solgae_bend"), "travel away from Sanbit")
	_check(g.f.ground.spots.is_empty() and g.f.ground.gathered(Vector3(0, 0, 20)) == 0.0, "traveling clears the ground")
	g.f.ground.feed(Vector3(0, 0, 20))
	g.travel("sanbit_reservoir")
	_check(g.f.ground.spots.is_empty(), "coming back starts empty")
	for path in [g.save_path, g.aquarium_save_path]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	g.queue_free()
	await process_frame
