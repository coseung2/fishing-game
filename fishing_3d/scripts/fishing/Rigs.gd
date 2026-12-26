extends RefCounted
## Rigs the angler switches with Z while idle. Each rig puts the bait at one
## water column, and BiteModel weighs every species by how well that column
## suits it. Rigs are free for now: the shop, the wallet and the save format
## do not know about them.
##
## The default float rig sets no column, so its bites are exactly the bites
## the game had before rigs. Surface and sabiki rigs arrive with the places
## that use them.

const DEFAULT := "float"
const ORDER := ["float", "float_shallow", "float_deep", "bottom", "lure", "wakasagi"]

## column: where the bait sits ("" keeps the original draw).
## bait: bite bait that replaces the chosen bait ("" keeps it).
## fight: extra FightModel data while a fish is on.
const RIGS := {
	"float": {"title": "기본 찌 채비", "column": "", "bait": "",
		"hint": "어느 물고기에나 무난해요", "fight": {}},
	"float_shallow": {"title": "얕은 찌 채비", "column": "surface", "bait": "",
		"hint": "수면 가까이 노는 물고기가 잘 물어요", "fight": {"float_depth": 0.3, "min_float_depth": 0.2}},
	"float_deep": {"title": "깊은 찌 채비", "column": "mid", "bait": "",
		"hint": "중층을 도는 물고기가 잘 물어요", "fight": {"float_depth": 0.85}},
	"bottom": {"title": "바닥 채비", "column": "bottom", "bait": "",
		"hint": "바닥에 붙어 사는 물고기가 잘 물어요", "fight": {"float_depth": 8.0}},
	"lure": {"title": "루어", "column": "mid", "bait": "lure",
		"hint": "왼쪽 버튼으로 감고 멈추고, 오른쪽 버튼으로 톡 채거나 길게 당겨 루어를 움직여요", "fight": {"bait_key": "lure"}},
	"wakasagi": {"title": "빙어 채비", "column": "mid", "bait": "",
		"hint": "후지산 호숫가의 빙어 떼에 내리는 가지바늘이에요", "fight": {"float_depth": 0.85}},
	# 물안개 계곡의 여울에서만 쓰는 68 cm 견지대. 보통 채비 차례(ORDER)에는
	# 넣지 않고, 자리에 섰을 때만 고를 수 있다(scripts/fishing/Gyeonji.gd).
	"gyeonji": {"title": "견지대", "column": "", "bait": "",
		"hint": "여울에 들어서 견지대로 스침질해요", "fight": {}},
}

## The branched rig: small hooks one above the other on a single line, for a
## shoal that takes several at once. It does that only for its own fish in its
## own lake, on hooks of its own; anywhere else it fishes as the deep float.
const STRING := {"rig": "wakasagi", "place": "fuji_lake", "species": "bingeo", "hook": 3,
	"here": "빙어가 한 번에 세 마리까지 올라와요"}
## One fish up to the first of these rolls, two up to the second, else three.
const TOGETHER := [.50, .85]

## How much a species likes bait at each column, by where it usually feeds.
const SAME_COLUMN := 1.6
const NEAR_COLUMN := 1.0
const FAR_COLUMN := 0.4
const COLUMNS := ["surface", "mid", "bottom"]

## Where each catalog species usually feeds. A species missing here takes no
## column factor, so a new catalog row never vanishes because of a rig.
const FEEDS := {
	"mid_latitude_minnow": "surface",
	"mid_latitude_carp": "bottom",
	"mid_latitude_catfish": "bottom",
	"mid_latitude_bass": "mid",
	"mid_latitude_trout_or_salmon": "mid",
	"crucian_carp": "bottom",
	"shiri": "bottom",
	"northern_snakehead": "surface",
	"bluegill": "mid",
	"salchi": "surface",
	"bingeo": "mid",
	"julmolgae": "mid",
	"largemouth_bass": "mid",
	"mandarin_fish": "bottom",
	"predatory_carp": "surface",
	"nuchi": "bottom",
	"chammolgai": "mid",
	"huinjul": "mid",
	"choeo": "mid",
	"baengnyeoneo": "surface",
	"pale_chub": "surface",
	"pseudorasbora_parva": "mid",
	"rhodeus_uyekii": "mid",
	"tanakia_lanceolata": "mid",
	"tanakia_koreensis": "mid",
	"acheilognathus_yamatsutae": "mid",
	"dongjagae": "bottom",
	"misgurnus_anguillicaudatus": "bottom",
	"misgurnus_mizolepis": "bottom",
	"hemibarbus_longirostris": "bottom",
	"beodeulmaechi": "bottom",
	"pseudogobio_esocinus": "bottom",
	"tridentiger_brevispinis": "bottom",
	"sarcocheilichthys_variegatus_wakiyae": "bottom",
	"red_piranha": "mid",
	"black_piranha": "mid",
	"jaraqui": "mid",
	"tambaqui": "surface",
	"oscar": "mid",
	"peacock_bass": "mid",
	"silver_arowana": "surface",
	"redtail_catfish": "bottom",
	"tiger_shovelnose": "bottom",
	"payara": "mid",
	"aimara": "surface",
	"pirarucu": "surface",
	"alligator_gar": "surface",
	"black_crappie": "mid",
	"blue_catfish": "bottom",
	"bowfin": "mid",
	"chain_pickerel": "surface",
	"channel_catfish": "bottom",
	"flathead_catfish": "bottom",
	"freshwater_drum": "bottom",
	"redear_sunfish": "bottom",
	"spotted_gar": "surface",
	"warmouth": "mid",
	"white_crappie": "mid",
	"bengedom": "mid",
	"bokseom": "bottom",
	"bollak": "mid",
	"bungjangeo": "bottom",
	"dorumuk": "bottom",
	"gamseongdom": "bottom",
	"godeungeo": "mid",
	"hakgongchi": "surface",
	"imyeonsueo": "mid",
	"jeongaengi": "mid",
	"jopibollak": "bottom",
	"jwichi": "mid",
	"jwinoraemi": "bottom",
	"mangsangeo": "mid",
	"noraemi": "bottom",
	"yongchinollaegi": "bottom",
	"beodeulgae": "surface",
	"daeryukjonggae": "bottom",
	"dolgogi": "mid",
	"dukjunggae": "bottom",
	"eoreumchi": "bottom",
	"geumgangmochi": "surface",
	"kkeokji": "mid",
	"miyugi": "bottom",
	"nipponocypris_koreanus": "surface",
	"rhynchocypris_oxycephala": "surface",
	"saekomi": "bottom",
	"sancheoneo": "mid",
	"tunggari": "bottom",
	"yeolmogeo": "mid",
	"baegasari": "bottom",
	"chamjonggae": "bottom",
	"dolmaja": "bottom",
	"dongsari": "bottom",
	"eolrukdongsari": "bottom",
	"ginmolgae": "mid",
	"jagasari": "bottom",
	"kkuguri": "bottom",
	"milleo": "bottom",
	"nipponocypris_temminckii": "surface",
	"susumikkuri": "bottom",
	"waemaechi": "bottom",
	"baemjangeo": "bottom",
	"baendaengi": "mid",
	"euneo": "mid",
	"gasungeo": "surface",
	"hwangbok": "bottom",
	"hwangeo": "mid",
	"jeoneo": "mid",
	"jjangttungeo": "surface",
	"keungasigogi": "mid",
	"kkukjeogu": "bottom",
	"malttukmangdungeo": "surface",
	"munjeolmangduk": "bottom",
	"nalmangduk": "bottom",
	"pulmangduk": "bottom",
	"sungeo": "surface",
	"ungeo": "mid",
	"bangeo": "mid",
	"bulbollak": "mid",
	"busiri": "surface",
	"chamdarangeo": "surface",
	"chamjogi": "bottom",
	"daegu": "bottom",
	"dotsaechi": "surface",
	"gadarangeo": "surface",
	"galchi": "mid",
	"jaetbangeo": "mid",
	"mansaegi": "surface",
	"mineo": "bottom",
	"myeongtae": "bottom",
	"nunbolde": "bottom",
	"okdom": "bottom",
	"samchi": "mid",
	"buanjonggae": "bottom",
	"dolsangeo": "bottom",
	"ganeundolgogi": "mid",
	"kkeokjeogi": "mid",
	"kkochi_dongjagae": "bottom",
	"muknapjaru": "mid",
	"pseudopungtungia_nigra": "mid",
	"saemi": "bottom",
	"yeonjunmochi": "surface",
	"benjari": "mid",
	"beomdom": "mid",
	"borimyeol": "bottom",
	"bulkbari": "bottom",
	"chamdom": "bottom",
	"dokgasichi": "mid",
	"doldom": "bottom",
	"gaebollak": "bottom",
	"gangdamdom": "bottom",
	"hokdom": "bottom",
	"jabari": "bottom",
	"jaridom": "mid",
	"maljwichi": "mid",
	"miyeokchi": "bottom",
	"neungseongeo": "bottom",
	"nollaegi": "bottom",
	"samsegi": "bottom",
	"seongdae": "bottom",
	"sseombaengi": "bottom",
}


static func valid(id: String) -> bool:
	return RIGS.has(id)


static func info(id: String) -> Dictionary:
	return RIGS.get(id, RIGS[DEFAULT])


## Whether a rig is the branched one, in the lake it is made for.
static func strings(id: String, place: String) -> bool:
	return id == STRING.rig and place == STRING.place


## How many come up together, for one uniform roll in 0..1.
static func together(roll: float) -> int:
	return 1 + int(roll >= TOGETHER[0]) + int(roll >= TOGETHER[1])


static func next(id: String) -> String:
	var at := ORDER.find(id)
	return ORDER[(at + 1) % ORDER.size()]


## Multiplier for a species that feeds at `feeds` when the bait sits at `column`.
static func column_factor(feeds: String, column: String) -> float:
	var a := COLUMNS.find(feeds)
	var b := COLUMNS.find(column)
	if a < 0 or b < 0:
		return 1.0
	match absi(a - b):
		0: return SAME_COLUMN
		1: return NEAR_COLUMN
	return FAR_COLUMN


## BiteModel traits: species_id -> {"column": {column: multiplier}}.
static func bite_traits() -> Dictionary:
	var traits := {}
	for species_id in FEEDS:
		var table := {}
		for column in COLUMNS:
			table[column] = column_factor(FEEDS[species_id], column)
		traits[species_id] = {"column": table}
	return traits


## Bite conditions this rig adds. The default rig adds none.
static func conditions(id: String) -> Dictionary:
	var column: String = info(id).column
	return {} if column.is_empty() else {"column": column}
