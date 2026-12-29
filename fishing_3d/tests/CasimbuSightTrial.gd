extends "res://tools/CheckedTree.gd"
## CI: (?m)^CASIMBU_SIGHT_TRIAL: [1-9]\d* checks, 0 failures$
## Sight casting is read at the splash, only where the map offers it: alarm
## slows a float's wait x1/0.3 and slows a lure's chance x0.3, a fish ahead
## weighs x4 (x2.8 in rain), a lure within 3 m of that fish takes x1.5 and is
## taken by that fish, and a rise without a visible fish keeps its bonus plus
## x1.3 above it (x1.21 in rain). A map without the feature is never asked for
## fish and keeps the same random stream. Also checks Walker's low flag and
## the bend's tread signature. No scene, save or external service is opened.
const Spots := preload("res://scripts/fishing/Spots.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const SightFish := preload("res://scripts/fishing/SightFish.gd")

class FakePlayer extends Node3D:
	var wait_for_keys := true
	var eye := Node3D.new()
	func _init() -> void:
		eye.position = Vector3(0, 1.6, 0)
		add_child(eye)

class FakeWorld extends RefCounted:
	var place_id := "mist_valley"
	var rises: Array = []
	var feature_kind := ""
	var state = null
	var trap_rng := false
	var state_calls := 0
	func height(_x: float, _z: float) -> float:
		return -2.5
	func shore(_x: float, _z: float) -> float:
		return -10.0
	func spot_at(_x: float, _z: float) -> String:
		return "deep"
	func cast_blocked(_p: Vector3) -> bool:
		return false
	func fishing_features() -> Dictionary:
		return {"kind": feature_kind}
	func sight_state():
		state_calls += 1
		if trap_rng:
			randf()
		return state

class FakeState extends RefCounted:
	var landing_info := {"alarmed": [], "ahead": "", "ahead_uid": -1}
	var landing_calls: Array = []
	var penalty := 1.0
	var alive := true
	var within := false
	var took_calls: Array = []
	func landing(at: Vector3) -> Dictionary:
		landing_calls.append(at)
		return landing_info.duplicate(true)
	func cast_penalty(_at: Vector3) -> float:
		return penalty
	func ahead_alive(_uid: int) -> bool:
		return alive
	func ahead_within(_uid: int, _at: Vector3, _distance: float) -> bool:
		return within
	func took(species: String, at: Vector3) -> bool:
		took_calls.append([species, at])
		return true

class FakeSpin extends RefCounted:
	var at := Vector3(0, 0, 10)
	var home := false
	var move := "steady"
	var chance := 1.0
	var knocks := 0
	func step(_dt, _winding, _at, _world, _fast, _speed := 1.0, _free := false) -> float:
		return chance
	func knock() -> bool:
		knocks += 1
		return false

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CASIMBU_SIGHT_FAIL: " + name)


func _run() -> void:
	_gating_and_rng()
	_rise_conditions()
	_traits_and_odds()
	_float_landing()
	_lure_rules()
	_landed_and_walker()
	print("CASIMBU_SIGHT_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _row_of(catalog: Array, id: String) -> int:
	for i in catalog.size():
		if str(catalog[i].get("species_id", "")) == id:
			return i
	return -1


func _cast(world, seed_value: int) -> Dictionary:
	seed(seed_value)
	var actor = load("res://Angling.gd").new()
	actor.by_chance = false
	actor.species_weights = MapCatalog.find(world.place_id).species
	var angler := FakePlayer.new()
	root.add_child(angler)
	angler.position = Vector3.ZERO
	actor.bail_open = true
	actor.click(true, angler, world)
	actor.power = 0.5
	actor.click(false, angler, world)
	actor.tick(actor.FLIGHT_S, angler, null, world)
	var out := {
		"phase": actor.phase, "timer": actor.timer, "index": actor.index,
		"spot": actor.spot_conditions.duplicate(true), "bob": actor.bob,
		"ahead": actor._sight_ahead_species, "uid": actor._sight_ahead_uid,
		"left": actor._sight_ahead_left, "alarm": actor._sight_cast_alarm,
		"next": [randf(), randf(), randf(), randf(), randf()],
	}
	actor.free()
	angler.free()
	return out


func _gating_and_rng() -> void:
	_check(Spots.sight_state(null) == null, "no map has no sight state")
	var trap := FakeWorld.new()
	trap.place_id = "mist_valley"
	trap.feature_kind = ""
	trap.state = FakeState.new()
	trap.trap_rng = true
	_check(Spots.sight_state(trap) == null and trap.state_calls == 0, "a map without the feature is never asked for fish")
	trap.feature_kind = "other_feature"
	_check(Spots.sight_state(trap) == null and trap.state_calls == 0, "another feature is not sight casting")
	trap.feature_kind = "sight_cast"
	var opened := Spots.sight_state(trap)
	_check(opened == trap.state and trap.state_calls == 1, "a sight-casting map hands over its fish state")
	trap.feature_kind = ""
	trap.state_calls = 0
	var plain := FakeWorld.new()
	plain.place_id = "mist_valley"
	plain.feature_kind = ""
	var off := _cast(trap, 777)
	_check(trap.state_calls == 0, "a cast on a map without the feature never calls its fish state")
	var reference := _cast(plain, 777)
	_check(off.phase == reference.phase and is_equal_approx(float(off.timer), float(reference.timer)) and off.index == reference.index and off.spot == reference.spot and off.bob == reference.bob, "the disabled map casts exactly as a plain map")
	_check(off.next == reference.next, "and leaves the same random stream behind: %s vs %s" % [str(off.next), str(reference.next)])
	_check(not off.spot.has("ahead") and not off.spot.has("rise_rain") and not off.spot.has("rise_above"), "no sight conditions leak onto a disabled map")

	# An enabled map whose fish did nothing still leaves the cast's draw and
	# random stream exactly as a plain map's.
	var quiet_world := FakeWorld.new()
	quiet_world.place_id = "mist_valley"
	quiet_world.feature_kind = "sight_cast"
	quiet_world.state = FakeState.new()
	var quiet := _cast(quiet_world, 777)
	_check(quiet_world.state_calls > 0 and is_equal_approx(float(quiet.timer), float(reference.timer)) and quiet.index == reference.index and quiet.spot == reference.spot, "an unalarmed sight map lands as before")
	_check(quiet.next == reference.next, "and draws the same random numbers from the same seed: %s vs %s" % [str(quiet.next), str(reference.next)])


func _sight_world() -> FakeWorld:
	var world := FakeWorld.new()
	world.place_id = "casimbu_riffle"
	world.feature_kind = "sight_cast"
	world.state = FakeState.new()
	return world


func _rise_conditions() -> void:
	var sight := _sight_world()
	sight.rises = [{"at": Vector3(0, 0, 10), "msec": 9000}]
	var now := 10000
	var clear: Dictionary = Spots.conditions(sight, Vector3(0, 0, 8), now)
	_check(clear == {"spot": "deep", "rise": "near", "rise_above": "clear"}, "2 m above a recent rise adds the upstream x1.3: %s" % str(clear))
	var wet: Dictionary = Spots.conditions(sight, Vector3(0, 0, 8), now, "rain")
	_check(wet == {"spot": "deep", "rise": "near", "rise_above": "rain", "rise_rain": "near"}, "in rain the rise keeps seven tenths of its bonus and the upstream one x1.21: %s" % str(wet))
	var below: Dictionary = Spots.conditions(sight, Vector3(0, 0, 12), now)
	_check(below == {"spot": "deep", "rise": "near"}, "downstream of a rise is near its bonus but not above it: %s" % str(below))
	var on_rise: Dictionary = Spots.conditions(sight, Vector3(0, 0, 10), now)
	_check(on_rise == {"spot": "deep", "rise": "near"}, "on the rise itself adds no upstream bonus")
	for case in [
		[Vector3(0, 0, 8.8), true, "1.2 m above the rise"],
		[Vector3(0, 0, 8.81), false, "1.19 m above the rise"],
		[Vector3(0, 0, 5.5), true, "4.5 m above the rise"],
		[Vector3(0, 0, 5.49), false, "4.51 m above the rise"],
		[Vector3(1.5, 0, 8), true, "1.5 m aside of the upstream window"],
		[Vector3(1.51, 0, 8), false, "1.51 m aside of the upstream window"],
	]:
		var cond: Dictionary = Spots.conditions(sight, case[0], now)
		_check(cond.has("rise_above") == bool(case[1]), "%s: %s" % [case[2], str(cond)])
	sight.rises = [{"at": Vector3(0, 0, 10), "msec": 1000}]
	var old: Dictionary = Spots.conditions(sight, Vector3(0, 0, 8), now)
	_check(not old.has("rise") and not old.has("rise_above"), "an old rise counts for neither bonus: %s" % str(old))
	# A place without sight keeps its old conditions even in rain.
	var plain := FakeWorld.new()
	plain.place_id = "mist_valley"
	plain.rises = [{"at": Vector3(0, 0, 10), "msec": 9000}]
	var old_place: Dictionary = Spots.conditions(plain, Vector3(0, 0, 8), now, "rain")
	_check(old_place == {"spot": "deep", "rise": "near"}, "a map without sight keeps its rise conditions in rain: %s" % str(old_place))


func _traits_and_odds() -> void:
	var actor = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog
	var traits: Dictionary = Spots.bite_traits()
	_check(float(traits.peacock_bass.ahead.peacock_bass) == 4.0 and float(traits.peacock_bass.ahead_rain.peacock_bass) == .7, "ahead weighs x4 and rain x0.7 on the same fish")
	_check(float(traits.peacock_bass.rise_above.clear) == 1.3 and is_equal_approx(float(traits.peacock_bass.rise_above.rain), 1.21), "above a rise is x1.3 and x1.21 in rain")
	_check(is_equal_approx(float(traits.tambaqui.rise_rain.near), 1.7 / 2.0) and is_equal_approx(float(traits.redtail_catfish.rise_rain.near), 1.0), "rain keeps 70% of the bonus above 1, and bottom fish stay at 1")
	var weights: Array = MapCatalog.find("casimbu_riffle").species
	var base: Array = BiteModel.odds(catalog, weights, "worm", {}, traits)
	var peacock := _row_of(catalog, "peacock_bass")
	var tambaqui := _row_of(catalog, "tambaqui")
	var catfish := _row_of(catalog, "redtail_catfish")
	var ahead: Array = BiteModel.odds(catalog, weights, "worm", {"ahead": "peacock_bass"}, traits)
	_check(is_equal_approx(float(ahead[peacock]) / float(base[peacock]), 4.0) and is_equal_approx(float(ahead[tambaqui]) / float(base[tambaqui]), 1.0), "only the ahead species is raised")
	var rain_ahead: Array = BiteModel.odds(catalog, weights, "worm", {"ahead": "peacock_bass", "ahead_rain": "peacock_bass"}, traits)
	_check(is_equal_approx(float(rain_ahead[peacock]) / float(base[peacock]), 2.8), "rain ahead is x2.8")
	var rise: Array = BiteModel.odds(catalog, weights, "worm", {"rise": "near"}, traits)
	var rain_rise: Array = BiteModel.odds(catalog, weights, "worm", {"rise": "near", "rise_rain": "near"}, traits)
	_check(is_equal_approx(float(rise[tambaqui]) / float(base[tambaqui]), 2.0) and is_equal_approx(float(rain_rise[tambaqui]) / float(base[tambaqui]), 1.7), "surface rise 2.0 becomes 1.7 in rain")
	_check(is_equal_approx(float(rise[catfish]) / float(base[catfish]), 1.0) and is_equal_approx(float(rain_rise[catfish]) / float(base[catfish]), 1.0), "bottom rise stays 1 in rain")
	var rise_above: Array = BiteModel.odds(catalog, weights, "worm", {"rise": "near", "rise_rain": "near", "rise_above": "rain"}, traits)
	_check(is_equal_approx(float(rise_above[tambaqui]) / float(base[tambaqui]), 1.7 * 1.21), "above a rise multiplies on top in rain")
	actor.free()


func _float_landing() -> void:
	var neutral := _sight_world()
	var quiet := _cast(neutral, 42)
	var alerted := _sight_world()
	alerted.state.landing_info = {"alarmed": [{"species": "peacock_bass", "at": Vector3(0, 0, 0), "recover": 20.0}], "ahead": "", "ahead_uid": -1}
	var scared := _cast(alerted, 42)
	_check(scared.alarm and is_equal_approx(absf(float(scared.timer)), absf(float(quiet.timer)) / .3), "a cast-alarmed float waits 1/0.3 as long: %.3f vs %.3f" % [float(scared.timer), float(quiet.timer)])
	_check(alerted.state.landing_calls.size() == 1, "the landing is read once at the splash")
	# Ahead: the condition is put on the spot before the species is drawn.
	var ahead := _sight_world()
	var uid := 77
	ahead.state.landing_info = {"alarmed": [], "ahead": "peacock_bass", "ahead_uid": uid}
	var aimed := _cast(ahead, 42)
	_check(aimed.spot.get("ahead", "") == "peacock_bass" and int(aimed.uid) == uid and is_equal_approx(float(aimed.left), 8.0), "an ahead fish is remembered for 8 s on the landing: %s" % str(aimed))
	var wet_world := _sight_world()
	wet_world.state.landing_info = {"alarmed": [], "ahead": "peacock_bass", "ahead_uid": uid}
	# Rerun with rain weather by using a tiny wrapper around the cast: set it
	# in the actor before it lands.
	seed(42)
	var actor = load("res://Angling.gd").new()
	actor.by_chance = false
	actor.species_weights = MapCatalog.find("casimbu_riffle").species
	actor.bite_conditions = {"weather": "rain", "time": "day"}
	var angler := FakePlayer.new()
	root.add_child(angler)
	actor.bail_open = true
	actor.click(true, angler, wet_world)
	actor.power = 0.5
	actor.click(false, angler, wet_world)
	actor.tick(actor.FLIGHT_S, angler, null, wet_world)
	_check(actor.spot_conditions.get("ahead", "") == "peacock_bass" and actor.spot_conditions.get("ahead_rain", "") == "peacock_bass", "in rain the remembered ahead also puts its x0.7 factor: %s" % str(actor.spot_conditions))
	actor.free()
	angler.free()


func _lure_rules() -> void:
	var actor = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog
	var peacock := _row_of(catalog, "peacock_bass")
	var state := FakeState.new()
	actor._sight_cast_state = state
	actor._sight_ahead_species = "peacock_bass"
	actor._sight_ahead_uid = 7
	actor._sight_ahead_left = 8.0
	state.penalty = .3
	state.within = false
	var slowed: Dictionary = actor._sight_lure(Vector3(0, 0, 0))
	_check(is_equal_approx(float(slowed.mult), .3) and int(slowed.take) == -1, "cast alarm slows a lure x0.3")
	state.penalty = 1.0
	state.within = true
	var led: Dictionary = actor._sight_lure(Vector3(0, 0, 0))
	_check(is_equal_approx(float(led.mult), 1.5) and int(led.take) == peacock, "a lure within 3 m of the ahead fish gets x1.5 and that fish takes it")
	state.penalty = .3
	state.within = true
	var both: Dictionary = actor._sight_lure(Vector3(0, 0, 0))
	_check(is_equal_approx(float(both.mult), .45) and int(both.take) == peacock, "both factors multiply")
	state.within = false
	state.penalty = 1.0
	state.alive = false
	_check(int(actor._sight_lure(Vector3(0, 0, 0)).take) == -1, "an alarmed ahead fish is no longer taken")
	state.alive = true
	actor._sight_ahead_left = 0.0
	_check(is_equal_approx(float(actor._sight_lure(Vector3(0, 0, 0)).mult), 1.0), "after 8 s the ahead lure effect is gone")
	actor._sight_cast_state = null
	_check(actor._sight_lure(Vector3(0, 0, 0)) == {"mult": 1.0, "take": -1}, "without a sight state a lure is unchanged")
	# The forced fish takes even when its place weight is zero: only that fish
	# can take, and normal lure drawing would find nothing.
	state.penalty = 1.0
	state.within = true
	state.alive = true
	actor._sight_cast_state = state
	actor._sight_ahead_left = 8.0
	actor._cast_rig = "lure"
	actor._cast_bait = "lure"
	actor._spot_place = "casimbu_riffle"
	actor.bite_conditions = {"time": "day", "weather": "clear"}
	actor.species_weights = []
	for i in actor.catalog.size():
		actor.species_weights.append(0)
	actor.species_weights[peacock] = 0
	actor.species_weights[_row_of(catalog, "tambaqui")] = 1
	actor.spot_conditions = {}
	var spin := FakeSpin.new()
	actor.spin = spin
	var player := FakePlayer.new()
	root.add_child(player)
	var world := _sight_world()
	var took := false
	for s in range(1, 60):
		seed(s)
		if actor._work_lure(.016, player, world):
			took = true
			break
	_check(took and actor.index == peacock, "the ahead fish is the one drawn to take the lure: took=%s index=%s" % [str(took), str(actor.index)])
	_check(spin.at == Vector3(0, 0, 10) and actor.target == Vector3(0, 0, 10), "the lure is struck at its own place")
	actor.free()
	player.free()


func _landed_and_walker() -> void:
	var actor = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog
	var peacock := _row_of(catalog, "peacock_bass")
	var state := FakeState.new()
	actor._sight_cast_state = state
	actor._spot_place = "casimbu_riffle"
	actor._cast_rig = "float"
	actor._cast_bait = "worm"
	actor.index = peacock
	actor.hooked_cm = 30.0
	actor.target = Vector3(1, 0, 2)
	actor._landed_at_bank()
	_check(state.took_calls.size() == 1 and state.took_calls[0][0] == "peacock_bass", "landing a single fish tells the sight state")
	actor.free()
	var has_low := false
	for prop in load("res://Walker.gd").get_script_property_list():
		if str(prop.name) == "low":
			has_low = true
	_check(has_low, "Walker carries a low flag for the places that listen to steps")
	var tread_args := 0
	for method in load("res://maps/SolgaeBend.gd").get_script_method_list():
		if str(method.name) == "tread":
			tread_args = method.args.size()
	_check(tread_args >= 5, "the bend's tread accepts the walker's low and line-out flags")
