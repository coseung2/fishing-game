extends SceneTree
## CI: (?m)^SPOTS_TRIAL: [1-9]\d* checks, 0 failures$
## Spots read the water where the float lands: shallow margins, bank edges,
## drops and deep water each favour fish that feed at a matching depth, a
## cast next to a fish that just rose favours surface feeders, open water and
## Sanbit keep the original draw, and the angler hears what kind of water
## the line landed in. A small fake map stands in for the terrain; no scene,
## weather node, shop wallet or save file is opened.
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

## Bank along z = 0, water at z > 0. West of x = -50 is a shallow flat, east
## of x = 50 the bottom falls away steeply, and between them the water is
## 2 m deep near the bank and 4 m from z = 20 out.
const FAKE_MAP := """extends RefCounted
var place_id := "mist_valley"
var last_rise := {}
func shore(_x: float, z: float) -> float:
	return -z
func height(x: float, z: float) -> float:
	if x < -50.0:
		return -0.6
	if x > 50.0:
		return -(1.5 + 0.5 * (x - 50.0))
	return -4.0 if z >= 20.0 else -2.0
"""

var checks := 0
var failures := 0
var notices: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SPOTS_FAIL: " + name)


func _share(pool: Array, rows: Array) -> float:
	var n := 0
	for row in rows:
		n += pool.count(row)
	return float(n) / float(maxi(pool.size(), 1))


## Rows at a place that feed in `column`.
func _rows(catalog: Array, weights: Array, column: String) -> Array:
	var out := []
	for i in catalog.size():
		if i < weights.size() and float(weights[i]) > 0.0 and Rigs.FEEDS.get(catalog[i].species_id, "") == column:
			out.append(i)
	return out


func _run() -> void:
	var script := GDScript.new()
	script.source_code = FAKE_MAP
	_check(script.reload() == OK, "fake map compiles")
	var world: Object = script.new()

	# Reading the water.
	_check(Spots.classify(world, Vector3(-75, 0, 30)) == "shallows", "shallow flat reads as shallows")
	_check(Spots.classify(world, Vector3(75, 0, 30)) == "dropoff", "steep bottom reads as a drop")
	_check(Spots.classify(world, Vector3(0, 0, 2)) == "edge", "near the bank reads as the edge")
	_check(Spots.classify(world, Vector3(0, 0, 40)) == "deep", "far out and deep reads as deep")
	_check(Spots.classify(world, Vector3(0, 0, 12)) == Spots.OPEN, "middle water reads as open")
	for id in Spots.SPOTS:
		_check(Spots.SPOTS[id].title is String and not String(Spots.SPOTS[id].title).is_empty(), "spot %s has a title" % id)

	# Conditions.
	_check(Spots.conditions(world, Vector3(0, 0, 12), 0).is_empty(), "open water adds no condition")
	_check(Spots.conditions(world, Vector3(0, 0, 40), 0) == {"spot": "deep"}, "deep water adds its spot")
	for place in MapCatalog.PLACES:
		if place.id in Spots.PLACES:
			continue
		world.set("place_id", place.id)
		_check(not Spots.enabled(world) and Spots.conditions(world, Vector3(-75, 0, 30), 0).is_empty(), "%s keeps its original odds" % place.id)
	world.set("place_id", "mist_valley")
	_check(Spots.enabled(world), "spots are on at mist_valley")

	# Rises.
	world.set("last_rise", {"at": Vector3(0, 0, 40), "msec": 1000})
	_check(Spots.rise_near(world, Vector3(2, 0, 41), 3000), "a fresh rise close by counts")
	_check(not Spots.rise_near(world, Vector3(10, 0, 40), 3000), "a rise far away does not count")
	_check(not Spots.rise_near(world, Vector3(2, 0, 41), 1000 + Spots.RISE_MSEC + 1), "an old rise does not count")
	_check(not Spots.rise_near(world, Vector3(2, 0, 41), 500), "a rise from a later clock does not count")
	_check(Spots.conditions(world, Vector3(2, 0, 41), 3000) == {"spot": "deep", "rise": "near"}, "a rise adds to the spot")
	world.set("last_rise", {})
	_check(not Spots.rise_near(world, Vector3(0, 0, 40), 3000), "no rise yet")

	# Trait tables.
	var traits := Spots.bite_traits()
	var actor = load("res://Angling.gd").new()
	actor.notice.connect(func(text): notices.append(text))
	var catalog: Array = actor.catalog
	for i in mini(34, catalog.size()):
		var own: Dictionary = traits.get(catalog[i].species_id, {})
		var ok: bool = own.get("spot") is Dictionary and own.get("rise") is Dictionary
		if ok:
			for id in own.spot:
				ok = ok and float(own.spot[id]) > 0.0
			ok = ok and float(own.rise.near) > 0.0
		_check(ok, "row %d has spot and rise factors above zero" % i)
	var merged := Spots.merge_traits(Rigs.bite_traits(), traits)
	var sample: String = catalog[0].species_id
	_check(merged[sample].has("column") and merged[sample].has("spot") and merged[sample].has("rise"), "rig and spot tables merge per species")
	_check(actor._bite_traits == merged, "the angler weighs rigs and spots together")

	# The draw at a place with fish at every depth.
	var weights: Array = []
	var bottom: Array = []
	var surface: Array = []
	for id in Spots.PLACES:
		var w: Array = MapCatalog.find(id).species
		bottom = _rows(catalog, w, "bottom")
		surface = _rows(catalog, w, "surface")
		if not bottom.is_empty() and not surface.is_empty():
			weights = w
			break
	_check(not weights.is_empty(), "some place has bottom and surface feeders")
	actor.species_weights = weights
	var plain: Array = actor._species_pool("worm")
	_check(plain == BiteModel.pool(BiteModel.odds(catalog, weights, "worm")), "open water keeps the original draw")
	actor.spot_conditions = {"spot": "deep"}
	var deep: Array = actor._species_pool("worm")
	_check(_share(deep, bottom) > _share(plain, bottom), "deep water favours bottom feeders")
	_check(_share(deep, surface) < _share(plain, surface), "deep water holds fewer surface feeders")
	actor.spot_conditions = {"spot": "shallows"}
	var shallows: Array = actor._species_pool("worm")
	_check(_share(shallows, surface) > _share(plain, surface), "shallows favour surface feeders")
	actor.set_rig("bottom")
	_check(actor._species_pool("worm") == shallows, "no rig reaches a column in shallow water")
	actor.spot_conditions = {"spot": "dropoff"}
	_check(actor._species_pool("worm") == BiteModel.pool(BiteModel.odds(catalog, weights, "worm", {"spot": "dropoff", "column": "bottom"}, merged)), "a rig still counts off the shallows")
	actor.set_rig(Rigs.DEFAULT)
	actor.spot_conditions = {"rise": "near"}
	_check(_share(actor._species_pool("worm"), surface) > _share(plain, surface), "a rise close by favours surface feeders")
	actor.spot_conditions = {"spot": "deep"}
	actor.cancel()
	_check(actor.spot_conditions.is_empty(), "cancel forgets the spot")

	# What the angler hears.
	notices.clear()
	actor.spot_conditions = {"spot": "deep"}
	actor._tell_spot()
	_check(notices.size() == 1 and String(notices[0]).begins_with(Spots.SPOTS.deep.title), "landing in new water says so")
	actor._tell_spot()
	_check(notices.size() == 1, "the same water is not repeated")
	actor.spot_conditions = {"spot": "deep", "rise": "near"}
	actor._tell_spot()
	_check(notices.size() == 2 and String(notices[1]).contains("솟은"), "a rise close by is always told")
	actor.spot_conditions = {}
	actor._tell_spot()
	_check(notices.size() == 2, "open water says nothing")
	actor.spot_conditions = {"spot": "deep"}
	actor._tell_spot()
	_check(notices.size() == 3, "back in deep water after open water is told again")

	# The map records rises.
	var has_last_rise := false
	for prop in load("res://maps/MapBase.gd").get_script_property_list():
		if prop.name == "last_rise":
			has_last_rise = true
	_check(has_last_rise, "maps remember the last rise")

	actor.free()
	print("SPOTS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
