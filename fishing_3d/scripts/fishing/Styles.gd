extends RefCounted
## How each place is fished. Every place has a way of fishing that suits its
## water: a rig (by the column it reaches) cast into a kind of spot (Spots)
## makes the fish that live there bite more readily. Casting the place's way
## is told once per kind of water, and the first landing at a new place gives
## a short tip on how the place is fished.
##
## A rule only raises the odds of fish the place already has, and only in a
## named kind of spot, so open water and shallows keep the draw that rigs and
## spots give them. New maps and their species bring their own rules here.

const Spots = preload("res://scripts/fishing/Spots.gd")

## place_id -> {
##   title: the way of fishing, tip: how to do it, told on the first landing,
##   rules: [{columns, spots, species: {species_id: factor},
##            title, hint: told when a cast lands this way}]
## }
const STYLES := {
	"mist_valley": {
		"title": "계곡 소 낚시",
		"tip": "깊어지는 소 가장자리에 찌를 깊게 맞추면 산천어와 열목어, 꺽지가 잘 물어요",
		"rules": [
			{"columns": ["mid"], "spots": ["dropoff", "deep"],
				"species": {"sancheoneo": 2.0, "yeolmogeo": 2.0, "kkeokji": 1.6},
				"title": "소 가장자리를 중층으로 지나요", "hint": "산천어와 열목어가 잘 물어요"},
		],
	},
	"solgae_bend": {
		"title": "굽이 따라 루어낚시",
		"tip": "여울을 건너 굽이마다 들러 보세요. 바위 뒤와 파인 둑 밑으로 루어를 감아 지나면 꺽지와 쏘가리가 덮쳐요",
		"rules": [
			{"columns": ["mid"], "spots": ["boulder"],
				"species": {"kkeokji": 2.6, "mandarin_fish": 1.6, "eolrukdongsari": 1.5},
				"title": "바위 뒤를 지나요", "hint": "꺽지가 숨어 있는 자리예요"},
			{"columns": ["mid"], "spots": ["undercut", "deep"],
				"species": {"mandarin_fish": 2.6, "predatory_carp": 1.8},
				"title": "그늘진 깊은 물을 지나요", "hint": "쏘가리가 노리는 자리예요"},
			{"columns": ["mid"], "spots": ["riffle"],
				"species": {"pale_chub": 3.0},
				"title": "여울을 가로질러요", "hint": "피라미가 떼로 쫓아와요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep", "undercut"],
				"species": {"mid_latitude_carp": 1.6, "mid_latitude_catfish": 1.8},
				"title": "굽이 소 바닥에 채비가 닿았어요", "hint": "잉어와 메기가 잘 물어요"},
		],
	},
	"estuary_breakwater": {
		"title": "방파제 골 공략",
		"tip": "방파제 앞 깊어지는 골을 중층으로 노리면 농어가, 바닥 채비를 넣으면 우럭과 감성돔이 잘 물어요",
		"rules": [
			{"columns": ["mid"], "spots": ["dropoff", "deep"],
				"species": {"mid_latitude_bass": 2.0},
				"title": "방파제 앞 골을 중층으로 노려요", "hint": "농어가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"jopibollak": 2.0, "gamseongdom": 1.8, "jwinoraemi": 1.8},
				"title": "테트라포드 앞 골 바닥에 닿았어요", "hint": "우럭과 감성돔이 잘 물어요"},
		],
	},
	"cypress_bayou": {
		"title": "뿌리 물길 바닥낚시",
		"tip": "나무뿌리 사이 깊은 물길에 바닥 채비를 넣으면 메기가, 물가에 얕은 찌를 띄우면 블루길이 잘 물어요",
		"rules": [
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"channel_catfish": 2.2, "blue_catfish": 2.2, "flathead_catfish": 2.2},
				"title": "뿌리 사이 물길 바닥에 닿았어요", "hint": "메기가 잘 물어요"},
			{"columns": ["surface"], "spots": ["edge"],
				"species": {"bluegill": 1.8},
				"title": "뿌리 그늘 물가에 찌를 띄웠어요", "hint": "블루길이 잘 물어요"},
		],
	},
	"fuji_lake": {
		"title": "호수 깊은 찌낚시",
		"tip": "물가에서 멀리 깊은 곳에 찌를 깊게 맞추면 송어가 잘 물어요",
		"rules": [
			{"columns": ["mid"], "spots": ["deep"],
				"species": {"mid_latitude_trout_or_salmon": 2.0},
				"title": "깊은 호수 중층을 노려요", "hint": "송어가 잘 물어요"},
		],
	},
	"amazon_blackwater": {
		"title": "흑수 강 물길 낚시",
		"tip": "깊은 물길은 바닥 채비로, 물가 가장자리는 얕은 찌나 루어로 노려요",
		"rules": [
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"redtail_catfish": 2.0, "tiger_shovelnose": 2.0},
				"title": "검은 물 바닥에 채비가 닿았어요", "hint": "레드테일캣피시와 타이거쇼벨노즈가 잘 물어요"},
			{"columns": ["surface"], "spots": ["edge"],
				"species": {"silver_arowana": 1.8},
				"title": "물가 가장자리 수면에 찌를 띄웠어요", "hint": "실버아로와나가 잘 물어요"},
			{"columns": ["mid"], "spots": ["edge"],
				"species": {"peacock_bass": 1.8},
				"title": "물가 가장자리 중층을 노려요", "hint": "피코크배스가 잘 물어요"},
		],
	},
	"tidal_flat": {
		"title": "갯골 망둥어 낚시",
		"tip": "갯골 깊은 바닥에 바닥 채비를 넣으면 문절망둑과 풀망둑이, 갯벌 가장자리에 얕은 찌를 띄우면 숭어와 짱뚱어가 잘 물어요",
		"rules": [
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"munjeolmangduk": 2.0, "pulmangduk": 2.0, "hwangbok": 1.6},
				"title": "갯골 바닥에 채비가 닿았어요", "hint": "문절망둑과 풀망둑이 잘 물어요"},
			{"columns": ["surface"], "spots": ["edge"],
				"species": {"sungeo": 1.8, "gasungeo": 1.8, "jjangttungeo": 1.8, "malttukmangdungeo": 1.8},
				"title": "갯벌 가장자리에 찌를 띄웠어요", "hint": "숭어와 짱뚱어가 잘 물어요"},
		],
	},
	"open_sea": {
		"title": "여 위 선상낚시",
		"tip": "여 바닥까지 바닥 채비를 내리면 옥돔과 참조기가, 중층을 루어로 훑으면 방어와 부시리가 잘 물어요",
		"rules": [
			{"columns": ["bottom"], "spots": ["deep", "dropoff"],
				"species": {"okdom": 1.8, "nunbolde": 1.8, "chamjogi": 1.8},
				"title": "여 바닥에 채비가 닿았어요", "hint": "옥돔과 참조기가 잘 물어요"},
			{"columns": ["mid"], "spots": ["deep", "dropoff"],
				"species": {"bangeo": 1.8, "busiri": 1.8, "samchi": 1.6},
				"title": "여 위 중층을 훑어요", "hint": "방어와 부시리가 잘 물어요"},
		],
	},
	"jeju_rocks": {
		"title": "갯바위 찌낚시",
		"tip": "갯바위 가장자리를 중층 찌로 흘리면 벵에돔과 자리돔이, 깊어지는 골 바닥에 바닥 채비를 넣으면 돌돔과 참돔이 잘 물어요",
		"rules": [
			{"columns": ["mid"], "spots": ["edge", "dropoff"],
				"species": {"bengedom": 1.8, "jaridom": 1.6, "benjari": 1.6},
				"title": "갯바위 가장자리를 중층 찌가 흘러요", "hint": "벵에돔과 자리돔이 잘 물어요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"doldom": 1.8, "chamdom": 1.6, "jabari": 1.6},
				"title": "깊어지는 골 바닥에 채비가 닿았어요", "hint": "돌돔과 참돔이 잘 물어요"},
		],
	},
	"casimbu_riffle": {
		"title": "여울 아래 소 찌낚시",
		"tip": "바위턱 앞 깊어지는 골에 찌를 깊게 흘려요",
		"rules": [
			{"columns": ["mid"], "spots": ["edge", "dropoff"],
				"species": {"mid_latitude_catfish": 1.6},
				"title": "바위턱 앞 골을 찌가 흘러요", "hint": "메기가 기다리는 자리예요"},
		],
	},
	"sanbit_reservoir": {
		"title": "저수지 바닥낚시",
		"tip": "바닥 채비를 같은 자리에 거듭 던져 물고기를 모으고, 낚싯대를 내려놓고 방울 소리를 기다려 보세요",
		"rules": [
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"mid_latitude_carp": 1.8, "crucian_carp": 1.8, "mid_latitude_catfish": 2.2,
					"dongjagae": 1.8, "nuchi": 1.5},
				"title": "깊어지는 골 바닥에 채비가 닿았어요", "hint": "잉어와 붕어, 메기가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["edge"],
				"species": {"crucian_carp": 1.6, "misgurnus_mizolepis": 1.5, "misgurnus_anguillicaudatus": 1.5},
				"title": "물가 가장자리 바닥에 채비가 닿았어요", "hint": "붕어와 미꾸라지, 미꾸리가 잘 물어요"},
			{"columns": ["mid"], "spots": ["edge", "dropoff"],
				"species": {"largemouth_bass": 1.6},
				"title": "물가 가장자리 중층을 노려요", "hint": "큰입배스가 잘 물어요"},
		],
	},
}


static func has_style(place: String) -> bool:
	return STYLES.has(place)


## The "style" condition for BiteModel: place, column and spot together, or
## "" where the place has no style or the line is not in a named spot.
static func condition(place: String, conditions: Dictionary) -> String:
	if not has_style(place) or not conditions.has("spot"):
		return ""
	return "%s|%s|%s" % [place, str(conditions.get("column", "")), str(conditions.spot)]


## species_id -> {"style": {condition: factor}} for BiteModel. Rules that
## meet at the same condition multiply.
static func bite_traits() -> Dictionary:
	var out := {}
	for place in STYLES:
		for rule in STYLES[place].rules:
			for species_id in rule.species:
				var own: Dictionary = out.get(species_id, {})
				var table: Dictionary = own.get("style", {})
				for column in rule.columns:
					for spot in rule.spots:
						var key := "%s|%s|%s" % [place, column, spot]
						table[key] = float(table.get(key, 1.0)) * float(rule.species[species_id])
				own["style"] = table
				out[species_id] = own
	return out


## The rule a cast fits, or {} when it is not fished the place's way.
static func fit(place: String, column: String, spot: String) -> Dictionary:
	if not has_style(place):
		return {}
	for rule in STYLES[place].rules:
		if column in rule.columns and spot in rule.spots:
			return rule
	return {}
