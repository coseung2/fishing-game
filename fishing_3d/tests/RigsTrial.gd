extends "res://tools/CheckedTree.gd"
## CI: (?m)^RIGS_TRIAL: [1-9]\d* checks, 0 failures$
## Rigs change which species bite and where the bait sits in a fight, the
## default float rig keeps the original draw, Z opens the tackle page on the
## rig cell only on the fishing screen while idle or waiting, and a shop bait
## is never replaced by a lure.
## No map, weather node, shop wallet or save file is opened.
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const FightModelScript := preload("res://scripts/fishing/FightModel.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

var checks := 0
var failures := 0
var notices: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("RIGS_FAIL: " + name)


func _share(pool: Array, row: int) -> float:
	return float(pool.count(row)) / float(maxi(pool.size(), 1))


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.pressed = true
	e.physical_keycode = code
	e.keycode = code
	return e


func _run() -> void:
	var actor = load("res://Angling.gd").new()
	actor.notice.connect(func(text): notices.append(text))
	var catalog: Array = actor.catalog

	# Rig table.
	_check(actor.rig == Rigs.DEFAULT and Rigs.conditions(Rigs.DEFAULT).is_empty(), "default rig adds no bite condition")
	var seen := [Rigs.DEFAULT]
	var at: String = Rigs.DEFAULT
	for n in Rigs.ORDER.size():
		at = Rigs.next(at)
		if not at in seen:
			seen.append(at)
	_check(at == Rigs.DEFAULT and seen.size() == Rigs.ORDER.size(), "next() visits every rig and comes back")
	for id in Rigs.ORDER:
		var about: Dictionary = Rigs.info(id)
		_check(Rigs.valid(id) and about.title is String and about.fight is Dictionary, "rig %s is complete" % id)
		_check(about.column == "" or about.column in Rigs.COLUMNS, "rig %s column is known" % id)
	var ids := catalog.map(func(row): return row.species_id)
	for species_id in Rigs.FEEDS:
		_check(species_id in ids and Rigs.FEEDS[species_id] in Rigs.COLUMNS, "feeding column for %s" % species_id)
	for i in mini(34, catalog.size()):
		_check(Rigs.FEEDS.has(catalog[i].species_id), "row %d has a feeding column" % i)
	_check(Rigs.column_factor("bottom", "bottom") == Rigs.SAME_COLUMN and Rigs.column_factor("bottom", "mid") == Rigs.NEAR_COLUMN \
		and Rigs.column_factor("bottom", "surface") == Rigs.FAR_COLUMN and Rigs.column_factor("", "bottom") == 1.0, "column factors")

	# The default rig keeps the original draw at every place.
	for place in MapCatalog.PLACES:
		actor.species_weights = place.species
		for bait in ["worm", "shrimp", "minnow"]:
			_check(actor._species_pool(bait) == BiteModel.pool(BiteModel.odds(catalog, place.species, bait)), "default rig unchanged at %s with %s" % [place.id, bait])

	# Each rig moves odds toward the species that feed at its column.
	actor.species_weights = []
	var plain: Array = actor._species_pool("worm")
	_check(actor.set_rig("bottom") and actor.rig == "bottom", "bottom rig set while idle")
	var bottom: Array = actor._species_pool("worm")
	_check(_share(bottom, 1) > _share(plain, 1) and _share(bottom, 2) > _share(plain, 2), "bottom rig favours carp and catfish")
	_check(_share(bottom, 0) < _share(plain, 0), "bottom rig disfavours the surface minnow")
	for i in catalog.size():
		_check(i in bottom, "row %d can still bite on the bottom rig" % i)
	actor.set_rig("float_shallow")
	var shallow: Array = actor._species_pool("worm")
	_check(_share(shallow, 0) > _share(plain, 0) and _share(shallow, 1) < _share(plain, 1), "shallow float favours the minnow over carp")
	actor.set_rig("float_deep")
	var deep: Array = actor._species_pool("worm")
	_check(_share(deep, 8) > _share(plain, 8), "deep float favours the mid-water bluegill")
	_check(notices.is_empty(), "a change of rig says nothing on the water: %s" % str(notices))

	# Lure: replaces a free bait, never a bait the shop handed out.
	actor.set_rig("lure")
	_check(actor._bite_bait("worm") == "lure", "lure replaces the free bait")
	var lure: Array = BiteModel.pool(BiteModel.odds(catalog, [], "lure", Rigs.conditions("lure"), Rigs.bite_traits()))
	_check(actor._species_pool(actor._bite_bait("worm")) == lure, "lure rig draws with lure bait")
	_check(_share(lure, 12) > _share(lure, 1), "largemouth bass takes a lure more than carp")
	actor._managed_cast = true
	actor._free_bait = false
	_check(actor._bite_bait("shrimp") == "shrimp", "a shop bait stays on a lure rig")
	_check(actor._cast_rig == Rigs.DEFAULT and actor.rig == "lure", "a shop bait cast is fished on the plain float")
	_check(actor._species_pool("shrimp", actor._cast_rig) == BiteModel.pool(BiteModel.odds(catalog, [], "shrimp")), "a shop bait cast keeps no lure column")
	_check(actor._fight_data() == {"rod_tier": 2, "line_strength": float(actor._cast_loadout["line_strength"]), "line_control": 1.0}, "a shop bait cast fights like the plain float")
	actor._free_bait = true
	_check(actor._bite_bait("worm") == "lure", "a free bait in a managed cast still becomes the lure")
	_check(actor._cast_rig == "lure" and actor._fight_data().get("bait_key") == "lure", "a lure cast fights as a lure")
	actor._managed_cast = false
	actor._free_bait = false

	# Fight data: the default rig sends exactly the original data.
	actor.set_rig("float")
	actor._cast_rig = "float"
	_check(actor._fight_data() == {"rod_tier": 2, "line_strength": float(actor._cast_loadout["line_strength"]), "line_control": 1.0}, "default rig fight data unchanged")
	var model = FightModelScript.new()
	var depths := {}
	for id in ["float", "float_shallow", "bottom", "lure"]:
		actor.rig = id
		actor._cast_rig = id
		var state := {"fish": catalog[1], "distance": 30.0, "slack": 0.0, "tension": 37.0, "stamina": 100.0, "fish_depth": .8, "bait_depth": .65}
		var after: Dictionary = model.update_fight_state(state, {"time": 1.0, "reeling": false, "rod_aim": 0.0, "rod_pitch": 0.0}, actor._fight_data(), 0.1)
		depths[id] = float(after.bait_depth)
	_check(is_equal_approx(depths["float"], 0.5), "default float bait depth is the old 0.5")
	_check(depths["float_shallow"] < depths["float"], "shallow float sits higher")
	_check(depths["bottom"] > depths["float"], "bottom rig sits lower")
	_check(depths["lure"] > 0.65, "an unreeled lure sinks")

	# Draw: a condition that zeroes everything falls back to place and bait.
	actor.rig = Rigs.DEFAULT
	actor._cast_rig = Rigs.DEFAULT
	actor.species_weights = [1]
	actor.bite_conditions = {"weather": "storm"}
	actor._bite_traits = {catalog[0].species_id: {"weather": {"storm": 0}}}
	_check(actor._species_pool("worm").is_empty(), "a zero factor can empty the pool")
	_check(actor._draw_species("worm") == 0, "an empty pool falls back to place and bait")
	actor.species_weights = [0]
	_check(actor._draw_species("worm") == -1, "a place with no species gives no draw")
	actor.bite_conditions = {}
	actor._bite_traits = Rigs.bite_traits()
	actor.species_weights = []

	# Z on the fishing screen opens the tackle page on the rig cell and never
	# changes the rig itself; elsewhere it does nothing.
	var host_script := GDScript.new()
	host_script.source_code = "extends Node\nvar screen := 'play'\nvar opened: Array = []\nfunc open_gear(part: StringName = &\"\") -> bool:\n\topened.append(part)\n\treturn true\n"
	host_script.reload()
	var host: Node = host_script.new()
	root.add_child(host)
	host.add_child(actor)
	actor.phase = "idle"
	actor.rig = Rigs.DEFAULT
	actor._unhandled_input(_key(KEY_Z))
	_check(actor.rig == Rigs.DEFAULT and host.get("opened") == [&"rig"], "Z opens the tackle page on the rig cell without changing the rig")
	host.set("screen", "bag")
	actor._unhandled_input(_key(KEY_Z))
	_check(host.get("opened").size() == 1, "Z does nothing off the fishing screen")
	host.set("screen", "play")
	actor.phase = "wait"
	actor._unhandled_input(_key(KEY_Z))
	_check(actor.rig == Rigs.DEFAULT and host.get("opened").size() == 2, "Z opens the page to look only with a line in the water")
	actor.phase = "charge"
	actor._unhandled_input(_key(KEY_Z))
	_check(host.get("opened").size() == 2, "Z opens nothing during a cast, a fight or a retrieve")
	actor.phase = "idle"
	var ctrl := _key(KEY_Z)
	ctrl.ctrl_pressed = true
	actor._unhandled_input(ctrl)
	_check(host.get("opened").size() == 2, "Ctrl+Z is left alone")
	actor._unhandled_input(_key(KEY_B))
	_check(host.get("opened").size() == 2, "other keys are left alone")
	actor._unhandled_input(_key(KEY_K))
	_check(host.get("opened").size() == 2, "K stays free for the weather switch")
	_check(not actor.set_rig("no_such_rig"), "unknown rig refused")

	host.free()
	print("RIGS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
