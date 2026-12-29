extends "res://tools/CheckedTree.gd"
## CI: (?m)^CATCH_LOG_VIEW_TRIAL: [1-9]\d* checks, 0 failures$
## The catch log page speaks of places, spots, rigs and baits by their names,
## lists fish with records in catalog order, and shows one fish's records and
## the conditions learned for it. Its log lives in a fresh user:// folder
## that the test removes.
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const View := preload("res://scripts/records/CatchLogView.gd")
const LogPanel := preload("res://scripts/records/CatchLogPanel.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CATCH_LOG_VIEW_FAIL: %s" % name)


func _row(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i] is Dictionary and str(catalog[i].get("species_id", "")) == species_id:
			return i
	return -1


func _run() -> void:
	var actor: Node = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog
	var folder := "user://catch-log-view-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var book := CatchLog.new(folder.path_join(CatchLog.FILE))

	# Words for conditions.
	_check(View.word("place", "sanbit_reservoir") == "산빛 저수지" and View.word("place", "nowhere") == "nowhere", "places by their names")
	_check(View.word("spot", "dropoff") == "깊어지는 골" and View.word("spot", "open") == "탁 트인 물", "spots by their names")
	_check(View.word("rig", "bottom") == "바닥 채비" and View.word("rig", "lure") == "루어" and View.word("rig", "net") == "net", "rigs by their names")
	_check(View.word("bait", "worm") == "지렁이" and View.word("bait", "minnow") == "작은 물고기" and View.word("bait", "corn") == "옥수수" and View.word("bait", "bread") == "bread", "baits by their names")
	_check(View.word("time", "dusk") == "저녁" and View.word("weather", "rain") == "비" and View.word("time", "noon") == "noon", "parts of the day and weather by their names")
	_check(View.word("tide", "flood") == "들물" and View.word("tide", "ebb") == "날물" and View.word("tide", "slack") == "slack", "tides by their names")
	_check(View.word("weather", "mist") == "mist", "conditions without words keep their ids")

	# An empty log.
	_check(View.summary(book, catalog) == PackedStringArray([View.EMPTY]), "an empty log says so")
	var blank := LogPanel.new()
	blank.show_list(book, catalog)
	_check(blank.shown() == PackedStringArray([LogPanel.TITLE, View.EMPTY]), "an empty page has a plain title")
	blank.free()
	_check(View.records(book, catalog, "crucian_carp") == PackedStringArray([View.UNCAUGHT]) and View.learned(book, "crucian_carp").is_empty(), "an uncaught fish says so")

	var carp := _row(catalog, "crucian_carp")
	var big := _row(catalog, "mid_latitude_carp")
	_check(carp >= 0 and big >= 0, "the catalog has both carp")
	var carp_name := str(catalog[carp].name)
	var big_name := str(catalog[big].name)
	book.add({"species": "mid_latitude_carp", "cm": 41.5, "place": "solgae_bend", "spot": "deep", "rig": "bottom", "bait": "worm", "time": "dawn", "weather": "fog"})
	book.add({"species": "crucian_carp", "cm": 22.0, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"})
	book.add({"species": "crucian_carp", "cm": 18.5, "place": "solgae_bend", "spot": "edge", "rig": "float_shallow", "bait": "shrimp"})
	var fish := book.species()
	fish.sort()
	_check(fish == ["crucian_carp", "mid_latitude_carp"], "both fish have records")
	_check(book.places_for("crucian_carp") == {"sanbit_reservoir": 22.0, "solgae_bend": 18.5} and book.places_for("trout").is_empty(), "the best of a fish at each place")

	# The list, in catalog order.
	var first := mini(carp, big)
	var listed := View.summary(book, catalog)
	_check(listed.size() == 2, "two fish are listed")
	var carp_line := "%s (최고 22.0cm, 알아낸 조건 7가지)" % carp_name
	var big_line := "%s (최고 41.5cm, 알아낸 조건 6가지)" % big_name
	_check(listed == (PackedStringArray([carp_line, big_line]) if first == carp else PackedStringArray([big_line, carp_line])), "the list follows the catalog: %s" % str(listed))

	# One fish.
	_check(View.records(book, catalog, "crucian_carp") == PackedStringArray(["개인 최고 22.0cm (산빛 저수지)", "산빛 저수지 22.0cm", "솔개 강굽이 18.5cm"]), "a fish's records, longest place first")
	_check(View.records(book, catalog, "mid_latitude_carp") == PackedStringArray(["개인 최고 41.5cm (솔개 강굽이)"]), "a fish from one place has one line")
	_check(View.learned(book, "mid_latitude_carp") == PackedStringArray(["장소: 솔개 강굽이", "자리: 깊은 곳", "채비: 바닥 채비", "미끼: 지렁이", "시간: 새벽", "날씨: 안개"]), "time and weather are learned in words: %s" % str(View.learned(book, "mid_latitude_carp")))
	_check(View.learned(book, "crucian_carp") == PackedStringArray(["장소: 산빛 저수지, 솔개 강굽이", "자리: 물가 가장자리", "채비: 기본 찌 채비, 얕은 찌 채비", "미끼: 지렁이, 새우"]), "a fish's learned conditions in words: %s" % str(View.learned(book, "crucian_carp")))

	# The page.
	var page := LogPanel.new()
	page.show_list(book, catalog)
	_check(page.shown()[0] == "조과 일지: 2종, 총 3마리" and page.shown().slice(1) == listed, "the page lists the fish")
	page.show_fish(book, catalog, "crucian_carp", carp_name)
	var expected := PackedStringArray(["조과 일지: %s" % carp_name])
	expected.append_array(View.records(book, catalog, "crucian_carp"))
	expected.append("알아낸 조건")
	expected.append_array(View.learned(book, "crucian_carp"))
	_check(page.shown() == expected, "the page shows one fish")
	page.show_fish(book, catalog, "trout", "송어")
	_check(page.shown() == PackedStringArray(["조과 일지: 송어", View.UNCAUGHT]), "the page shows an uncaught fish without stale lines")
	page.free()
	actor.free()

	var dir := DirAccess.open(folder)
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(folder)
	_check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	print("CATCH_LOG_VIEW_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
