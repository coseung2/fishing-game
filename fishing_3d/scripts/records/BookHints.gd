extends RefCounted
## The book's hint for a species not yet caught: where it bites and when it
## bites best, so a missing row tells the angler where to go next.
##
## Places come from MapCatalog's own weights (one row per catalog row), in the
## catalog's order, the first few by name and the rest counted. The best time
## comes from Feeding: the parts of the day that raise the odds, or the one
## that keeps them highest when none does. Nothing here reads or writes saves.

const MapCatalog=preload('res://maps/MapCatalog.gd')
const BiteModel=preload('res://scripts/fishing/BiteModel.gd')
const Feeding=preload('res://scripts/fishing/Feeding.gd')
const GameClock=preload('res://scripts/fishing/GameClock.gd')
## Place names shown before the rest are counted.
const SHOWN_PLACES := 2
## A part of the day counts as a good time from this factor up.
const GOOD := 1.3
const SEP := '  ·  '


## Titles of the places where the row can bite. weights_for turns a place's
## catalog weights into the ones this game can draw (the protected web mode
## caps the rows); leave it empty to use them as they are.
static func places_for(catalog: Array, row: int, weights_for: Callable = Callable()) -> Array[String]:
	var found: Array[String] = []
	if row < 0 or row >= catalog.size():
		return found
	for place in MapCatalog.PLACES:
		var weights: Array = place.get('species', [])
		if weights_for.is_valid():
			weights = weights_for.call(weights)
		if BiteModel.place_share(weights, catalog[row], row) > 0.0:
			found.append(str(place.title))
	return found


## The parts of the day the species feeds best in, in day order: those whose
## factor is GOOD or more, or else those with the highest factor.
## Empty for a species Feeding doesn't know, which bites alike all day.
static func best_times(species_id: String) -> Array[String]:
	var times: Array[String] = []
	var group := Feeding.group_of(species_id)
	if group.is_empty():
		return times
	var table: Dictionary = Feeding.GROUPS[group].get('time', {})
	var top := 0.0
	for period_id in GameClock.PERIODS:
		top = maxf(top, float(table.get(period_id, 1.0)))
	for period_id in GameClock.PERIODS:
		var factor := float(table.get(period_id, 1.0))
		if factor >= GOOD or (top < GOOD and is_equal_approx(factor, top)):
			times.append(str(GameClock.WORDS[period_id]))
	return times


## "물안개 계곡·솔개 물굽이 외 2곳  ·  새벽·저녁에 잘 물어요", or '' when
## the species bites nowhere this game can go.
static func line(catalog: Array, row: int, weights_for: Callable = Callable()) -> String:
	var places := places_for(catalog, row, weights_for)
	if places.is_empty():
		return ''
	var said := '·'.join(places.slice(0, SHOWN_PLACES))
	if places.size() > SHOWN_PLACES:
		said += ' 외 %d곳' % (places.size() - SHOWN_PLACES)
	var times := best_times(str(catalog[row].get('species_id', '')))
	if not times.is_empty():
		said += SEP + '%s에 잘 물어요' % '·'.join(times)
	return said
