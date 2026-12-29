extends RefCounted
## The hook on the rig, by size. A hook never pulls out of a fish: its size
## says who takes the bait. Every kind has a share at every size, highest where
## the hook fits its mouth and falling smoothly to either side, so a size leans
## the draw and never shuts a fish out. A small mouth cannot get a big hook in;
## a big fish seldom bothers with a small one.
##
## The share goes in as one more bite condition ("hook"), so school, bait, rig
## and hour still count on top. A hook that fits few of the fish about also
## waits longer for one (Angling._wait_for_bite).

## The size on every rod to begin with: right for a crucian carp.
const DEFAULT := 5
const ORDER := [3, 5, 7, 9, 12, 16]
## The length of an ordinary-mouthed fish (cm) each size fits best.
const FITS := {3: 8.0, 5: 19.0, 7: 30.0, 9: 43.0, 12: 60.0, 16: 120.0}
const HINTS := {
	3: "입이 작은 물고기에 맞아요",
	5: "붕어만 한 물고기에 맞아요",
	7: "한 뼘 넘는 물고기에 맞아요",
	9: "팔뚝만 한 물고기에 맞아요",
	12: "아주 큰 입에 맞아요",
	16: "사람만 한 물고기에 맞아요",
}
## How fast the share falls as a mouth and a hook part ways, by the logarithm
## of their ratio, and the share that is always left.
const SPREAD := .43
const LEAST := .002

## Mouths that are not what the length says: gulpers and hunters take a hook
## made for a longer fish, suckers and pickers one for a shorter.
const WIDE := 1.35
const SMALL := .75
const WIDE_MOUTHS := ["mid_latitude_catfish", "northern_snakehead", "largemouth_bass", "mid_latitude_bass",
	"mandarin_fish", "kkeokji", "kkeokjeogi", "dongsari", "eolrukdongsari", "tridentiger_brevispinis", "miyugi",
	"channel_catfish", "blue_catfish", "flathead_catfish", "redtail_catfish", "tiger_shovelnose", "peacock_bass",
	"bowfin", "aimara", "warmouth", "jopibollak", "sseombaengi", "samsegi", "bulkbari", "jabari", "neungseongeo", "daegu"]
const SMALL_MOUTHS := ["misgurnus_anguillicaudatus", "misgurnus_mizolepis", "pseudogobio_esocinus",
	"sarcocheilichthys_variegatus_wakiyae", "pseudorasbora_parva", "nuchi", "baengnyeoneo", "daeryukjonggae",
	"saekomi", "chamjonggae", "susumikkuri", "buanjonggae", "euneo", "jwichi", "maljwichi", "bokseom", "hakgongchi",
	"baemjangeo", "sungeo", "gasungeo"]


## Each size comes tied on the leader that goes with it: what that holds (kgf),
## and the heaviest fish (kg) it is made for. A heavier one frays it for as long
## as it is worked, so it fights first and breaks off after.
const LEADER := {3: 1.5, 5: 3.06, 7: 4.5, 9: 6.5, 12: 9.0, 16: 30.0}
const MADE_FOR := {3: .12, 5: .5, 7: 1.3, 9: 3.5, 12: 10.0, 16: 90.0}


## The same weight as it is written on the tackle page. It holds in every
## fight; LEADER's strength is a limit only in the native one (RustTug).
static func made_for(size: int) -> String:
	var kg: float = MADE_FOR[size]
	return "%d g" % roundi(kg * 1000.0) if kg < 1.0 else "%s kg" % String.num(kg, 1).trim_suffix(".0")


## How far a fish outweighs the leader, in doublings; 0 for one it is made for.
static func outmatched(size: int, kg: float) -> float:
	return maxf(0.0, log(maxf(kg, .001) / float(MADE_FOR[size])) / log(2.0))


## The share of its strength the leader loses in a second at full load.
static func fray(size: int, kg: float) -> float:
	return minf(.18, .08 * outmatched(size, kg))


## The tightest drag step (TugFight) that spares the leader to begin with.
static func safe_drag(size: int) -> int:
	return int((.7 * float(LEADER[size]) - .1) / .3)


static func valid(size: int) -> bool:
	return size in ORDER


static func next(size: int) -> int:
	return ORDER[(ORDER.find(size) + 1) % ORDER.size()]


## The length of an ordinary-mouthed fish with this one's mouth.
static func mouth(row: Dictionary) -> float:
	var id := str(row.get("species_id", ""))
	var wide := WIDE if id in WIDE_MOUTHS else (SMALL if id in SMALL_MOUTHS else 1.0)
	return maxf(1.0, float(row.get("nominal_cm", FITS[DEFAULT]))) * wide


## The share of its bites a kind gives this size, LEAST to 1.
static func share(row: Dictionary, size: int) -> float:
	var off := log(mouth(row) / float(FITS[size])) / SPREAD
	return maxf(LEAST, exp(-.5 * off * off))


## BiteModel traits: species_id -> {"hook": {size: share}}.
static func bite_traits(catalog: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in catalog:
		var table := {}
		for size: int in ORDER: table[str(size)] = share(row, size)
		out[str(row.get("species_id", ""))] = {"hook": table}
	return out
