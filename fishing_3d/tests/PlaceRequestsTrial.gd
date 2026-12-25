extends SceneTree
## CI: (?m)^PLACE_REQUESTS_TRIAL: [1-9]\d* checks, 0 failures$
## Requests for the place reasons (A): each new request is done only by a
## catch that meets every condition written on it, at the right place, spot,
## size and hour; the requests that came before keep their old judgements;
## and a purse saved before the new requests is still read.
## A catch log and purse live in a fresh user:// folder that the trial removes.
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")

const OLD_IDS := ["crucian_first", "kinds_5", "shiri_mist", "carp_bottom", "mandarin_dropoff",
	"bass_breakwater", "crucian_big", "goby_flood", "catfish_night", "nuchi_dawn", "kinds_10",
	"home_again", "home_10", "smelt_30", "channel_night"]

var checks := 0
var failures := 0
var catalog: Array = []
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PLACE_REQUESTS_FAIL: " + name)


## The judgement Requests.done gave before conditions were combined.
func _old_done(book: CatchLog, request: Dictionary) -> bool:
	if request.has("kinds"):
		return book.species().size() >= int(request.kinds)
	if request.has("count"):
		return Requests.so_far(book, request) >= int(request.count)
	var fish := str(request.get("species", ""))
	var top := book.best(fish)
	if top.is_empty():
		return false
	if request.has("place"):
		return book.places_for(fish).has(str(request.place))
	if request.has("field"):
		return str(request.value) in book.learned(fish).get(str(request.field), [])
	if request.has("size"):
		var cm := Requests.size_cm(catalog, request)
		return cm > 0.0 and snappedf(float(top.cm), .1) >= cm
	return true


func _book(name: String) -> CatchLog:
	return CatchLog.new(folder.path_join(name + ".json"))


func _fed(book: CatchLog, entries: Array) -> CatchLog:
	for entry: Dictionary in entries:
		book.add(entry)
	return book


func _done(book: CatchLog, id: String) -> bool:
	return Requests.done(book, catalog, Requests.find(id))


func _run() -> void:
	var actor: Node = load("res://Angling.gd").new()
	catalog = actor.catalog
	folder = "user://place-requests-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)

	# The new ids are there, and every one pays.
	var pays := {"busiri_open_sea": 80, "bengedom_shallow": 60, "gamseongdom_high": 50,
		"sancheoneo_dusk": 50, "peacock_trophy": 100}
	_check(Requests.LIST.size() == OLD_IDS.size() + pays.size(), "the list holds the old fifteen and the five new requests")
	for id in OLD_IDS:
		_check(not Requests.find(id).is_empty() and Purse.REQUESTS.has(id), "the old request %s stays" % id)
	for id in pays:
		_check(not Requests.find(id).is_empty() and int(Purse.REQUESTS.get(id, 0)) == pays[id], "%s is listed and pays %d" % [id, pays[id]])
	_check(Requests.find("mandarin_dropoff").title == "솔개 강굽이 둑 밑에서 쏘가리 낚기", "the mandarin request keeps its id and asks the bend's undercut")
	_check(Purse.REQUESTS.mandarin_dropoff == 80, "the mandarin request still pays 80")

	# 1. Open sea busiri: the place is part of the catch.
	var busiri := _book("busiri")
	_fed(busiri, [{"species": "busiri", "cm": 80.0, "place": "estuary_breakwater", "rig": "lure"}])
	_check(not _done(busiri, "busiri_open_sea"), "a busiri at the breakwater does not count")
	_fed(busiri, [{"species": "busiri", "cm": 80.0, "place": "open_sea", "rig": "lure"}])
	_check(_done(busiri, "busiri_open_sea"), "a busiri in the open sea counts")

	# 2. Jeju shallow float opaleye: place and rig on the same catch.
	var opal := _book("opal")
	_fed(opal, [{"species": "bengedom", "cm": 25.0, "place": "estuary_breakwater", "rig": "float_shallow"}])
	_check(not _done(opal, "bengedom_shallow"), "a shallow-float opaleye at the breakwater does not count")
	_fed(opal, [{"species": "bengedom", "cm": 25.0, "place": "jeju_rocks", "rig": "float_deep"}])
	_check(not _done(opal, "bengedom_shallow"), "a deep-float opaleye at Jeju does not count, even after a shallow one elsewhere")
	_fed(opal, [{"species": "bengedom", "cm": 25.0, "place": "jeju_rocks", "rig": "float_shallow"}])
	_check(_done(opal, "bengedom_shallow"), "a shallow-float opaleye at Jeju counts")

	# 3. Jeju high-tide black bream: place and tide on the same catch.
	var bream := _book("bream")
	_fed(bream, [{"species": "gamseongdom", "cm": 28.0, "place": "estuary_breakwater", "tide": "high"}])
	_check(not _done(bream, "gamseongdom_high"), "a high-tide black bream at the breakwater does not count")
	_fed(bream, [{"species": "gamseongdom", "cm": 28.0, "place": "jeju_rocks", "tide": "ebb"}])
	_check(not _done(bream, "gamseongdom_high"), "an ebb-tide black bream at Jeju does not count, even after a high-tide one elsewhere")
	_fed(bream, [{"species": "gamseongdom", "cm": 28.0, "place": "jeju_rocks", "tide": "high"}])
	_check(_done(bream, "gamseongdom_high"), "a high-tide black bream at Jeju counts")

	# 4. Mist valley dusk masu salmon: place and hour on the same catch.
	var trout := _book("trout")
	_fed(trout, [{"species": "sancheoneo", "cm": 22.0, "place": "solgae_bend", "time": "dusk"}])
	_check(not _done(trout, "sancheoneo_dusk"), "a dusk masu at the bend does not count")
	_fed(trout, [{"species": "sancheoneo", "cm": 22.0, "place": "mist_valley", "time": "day"}])
	_check(not _done(trout, "sancheoneo_dusk"), "a daytime masu at the mist valley does not count, even after a dusk one elsewhere")
	_fed(trout, [{"species": "sancheoneo", "cm": 22.0, "place": "mist_valley", "time": "dusk"}])
	_check(_done(trout, "sancheoneo_dusk"), "a dusk masu at the mist valley counts")

	# 5. Solgae bend undercut mandarin fish: place and spot on the same catch.
	var mandarin := _book("mandarin")
	_fed(mandarin, [{"species": "mandarin_fish", "cm": 24.0, "place": "mist_valley", "spot": "undercut"}])
	_check(not _done(mandarin, "mandarin_dropoff"), "an undercut mandarin at another place does not count")
	_fed(mandarin, [{"species": "mandarin_fish", "cm": 24.0, "place": "solgae_bend", "spot": "dropoff"}])
	_check(not _done(mandarin, "mandarin_dropoff"), "a dropoff mandarin at the bend does not count, even after an undercut one elsewhere")
	_fed(mandarin, [{"species": "mandarin_fish", "cm": 24.0, "place": "solgae_bend", "spot": "undercut"}])
	_check(_done(mandarin, "mandarin_dropoff"), "an undercut mandarin at the bend counts")

	# 6. Negro peacock bass trophy: place and size on the same catch.
	var peacock := Requests.find("peacock_trophy")
	var trophy_cm := Requests.size_cm(catalog, peacock)
	var bass := _book("peacock")
	_fed(bass, [{"species": "peacock_bass", "cm": trophy_cm, "place": "open_sea"}])
	_check(not _done(bass, "peacock_trophy"), "a trophy peacock bass at another place does not count")
	_fed(bass, [{"species": "peacock_bass", "cm": trophy_cm - 0.1, "place": "amazon_blackwater"}])
	_check(not _done(bass, "peacock_trophy"), "a peacock bass just under trophy still does not count")
	_fed(bass, [{"species": "peacock_bass", "cm": trophy_cm, "place": "amazon_blackwater"}])
	_check(_done(bass, "peacock_trophy"), "a trophy peacock bass in the Negro counts")

	# News names a new request and the purse pays it once.
	var before := Requests.done_ids(_book("empty"), catalog)
	var second := _book("news")
	_fed(second, [{"species": "busiri", "cm": 80.0, "place": "open_sea", "rig": "lure"}])
	var purse := Purse.new(folder.path_join("news.purse-v1.json"))
	var paid := purse.pay_requests(PackedStringArray(["busiri_open_sea", "busiri_open_sea"]))
	_check(paid == 80 and purse.pay_requests(PackedStringArray(["busiri_open_sea"])) == 0, "a new request pays once")
	_check(before.is_empty() and "busiri_open_sea" in Requests.done_ids(second, catalog), "the empty log was not done and the new catch is")
	_check(Requests.news(before, second, catalog) == "의뢰 완료: 푸른여 먼바다에서 부시리 낚기", "a new request is named in the news")

	# The old fifteen keep the old judgement, except the mandarin request the
	# bend rule changes on purpose. Every catch in turn is compared.
	var kept := _book("kept")
	var catches := [
		{"species": "crucian_carp", "cm": 20.0, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"},
		{"species": "crucian_carp", "cm": 24.4, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"},
		{"species": "shiri", "cm": 10.0, "place": "sanbit_reservoir", "rig": "float", "bait": "worm"},
		{"species": "shiri", "cm": 10.0, "place": "mist_valley", "rig": "float", "bait": "worm"},
		{"species": "mid_latitude_carp", "cm": 50.0, "place": "solgae_bend", "rig": "float", "bait": "worm"},
		{"species": "mid_latitude_carp", "cm": 45.0, "place": "solgae_bend", "rig": "bottom", "bait": "worm"},
		{"species": "mandarin_fish", "cm": 24.0, "place": "solgae_bend", "spot": "undercut", "rig": "bottom", "bait": "minnow"},
		{"species": "mid_latitude_bass", "cm": 30.0, "place": "estuary_breakwater", "rig": "lure", "bait": "lure"},
		{"species": "munjeolmangduk", "cm": 12.0, "place": "tidal_flat", "tide": "ebb", "rig": "bottom", "bait": "worm"},
		{"species": "munjeolmangduk", "cm": 13.0, "place": "tidal_flat", "tide": "flood", "rig": "bottom", "bait": "worm"},
		{"species": "mid_latitude_catfish", "cm": 40.0, "place": "solgae_bend", "time": "day", "rig": "bottom", "bait": "worm"},
		{"species": "mid_latitude_catfish", "cm": 42.0, "place": "solgae_bend", "time": "night", "rig": "bottom", "bait": "worm"},
		{"species": "nuchi", "cm": 35.0, "place": "solgae_bend", "time": "day", "rig": "bottom", "bait": "worm"},
		{"species": "nuchi", "cm": 36.0, "place": "solgae_bend", "time": "dawn", "rig": "bottom", "bait": "worm"},
		{"species": "bingeo", "cm": 10.0, "place": "fuji_lake", "rig": "float", "bait": "maggot"},
		{"species": "channel_catfish", "cm": 40.0, "place": "cypress_bayou", "time": "day", "rig": "bottom", "bait": "worm"},
		{"species": "channel_catfish", "cm": 40.0, "place": "cypress_bayou", "time": "night", "rig": "bottom", "bait": "worm"},
	]
	var old_periods := [
		[],
		catches,
	]
	for period: Array in old_periods:
		var book := _book("compare_%d" % checks)
		_fed(book, period)
		for id in OLD_IDS:
			if id == "mandarin_dropoff":
				continue
			var request := Requests.find(id)
			_check(Requests.done(book, catalog, request) == _old_done(book, request), "%s keeps the old judgement on a log of %d catches" % [id, period.size()])
	# And step by step as the catches arrive.
	for i in catches.size():
		kept.add(catches[i])
		for id in OLD_IDS:
			if id == "mandarin_dropoff":
				continue
			_check(Requests.done(kept, catalog, Requests.find(id)) == _old_done(kept, Requests.find(id)), "%s agrees after catch %d" % [id, i + 1])

	# A purse written before the five new requests still opens and pays nothing twice.
	var old_save := folder.path_join("old.purse-v1.json")
	var file := FileAccess.open(old_save, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "points": 123, "bait": {}, "hooks": [5], "paid": OLD_IDS, "settled": {}}))
	file.close()
	var old := Purse.new(old_save)
	_check(not old.locked and old.points == 123 and old.hooks == [5] and old.paid.size() == OLD_IDS.size(), "a purse saved with the old fifteen requests opens unchanged")
	_check(old.pay_requests(PackedStringArray(["crucian_first", "kinds_5", "mandarin_dropoff"])) == 0, "the old paid requests are not paid again")
	_check(old.pay_requests(PackedStringArray(["busiri_open_sea"])) == 80 and old.points == 203, "a new request can still be paid on an old purse")
	_check(Purse.new(old_save).paid.size() == OLD_IDS.size() + 1, "the old purse writes back with the new payment")

	var dir := DirAccess.open(folder)
	if dir != null:
		for name in dir.get_files():
			dir.remove(name)
	DirAccess.remove_absolute(folder)
	_check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	_check(SizeClass.KEYS.find(Requests.MIN_SIZE_KEY) > 0, "size requests start at the adult class")
	actor.free()
	print("PLACE_REQUESTS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
