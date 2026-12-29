extends RefCounted
## Words for the catch log (CatchLog): each fish's records and the conditions
## learned for it, as lines a page or the 도감 can show. Nothing here reads
## or writes a file; it only reads a CatchLog it is given.

const CatchLog = preload("res://scripts/records/CatchLog.gd")
const MapCatalog = preload("res://maps/MapCatalog.gd")
const Spots = preload("res://scripts/fishing/Spots.gd")
const Rigs = preload("res://scripts/fishing/Rigs.gd")
const GameClock = preload("res://scripts/fishing/GameClock.gd")
const Weathers = preload("res://scripts/fishing/Weathers.gd")
const Tides = preload("res://scripts/fishing/Tides.gd")

const BAIT_WORDS := {"worm": "지렁이", "shrimp": "새우", "paste": "떡밥", "maggot": "구더기", "corn": "옥수수", "minnow": "작은 물고기", "lure": "루어"}
## The kinds of condition the page speaks of.
const SHOWN_FIELDS := ["place", "spot", "rig", "bait", "time", "weather", "tide"]
const EMPTY := "아직 조과 일지에 남은 물고기가 없어요"
const UNCAUGHT := "아직 잡은 기록이 없어요"


## How one condition is spoken of: a place, spot, rig, bait, part of the day,
## weather or tide by its own name, and an id with no name as itself. Giving a
## kind of condition words here and adding it to SHOWN_FIELDS go together, so
## the page names it as soon as it is shown.
static func word(field: String, id: String) -> String:
	match field:
		"place":
			var place := MapCatalog.find(id)
			return str(place.title) if not place.is_empty() else id
		"spot":
			return str(Spots.SPOTS[id].title) if Spots.SPOTS.has(id) else id
		"rig":
			if id == "yoyo": return "요요 릴"
			return str(Rigs.info(id).title) if Rigs.valid(id) else id
		"bait":
			return str(BAIT_WORDS.get(id, id))
		"time":
			return str(GameClock.WORDS.get(id, id))
		"weather":
			return Weathers.word(id)
		"tide":
			var said := Tides.word(id)
			return said if not said.is_empty() else id
	return id


## Whether the page speaks of this kind of condition: the count in the list
## and the learned lines both ask this, so they always agree.
static func _shown(field: String) -> bool:
	return field in SHOWN_FIELDS


static func word_of(catalog: Array, species_id: String) -> String:
	return _name(catalog, species_id)


static func _name(catalog: Array, species_id: String) -> String:
	var row := CatchLog.catalog_row(catalog, species_id)
	return species_id if row < 0 else str(catalog[row].get("name", species_id))


static func _catalog_order(catalog: Array, species_id: String) -> int:
	var row := CatchLog.catalog_row(catalog, species_id)
	return catalog.size() if row < 0 else row


## One line per fish with a record, in catalog order: name, best length and
## how many conditions the page can name are known.
static func summary(book: CatchLog, catalog: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var fish := book.species()
	fish.sort_custom(func(a, b): return _catalog_order(catalog, a) < _catalog_order(catalog, b))
	for species_id in fish:
		var top := book.best(species_id)
		var known := 0
		var seen := book.learned(species_id)
		for field in seen:
			if _shown(field):
				known += seen[field].size()
		out.append("%s (최고 %.1fcm, 알아낸 조건 %d가지)" % [_name(catalog, species_id), float(top.cm), known])
	if out.is_empty():
		out.append(EMPTY)
	return out


## The record lines of one fish: the best overall with its place, then the
## best at each place, longest first.
static func records(book: CatchLog, catalog: Array, species_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var top := book.best(species_id)
	if top.is_empty():
		out.append(UNCAUGHT)
		return out
	var line := "개인 최고 %.1fcm" % float(top.cm)
	if top.has("place"):
		line += " (%s)" % word("place", top.place)
	out.append(line)
	var here := book.places_for(species_id)
	var places := here.keys()
	places.sort_custom(func(a, b): return here[a] > here[b] if here[a] != here[b] else str(a) < str(b))
	if places.size() > 1:
		for place in places:
			out.append("%s %.1fcm" % [word("place", place), float(here[place])])
	return out


## The conditions one fish was caught under, one line per kind of condition
## the page can name, in the order the log keeps them, as "채비: a, b" so the
## label stands apart from names that hold commas or labels themselves.
static func learned(book: CatchLog, species_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var seen := book.learned(species_id)
	for field in CatchLog.FIELDS:
		if not seen.has(field) or not _shown(field):
			continue
		var words := PackedStringArray()
		for id in seen[field]:
			words.append(word(field, id))
		out.append("%s: %s" % [CatchLog.FIELD_WORDS[field], ", ".join(words)])
	var spots := PackedStringArray()
	var caught := book.recent()
	caught.reverse()
	for one: Dictionary in caught:
		if one.species != species_id or not one.has(CatchLog.AT): continue
		var said := "%s %s" % [word("place", str(one.get("place", ""))), CatchLog.GeoFrame.grid_words(one[CatchLog.AT])]
		if not said in spots: spots.append(said)
		if spots.size() == 3: break
	if not spots.is_empty(): out.append("잡은 곳: " + ", ".join(spots))
	return out
