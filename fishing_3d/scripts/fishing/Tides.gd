extends RefCounted
## The tide at the sea places, read from the game clock (GameClock), and how
## it moves the bite odds there: the "tide" bite table (BiteModel), kept
## outside catalog.json like Feeding.
##
## The tide turns twice a game day, so a cycle is 720 game minutes: low
## water, the flood (rising), high water, the ebb (falling). The real cycle is
## about 12 h 25 min; 720 keeps the same tides at the same hour every game
## day, so the outing picker's hours always meet the same water. Each sea
## place has its own offset, so the breakwater and the reef do not turn
## together. Freshwater places have no tide and pass no condition.
##
## Moving water feeds the hunters and the shoal fish, the rising flood brings
## the gobies and mudskippers up the flat, and the rock and reef fish feed best
## around the turn. No factor is zero, so the tide changes odds but never which
## fish a place can give, and a species with no table keeps 1.0.

const CYCLE := 720.0
const LOW := "low"
const FLOOD := "flood"
const HIGH := "high"
const EBB := "ebb"
const STAGES := [LOW, FLOOD, HIGH, EBB]
## Where each stage starts, in minutes after low water. Slack water is short.
const STARTS := [[0.0, LOW], [60.0, FLOOD], [360.0, HIGH], [420.0, EBB]]
const WORDS := {LOW: "간조", FLOOD: "들물", HIGH: "만조", EBB: "날물"}
const NEWS := {
	LOW: "물이 다 빠졌어요(간조). 물살이 멈춰 입질이 뜸해져요",
	FLOOD: "물이 들어와요(들물). 물살을 타고 입질이 살아나요",
	HIGH: "물이 꽉 찼어요(만조). 갯바위 고기가 움직일 때예요",
	EBB: "물이 빠지기 시작해요(날물). 물살을 따라 고기가 돌아요",
}
## Game minutes after midnight of a low water at each sea place.
const PLACES := {
	"estuary_breakwater": 120.0,
	"tidal_flat": 0.0,
	"open_sea": 240.0,
	"jeju_rocks": 330.0,
}

const GROUPS := {
	## Hunters and shoal fish that feed in running water.
	"current": {
		"species": ["mid_latitude_bass", "godeungeo", "jeongaengi", "hakgongchi", "samchi", "bangeo", "busiri",
			"jaetbangeo", "gadarangeo", "chamdarangeo", "mansaegi", "dotsaechi", "galchi", "jeoneo", "baendaengi",
			"ungeo", "gasungeo", "sungeo", "hwangeo", "euneo", "mid_latitude_trout_or_salmon"],
		"tide": {"low": 0.7, "flood": 1.5, "high": 0.8, "ebb": 1.5},
	},
	## Flat fish that come up with the rising water.
	"flat": {
		"species": ["munjeolmangduk", "pulmangduk", "nalmangduk", "malttukmangdungeo", "jjangttungeo",
			"kkukjeogu", "keungasigogi", "hwangbok", "baemjangeo"],
		"tide": {"low": 0.6, "flood": 1.6, "high": 1.3, "ebb": 1.0},
	},
	## Rock and reef fish that feed around the turn of the tide.
	"turn": {
		"species": ["gamseongdom", "bengedom", "chamdom", "doldom", "beomdom", "benjari", "jaridom", "hokdom",
			"gangdamdom", "bollak", "jopibollak", "bulbollak", "gaebollak", "noraemi", "jwinoraemi", "sseombaengi",
			"mangsangeo", "jwichi", "maljwichi", "dokgasichi", "jabari", "bulkbari", "neungseongeo"],
		"tide": {"low": 1.2, "flood": 1.1, "high": 1.3, "ebb": 1.0},
	},
}


static func has_tide(place_id: String) -> bool:
	return PLACES.has(place_id)


## The stage of the tide at a place for a game minute, or "" where there is
## no tide (a freshwater place, or a minute that is not a number).
static func stage_at(place_id: String, minute: float) -> String:
	if not PLACES.has(place_id) or not is_finite(minute):
		return ""
	var since := fposmod(minute - float(PLACES[place_id]), CYCLE)
	var found: String = LOW
	for start in STARTS:
		if since >= float(start[0]):
			found = start[1]
	return found


## Game minutes until the stage after the current one starts, or -1 where
## there is no tide.
static func minutes_to_turn(place_id: String, minute: float) -> float:
	if stage_at(place_id, minute).is_empty():
		return -1.0
	var since := fposmod(minute - float(PLACES[place_id]), CYCLE)
	for start in STARTS:
		if float(start[0]) > since:
			return float(start[0]) - since
	return CYCLE - since


static func word(stage: String) -> String:
	return str(WORDS.get(stage, ""))


## species_id -> {"tide": table}, for Angling's bite traits.
static func bite_traits() -> Dictionary:
	var out := {}
	for group in GROUPS:
		var info: Dictionary = GROUPS[group]
		for species_id in info.species:
			out[species_id] = {"tide": (info.tide as Dictionary).duplicate()}
	return out


## The group a species feeds with at the tide, or "" for one the tide leaves
## alone.
static func group_of(species_id: String) -> String:
	for group in GROUPS:
		if species_id in GROUPS[group].species:
			return group
	return ""
