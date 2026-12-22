extends RefCounted
## The book's hint for a species not yet caught: where it bites and when it
## bites best, so a missing row tells the angler where to go next.
##
## Places come from MapCatalog's own weights (one row per catalog row), the
## likeliest first: the place where the row takes the biggest part of the
## draw (its weight over the place's total) leads, ties keep the catalog's
## order, the first few by name and the rest counted. A place with an empty table (every fish alike) is left
## out, so it never lands on every row. The best time
## comes from Feeding: the parts of the day that raise the odds, or the one
## that keeps them highest when none does. Nothing here reads or writes saves.

const MapCatalog=preload('res://maps/MapCatalog.gd')
const BiteModel=preload('res://scripts/fishing/BiteModel.gd')
const Feeding=preload('res://scripts/fishing/Feeding.gd')
const GameClock=preload('res://scripts/fishing/GameClock.gd')
const Weathers=preload('res://scripts/fishing/Weathers.gd')
const Rigs=preload('res://scripts/fishing/Rigs.gd')
## Place names shown before the rest are counted.
const SHOWN_PLACES := 2
## A part of the day counts as a good time from this factor up.
const GOOD := 1.3
const SEP := '    '


## Titles of the places where the row can bite. weights_for turns a place's
## catalog weights into the ones this game can draw (the protected web mode
## caps the rows); leave it empty to use them as they are.
static func places_for(catalog: Array, row: int, weights_for: Callable = Callable()) -> Array[String]:
	return rank_places(MapCatalog.PLACES, catalog, row, weights_for)


## places_for over any list of places. A place's own table may be rows (Array)
## or species ids (Dictionary), like what weights_for hands back.
static func rank_places(places: Array, catalog: Array, row: int, weights_for: Callable = Callable()) -> Array[String]:
	var found: Array[String] = []
	for place in _ranked(places, catalog, row, weights_for):
		found.append(str(place.title))
	return found


## The same places as MapCatalog's own rows, for a page that shows more than names.
static func ranked_places(catalog: Array, row: int, weights_for: Callable = Callable()) -> Array:
	return _ranked(MapCatalog.PLACES, catalog, row, weights_for)


static func _ranked(places: Array, catalog: Array, row: int, weights_for: Callable) -> Array:
	if row < 0 or row >= catalog.size():
		return []
	var ranked := []
	for place in places:
		# Any list may come in: skip what is not a place or has no name to show.
		if not place is Dictionary:
			continue
		var title: Variant = place.get('title', '')
		if not (title is String or title is StringName) or str(title).is_empty():
			continue
		var table: Variant = place.get('species', [])
		if not (table is Array or table is Dictionary) or table.is_empty():
			continue
		# weights_for may hand back rows (Array) or species ids (Dictionary).
		var weights: Variant = weights_for.call(table) if weights_for.is_valid() else table
		var share := chance_at(weights, catalog[row], row, catalog)
		if share > 0.0:
			ranked.append([share, ranked.size(), place])
	ranked.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	return ranked.map(func(entry): return entry[2])


## The part of a place's draw that goes to the row: its weight over the sum of
## the place's positive weights, as the bite draw (BiteModel.pool) picks.
## 0 when the row can't bite there; 1 for a place that draws every fish alike.
## A table keyed by species_id counts only the ids in catalog, as the draw
## walks the catalog's rows (with no catalog, every key counts).
static func chance_at(place_weights: Variant, catalog_row: Dictionary, row: int, catalog: Array = []) -> float:
	var share := BiteModel.place_share(place_weights, catalog_row, row)
	if share <= 0.0:
		return 0.0
	var values: Array = []
	if place_weights is Array:
		values = place_weights
	elif place_weights is Dictionary:
		var by_id: Dictionary = place_weights
		if catalog.is_empty():
			values = by_id.values()
		else:
			for entry in catalog:
				var id := str(entry.get('species_id', ''))
				if by_id.has(id):
					values.append(by_id[id])
	var total := 0.0
	for value in values:
		total += maxf(0.0, float(value))
	return share / total if total > 0.0 else 1.0


## The parts of the day the species feeds best in, in day order: those whose
## factor is GOOD or more, or else those with the highest factor.
## Empty for a species Feeding doesn't know, which bites alike all day.
static func best_times(species_id: String) -> Array[String]:
	return _best(_time_table(species_id), GameClock.PERIODS, GameClock.WORDS)


## The weathers it feeds best in, by the same rule.
static func best_weathers(species_id: String) -> Array[String]:
	return _best(_table_of(species_id, 'weather'), Weathers.IDS, Weathers.WORDS)


static func _best(table: Dictionary, ids: Array, words: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if table.is_empty():
		return found
	var top := 0.0
	for id in ids:
		top = maxf(top, float(table.get(id, 1.0)))
	for id in ids:
		var factor := float(table.get(id, 1.0))
		if factor >= GOOD or (top < GOOD and is_equal_approx(factor, top)):
			found.append(str(words[id]))
	return found


## How much this hour and weather raise the species' odds (1 is usual), or -1
## for one that bites alike all day.
static func lift(species_id: String, period: String, sky: String) -> float:
	var times := _time_table(species_id)
	if times.is_empty():
		return -1.0
	return float(times.get(period, 1.0)) * float(_table_of(species_id, 'weather').get(sky, 1.0))


## {layer, title}: where in the water it feeds and the rig that puts a bait
## there, or {} for a species Rigs doesn't know.
static func rig_for(species_id: String) -> Dictionary:
	var column: String = Rigs.FEEDS.get(species_id, '')
	for id in Rigs.ORDER:
		if not column.is_empty() and Rigs.info(id).column == column and str(Rigs.info(id).bait).is_empty():
			return {'layer': {'surface': '물 위쪽', 'mid': '물 가운데', 'bottom': '바닥'}[column], 'title': str(Rigs.info(id).title)}
	return {}


## True when some part of the day lifts the species' odds to GOOD or more;
## false when best_times only names the part that keeps them highest.
static func feeds_strongly(species_id: String) -> bool:
	var table := _time_table(species_id)
	for period_id in GameClock.PERIODS:
		if float(table.get(period_id, 1.0)) >= GOOD:
			return true
	return false


## The species' time factors from Feeding, or {} for a fish it doesn't know.
static func _time_table(species_id: String) -> Dictionary:
	return _table_of(species_id, 'time')


static func _table_of(species_id: String, kind: String) -> Dictionary:
	var group := Feeding.group_of(species_id)
	if group.is_empty():
		return {}
	return Feeding.GROUPS[group].get(kind, {})


## "장소 후지산 호숫가, 솔개 강굽이 외 1곳  시간 새벽, 저녁",
## or '' when the species bites nowhere this game can go. best_times and
## feeds_strongly still expose whether the time is a strong lift.
static func line(catalog: Array, row: int, weights_for: Callable = Callable()) -> String:
	var places := places_for(catalog, row, weights_for)
	if places.is_empty():
		return ''
	var said := '장소 ' + ', '.join(places.slice(0, SHOWN_PLACES))
	if places.size() > SHOWN_PLACES:
		said += ' 외 %d곳' % (places.size() - SHOWN_PLACES)
	var species_id := str(catalog[row].get('species_id', ''))
	var times := best_times(species_id)
	if not times.is_empty():
		said += '  시간 ' + ', '.join(times)
	return said
