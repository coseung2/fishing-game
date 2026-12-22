extends SceneTree
## CI: (?m)^BOOK_HINTS_TRIAL: [1-9]\d* checks, 0 failures$
## The book's hint for a fish not yet caught (BookHints): the places whose
## catalog weights let it bite, the first two by name and the rest counted,
## and the parts of the day Feeding says it bites best in.

const BookHints := preload("res://scripts/records/BookHints.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

var checks := 0
var _catalog: Array = []
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BOOK_HINTS_FAIL: ", description)


func load_catalog() -> Array:
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string("res://catalog.json")) != OK:
		return []
	return parser.data if parser.data is Array else []


func row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if str(catalog[i].get("species_id", "")) == species_id:
			return i
	return -1


func nothing(_weights: Array) -> Array:
	return [0]


## A mode that keys every place by species id, with one stray id that isn't in
## the catalog and must not thin out the real fish's share.
func by_species_id(weights: Array) -> Dictionary:
	var out := {"not_a_fish": 100}
	for i in mini(weights.size(), _catalog.size()):
		if float(weights[i]) > 0.0:
			out[str(_catalog[i].species_id)] = weights[i]
	return out


func run() -> void:
	var catalog := load_catalog()
	check(catalog.size() == 160, "the catalog loads")

	var carp := row_of(catalog, "crucian_carp")
	check(", ".join(BookHints.places_for(catalog, carp)) == "후지산 호숫가, 솔개 강굽이, 산빛 저수지", "crucian carp bites at three places, likeliest first: %s" % str(BookHints.places_for(catalog, carp)))
	check(BookHints.line(catalog, carp) == "장소 후지산 호숫가, 솔개 강굽이 외 1곳  시간 새벽, 저녁", "the carp line: %s" % BookHints.line(catalog, carp))
	var common_carp := row_of(catalog, "mid_latitude_carp")
	check(BookHints.line(catalog, common_carp) == "장소 후지산 호숫가, 솔개 강굽이 외 2곳  시간 새벽, 저녁", "the common carp leads with Fuji, where it is a fifth of the draw: %s" % BookHints.line(catalog, common_carp))
	var catfish := row_of(catalog, "mid_latitude_catfish")
	check(BookHints.line(catalog, catfish) == "장소 카심부 여울, 솔개 강굽이 외 1곳  시간 새벽, 저녁, 밤", "the catfish leads with the riffle, where it is the only fish: %s" % BookHints.line(catalog, catfish))
	var bluegill := row_of(catalog, "bluegill")
	check(BookHints.places_for(catalog, bluegill).size() > 1 and BookHints.places_for(catalog, bluegill)[0] == "후지산 호숫가", "the bluegill leads with Fuji: %s" % str(BookHints.places_for(catalog, bluegill)))
	var bingeo := row_of(catalog, "bingeo")
	check(", ".join(BookHints.places_for(catalog, bingeo)) == "후지산 호숫가, 산빛 저수지", "the smelt leads with Fuji: %s" % str(BookHints.places_for(catalog, bingeo)))
	check(is_equal_approx(BookHints.chance_at([1, 0, 3], catalog[2], 2), 0.75) and BookHints.chance_at([1, 0, 3], catalog[1], 1) == 0.0 and BookHints.chance_at([], catalog[0], 0) == 1.0, "a place's chance is the row's weight over the place's total")
	_catalog = catalog
	check(BookHints.places_for(catalog, carp, Callable(self, "by_species_id")) == BookHints.places_for(catalog, carp), "a mode keyed by species id names the same places in the same order: %s" % str(BookHints.places_for(catalog, carp, Callable(self, "by_species_id"))))
	var by_id := {str(catalog[2].species_id): 1, str(catalog[1].species_id): 3, "not_a_fish": 4}
	check(is_equal_approx(BookHints.chance_at(by_id, catalog[2], 2, catalog), 0.25) and is_equal_approx(BookHints.chance_at(by_id, catalog[2], 2), 0.125), "a table by species id counts only the catalog's fish when given the catalog")
	var made_up := [
		{"title": "물 A", "species": {str(catalog[2].species_id): 1, str(catalog[1].species_id): 1}},
		{"title": "물 B", "species": [0, 1, 3]},
		{"title": "물 C", "species": 5},
		{"title": "물 D", "species": {}},
		{"title": "물 E"},
		{"species": [0, 1, 3]},
		{"title": "", "species": [0, 1, 3]},
		{"title": null, "species": [0, 1, 3]},
		{"title": 7, "species": [0, 1, 3]},
		"물 F",
		7,
	]
	check(", ".join(BookHints.rank_places(made_up, catalog, 2)) == "물 B, 물 A", "a place may keep its table by species id, and a place with no table, no name or no place at all is left out: %s" % str(BookHints.rank_places(made_up, catalog, 2)))
	var shiri := row_of(catalog, "shiri")
	check(BookHints.line(catalog, shiri) == "장소 물안개 계곡, 산빛 저수지  시간 낮", "a small day fish bites best in the day: %s" % BookHints.line(catalog, shiri))
	var minnow := row_of(catalog, "mid_latitude_minnow")
	check(BookHints.line(catalog, minnow) == "장소 산빛 저수지  시간 낮", "one place needs no count: %s" % BookHints.line(catalog, minnow))

	var plain := -1
	for i in catalog.size():
		if Feeding.group_of(str(catalog[i].get("species_id", ""))).is_empty():
			plain = i
			break
	check(plain >= 0 and BookHints.best_times(str(catalog[plain].species_id)).is_empty() and not BookHints.line(catalog, plain).contains("시간 "), "a fish with the usual odds all day gets no time")
	check(BookHints.best_times("").is_empty() and BookHints.best_times("not_a_fish").is_empty(), "an unknown fish gets no time")

	check(BookHints.feeds_strongly("crucian_carp") and not BookHints.feeds_strongly("shiri") and not BookHints.feeds_strongly("not_a_fish"), "only a real lift counts as biting strongly")
	var gamseongdom := row_of(catalog, "gamseongdom")
	check(BookHints.line(catalog, gamseongdom) == "장소 솔바람항 방파제, 제주 검은여 갯바위 외 1곳  시간 새벽, 저녁", "the longest hint: %s" % BookHints.line(catalog, gamseongdom))

	check(BookHints.best_weathers("crucian_carp") == ["흐림", "비"] and BookHints.best_weathers("shiri") == ["맑음"] and BookHints.best_weathers("not_a_fish").is_empty(),
		"the weathers it likes, by the same rule as the hours")
	check(is_equal_approx(BookHints.lift("crucian_carp", "dawn", "rain"), 2.1) and BookHints.lift("not_a_fish", "dawn", "rain") < 0.0, "how good this moment is")
	check(catalog.all(func(row): return not BookHints.rig_for(str(row.species_id)).is_empty()) and BookHints.rig_for("crucian_carp") == {"layer": "바닥", "title": "바닥 채비"},
		"every fish has its depth and the rig that reaches it")

	var everywhere := true
	var counted := true
	var ordered := true
	for i in catalog.size():
		var places := BookHints.places_for(catalog, i)
		if places.is_empty():
			everywhere = false
		var last := INF
		for title in places:
			for place in MapCatalog.PLACES:
				if str(place.title) == title:
					var share := BookHints.chance_at(place.species, catalog[i], i)
					if share > last:
						ordered = false
					last = share
		for place in MapCatalog.PLACES:
			var bites := BiteModel.place_share(place.species, catalog[i], i) > 0.0
			if bites != places.has(str(place.title)):
				counted = false
		var said := BookHints.line(catalog, i)
		if places.size() > BookHints.SHOWN_PLACES and not said.contains("외 %d곳" % (places.size() - BookHints.SHOWN_PLACES)):
			counted = false
	check(everywhere, "every fish in the catalog bites somewhere the game can go")
	check(counted, "every line names exactly the places whose weights let the fish bite")
	check(ordered, "every line names first the places where the fish is the biggest part of the draw")

	check(BookHints.places_for(catalog, carp, Callable(self, "nothing")).is_empty() and BookHints.line(catalog, carp, Callable(self, "nothing")) == "", "a fish that can't bite anywhere in this mode gets no hint")
	check(BookHints.places_for(catalog, -1).is_empty() and BookHints.places_for(catalog, catalog.size()).is_empty(), "rows outside the catalog get no places")
	print("BOOK_HINTS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
