extends RefCounted
## The weather at the current place, the "weather" a bite condition speaks of.
## Each place has its own odds for clear, overcast, rain and fog. On arrival a
## place keeps the weather if it can have it, or draws one; after that the
## weather may change every SPELL_MINUTES of game time, staying the same about
## half the time. Draws use this object's own random stream, never the global
## one the bite draw uses, so weather never shifts which fish bites.
##
## This is the weather for bites only. The sky, fog and light of each place are
## drawn elsewhere: on Forward+ every place shows it (MapBase.weather, then
## maps/photoreal/WeatherLook.gd); headless trials keep the clear look.
## Nothing here is saved.

const CLEAR := "clear"
const OVERCAST := "overcast"
const RAIN := "rain"
const FOG := "fog"
const IDS := [CLEAR, OVERCAST, RAIN, FOG]
const WORDS := {CLEAR: "맑음", OVERCAST: "흐림", RAIN: "비", FOG: "안개"}
## Game minutes between chances to change (three game hours).
const SPELL_MINUTES := 180.0
## The chance the weather stays as it is when a spell ends.
const STAY := 0.5
## Odds per place id, shaped by each place's climate: a foggy mountain valley,
## a showery southern bayou, a dry-season clearwater riffle, coastal flats and
## open sea each lean differently. A place not listed uses FALLBACK.
const FALLBACK := {CLEAR: 5, OVERCAST: 3, RAIN: 1, FOG: 1}
const PLACES := {
	"sanbit_reservoir": {CLEAR: 5, OVERCAST: 3, RAIN: 2, FOG: 2},
	"mist_valley": {CLEAR: 2, OVERCAST: 3, RAIN: 4, FOG: 4},
	"solgae_bend": {CLEAR: 6, OVERCAST: 3, RAIN: 2, FOG: 1},
	"estuary_breakwater": {CLEAR: 4, OVERCAST: 3, RAIN: 2, FOG: 3},
	"cypress_bayou": {CLEAR: 5, OVERCAST: 3, RAIN: 4, FOG: 2},
	"fuji_lake": {CLEAR: 5, OVERCAST: 2, RAIN: 2, FOG: 3},
	"amazon_blackwater": {CLEAR: 2, OVERCAST: 3, RAIN: 6, FOG: 1},
	"casimbu_riffle": {CLEAR: 6, OVERCAST: 2, RAIN: 2, FOG: 0},
	"tidal_flat": {CLEAR: 4, OVERCAST: 4, RAIN: 2, FOG: 2},
	"open_sea": {CLEAR: 6, OVERCAST: 2, RAIN: 5, FOG: 1},
	"jeju_rocks": {CLEAR: 4, OVERCAST: 3, RAIN: 4, FOG: 1},
}
## Surface water temperature in degrees Celsius, for the place's climate.
## Display only: it does not change bite odds or save files.
const WATER_TEMP := {
	"sanbit_reservoir": 14.0,
	"mist_valley": 11.0,
	"solgae_bend": 13.0,
	"estuary_breakwater": 17.0,
	"cypress_bayou": 24.0,
	"fuji_lake": 12.0,
	"amazon_blackwater": 28.0,
	"casimbu_riffle": 26.0,
	"tidal_flat": 16.0,
	"open_sea": 21.0,
	"jeju_rocks": 25.0,
}

var current := CLEAR
var place := ""
var rng := RandomNumberGenerator.new()
var _spell := 0.0


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


static func table(place_id: String) -> Dictionary:
	return PLACES.get(place_id, FALLBACK)


static func possible(place_id: String, id: String) -> bool:
	return float(table(place_id).get(id, 0)) > 0.0


static func word(id: String) -> String:
	return str(WORDS.get(id, id))


## Surface water temperature of a place, in degrees Celsius.
static func water_temp(place_id: String) -> float:
	return float(WATER_TEMP.get(place_id, 15.0))


## The place's normal weather mix as a short line, e.g. "맑음 42%  흐림 25%".
## Largest-remainder rounding makes the shown percentages add up to 100.
static func odds_text(place_id: String) -> String:
	var odds := table(place_id)
	var total := 0.0
	for id in IDS:
		total += maxf(0.0, float(odds.get(id, 0)))
	if total <= 0.0:
		return ""
	var floors := {}
	var remainders := {}
	var given := 0
	for id in IDS:
		var exact := maxf(0.0, float(odds.get(id, 0))) / total * 100.0
		floors[id] = int(floor(exact))
		remainders[id] = exact - float(floors[id])
		given += int(floors[id])
	while given < 100:
		var pick := ""
		var best := 0.0
		for id in IDS:
			if float(odds.get(id, 0)) <= 0.0 or float(remainders[id]) <= 0.0:
				continue
			if pick == "" or float(remainders[id]) > best:
				best = float(remainders[id])
				pick = str(id)
		if pick == "":
			break
		floors[pick] = int(floors[pick]) + 1
		remainders[pick] = 0.0
		given += 1
	var parts := PackedStringArray()
	for id in IDS:
		if float(odds.get(id, 0)) <= 0.0:
			continue
		parts.append("%s %d%%" % [word(id), int(floors[id])])
	return "  ".join(parts)


## The climate line for a place card: water temperature and usual weather.
static func climate_text(place_id: String) -> String:
	var said := "수온 약 %d°C" % roundi(water_temp(place_id))
	var mix := odds_text(place_id)
	return said if mix.is_empty() else said + "  " + mix


## One weather drawn from a place's odds with the given stream.
static func draw(place_id: String, stream: RandomNumberGenerator) -> String:
	var odds := table(place_id)
	var total := 0.0
	for id in IDS:
		total += maxf(0.0, float(odds.get(id, 0)))
	if total <= 0.0:
		return CLEAR
	var roll := stream.randf() * total
	for id in IDS:
		var share := maxf(0.0, float(odds.get(id, 0)))
		if share > 0.0 and roll < share:
			return id
		roll -= share
	return CLEAR


## Arriving at a place: the weather stays if the place can have it, otherwise
## the place draws its own. Returns true when the weather changed.
func arrive(place_id: String) -> bool:
	place = place_id
	if possible(place_id, current):
		return false
	current = draw(place_id, rng)
	_spell = 0.0
	return true


## Lets game minutes pass. Returns true when the weather changed.
func advance(game_minutes: float) -> bool:
	if not is_finite(game_minutes) or game_minutes <= 0.0:
		return false
	_spell += game_minutes
	var changed := false
	while _spell >= SPELL_MINUTES:
		_spell -= SPELL_MINUTES
		if rng.randf() < STAY:
			continue
		var next := draw(place, rng)
		if next != current:
			current = next
			changed = true
	return changed
