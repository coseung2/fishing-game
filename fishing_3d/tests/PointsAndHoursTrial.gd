extends "res://tools/CheckedTree.gd"
## CI: (?m)^PointsAndHours: [1-9]\d* checks, 0 failures$
## Sanbit's named points, rules by hour, bottom wait hours, lure hours and the
## two-draw size reward. No scene, save file or external service is opened.
const Reservoir := preload("res://Reservoir.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const FAKE_WORLD := """extends RefCounted
var place_id := "nowhere"
var rises := []
func shore(_x: float, z: float) -> float:
	return -z
func height(_x: float, _z: float) -> float:
	return -2.0
func cast_blocked(_p: Vector3) -> bool:
	return false
func lie_at(_x: float, _z: float) -> float:
	return 1.0
func disturb(_x: float, _z: float, _amount: float) -> void:
	pass
"""

class FakeSpin extends RefCounted:
	var at := Vector3(0, 0, 10)
	var home := false
	var move := "steady"
	func step(_dt, _winding, _at, _world, _fast, _speed := 1.0, _free := false) -> float:
		return 1.0
	func knock() -> bool: return false

class FakePlayer extends Node3D:
	var wait_for_keys := true

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("POINTS_HOURS_FAIL: " + name)


func _row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i].species_id == species_id:
			return i
	return -1


func _share(actor, place: String, weights: Array, bait: String, conditions: Dictionary, ids: Array) -> float:
	var c: Dictionary = conditions.duplicate()
	var style := Styles.condition(place, c)
	if not style.is_empty(): c["style"] = style
	var odds: Array = BiteModel.odds(actor.catalog, weights, bait, c, actor._bite_traits)
	var total := 0.0
	for w in odds: total += float(w)
	var part := 0.0
	for id in ids:
		var row := _row_of(actor.catalog, id)
		if row >= 0: part += float(odds[row])
	return part / maxf(total, .001)


func _run() -> void:
	_points()
	_hours()
	_lure_hours()
	_size_reward()
	print("PointsAndHours: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _points() -> void:
	var world = Reservoir.new()
	world.noise.seed = 1287
	world.noise.frequency = .061
	var points: Array = Reservoir.POINTS
	_check(points.size() == 7, "seven named points")
	var counts := {}
	var expect := {
		"hollow": {"surface": .6, "mid": .9, "bottom": 1.8},
		"weedline": {"surface": 1.2, "mid": 1.4, "bottom": 1.4},
		"sunken": {"surface": .8, "mid": 1.8, "bottom": 1.4},
	}
	for p in points:
		_check(p.size() == 4, "a point holds x, z, radius and kind")
		var x: float = p[0]
		var z: float = p[1]
		var r: float = p[2]
		var kind: String = p[3]
		counts[kind] = counts.get(kind, 0) + 1
		_check(r >= 2.6 and r <= 3.6, "%s radius is 2.6-3.6 m" % kind)
		_check(expect.has(kind), "known point kind %s" % kind)
		_check(Spots.SPOTS.has(kind) and String(Spots.SPOTS[kind].title) != "", "%s is a named spot" % kind)
		for column in expect.get(kind, {}):
			_check(is_equal_approx(float(Spots.BY_COLUMN[column][kind]), float(expect[kind][column])), "%s %s factor" % [column, kind])
		var dist := -float(world.shore(x, z))
		var depth := -float(world.height(x, z))
		_check(dist > 0.0 and not world.cast_blocked(Vector3(x, 0, z)), "%s point is open water" % kind)
		match kind:
			"hollow":
				_check(dist >= 14.0 and dist <= 24.0 and depth >= 3.5, "hollow %s,%s meets shore 14-24 m and depth 3.5+ m" % [x, z])
			"weedline":
				_check(dist >= 3.0 and dist <= 7.0 and depth >= .8 and depth <= 1.8, "weedline %s,%s meets shore 3-7 m and depth .8-1.8 m" % [x, z])
			"sunken":
				_check(dist >= 6.0 and dist <= 12.0 and depth >= 1.5 and depth <= 3.0, "sunken %s,%s meets shore 6-12 m and depth 1.5-3 m" % [x, z])
		_check(world.spot_at(x, z) == kind, "spot_at names %s" % kind)
		_check(Spots.classify(world, Vector3(x, 0, z)) == kind, "Spots.classify asks spot_at first")
		var away := Vector2(x, z).normalized()
		if away == Vector2.ZERO: away = Vector2.RIGHT
		var out := Vector2(x, z) + away * (r + .6)
		_check(world.spot_at(out.x, out.y) == "", "outside the %s radius is no point" % kind)
	_check(counts.get("hollow", 0) == 2 and counts.get("weedline", 0) == 3 and counts.get("sunken", 0) == 2,
		"two hollows, three weedlines and two sunken trees")
	for i in points.size():
		for j in range(i + 1, points.size()):
			var d := Vector2(points[i][0] - points[j][0], points[i][1] - points[j][1]).length()
			_check(d >= 12.0, "points %d and %d are at least 12 m apart" % [i, j])
	var pier := false
	for p in points:
		var x: float = p[0]
		var z: float = p[1]
		var stance := false
		for a in 72:
			var ang := TAU * a / 72.0
			for d in range(14, 27):
				var sx: float = x + cos(ang) * d
				var sz: float = z + sin(ang) * d
				if world.shore(sx, sz) >= 0.0 and world.shore(sx, sz) <= 6.0:
					stance = true
					break
			if stance: break
		_check(stance, "point %s,%s is reachable from the bank" % [x, z])
		var pd := Vector2(x, z - 23.0).length()
		if pd >= 14.0 and pd <= 26.0 and world.shore(0.0, 23.0) <= 6.0 and not world.cast_blocked(Vector3(x, 0, z)):
			pier = true
	_check(pier, "one point is reachable from the pier end")
	_check(world.spot_at(0, 0) == "", "the middle of the lake is no named point")
	world.mirror.free()
	world.reflection.free()
	world.sun.free()
	world.free()


func _hours() -> void:
	var actor = load("res://Angling.gd").new()
	var weights: Array = MapCatalog.find("sanbit_reservoir").species
	var bottom_ids := ["crucian_carp", "mid_latitude_carp", "mid_latitude_catfish", "dongjagae"]
	var day := _share(actor, "sanbit_reservoir", weights, "worm", {"column": "bottom", "spot": "hollow", "time": "day"}, bottom_ids)
	var night := _share(actor, "sanbit_reservoir", weights, "worm", {"column": "bottom", "spot": "hollow", "time": "night"}, bottom_ids)
	_check(night > day * 1.5, "night bottom hollow favours crucian, carp, catfish and dongjagae over day: %.3f vs %.3f" % [night, day])
	var bass_day := _share(actor, "sanbit_reservoir", weights, "lure", {"column": "mid", "spot": "sunken", "time": "day"}, ["largemouth_bass"])
	var bass_night := _share(actor, "sanbit_reservoir", weights, "lure", {"column": "mid", "spot": "sunken", "time": "night"}, ["largemouth_bass"])
	_check(bass_day > bass_night * 1.5, "day mid at the sunken tree favours largemouth bass over night: %.3f vs %.3f" % [bass_day, bass_night])
	# Sanbit and Solgae rules by hour.
	_check(Styles.fit("sanbit_reservoir", "bottom", "hollow", "night").get("times", []) == ["night"], "night bottom rule fits at night")
	_check(Styles.fit("sanbit_reservoir", "bottom", "hollow", "day").get("times", []) == ["day"], "day bottom rule fits by day")
	_check(Styles.fit("sanbit_reservoir", "bottom", "weedline", "day").is_empty(), "no day bottom rule at the weedline")
	_check(not Styles.fit("sanbit_reservoir", "bottom", "weedline", "night").is_empty(), "night bottom rule fits at the weedline")
	_check(Styles.fit("sanbit_reservoir", "mid", "sunken", "night").is_empty(), "bass mid rule does not fit at night")
	_check(not Styles.fit("sanbit_reservoir", "mid", "sunken", "day").is_empty(), "bass mid rule fits by day")
	_check(not Styles.fit("solgae_bend", "mid", "boulder", "day").is_empty(), "Solgae mid lure rule fits by day")
	_check(Styles.fit("solgae_bend", "mid", "boulder", "night").is_empty(), "Solgae mid lure rule is not at night")
	_check(not Styles.fit("solgae_bend", "bottom", "deep", "night").is_empty(), "Solgae bottom rule holds at night")
	# Places without times hold every hour, as before.
	var traits := Styles.bite_traits()
	for time in Styles.PERIODS:
		_check(is_equal_approx(float(traits["blue_catfish"].style["cypress_bayou|bottom|deep|%s" % time]), 3.0),
			"Cypress bottom rule holds at %s" % time)
	_check(Styles.fit("cypress_bayou", "bottom", "deep", "night") == Styles.fit("cypress_bayou", "bottom", "deep", "day"),
		"a rule without times fits every hour alike")
	_check(Styles.condition("cypress_bayou", {"spot": "deep", "column": "bottom"}) == "cypress_bayou|bottom|deep|day",
		"a missing time counts as day")
	actor.free()


func _lure_hours() -> void:
	_check(is_equal_approx(Feeding.lure_hour("mid_latitude_catfish", "night"), 1.3), "night catfish lure at night")
	_check(is_equal_approx(Feeding.lure_hour("mid_latitude_catfish", "day"), .8), "night catfish lure by day")
	_check(is_equal_approx(Feeding.lure_hour("mid_latitude_catfish", "dawn"), 1.0), "night catfish lure at dawn")
	_check(is_equal_approx(Feeding.lure_hour("bollak", "dusk"), 1.2), "night rockfish lure at dusk")
	_check(is_equal_approx(Feeding.lure_hour("largemouth_bass", "dawn"), 1.3), "bass lure at dawn")
	_check(is_equal_approx(Feeding.lure_hour("largemouth_bass", "dusk"), 1.3), "bass lure at dusk")
	_check(is_equal_approx(Feeding.lure_hour("largemouth_bass", "day"), 1.0), "bass lure by day")
	_check(is_equal_approx(Feeding.lure_hour("largemouth_bass", "night"), .45), "bass lure at night")
	_check(is_equal_approx(Feeding.lure_hour("largemouth_bass", ""), 1.0), "no hour means 1.0")
	_check(is_equal_approx(Feeding.lure_hour("largemouth_bass", "noon"), 1.0), "an unknown hour means 1.0")
	# A lure worked steadily draws the same bass more often by day than at night.
	var script := GDScript.new()
	script.source_code = FAKE_WORLD
	_check(script.reload() == OK, "fake lure world compiles")
	var world: Object = script.new()
	var player := FakePlayer.new()
	root.add_child(player)
	var actor = load("res://Angling.gd").new()
	var bass := _row_of(actor.catalog, "largemouth_bass")
	var weights: Array = []
	for i in actor.catalog.size(): weights.append(1 if i == bass else 0)
	actor.species_weights = weights
	actor._cast_bait = "lure"
	actor._cast_rig = "lure"
	actor._spot_place = ""
	var hits := {}
	for hour in ["day", "night"]:
		actor.bite_conditions = {"time": hour}
		var taken := 0
		for s in 300:
			actor.cancel()
			actor.phase = "wait"
			actor.spin = FakeSpin.new()
			actor.held = true
			actor.bail_open = false
			seed(7000 + s)
			if actor._work_lure(1.0 / 60.0, player, world):
				taken += 1
		hits[hour] = taken
	_check(int(hits.day) > int(hits.night) * 1.5, "day lure takes more bass than night: %d vs %d" % [hits.day, hits.night])
	actor.free()
	player.free()


func _strike(actor, index: int, place: String, rig: String, spot: String, hour: String, twice: bool, name: String) -> void:
	actor.phase = "bite"
	actor.timer = 0.0
	actor._spot_place = place
	actor.rig = rig
	actor._cast_rig = rig
	actor.spot_conditions = {"spot": spot}
	actor.bite_conditions = {"time": hour}
	actor.index = index
	actor.beginner = true
	seed(8200)
	var cm := SizeClass.length_for(index, randf())
	if twice:
		cm = maxf(cm, SizeClass.length_for(index, randf()))
	# Technique.begin seeds its own generator from the global one once.
	var tech_seed := randi()
	var after := randi()
	seed(8200)
	actor.click(true, null, null)
	_check(actor.phase == "fight" and is_equal_approx(actor.hooked_cm, cm), name + ": size draw")
	_check(actor.tech.rng.seed == tech_seed and randi() == after, name + ": number of size draws")


func _size_reward() -> void:
	var actor = load("res://Angling.gd").new()
	var index := _row_of(actor.catalog, "crucian_carp")
	_check(index >= 0 and SizeClass.length_for(index, .5) > 0.0, "size row is ready")
	_strike(actor, index, "sanbit_reservoir", "bottom", "hollow", "night", true, "Sanbit bottom at a hollow at night")
	_strike(actor, index, "sanbit_reservoir", "float", "deep", "day", false, "Sanbit plain float is not the way")
	_strike(actor, index, "solgae_bend", "bottom", "deep", "night", true, "Solgae bottom rule at night")
	_strike(actor, index, "solgae_bend", "lure", "boulder", "day", true, "Solgae mid lure rule by day")
	_strike(actor, index, "solgae_bend", "lure", "boulder", "night", false, "Solgae mid lure rule is not at night")
	actor.free()
