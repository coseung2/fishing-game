extends RefCounted
## What each bait is and who takes it. Where the schools are laid out
## (Schools), a kind takes each bait by its own share: 1 for what it feeds on,
## less for what it will make do with, and SELDOM for the rest, so no bait
## shuts a fish out. The share goes in as one more bite condition ("taste"),
## beside school, hook, layer and hour, and a bait that few of the fish about
## care for waits longer (Angling._draw_species).
##
## A lure is a rig of its own and is not judged here (LureMoves).

## The order B turns them over in. The first two are for every water, the
## others for places with schools; a small live fish is put on with N.
const ORDER := ["worm", "shrimp", "paste", "maggot", "corn"]
const EVERYWHERE := 2
## Krill on the hook and chum thrown in after it with every cast, for the rocks
## where the tide carries chum (Chum). The fish take the krill as they do shrimp.
const CHUM_BAIT := "chum"
const SEA := ["worm", "shrimp", CHUM_BAIT]
const LIVE := "minnow"
const WORDS := {"worm": "지렁이", "shrimp": "새우", "paste": "떡밥", "maggot": "구더기", "corn": "옥수수",
	"minnow": "작은 물고기", "lure": "루어", "chum": "크릴과 밑밥"}
const HINTS := {"worm": "무엇이든 무난하게 물어요", "shrimp": "지렁이보다 큰 물고기를 노려요",
	"paste": "붕어와 잉어, 납자루가 좋아하고 물고기를 모아요", "maggot": "빙어와 몰개처럼 작은 물고기가 좋아해요",
	"corn": "잉어와 초어가 좋아해요. 입질은 더뎌요", "minnow": "메기와 쏘가리 같은 육식어를 노려요",
	"chum": "던질 때마다 밑밥이 들어가 물살에 흘러요"}
## Said when B or N puts one on.
const TOLD := {"worm": "지렁이 미끼: 무엇이든 무난하게 물어요",
	"shrimp": "새우 미끼: 지렁이보다 큰 물고기를 노려요",
	"paste": "떡밥 미끼: 붕어와 잉어, 납자루가 좋아하고 물고기를 모아요",
	"maggot": "구더기 미끼: 빙어와 몰개처럼 작은 물고기가 좋아해요",
	"corn": "옥수수 미끼: 잉어와 초어가 좋아해요. 입질은 더뎌요",
	"minnow": "작은 물고기 미끼: 메기와 쏘가리 같은 육식어를 노려요",
	"chum": "크릴과 밑밥: 던질 때마다 밑밥이 들어가 물살에 흘러요"}
## How much each landing feeds the water against a worm (Groundbait).
const CHUM := {"paste": 1.8, "corn": 1.3}

const Chum := preload("res://scripts/fishing/Chum.gd")

const SELDOM := .005
## Where bait is told apart without schools laid out: worm and shrimp only.
const TOLD_AT := ["tidal_flat"]
## From this share on, a bait counts as one the kind likes (the fish book).
const LIKED := .5
## worm, shrimp, paste, maggot, corn, small live fish. By how each is usually
## fished for in Korea; 0 stands for SELDOM.
const TASTE := {
	"mid_latitude_minnow": [.3, .05, .5, 1, 0, 0],
	"mid_latitude_carp": [.4, .1, 1, .1, 1, 0],
	"mid_latitude_catfish": [.8, .7, 0, 0, 0, 1],
	"mid_latitude_bass": [.1, .5, 0, 0, 0, 1],
	"mid_latitude_trout_or_salmon": [.3, .35, 0, .15, .1, 1],
	"crucian_carp": [.7, .6, 1, .2, .6, 0],
	"shiri": [1, .05, 0, 1, 0, 0],
	"northern_snakehead": [.3, .3, 0, 0, 0, 1],
	"bluegill": [1, .8, .2, .8, .05, .1],
	"salchi": [.4, .1, .8, 1, 0, 0],
	"bingeo": [.3, .05, .05, 1, 0, 0],
	"julmolgae": [.5, .05, .4, 1, 0, 0],
	"largemouth_bass": [.35, .6, 0, 0, 0, 1],
	"mandarin_fish": [.1, .6, 0, 0, 0, 1],
	"predatory_carp": [.3, .3, .2, .1, 0, 1],
	"nuchi": [1, .1, .8, .5, .2, 0],
	"chammolgai": [.5, .05, .5, 1, 0, 0],
	"huinjul": [.2, 0, 1, .8, 0, 0],
	"choeo": [.1, 0, .5, 0, 1, 0],
	"baengnyeoneo": [.05, 0, 1, 0, .05, 0],
	"pale_chub": [.7, .1, .5, 1, 0, 0],
	"pseudorasbora_parva": [.4, .05, .8, 1, 0, 0],
	"rhodeus_uyekii": [.2, 0, 1, .8, 0, 0],
	"tanakia_lanceolata": [.3, 0, 1, .8, 0, 0],
	"tanakia_koreensis": [.5, 0, .5, 1, 0, 0],
	"acheilognathus_yamatsutae": [.2, 0, 1, .8, 0, 0],
	"dongjagae": [1, .5, .05, .3, 0, .15],
	"misgurnus_anguillicaudatus": [1, .05, .2, .4, 0, 0],
	"misgurnus_mizolepis": [1, .05, .2, .4, 0, 0],
	"hemibarbus_longirostris": [1, .1, .3, .8, 0, 0],
	"beodeulmaechi": [1, .1, .2, .5, 0, 0],
	"pseudogobio_esocinus": [1, .1, .1, .8, 0, 0],
	"tridentiger_brevispinis": [1, .5, 0, .4, 0, .05],
	"sarcocheilichthys_variegatus_wakiyae": [1, .3, .05, .5, 0, 0],
	# The creek of the flat: gobies are fished with lugworm above all, while
	# mullet and skippers, which graze the mud, take any bait seldom.
	"munjeolmangduk": [1, .3, 0, 0, 0, .2],
	"pulmangduk": [1, .35, 0, 0, 0, .3],
	"nalmangduk": [1, .3, 0, 0, 0, 0],
	"kkukjeogu": [1, .4, 0, 0, 0, .2],
	"sungeo": [.6, .2, .4, .1, 0, 0],
	"gasungeo": [.6, .2, .4, .1, 0, 0],
	"jjangttungeo": [.3, .05, 0, 0, 0, 0],
	"malttukmangdungeo": [.4, .15, 0, 0, 0, 0],
	"hwangbok": [.6, 1, 0, 0, 0, .4],
	"baemjangeo": [1, .5, 0, 0, 0, .8],
	"keungasigogi": [1, .2, 0, .6, 0, 0],
	"gamseongdom": [1, 1, 0, 0, .6, .1],
	"hakgongchi": [.6, 1, 0, .2, 0, 0],
	"hwangeo": [1, .4, .5, .6, .2, .1],
	"euneo": [.3, .05, 0, .3, 0, 0],
	"baendaengi": [.6, 1, 0, .1, 0, 0],
	"jeoneo": [.5, .8, .2, .1, 0, 0],
	"ungeo": [.5, 1, 0, .1, 0, .2],
}


## The baits to be had at a place, in the order B turns them over.
static func at_place(place: String) -> Array:
	return SEA if Chum.FLOWING.has(place) else ORDER


## Where the bait at one place in a list stands in another; a worm if nowhere.
static func kept(from: Array, at: int, to: Array) -> int:
	return maxi(0, to.find(from[at])) if at >= 0 and at < from.size() else 0


## What the fish find on the hook with this bait chosen.
static func on_hook(bait: String) -> String:
	return "shrimp" if bait == CHUM_BAIT else bait


static func _at(bait: String) -> int:
	return ORDER.size() if bait == LIVE else ORDER.find(bait)


## The share of its bites a kind gives this bait; 1 where none is told.
static func share(species: String, bait: String) -> float:
	var at := _at(bait)
	return maxf(SELDOM, float(TASTE[species][at])) if at >= 0 and TASTE.has(species) else 1.0


## BiteModel traits. A bait in the row's own list already counts twice there,
## which is taken back so that the share is all that tells baits apart.
static func bite_traits(catalog: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in catalog:
		var id := str(row.get("species_id", ""))
		if not TASTE.has(id): continue
		var table := {}
		for bait: String in ORDER + [LIVE]:
			table[bait] = share(id, bait) * (.5 if bait in row.get("baits", []) else 1.0)
		out[id] = {"taste": table}
	return out


## The baits a kind likes, in the book's order; told: whether the water at hand
## has the reservoir's baits.
static func liked(row: Dictionary, told := true) -> Array:
	var id := str(row.get("species_id", ""))
	var own: Array = row.get("baits", [])
	if not told or not TASTE.has(id): return own
	var out: Array = (ORDER + [LIVE]).filter(func(bait: String) -> bool: return share(id, bait) >= LIKED)
	return out + (["lure"] if "lure" in own else [])
