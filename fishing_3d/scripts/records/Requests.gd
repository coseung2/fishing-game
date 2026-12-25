extends RefCounted
## Requests: small goals read from the catch log (CatchLog), such as catching a
## fish at a place, on a rig, in a kind of water, on a tide, a big one, or
## many kinds.
## A request is done as soon as the log shows it, or when the purse already
## holds its id as paid, so nothing extra is saved and a log read on another
## day gives the same answer. Requests naming several conditions (place plus
## field or size) need one catch that met all of them in the recent log, or a
## paid completion; the old one-condition requests keep their judgements. What
## each one pays, once, is the purse's (Purse.REQUESTS). A request not yet done
## says where its fish bites best (hint), so a new angler knows which place,
## and for a tide which outing, to pick.

const CatchLog = preload("res://scripts/records/CatchLog.gd")
const SizeClass = preload("res://scripts/data/SizeClass.gd")
const Profile = preload("res://scripts/data/SanbitCatchProfile.gd")
const MapCatalog = preload("res://maps/MapCatalog.gd")
const BiteModel = preload("res://scripts/fishing/BiteModel.gd")
const GameClock = preload("res://scripts/fishing/GameClock.gd")
const Tides = preload("res://scripts/fishing/Tides.gd")
const Feeding = preload("res://scripts/fishing/Feeding.gd")
const BookHints = preload("res://scripts/records/BookHints.gd")
const Weathers = preload("res://scripts/fishing/Weathers.gd")

## In the order they are shown. Keys: species (a catalog id), and any of
## place (caught there), field + value (learned under that condition),
## size (a SizeClass key, caught at least that big), or kinds alone (this many
## kinds of fish caught), or home + count alone (a figure of the reservoir's
## household, HomeWater, that has come to this many). Every condition written
## on a request must hold for the same catch; a count request asks for that
## many among the log's latest catches.
const LIST := [
	{"id": "crucian_first", "title": "붕어 한 마리 낚기", "species": "crucian_carp"},
	{"id": "kinds_5", "title": "물고기 5종 낚기", "kinds": 5},
	{"id": "shiri_mist", "title": "물안개 계곡에서 쉬리 낚기", "species": "shiri", "place": "mist_valley"},
	{"id": "carp_bottom", "title": "바닥 채비로 중위도 잉어 낚기", "species": "mid_latitude_carp", "field": "rig", "value": "bottom"},
	{"id": "mandarin_dropoff", "title": "솔개 강굽이 둑 밑에서 쏘가리 낚기", "species": "mandarin_fish", "place": "solgae_bend", "field": "spot", "value": "undercut"},
	{"id": "bass_breakwater", "title": "솔바람항 방파제에서 중위도 농어 낚기", "species": "mid_latitude_bass", "place": "estuary_breakwater"},
	{"id": "crucian_big", "title": "붕어 대물 낚기", "species": "crucian_carp", "size": "big"},
	{"id": "goby_flood", "title": "들물에 문절망둑 낚기", "species": "munjeolmangduk", "field": "tide", "value": "flood"},
	{"id": "catfish_night", "title": "밤에 중위도 메기 낚기", "species": "mid_latitude_catfish", "field": "time", "value": "night"},
	{"id": "nuchi_dawn", "title": "새벽에 누치 낚기", "species": "nuchi", "field": "time", "value": "dawn"},
	{"id": "kinds_10", "title": "물고기 10종 낚기", "kinds": 10},
	{"id": "home_again", "title": "산빛에서 놓아준 물고기 다시 만나기", "home": "met", "count": 1},
	{"id": "home_10", "title": "산빛 저수지 식구 10마리로 늘리기", "home": "most", "count": 10},
	{"id": "smelt_30", "title": "후지산 호숫가에서 빙어 30마리 낚기", "species": "bingeo", "place": "fuji_lake", "count": 30},
	{"id": "channel_night", "title": "낙우송 호수에서 밤에 채널메기 낚기", "species": "channel_catfish", "field": "time", "value": "night"},
	{"id": "busiri_open_sea", "title": "푸른여 먼바다에서 부시리 낚기", "species": "busiri", "place": "open_sea"},
	{"id": "bengedom_shallow", "title": "제주 검은여 갯바위에서 얕은 찌로 벵에돔 낚기", "species": "bengedom", "place": "jeju_rocks", "field": "rig", "value": "float_shallow"},
	{"id": "gamseongdom_high", "title": "제주 검은여 갯바위에서 만조에 감성돔 낚기", "species": "gamseongdom", "place": "jeju_rocks", "field": "tide", "value": "high"},
	{"id": "sancheoneo_dusk", "title": "물안개 계곡에서 해 질 녘 산천어 낚기", "species": "sancheoneo", "place": "mist_valley", "field": "time", "value": "dusk"},
	{"id": "peacock_trophy", "title": "네그루강에서 트로피 피코크배스 낚기", "species": "peacock_bass", "place": "amazon_blackwater", "size": "trophy"},
]

## A size request asks at least this size; smaller keys are not size requests.
const MIN_SIZE_KEY := "adult"

const DONE_WORD := "완료"
## A hint names at most this many places.
const HINT_PLACES := 2
## The conditions a hint ranks under, with the bite traits that hold them.
const CONDITION_TRAITS := ["time", "weather", "tide"]
const NEWS := "의뢰 완료"


static func find(id: String) -> Dictionary:
	for request in LIST:
		if request.id == id:
			return request
	return {}


## The shortest length that counts for a size request, or 0 when the fish is
## unknown or the size is not MIN_SIZE_KEY or bigger. 0 means "not a size
## request", so a screen can ask size_cm(...) > 0 to tell one.
static func size_cm(catalog: Array, request: Dictionary) -> float:
	var row := CatchLog.catalog_row(catalog, str(request.get("species", "")))
	var size := SizeClass.KEYS.find(str(request.get("size", "")))
	if row < 0 or size < SizeClass.KEYS.find(MIN_SIZE_KEY):
		return 0.0
	var usual := Profile.nominal_cm_for(row)
	return snappedf(SizeClass.FROM[size] * usual, .1) if usual > 0 else 0.0


## The words shown for a request, with the length a size request asks for.
static func title(catalog: Array, request: Dictionary) -> String:
	var cm := size_cm(catalog, request)
	return str(request.title) if cm <= 0.0 else "%s (%.1fcm 이상)" % [request.title, cm]


## How far a request with a count has come: fish of the household (0 without
## one), or fish caught at its place. One that was paid for has come all the way.
static func so_far(book: CatchLog, request: Dictionary) -> int:
	var n := 0
	if request.has("home"): n = 0 if book.home == null else int(book.home.get(request.home))
	elif book.purse != null and request.id in book.purse.paid: n = int(request.count)
	else: n = book.caught(str(request.species), str(request.place))
	return mini(n, int(request.count))


static func done(book: CatchLog, catalog: Array, request: Dictionary) -> bool:
	# Paid stays paid even if the log is empty, rolled back to .bak or read-only.
	if book.purse != null and str(request.get("id", "")) in book.purse.paid:
		return true
	if request.has("kinds"):
		return book.species().size() >= int(request.kinds)
	if request.has("count"):
		return so_far(book, request) >= int(request.count)
	var fish := str(request.get("species", ""))
	var top := book.best(fish)
	if top.is_empty():
		return false
	if _condition_count(request) > 1:
		return _done_together(book, catalog, request)
	if request.has("place"):
		return book.places_for(fish).has(str(request.place))
	if request.has("field"):
		return str(request.value) in book.learned(fish).get(str(request.field), [])
	if request.has("size"):
		# Both sides at the recorded tenth, as SizeClass.of compares them: a
		# length read back from the file may differ from it in the last bit.
		var cm := size_cm(catalog, request)
		return cm > 0.0 and snappedf(float(top.cm), .1) >= cm
	return true


## How many of place, field and size a request names.
static func _condition_count(request: Dictionary) -> int:
	var count := 0
	for key in ["place", "field", "size"]:
		if request.has(key):
			count += 1
	return count


## A request that names more than one condition needs one catch that met all
## of them. The log keeps every condition of the latest catches in full
## (CatchLog.recent), which is where the conjunction is read; the longest at
## a place is kept for good, so place + size is read from there once the catch
## has left the recent list. A paid request was already let through by done().
static func _done_together(book: CatchLog, catalog: Array, request: Dictionary) -> bool:
	var fish := str(request.get("species", ""))
	var cm := 0.0
	if request.has("size"):
		cm = size_cm(catalog, request)
		if cm <= 0.0:
			return false
	var place := str(request.get("place", ""))
	var field := str(request.get("field", ""))
	var value := str(request.get("value", ""))
	for entry: Dictionary in book.recent():
		if str(entry.get("species", "")) != fish:
			continue
		if request.has("place") and str(entry.get("place", "")) != place:
			continue
		if request.has("field") and str(entry.get(field, "")) != value:
			continue
		if request.has("size") and snappedf(float(entry.get("cm", 0.0)), .1) < cm:
			continue
		return true
	if request.has("place") and request.has("size") and not request.has("field"):
		return snappedf(book.best_at(place, fish), .1) >= cm
	return false


## The ids of the requests the log shows done.
static func done_ids(book: CatchLog, catalog: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for request in LIST:
		if done(book, catalog, request):
			out.append(request.id)
	return out


## One line per request: done ones say so, a kinds request shows its count,
## and the rest say where to go (hint).
static func lines(book: CatchLog, catalog: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for request in LIST:
		var line := title(catalog, request)
		if done(book, catalog, request):
			line = "%s: %s" % [DONE_WORD, line]
		elif request.has("kinds"):
			line += " (%d/%d종)" % [mini(book.species().size(), int(request.kinds)), int(request.kinds)]
		elif int(request.get("count", 0)) > 1:
			line += " (%d/%d마리)" % [so_far(book, request), int(request.count)]
		else:
			var where := hint(catalog, request)
			if not where.is_empty():
				line += " (%s)" % where
		out.append(line)
	return out


## The places where a request's fish is the likeliest bite, best first, at
## most HINT_PLACES of them: its share of the place's whole draw, as the book's
## hints rank places (BookHints), so a place with few kinds counts for more
## than one where every fish bites alike. A time, weather or tide request
## ranks the draw under its own condition (CONDITION_TRAITS), as the bite
## then draws it: a fish that wakes at night beside fish that don't leads
## where the others sleep. A rig or spot request ranks the plain draw, since
## any place takes any rig and the spot is picked where the angler stands.
## A tide request keeps only the places with a tide, and names the outings
## that start on that tide there; a weather request keeps only the places
## where that weather comes (Weathers.possible). "" for a place or kinds request, or a fish
## that bites nowhere.
static func hint(catalog: Array, request: Dictionary) -> String:
	if request.has("place") or request.has("kinds"):
		return ""
	var row := CatchLog.catalog_row(catalog, str(request.get("species", "")))
	if row < 0:
		return ""
	var field := str(request.get("field", ""))
	var conditions := {field: str(request.value)} if field in CONDITION_TRAITS else {}
	var traits := condition_traits() if not conditions.is_empty() else {}
	var tide := str(request.value) if field == "tide" else ""
	var weather := str(request.value) if field == "weather" else ""
	var by_title := {}
	var places := []
	for place in MapCatalog.PLACES:
		if not tide.is_empty() and not Tides.has_tide(place.id):
			continue
		if not weather.is_empty() and not Weathers.possible(place.id, weather):
			continue
		places.append(place)
		by_title[str(place.title)] = place
	# The bite's own weights with no bait, so a hint follows any factor the
	# draw gains later.
	var weights_for := func(table: Variant) -> Array:
		return BiteModel.odds(catalog, table, "", conditions, traits)
	var named := PackedStringArray()
	for place_title in BookHints.rank_places(places, catalog, row, weights_for).slice(0, HINT_PLACES):
		var said: String = place_title
		if not tide.is_empty():
			var outings := PackedStringArray()
			for period in GameClock.PERIODS:
				if Tides.stage_at(by_title[place_title].id, float(GameClock.OUTING_STARTS[period])) == tide:
					outings.append(GameClock.WORDS[period])
			if not outings.is_empty():
				said += " %s 출조" % ", ".join(outings)
		named.append(said)
	return ", ".join(named)


## species_id -> {time, weather, tide tables}: Feeding's and Tides' bite
## traits together, as the bite reads them. Built once; the tables are
## constants. The cache itself is returned: read it, never change it.
static func condition_traits() -> Dictionary:
	if _condition_traits.is_empty():
		_condition_traits = Feeding.bite_traits()
		var tides := Tides.bite_traits()
		for species_id in tides:
			var own: Dictionary = _condition_traits.get(species_id, {})
			own.merge(tides[species_id])
			_condition_traits[species_id] = own
	return _condition_traits


static var _condition_traits := {}


## The line to show after a catch for requests done since before, or "".
static func news(before: PackedStringArray, book: CatchLog, catalog: Array) -> String:
	var titles := PackedStringArray()
	for id in done_ids(book, catalog):
		if not (id in before):
			titles.append(title(catalog, find(id)))
	return "" if titles.is_empty() else "%s: %s" % [NEWS, ", ".join(titles)]
