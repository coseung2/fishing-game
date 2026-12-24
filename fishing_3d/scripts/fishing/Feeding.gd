extends RefCounted
## When and in what weather each species feeds: the "time" and "weather" bite
## tables (BiteModel), kept outside catalog.json like Rigs and Spots.
##
## Day and clear are the usual odds, 1.0 for every species, so an outing at
## the default hour in clear weather draws exactly as before. Dawn and dusk
## wake the hunters and the carp, night belongs to catfish, eels and
## rockfish, and the small day fish slow down out of the light. Clouds and
## rain help shy and bottom fish and slow the small ones. No factor is zero,
## so time and weather change odds but never which fish a place can give.
##
## lure_hour is the separate time factor for a lure take: night fish come to
## a lure in the dark, and the rest hunt it best at dawn and dusk.

const GROUPS := {
	## Catfish, bullheads, eels, conger, cutlassfish and the night rockfish.
	"night": {
		"species": ["mid_latitude_catfish", "dongjagae", "kkochi_dongjagae", "tunggari", "miyugi",
			"channel_catfish", "blue_catfish", "flathead_catfish", "redtail_catfish", "tiger_shovelnose",
			"baemjangeo", "bungjangeo", "galchi", "bollak", "bulbollak", "gaebollak", "jopibollak",
			"sseombaengi", "dongsari", "eolrukdongsari", "freshwater_drum"],
		"time": {"dawn": 1.3, "day": 1.0, "dusk": 1.6, "night": 2.0},
		"weather": {"clear": 1.0, "overcast": 1.3, "rain": 1.5, "fog": 1.1},
	},
	## Hunters that feed in low light at either end of the day.
	"twilight": {
		"species": ["mid_latitude_bass", "largemouth_bass", "mandarin_fish", "predatory_carp",
			"northern_snakehead", "mid_latitude_trout_or_salmon", "peacock_bass", "payara", "aimara",
			"chain_pickerel", "bowfin", "alligator_gar", "spotted_gar", "black_crappie", "white_crappie",
			"red_piranha", "black_piranha", "kkeokji", "kkeokjeogi", "samchi", "bangeo", "busiri",
			"jaetbangeo", "sancheoneo", "yeolmogeo", "godeungeo", "jeongaengi", "gamseongdom", "chamdom"],
		"time": {"dawn": 1.6, "day": 1.0, "dusk": 1.6, "night": 0.7},
		"weather": {"clear": 1.0, "overcast": 1.4, "rain": 1.2, "fog": 1.3},
	},
	## Carp and the bottom grazers that come in early and late.
	"carp": {
		"species": ["crucian_carp", "mid_latitude_carp", "nuchi", "choeo", "baengnyeoneo", "hemibarbus_longirostris"],
		"time": {"dawn": 1.5, "day": 1.0, "dusk": 1.4, "night": 1.1},
		"weather": {"clear": 1.0, "overcast": 1.3, "rain": 1.4, "fog": 1.2},
	},
	## Small fish that feed by sight in daylight.
	"daylight": {
		"species": ["mid_latitude_minnow", "shiri", "julmolgae", "chammolgai", "pale_chub", "bluegill",
			"rhodeus_uyekii", "tanakia_lanceolata", "tanakia_koreensis", "acheilognathus_yamatsutae",
			"huinjul", "nipponocypris_koreanus", "nipponocypris_temminckii", "rhynchocypris_oxycephala",
			"yongchinollaegi", "nollaegi", "jaridom", "redear_sunfish", "warmouth"],
		"time": {"dawn": 0.8, "day": 1.0, "dusk": 0.8, "night": 0.4},
		"weather": {"clear": 1.0, "overcast": 0.9, "rain": 0.7, "fog": 0.8},
	},
}


## species_id -> {"time": table, "weather": table}, for Angling's bite traits.
static func bite_traits() -> Dictionary:
	var out := {}
	for group in GROUPS:
		var info: Dictionary = GROUPS[group]
		for species_id in info.species:
			out[species_id] = {"time": (info.time as Dictionary).duplicate(), "weather": (info.weather as Dictionary).duplicate()}
	return out


## The group a species feeds with, or "" for one with the usual odds all day.
static func group_of(species_id: String) -> String:
	for group in GROUPS:
		if species_id in GROUPS[group].species:
			return group
	return ""


## Lure takes by hour: the night group comes in the dark, the rest by day.
const LURE_NIGHT := {"dawn": 1.0, "day": .8, "dusk": 1.2, "night": 1.3}
const LURE_REST := {"dawn": 1.3, "day": 1.0, "dusk": 1.3, "night": .45}
## A place's own lure hour, overriding the group at a named spot: at the bend
## the mandarin fish hunts the riffles after dark.
const LURE_AT := {"solgae_bend": {"riffle": {"night": {"mandarin_fish": 1.3}}}}


## How readily a fish takes a lure at `time`; no time or an unknown one is 1.
static func lure_hour(species_id: String, time: String, place: String = "", spot: String = "") -> float:
	if time == "":
		return 1.0
	var place_at: Dictionary = LURE_AT.get(place, {})
	var spot_at: Dictionary = place_at.get(spot, {})
	var hour_at: Dictionary = spot_at.get(time, {})
	if hour_at.has(species_id):
		return float(hour_at[species_id])
	var table: Dictionary = LURE_NIGHT if species_id in GROUPS.night.species else LURE_REST
	return float(table.get(time, 1.0))


## How long the water waits between rises, against the place's own pace: in the
## mountain stream the flies hatch as the sun goes down, and before it is up.
const RISES := {"mist_valley": {"dusk": .33, "dawn": .55, "day": 1.35, "night": 3.5}}


static func rise_share(place: String, period: String) -> float:
	return float(RISES.get(place, {}).get(period, 1.0))
