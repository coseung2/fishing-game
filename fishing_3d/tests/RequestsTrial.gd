extends SceneTree
## CI: (?m)^REQUESTS_TRIAL: [1-9]\d* checks, 0 failures$
## Requests are read from the catch log: each names a fish that lives where it
## asks, a condition the game can give, and is done once the log shows it.
## Done requests stay done after the log is read again, and the news after a
## catch names only the requests that catch finished. The log lives in a fresh
## user:// folder that the test removes.
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const LogPanel := preload("res://scripts/records/CatchLogPanel.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const HomeWater := preload("res://scripts/records/HomeWater.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("REQUESTS_FAIL: %s" % name)


func _lives_at(catalog: Array, place: String, row: int) -> bool:
	var at := MapCatalog.find(place)
	return not at.is_empty() and BiteModel.place_share(at.species, catalog[row], row) > 0.0


## True when the spot raises bites in the kind of water a fish feeds in
## (Spots.BY_COLUMN), whatever rig is cast. A place's way of fishing
## (Styles) needs a matching rig too, so it does not count here.
func _column_suits(column: String, spot: String) -> bool:
	return Spots.BY_COLUMN.has(column) and float(Spots.BY_COLUMN[column].get(spot, 0.0)) > 1.0


func _run() -> void:
	var actor: Node = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog

	# Every request can be done in the game as it is.
	var ids := {}
	for request in Requests.LIST:
		var id := str(request.get("id", ""))
		_check(CatchLog.is_word(id) and not ids.has(id), "request ids are distinct words: %s" % id)
		ids[id] = true
		_check(not str(request.get("title", "")).is_empty(), "%s has a title" % id)
		var asks := 0
		for key in ["place", "field", "size"]:
			if request.has(key):
				asks += 1
		_check(asks <= 1 and request.has("field") == request.has("value"), "%s asks one condition at most" % id)
		if request.has("kinds"):
			_check(not request.has("species") and int(request.kinds) > 0 and int(request.kinds) <= catalog.size(), "%s counts kinds the catalog has" % id)
			continue
		if request.has("home"):
			_check(not request.has("species") and HomeWater.new().get(request.home) is int and int(request.count) in range(1, HomeWater.MOST + 1), "%s asks what the household counts" % id)
			_check(Requests.hint(catalog, request).is_empty(), "%s is its own hint" % id)
			continue
		var row := CatchLog.catalog_row(catalog, str(request.get("species", "")))
		_check(row >= 0, "%s names a fish of the catalog" % id)
		if row < 0:
			continue
		var anywhere := false
		for place in MapCatalog.ids():
			anywhere = anywhere or _lives_at(catalog, place, row)
		_check(anywhere, "%s names a fish that bites somewhere" % id)
		if request.has("place"):
			_check(_lives_at(catalog, str(request.place), row), "%s names a fish that bites at its place" % id)
		if request.has("field"):
			match str(request.field):
				"rig":
					_check(Rigs.valid(str(request.value)), "%s names a rig" % id)
				"spot":
					var spotted := false
					for place in Spots.PLACES:
						spotted = spotted or _lives_at(catalog, place, row)
					_check(Spots.SPOTS.has(str(request.value)) and spotted, "%s names a spot where the fish bites" % id)
					_check(_column_suits(str(Rigs.FEEDS.get(str(request.species), "")), str(request.value)), "%s names a spot that suits its fish" % id)
				"tide":
					var tidal := false
					for place in Tides.PLACES:
						tidal = tidal or _lives_at(catalog, place, row)
					_check(Tides.WORDS.has(str(request.value)) and tidal, "%s names a tide at a sea place where the fish bites" % id)
					var tide_table: Dictionary = Tides.bite_traits().get(str(request.species), {}).get("tide", {})
					_check(float(tide_table.get(str(request.value), 0.0)) > 1.0, "%s names a tide its fish bites better on" % id)
				"time":
					var time_table: Dictionary = Feeding.bite_traits().get(str(request.species), {}).get("time", {})
					_check(GameClock.WORDS.has(str(request.value)) and float(time_table.get(str(request.value), 0.0)) > 1.0, "%s names a part of the day its fish bites better in" % id)
				"weather":
					var rained := false
					for place in MapCatalog.ids():
						rained = rained or (_lives_at(catalog, place, row) and Weathers.possible(place, str(request.value)))
					var weather_table: Dictionary = Feeding.bite_traits().get(str(request.species), {}).get("weather", {})
					_check(rained and float(weather_table.get(str(request.value), 0.0)) > 1.0, "%s names a weather its fish meets and bites better in" % id)
				_:
					_check(str(request.field) in CatchLog.FIELDS, "%s names a logged condition" % id)
		if not request.has("place"):
			var where := Requests.hint(catalog, request)
			_check(not where.is_empty() and (where.split(", ").size() <= Requests.HINT_PLACES or (request.get("field", "") == "tide" and where.ends_with("출조"))), "%s says where its fish bites: %s" % [id, where])
		if request.has("size"):
			_check(SizeClass.KEYS.find(str(request.size)) >= SizeClass.KEYS.find(Requests.MIN_SIZE_KEY) and Requests.size_cm(catalog, request) > 0.0, "%s names a size the fish reaches" % id)

	var folder := "user://requests-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(CatchLog.FILE)
	var book := CatchLog.new(path)

	# An empty log.
	_check(Requests.done_ids(book, catalog).is_empty(), "nothing is done on an empty log")
	var empty_lines := Requests.lines(book, catalog)
	_check(empty_lines.size() == Requests.LIST.size() and empty_lines[1] == "물고기 5종 낚기 (0/5종)", "an empty log lists every request: %s" % str(empty_lines))
	_check(empty_lines[0] == "붕어 한 마리 낚기 (후지산 호숫가, 솔개 강굽이)", "a request not done says where its fish bites best: %s" % empty_lines[0])
	_check(Requests.hint(catalog, Requests.find("goby_flood")) == "노을 갯골 낮, 저녁, 밤 출조", "a tide request names the outings that start on its tide: %s" % Requests.hint(catalog, Requests.find("goby_flood")))
	_check(Requests.hint(catalog, {"species": "mid_latitude_catfish"}) == "카심부 여울, 솔개 강굽이", "a hint names the likeliest places first: %s" % Requests.hint(catalog, {"species": "mid_latitude_catfish"}))
	# At night the catfish wakes and most reservoir fish don't, so the
	# reservoir comes into the first two, a close call (0.0709 to the bend's
	# 0.0694); the check asks only that it is there.
	var night_hint := Requests.hint(catalog, Requests.find("catfish_night"))
	_check(night_hint.begins_with("카심부 여울, ") and "산빛 저수지" in night_hint.split(", "), "a time request ranks places under its own time: %s" % night_hint)
	# Fog never comes to the Casimbu riffle, so a fog request leaves it out. No
	# two places change over in the rain as the tables are, so the rain is made to
	# put the sunfish off for a moment: then the bayou, full of them, overtakes
	# the bend for a carp, and only for a request that asks for rain.
	var carp_in_rain := {"species": "mid_latitude_carp", "field": "weather", "value": "rain"}
	_check(Requests.hint(catalog, carp_in_rain) == "후지산 호숫가, 솔개 강굽이" and Requests.hint(catalog, {"species": "mid_latitude_carp"}) == "후지산 호숫가, 솔개 강굽이", "a carp is likeliest at Fuji and the bend: %s" % Requests.hint(catalog, carp_in_rain))
	var kept := {}
	for sunfish in ["bluegill", "redear_sunfish", "warmouth"]:
		var skies: Dictionary = Requests.condition_traits()[sunfish].weather
		kept[sunfish] = skies.rain
		skies.rain = .01
	var rain_hint := Requests.hint(catalog, carp_in_rain)
	_check(rain_hint == "후지산 호숫가, 낙우송 호수" and Requests.hint(catalog, {"species": "mid_latitude_carp"}) == "후지산 호숫가, 솔개 강굽이", "a weather request ranks places under its own weather: %s" % rain_hint)
	for sunfish: String in kept: Requests.condition_traits()[sunfish].weather.rain = kept[sunfish]
	var fog_hint := Requests.hint(catalog, {"species": "mid_latitude_catfish", "field": "weather", "value": "fog"})
	_check(not Weathers.possible("casimbu_riffle", "fog") and fog_hint == "솔개 강굽이, 산빛 저수지", "a weather request names only places where that weather comes: %s" % fog_hint)
	_check(Requests.condition_traits() == Requests.condition_traits() and Requests.condition_traits().has("munjeolmangduk") and Requests.condition_traits().mid_latitude_catfish.has("weather"), "the condition tables hold time, weather and tide")
	_check(Requests.hint(catalog, Requests.find("nuchi_dawn")) == "솔개 강굽이, 산빛 저수지", "the dawn nuchi hint names its river and the reservoir: %s" % Requests.hint(catalog, Requests.find("nuchi_dawn")))
	_check(Requests.hint(catalog, {"species": "mid_latitude_catfish", "field": "rig", "value": "bottom"}) == "카심부 여울, 솔개 강굽이", "a rig request ranks the plain draw: %s" % Requests.hint(catalog, {"species": "mid_latitude_catfish", "field": "rig", "value": "bottom"}))
	_check(Requests.hint(catalog, Requests.find("shiri_mist")).is_empty() and Requests.hint(catalog, Requests.find("kinds_5")).is_empty() and Requests.hint(catalog, {"species": "nowhere"}).is_empty(), "place, kinds and unknown requests have no hint")
	_check(empty_lines[2] == "물안개 계곡에서 쉬리 낚기", "a place request is its own hint")
	var page := LogPanel.new()
	page.show_requests(book, catalog)
	# Every hint shows on an empty log, so its page is the tallest: laid out on
	# the 1280 x 720 screen it stays under the strip and above the lower edge.
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 720)
	root.add_child(screen)
	screen.add_child(page)
	page.say_foot("2 / 9 쪽   좌우 방향키나 PageUp/PageDown으로 쪽 넘기기   Esc나 Enter로 닫기")
	page.show()
	for i in 4:
		await process_frame
	var pane: Rect2 = page.body.find_children("*", "PanelContainer", true, false)[0].get_global_rect()
	_check(pane.position.y >= LogPanel.STRIP and pane.end.y <= 720.0 - 26.0 and pane.size.x >= 820.0, "the requests page fits its screen: %s" % pane)
	# What the frame does not hold slides into it, down to the last request.
	var frame: Rect2 = page._slide.get_global_rect()
	var last: Label = page._lines.get_child(page._lines.get_child_count() - 1)
	print("REQUESTS_PAGE %d lines %.0f px tall in a frame of %.0f, pane %s" % [page._lines.get_child_count(), page._lines.size.y, frame.size.y, pane])
	for i in 12: page.slide(1)
	await process_frame
	_check(frame.encloses(last.get_global_rect().grow(-1.0)), "the last request can be read: %s in %s" % [last.get_global_rect(), frame])
	for i in 12: page.slide(-1)
	await process_frame
	_check(frame.encloses((page._lines.get_child(0) as Label).get_global_rect().grow(-1.0)), "and the first again")
	var empty_page := page.shown()
	_check(empty_page[0] == "조과 일지: 의뢰 0/%d 완료" % Requests.LIST.size() and empty_page.slice(1) == empty_lines, "the requests page lists every request under its count: %s" % str(empty_page))
	var big := Requests.find("crucian_big")
	var big_cm := Requests.size_cm(catalog, big)
	_check(big_cm == snappedf(SizeClass.FROM[SizeClass.BIG] * Requests.Profile.nominal_cm_for(CatchLog.catalog_row(catalog, "crucian_carp")), .1), "the big crucian length follows the size classes")
	_check(Requests.title(catalog, big) == "붕어 대물 낚기 (%.1fcm 이상)" % big_cm, "a size request names its length")
	_check(Requests.find("nowhere").is_empty(), "an unknown request is empty")
	_check(CatchLog.catalog_row(catalog, "nowhere") == -1, "an unknown fish has no catalog row")

	# One catch at a time.
	var before := Requests.done_ids(book, catalog)
	book.add({"species": "crucian_carp", "cm": big_cm - 0.2, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"})
	_check(Requests.news(before, book, catalog) == "의뢰 완료: 붕어 한 마리 낚기", "the first crucian finishes one request")
	_check(not Requests.done(book, catalog, big), "a crucian under the big length does not count")
	before = Requests.done_ids(book, catalog)
	book.add({"species": "crucian_carp", "cm": big_cm, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"})
	_check(Requests.done(book, catalog, big) and Requests.news(before, book, catalog) == "의뢰 완료: " + Requests.title(catalog, big), "a crucian at the big length finishes the size request")
	before = Requests.done_ids(book, catalog)
	book.add({"species": "crucian_carp", "cm": 20.0, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"})
	_check(Requests.news(before, book, catalog).is_empty(), "a catch that finishes nothing has no news")
	var misspelt := {"id": "crucian_huge", "title": "붕어 낚기", "species": "crucian_carp", "size": "huge"}
	_check(Requests.size_cm(catalog, misspelt) == 0.0 and not Requests.done(book, catalog, misspelt), "an unknown size counts no catch")
	var young := {"id": "crucian_young", "title": "붕어 낚기", "species": "crucian_carp", "size": "young"}
	_check(Requests.size_cm(catalog, young) == 0.0 and not Requests.done(book, catalog, young), "a size request asks adult and up")
	_check(not _column_suits(Rigs.FEEDS.mandarin_fish, "edge") and _column_suits(Rigs.FEEDS.mandarin_fish, "dropoff"), "the mandarin fish's spot suits the water it feeds in")

	book.add({"species": "shiri", "cm": 10.0, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"})
	_check(not Requests.done(book, catalog, Requests.find("shiri_mist")), "a shiri elsewhere does not count")
	book.add({"species": "shiri", "cm": 10.0, "place": "mist_valley", "spot": "dropoff", "rig": "float", "bait": "worm"})
	_check(Requests.done(book, catalog, Requests.find("shiri_mist")), "a shiri at the mist valley counts")
	_check(not Requests.done(book, catalog, Requests.find("mandarin_dropoff")), "the dropoff counts only for its own fish")

	book.add({"species": "mid_latitude_carp", "cm": 50.0, "place": "solgae_bend", "spot": "deep", "rig": "float", "bait": "worm"})
	_check(not Requests.done(book, catalog, Requests.find("carp_bottom")), "a carp on the float does not count")
	book.add({"species": "mid_latitude_carp", "cm": 45.0, "place": "solgae_bend", "spot": "deep", "rig": "bottom", "bait": "worm"})
	_check(Requests.done(book, catalog, Requests.find("carp_bottom")), "a carp on the bottom rig counts")

	before = Requests.done_ids(book, catalog)
	_check(not ("kinds_5" in before), "three kinds are not five")
	_check(Requests.lines(book, catalog)[1] == "물고기 5종 낚기 (3/5종)", "the kinds request shows its count")
	book.add({"species": "mandarin_fish", "cm": 25.0, "place": "solgae_bend", "spot": "edge", "rig": "float_deep", "bait": "minnow"})
	_check(not Requests.done(book, catalog, Requests.find("mandarin_dropoff")), "a mandarin fish at the edge does not count")
	book.add({"species": "mandarin_fish", "cm": 24.0, "place": "solgae_bend", "spot": "dropoff", "rig": "bottom", "bait": "minnow"})
	book.add({"species": "mid_latitude_bass", "cm": 30.0, "place": "estuary_breakwater", "spot": "dropoff", "rig": "lure", "bait": "lure"})
	var news := Requests.news(before, book, catalog)
	_check(news == "의뢰 완료: 물고기 5종 낚기, 깊어지는 골에서 쏘가리 낚기, 솔바람항 방파제에서 중위도 농어 낚기", "one news line names every request just finished in list order: %s" % news)
	book.add({"species": "munjeolmangduk", "cm": 12.0, "place": "tidal_flat", "rig": "bottom", "bait": "worm", "tide": "ebb"})
	_check(not Requests.done(book, catalog, Requests.find("goby_flood")), "a goby on the ebb does not count")
	before = Requests.done_ids(book, catalog)
	book.add({"species": "munjeolmangduk", "cm": 13.0, "place": "tidal_flat", "rig": "bottom", "bait": "worm", "tide": "flood"})
	_check(Requests.done(book, catalog, Requests.find("goby_flood")) and Requests.news(before, book, catalog) == "의뢰 완료: 들물에 문절망둑 낚기", "a goby on the flood finishes the tide request")
	book.add({"species": "mid_latitude_catfish", "cm": 40.0, "place": "solgae_bend", "rig": "bottom", "bait": "worm", "time": "day", "weather": "clear"})
	_check(not Requests.done(book, catalog, Requests.find("catfish_night")), "a catfish by day does not count")
	before = Requests.done_ids(book, catalog)
	book.add({"species": "mid_latitude_catfish", "cm": 42.0, "place": "solgae_bend", "rig": "bottom", "bait": "worm", "time": "night", "weather": "clear"})
	book.add({"species": "nuchi", "cm": 35.0, "place": "solgae_bend", "rig": "bottom", "bait": "worm", "time": "day", "weather": "clear"})
	_check(not Requests.done(book, catalog, Requests.find("nuchi_dawn")), "a nuchi by day does not count")
	book.add({"species": "nuchi", "cm": 36.0, "place": "solgae_bend", "rig": "bottom", "bait": "worm", "time": "dawn", "weather": "clear"})
	_check(Requests.news(before, book, catalog) == "의뢰 완료: 밤에 중위도 메기 낚기, 새벽에 누치 낚기", "time requests finish: %s" % Requests.news(before, book, catalog))
	var shown := Requests.lines(book, catalog)
	_check(shown[0] == "완료: 붕어 한 마리 낚기" and shown[10] == "물고기 10종 낚기 (8/10종)" and shown[12] == "산빛 저수지 식구 10마리로 늘리기 (0/10마리)" and shown[13] == "후지산 호숫가에서 빙어 30마리 낚기 (0/30마리)", "the list marks done requests and counts the rest: %s" % str(shown))
	_check(Requests.done_ids(book, catalog).size() == Requests.LIST.size() - 5, "all but ten kinds, the household's two and the two lakes' own are done")
	# Those two are read from the reservoir's household beside the log.
	before = Requests.done_ids(book, catalog)
	book.home = HomeWater.new()
	book.home.met = 1
	book.home.most = 9
	_check(Requests.news(before, book, catalog) == "의뢰 완료: 산빛에서 놓아준 물고기 다시 만나기" and Requests.lines(book, catalog)[12] == "산빛 저수지 식구 10마리로 늘리기 (9/10마리)", "a fish met again finishes one, and the household is counted")
	book.home = null

	# Read again from the file, the same requests are done.
	var again := CatchLog.new(path)
	_check(Requests.done_ids(again, catalog) == Requests.done_ids(book, catalog), "done requests stay done when the log is read again")

	page.show_requests(book, catalog)
	var full_page := page.shown()
	_check(full_page[0] == "조과 일지: 의뢰 %d/%d 완료" % [Requests.LIST.size() - 5, Requests.LIST.size()] and full_page.slice(1) == Requests.lines(book, catalog), "the requests page counts the done ones: %s" % full_page[0])
	page.free()
	actor.free()
	var dir := DirAccess.open(folder)
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(folder)
	_check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	print("REQUESTS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
