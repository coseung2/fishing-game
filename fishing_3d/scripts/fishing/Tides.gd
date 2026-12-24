extends RefCounted
## The tide at the sea places, read from the game clock (GameClock), and how
## it moves the bite odds there: the "tide" bite table (BiteModel), kept
## outside catalog.json like Feeding.
##
## The tide turns twice a game day, so a cycle is 720 game minutes: low
## water, the flood (rising), high water, the ebb (falling). The real cycle is
## about 12 h 25 min; 720 keeps the same tides at the same hour every game
## day, so the outing picker's hours always meet the same water (the day and
## night outings, twelve hours apart, meet the same stage). Each sea place has
## its own offset, so the breakwater and the reef do not turn together, and
## the boat's is set so its dawn, day and dusk outings meet three different
## stages. Freshwater places have no tide and pass no condition.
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
## What each means for the fishing, for a sea place's card (MapPicker).
const ABOUT := {
	LOW: "물이 다 빠져 멈췄어요. 입질이 뜸해요",
	FLOOD: "물이 들어와요. 물살을 타고 입질이 살아나요",
	HIGH: "물이 꽉 찼어요. 갯바위 고기가 움직일 때예요",
	EBB: "물이 빠져요. 물살을 따라 고기가 돌아요",
}
## Game minutes after midnight of a low water at each sea place.
const PLACES := {
	"estuary_breakwater": 120.0,
	# The flood starts with the evening outing: water comes in as the sun goes down.
	"tidal_flat": 290.0,
	"open_sea": 700.0,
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
		"species": ["munjeolmangduk", "pulmangduk", "nalmangduk",
			"kkukjeogu", "keungasigogi", "hwangbok", "baemjangeo"],
		"tide": {"low": 0.5, "flood": 1.5, "high": 1.3, "ebb": 1.0},
		"run": {"first_flood": 1.27, "last_ebb": 0.6},
	},
	## Skippers that feed on the mud the water has left.
	"mud": {
		"species": ["malttukmangdungeo", "jjangttungeo"],
		"tide": {"low": 1.4, "flood": 1.0, "high": 0.6, "ebb": 1.2},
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


## Within a stage: the first two hours of the flood, when fish come up with
## the water, and the second half of the ebb, when they have gone. "" between.
static func run_at(place_id: String, minute: float) -> String:
	if stage_at(place_id, minute).is_empty():
		return ""
	var since := fposmod(minute - float(PLACES[place_id]), CYCLE)
	if since >= 60.0 and since < 180.0: return "first_flood"
	return "last_ebb" if since >= 570.0 else ""


static func word(stage: String) -> String:
	return str(WORDS.get(stage, ""))


## species_id -> {"tide": table, "run": table}, for Angling's bite traits.
static func bite_traits() -> Dictionary:
	var out := {}
	for group in GROUPS:
		var info: Dictionary = GROUPS[group]
		for species_id in info.species:
			out[species_id] = {"tide": (info.tide as Dictionary).duplicate()}
			if info.has("run"): out[species_id]["run"] = (info.run as Dictionary).duplicate()
	return out
