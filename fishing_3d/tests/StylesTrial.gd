extends SceneTree
## CI: (?m)^STYLES_TRIAL: [1-9]\d* checks, 0 failures$
## Places are fished their own way: the right rig in the right kind of water
## makes that place's fish bite more readily, open water and shallows keep the
## draw they had, and the lodge's page lists how each place is fished, by the
## hour.
## No scene, map, weather node, shop wallet or save file is opened.
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")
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
		push_error("STYLES_FAIL: " + name)


func _share(pool: Array, row: int) -> float:
	return float(pool.count(row)) / float(maxi(pool.size(), 1))


func _row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i].species_id == species_id:
			return i
	return -1


## A rig that puts the bait at `column`, not the lure.
func _rig_for(column: String) -> String:
	for id in Rigs.ORDER:
		if Rigs.info(id).column == column and Rigs.info(id).bait == "":
			return id
	return ""


func _run() -> void:
	var actor = load("res://Angling.gd").new()
	actor.notice.connect(func(text): notices.append(text))
	var catalog: Array = actor.catalog

	# Every place that reads spots has a way of fishing, and only those do.
	var styled_places: Array = Styles.STYLES.keys()
	styled_places.sort()
	var spot_places: Array = Spots.PLACES.duplicate()
	spot_places.sort()
	_check(styled_places == spot_places, "ways of fishing are exactly the places that read spots")
	for id in styled_places:
		_check(MapCatalog.index_of(id) >= 0, "%s is a real place" % id)
	_check(Styles.has_style("sanbit_reservoir"), "Sanbit has its way of fishing")

	# The rules name real fish of their own place, real rigs and named water.
	for place in Styles.STYLES:
		var style: Dictionary = Styles.STYLES[place]
		var weights: Array = MapCatalog.find(place).species
		_check(String(style.title) != "" and String(style.tip) != "", "%s has a title and a tip" % place)
		_check(not style.rules.is_empty(), "%s has at least one rule" % place)
		for rule in style.rules:
			_check(String(rule.hint) != "", "%s rule has words to tell" % place)
			var columns_ok: bool = not rule.columns.is_empty()
			for column in rule.columns:
				columns_ok = columns_ok and column in Rigs.COLUMNS and _rig_for(column) != ""
			_check(columns_ok, "%s rule reaches real columns" % place)
			var spots_ok: bool = not rule.spots.is_empty()
			for spot in rule.spots:
				spots_ok = spots_ok and Spots.SPOTS.has(spot) and spot != Spots.OPEN and spot != "shallows"
			_check(spots_ok, "%s rule names water a rig can reach" % place)
			for species_id in rule.species:
				var row := _row_of(catalog, species_id)
				_check(row >= 0 and row < weights.size() and float(weights[row]) > 0.0, "%s rule names %s, which lives there" % [place, species_id])
				_check(float(rule.species[species_id]) > 1.0, "%s rule raises %s" % [place, species_id])

	# The condition BiteModel reads.
	_check(Styles.condition("sanbit_reservoir", {"spot": "deep", "column": "bottom"}) == "sanbit_reservoir|bottom|deep|day", "Sanbit's way names place, column, spot and day by default")
	_check(Styles.condition("cypress_bayou", {"column": "bottom"}) == "", "no condition without a spot")
	_check(Styles.condition("cypress_bayou", {"spot": "deep", "column": "bottom"}) == "cypress_bayou|bottom|deep|day", "place, column, spot and day together")
	_check(Styles.condition("cypress_bayou", {"spot": "deep", "time": "night"}) == "cypress_bayou||deep|night", "the plain float has no column and keeps the hour")
	var traits := Styles.bite_traits()
	for cat in ["channel_catfish", "blue_catfish", "flathead_catfish"]:
		_check(is_equal_approx(float(traits[cat].style["cypress_bayou|bottom|deep|day"]), 2.2), "%s on the bottom among Cypress roots" % cat)
	_check(not traits.channel_catfish.style.has("cypress_bayou||deep|day"), "the plain float is not the Cypress way")
	_check(not traits.mid_latitude_catfish.style.has("cypress_bayou|bottom|deep|day"), "the old stand-in catfish no longer fishes the Cypress way")
	var merged := Spots.merge_traits(Spots.merge_traits(Spots.merge_traits(Spots.merge_traits(Rigs.bite_traits(), Spots.bite_traits()), traits), Feeding.bite_traits()), Tides.bite_traits())
	_check(actor._bite_traits == merged, "the angler weighs rigs, spots, each place's way, feeding times and the tide together")

	# The draw: the place's way raises its fish, and nothing else changes.
	for place in Styles.STYLES:
		var weights: Array = MapCatalog.find(place).species
		actor.species_weights = weights
		var listed := 0
		for w in weights:
			if float(w) > 0.0:
				listed += 1
		for rule in Styles.STYLES[place].rules:
			var when := str(rule.get("times", ["day"])[0])
			actor.bite_conditions["time"] = when
			var rig := _rig_for(rule.columns[0])
			actor.set_rig(rig)
			actor.spot_conditions = {"spot": rule.spots[0]}
			actor._spot_place = ""
			var plain: Array = actor._species_pool("worm")
			actor._spot_place = place
			var styled: Array = actor._species_pool("worm")
			for species_id in rule.species:
				var row := _row_of(catalog, species_id)
				if listed > 1:
					_check(_share(styled, row) > _share(plain, row), "%s: %s bites more readily on %s in %s at %s" % [place, species_id, rig, rule.spots[0], when])
				else:
					_check(styled.has(row) and _share(styled, row) == 1.0, "%s: its one fish still bites" % place)
			actor.spot_conditions = {}
			actor._spot_place = place
			var open_styled: Array = actor._species_pool("worm")
			actor._spot_place = ""
			_check(open_styled == actor._species_pool("worm"), "%s: open water keeps its draw" % place)
			actor.spot_conditions = {"spot": "shallows"}
			actor._spot_place = place
			var shallow_styled: Array = actor._species_pool("worm")
			actor._spot_place = ""
			_check(shallow_styled == actor._species_pool("worm"), "%s: shallows keep their draw" % place)
		# Another rig in the same water is not the place's way.
		var first: Dictionary = Styles.STYLES[place].rules[0]
		var first_time := str(first.get("times", ["day"])[0])
		var off_rig := ""
		for id in Rigs.ORDER:
			if Styles.fit(place, Rigs.info(id).column, first.spots[0], first_time).is_empty():
				off_rig = id
				break
		actor.bite_conditions["time"] = first_time
		actor.set_rig(off_rig)
		actor.spot_conditions = {"spot": first.spots[0]}
		actor._spot_place = place
		var off_styled: Array = actor._species_pool("worm")
		actor._spot_place = ""
		_check(off_styled == actor._species_pool("worm"), "%s: %s there is fished as anywhere" % [place, off_rig])
	actor.bite_conditions.erase("time")
	actor.set_rig(Rigs.DEFAULT)

	# Open water at Sanbit draws as anywhere.
	actor.species_weights = []
	actor._spot_place = "sanbit_reservoir"
	actor.spot_conditions = {}
	_check(actor._species_pool("worm") == BiteModel.pool(BiteModel.odds(catalog, [], "worm")), "open water at Sanbit keeps the plain draw")
	actor.set_rig("bottom")
	_check(actor._species_pool("worm") == BiteModel.pool(BiteModel.odds(catalog, [], "worm", Rigs.conditions("bottom"), merged)), "Sanbit rigs count as before")
	actor.set_rig(Rigs.DEFAULT)

	# What the lodge lists: the way of the place, then every kind of water its
	# rules name, each with what bites there at this hour and at no other.
	for place in Styles.STYLES:
		var style: Dictionary = Styles.STYLES[place]
		for time in Styles.PERIODS:
			var listed: Array = Styles.rows(place, time)
			_check(listed[0] == {"title": style.title, "text": style.tip}, "%s at %s starts with its way" % [place, time])
			for rule in style.rules:
				for spot in rule.spots:
					var about: Array = listed.filter(func(row): return row.title == Spots.SPOTS[spot].title)
					_check(about.size() == 1 and String(about[0].text).begins_with(Spots.SPOTS[spot].hint), "%s lists %s once, with its words" % [place, spot])
					# Another rule may say the same words for the same water.
					var said: bool = style.rules.any(func(other): return other.hint == rule.hint and spot in other.spots and (not other.has("times") or time in other.times))
					_check(String(about[0].text).contains(rule.hint) == said, "%s at %s: %s in %s" % [place, time, rule.hint, spot])
	_check(Styles.rows("nowhere", "day").is_empty(), "a place without a way lists nothing")
	_check(notices.is_empty(), "nothing of it is told on the water: %s" % str(notices))

	actor.free()
	print("STYLES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
