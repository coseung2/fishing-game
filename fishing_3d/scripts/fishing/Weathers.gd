extends RefCounted
## The weather at the current place, the "weather" a bite condition speaks of.
## Each place has its own odds for clear, overcast, rain and fog. On arrival a
## place keeps the weather if it can have it, or draws one; after that the
## weather may change every SPELL_MINUTES of game time, staying the same about
## half the time. Draws use this object's own random stream, never the global
## one the bite draw uses, so weather never shifts which fish bites.
##
## This is the weather for bites only. The sky, fog and light of each place are
## drawn elsewhere (MapBase, and the 산빛 저수지's own looks) and do not follow
## it yet. Nothing here is saved.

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
## Odds per place id. A place not listed uses FALLBACK.
const FALLBACK := {CLEAR: 5, OVERCAST: 3, RAIN: 1, FOG: 1}
const PLACES := {
	"sanbit_reservoir": {CLEAR: 5, OVERCAST: 3, RAIN: 1, FOG: 2},
	"mist_valley": {CLEAR: 3, OVERCAST: 3, RAIN: 2, FOG: 4},
	"solgae_bend": {CLEAR: 5, OVERCAST: 3, RAIN: 2, FOG: 1},
	"estuary_breakwater": {CLEAR: 5, OVERCAST: 3, RAIN: 2, FOG: 1},
	"cypress_bayou": {CLEAR: 4, OVERCAST: 3, RAIN: 3, FOG: 2},
	"fuji_lake": {CLEAR: 5, OVERCAST: 3, RAIN: 1, FOG: 2},
	"amazon_blackwater": {CLEAR: 3, OVERCAST: 3, RAIN: 4, FOG: 1},
	"casimbu_riffle": {CLEAR: 5, OVERCAST: 2, RAIN: 3, FOG: 0},
	"tidal_flat": {CLEAR: 5, OVERCAST: 3, RAIN: 1, FOG: 2},
	"open_sea": {CLEAR: 6, OVERCAST: 3, RAIN: 1, FOG: 1},
	"jeju_rocks": {CLEAR: 5, OVERCAST: 3, RAIN: 2, FOG: 1},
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
