extends "res://tools/CheckedTree.gd"
## CI: (?m)^BITE_MODEL_TRIAL: [1-9]\d* checks, 0 failures$
## BiteModel must repeat the original Angling draw exactly while no condition
## is set, read species_id weights the same as row weights, and apply
## condition factors only where a catalog row asks for them.
## Pure data: no scene, map, weather node or save file is opened.
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const BAITS := ["worm", "shrimp", "minnow", "lure", ""]

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BITE_MODEL_FAIL: " + name)


## The draw exactly as Angling._species_pool built it before BiteModel.
func _original_pool(catalog: Array, weights: Array, bait_name: String) -> Array:
	var choices := []
	for i in catalog.size():
		var share := 1
		if not weights.is_empty():
			share = int(weights[i]) if i < weights.size() else 0
		for n in share:
			choices.append(i)
			if bait_name in catalog[i].baits: choices.append(i)
	return choices


func _by_id(catalog: Array, weights: Array) -> Dictionary:
	var out := {}
	for i in mini(catalog.size(), weights.size()):
		out[catalog[i].species_id] = weights[i]
	return out


func _run() -> void:
	var actor = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog
	_check(catalog.size() >= 9, "catalog has the original nine rows")
	_check(actor.bite_conditions is Dictionary and actor.bite_conditions.is_empty(), "no bite condition is set by default")

	var tables: Array = [[], [3], [0, 0, 0, 0, 0, 0, 0, 0, 0], [1, -2, 0, 4]]
	for place in MapCatalog.PLACES:
		tables.append(place.species)
	var every_row := []
	for i in catalog.size():
		every_row.append((i % 3) + 1)
	tables.append(every_row)

	for weights in tables:
		for bait in BAITS:
			var want := _original_pool(catalog, weights, bait)
			actor.species_weights = weights
			_check(actor._species_pool(bait) == want, "Angling pool unchanged for %s with %s" % [bait, str(weights)])
			_check(BiteModel.pool(BiteModel.odds(catalog, weights, bait)) == want, "BiteModel pool unchanged for %s with %s" % [bait, str(weights)])
			if not weights.is_empty():
				var named: Array = BiteModel.pool(BiteModel.odds(catalog, _by_id(catalog, weights), bait))
				_check(named == want, "species_id weights match row weights for %s with %s" % [bait, str(weights)])

	# A seeded draw lands on the same rows as before.
	for place in MapCatalog.PLACES:
		var old_pool := _original_pool(catalog, place.species, "worm")
		actor.species_weights = place.species
		var new_pool: Array = actor._species_pool("worm")
		if old_pool.is_empty():
			continue
		seed(9001)
		var old_draws := []
		for n in 40:
			old_draws.append(old_pool.pick_random())
		seed(9001)
		var new_draws := []
		for n in 40:
			new_draws.append(new_pool.pick_random())
		_check(old_draws == new_draws, "seeded draw unchanged at " + place.id)

	# Equal odds reach every row, the new species included.
	actor.species_weights = []
	var everywhere: Array = actor._species_pool("worm")
	for i in catalog.size():
		_check(i in everywhere, "row %d can bite with equal odds" % i)
	_check(BiteModel.pool(BiteModel.odds(catalog, {}, "worm")) == everywhere, "empty species_id table keeps equal odds")
	_check(BiteModel.pool(BiteModel.odds(catalog, {"no_such_fish": 5}, "worm")).is_empty(), "unknown species_id bites nowhere")

	# Condition factors, on a copy so the real catalog stays untouched.
	var rows: Array = catalog.duplicate(true)
	rows[1]["bite_weather"] = {"rain": 1.3, "storm": 0, "wind": -3}
	var shares := [1, 2, 0, 1]
	var plain: Array = BiteModel.odds(rows, shares, "worm")
	_check(BiteModel.odds(rows, shares, "worm", {"weather": "clear"}) == plain, "a value the table lacks keeps the weight")
	_check(BiteModel.odds(rows, shares, "worm", {"time": "dawn"}) == plain, "a key no row has keeps the weight")
	var rain: Array = BiteModel.odds(rows, shares, "worm", {"weather": "rain"})
	_check(is_equal_approx(rain[1], plain[1] * 1.3), "rain multiplies the row that asks for it")
	_check(rain[0] == plain[0] and rain[3] == plain[3], "rain leaves other rows alone")
	var fine: Array = BiteModel.pool(rain)
	_check(fine.count(1) == int(roundf(rain[1] * BiteModel.FINE_STEPS)), "fractional weight is scaled by FINE_STEPS")
	_check(fine.count(0) == int(plain[0]) * BiteModel.FINE_STEPS, "whole weights scale with it")
	_check(fine.count(2) == 0, "a zero place share stays out")
	var storm: Array = BiteModel.pool(BiteModel.odds(rows, shares, "worm", {"weather": "storm"}))
	_check(not (1 in storm) and 0 in storm, "a zero factor removes only that row")
	var wind: Array = BiteModel.odds(rows, shares, "worm", {"weather": "wind"})
	_check(wind[1] == 0.0, "a negative factor counts as zero")
	_check(BiteModel.pool([0.01, 0.0]) == [0], "a small weight above zero keeps one entry")
	_check(BiteModel.pool([1.3, 1.0]).count(0) == 26 and BiteModel.pool([1.3, 1.0]).count(1) == 20, "fractional weights keep 1/20 precision")
	var half: Array = BiteModel.odds(catalog, [0.5], "lure")
	_check(half[0] == 0.5, "row weights keep fractions")
	_check(half == BiteModel.odds(catalog, {catalog[0].species_id: 0.5}, "lure"), "fractional row weights match species_id weights")
	var traits := {catalog[0].species_id: {"weather": {"rain": 3.0}}}
	_check(BiteModel.odds(catalog, [1], "lure", {"weather": "rain"}, traits)[0] == 3.0, "traits give a factor outside the catalog")
	_check(BiteModel.odds(rows, shares, "worm", {"weather": "rain"}, {rows[1].species_id: {"weather": {"rain": 9.0}}})[1] == rain[1], "a catalog row table wins over traits")
	_check(BiteModel.pool([]).is_empty(), "no rows, no draw")
	_check(catalog[1].get("bite_weather") == null, "the real catalog row is untouched")

	actor.free()
	print("BITE_MODEL_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
