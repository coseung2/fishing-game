extends RefCounted
## How each place is fished. Every place has a way of fishing that suits its
## water: a rig (by the column it reaches) cast into a kind of spot (Spots)
## makes the fish that live there bite more readily. A rule may name the
## hours it holds in (`times`) and the tides (`tides`); without them it always holds. Nothing of
## it is told on the water: the lodge's page lists it (rows).
##
## A rule only raises the odds of fish the place already has, and only in a
## named kind of spot, so open water and shallows keep the draw that rigs and
## spots give them. New maps and their species bring their own rules here.

const Spots = preload("res://scripts/fishing/Spots.gd")
const RigGuide = preload("res://scripts/fishing/RigGuide.gd")
## The four parts of the day, in the order a rule's `times` may name them.
const PERIODS := ["dawn", "day", "dusk", "night"]
## What a rule's `tides` may name (Tides.STAGES).
const TIDES := ["low", "flood", "high", "ebb"]

## place_id -> {
##   title: the way of fishing, tip: how to do it,
##   rules: [{columns, spots, species: {species_id: factor}, times?, tides?,
##            hint: what bites there this way}]
## }
const STYLES := {
	"mist_valley": {
		"title": "솟는 산천어 낚시",
		"tip": "해 질 녘과 새벽에 날벌레를 먹으려고 물고기가 솟아요. 솟은 자리에 얕은 찌를 바로 얹으면 산천어가 물어요. 깊은 소의 중층에는 꺽지가 있어요",
		"rules": [
			{"columns": ["mid"], "spots": ["dropoff", "deep"],
				"species": {"kkeokji": 1.8},
				"hint": "꺽지가 잘 물어요"},
		],
	},
	"solgae_bend": {
		"title": "굽이 따라 루어낚시",
		"tip": "바위 뒤와 둑 밑에는 임자가 하나씩 있어요. 한 번 걸리면 놀라 그 자리는 비니 다음 자리로 걸어가요. 낮에는 바위 뒤 꺽지와 둑 밑 쏘가리를, 밤에는 여울로 나온 쏘가리를 루어로 노려요",
		"rules": [
			{"columns": ["mid"], "spots": ["boulder"], "times": ["day", "dawn", "dusk"],
				"species": {"kkeokji": 2.6, "mandarin_fish": 1.6, "eolrukdongsari": 1.5},
				"hint": "꺽지가 숨어 있는 자리예요"},
			{"columns": ["mid"], "spots": ["undercut", "deep"], "times": ["day", "dawn", "dusk"],
				"species": {"mandarin_fish": 2.6, "predatory_carp": 1.8},
				"hint": "쏘가리가 노리는 자리예요"},
			{"columns": ["mid"], "spots": ["riffle"], "times": ["day", "dawn", "dusk"],
				"species": {"pale_chub": 3.0},
				"hint": "피라미가 떼로 쫓아와요"},
			{"columns": ["mid"], "spots": ["riffle"], "times": ["night"],
				"species": {"mandarin_fish": 4.0},
				"hint": "쏘가리가 여울로 사냥을 나왔어요"},
			{"columns": ["mid"], "spots": ["undercut", "deep"], "times": ["night"],
				"species": {"mandarin_fish": 2.2},
				"hint": "쏘가리가 노리는 자리예요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep", "undercut"],
				"species": {"mid_latitude_carp": 1.6, "mid_latitude_catfish": 1.8},
				"hint": "잉어와 메기가 잘 물어요"},
		],
	},
	"estuary_breakwater": {
		"title": "방파제 골 공략",
		"tip": "방파제 앞 깊어지는 골을 중층으로 노리면 농어가, 바닥 채비를 넣으면 우럭과 감성돔이 잘 물어요",
		"rules": [
			{"columns": ["mid"], "spots": ["dropoff", "deep"],
				"species": {"mid_latitude_bass": 2.0},
				"hint": "농어가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"jopibollak": 2.0, "gamseongdom": 1.8, "jwinoraemi": 1.8},
				"hint": "우럭과 감성돔이 잘 물어요"},
		],
	},
	"cypress_bayou": {
		"title": "세 대로 하는 밤 메기낚시",
		"tip": "해가 지면 바닥 채비 세 대를 물가의 얕은 턱, 낙우송 곁, 깊은 물길에 하나씩 펴고 방울을 기다려요. 자리마다 다른 메기가 물어요. 낮에는 나무 곁 깊은 찌에 크래피가 물어요",
		"rules": [
			{"columns": ["bottom"], "spots": ["edge"], "times": ["dusk", "night"],
				"species": {"channel_catfish": 2.4},
				"hint": "채널메기가 얕은 턱으로 올라왔어요"},
			{"columns": ["bottom"], "spots": ["sunken"], "times": ["dusk", "night"],
				"species": {"flathead_catfish": 2.6},
				"hint": "플랫헤드메기가 나무 곁에서 사냥해요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"blue_catfish": 3.0, "flathead_catfish": 1.6},
				"hint": "블루메기가 잘 물어요"},
			{"columns": ["mid"], "spots": ["sunken"], "times": ["dawn", "day"],
				"species": {"black_crappie": 1.8, "white_crappie": 1.8},
				"hint": "크래피가 나무 곁에 모여 있어요"},
			{"columns": ["surface"], "spots": ["edge"],
				"species": {"bluegill": 1.8},
				"hint": "블루길이 잘 물어요"},
		],
	},
	"fuji_lake": {
		"title": "호수 중층 빙어낚시",
		"tip": "깊은 물에 빙어 떼가 돌아다녀요. 잔교와 산책로를 걸어 잔물결이 이는 떼를 찾고, 그 위에 빙어 채비를 내리면 한 번에 세 마리까지 올라와요. 떼가 떠나면 따라가요",
		"rules": [
			{"columns": ["mid"], "spots": ["deep"],
				"species": {"bingeo": 2.4, "mid_latitude_trout_or_salmon": 1.4},
				"hint": "깊은 곳 중층에 빙어 떼가 있어요"},
		],
	},
	"amazon_blackwater": {
		"title": "흑수 강 물길 낚시",
		"tip": "깊은 물길은 바닥 채비로, 물가 가장자리는 얕은 찌나 루어로 노려요",
		"rules": [
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"redtail_catfish": 2.0, "tiger_shovelnose": 2.0},
				"hint": "레드테일캣피시와 타이거쇼벨노즈가 잘 물어요"},
			{"columns": ["surface"], "spots": ["edge"],
				"species": {"silver_arowana": 1.8},
				"hint": "실버아로와나가 잘 물어요"},
			{"columns": ["mid"], "spots": ["edge"],
				"species": {"peacock_bass": 1.8},
				"hint": "피코크배스가 잘 물어요"},
		],
	},
	"tidal_flat": {
		"title": "갯골 망둥어 낚시",
		"tip": "망둥어는 물을 따라다녀요. 들물에는 발 앞, 만조에는 멀리, 날물과 간조에는 갯골 가운데 바닥을 노려요. 갯벌 가장자리의 얕은 찌에는 숭어가 물어요",
		"rules": [
			{"columns": ["bottom"], "spots": ["edge"], "tides": ["flood"],
				"species": {"munjeolmangduk": 3.0, "pulmangduk": 3.0, "nalmangduk": 2.0, "kkukjeogu": 2.0},
				"hint": "문절망둑과 풀망둑이 물을 따라 발 앞까지 왔어요"},
			{"columns": ["bottom"], "spots": ["deep", "dropoff"], "tides": ["high"],
				"species": {"munjeolmangduk": 1.5, "pulmangduk": 1.5},
				"hint": "문절망둑과 풀망둑이 넓게 퍼졌어요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep"], "tides": ["ebb", "low"],
				"species": {"munjeolmangduk": 1.6, "pulmangduk": 1.6, "hwangbok": 1.6},
				"hint": "문절망둑과 풀망둑이 물길로 내려갔어요"},
			{"columns": ["surface"], "spots": ["edge"],
				"species": {"sungeo": 1.8, "gasungeo": 1.8, "jjangttungeo": 1.8, "malttukmangdungeo": 1.8},
				"hint": "숭어와 짱뚱어가 잘 물어요"},
		],
	},
	"open_sea": {
		"title": "새떼를 쫓는 선상낚시",
		"tip": "갈색 새떼가 내리꽂는 물 앞쪽으로 루어를 던지면 회유어가, 새가 없으면 여 바닥에서 옥돔이 잘 물어요",
		"rules": [
			{"columns": ["bottom"], "spots": ["deep", "dropoff"],
				"species": {"okdom": 1.8, "nunbolde": 1.8, "chamjogi": 1.8},
				"hint": "옥돔과 참조기가 잘 물어요"},
		],
	},
	"jeju_rocks": {
		"title": "갯바위 찌낚시",
		"tip": "크릴과 밑밥을 달면 밑밥이 물살에 흘러요. 30초쯤 뒤 그 띠가 흘러간 자리에 깊은 찌를 이어 던지면 벵에돔이 모이고, 떠오르면 얕은 찌로 바꿔요. 발밑에 짧게 던져 두면 잡어가 거기 묶여요",
		"rules": [
			{"columns": ["mid"], "spots": ["edge", "dropoff"],
				"species": {"bengedom": 1.8, "benjari": 1.6},
				"hint": "벵에돔과 벤자리가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["dropoff", "deep"],
				"species": {"doldom": 1.8, "chamdom": 1.6, "jabari": 1.6},
				"hint": "돌돔과 참돔이 잘 물어요"},
		],
	},
	"casimbu_riffle": {
		"title": "여울 아래 자리별 낚시",
		"tip": "여울 아래 깊은 소의 중층은 새벽과 해 질 녘에 파야라가, 물가 가장자리의 중층은 피코크배스가, 낮의 수면 가장자리는 탐바키가 노려요",
		"rules": [
			{"columns": ["mid"], "spots": ["dropoff", "deep"], "times": ["dawn", "dusk"],
				"species": {"payara": 2.4},
				"hint": "파야라가 깊은 소에서 노려요"},
			{"columns": ["mid"], "spots": ["edge"], "times": ["dawn", "day", "dusk"],
				"species": {"peacock_bass": 1.8},
				"hint": "피코크배스가 가장자리에서 잘 물어요"},
			{"columns": ["surface"], "spots": ["edge"], "times": ["day"],
				"species": {"tambaqui": 1.6},
				"hint": "탐바키가 수면 가장자리에서 잘 물어요"},
		],
	},
	"sanbit_reservoir": {
		"title": "저수지 바닥낚시",
		"tip": "밤에는 바닥 채비를 같은 자리에 거듭 던져 물고기를 모으고, 낮에는 중층 루어로 배스를 노려 보세요",
		"rules": [
			{"columns": ["bottom"], "spots": ["hollow", "dropoff", "deep"], "times": ["night"],
				"species": {"crucian_carp": 2.4, "mid_latitude_carp": 2.2, "mid_latitude_catfish": 2.4, "dongjagae": 2.0},
				"hint": "붕어와 잉어, 메기가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["hollow", "dropoff", "deep"], "times": ["dawn", "dusk"],
				"species": {"mid_latitude_carp": 1.8, "crucian_carp": 1.8, "nuchi": 1.6, "mid_latitude_catfish": 1.6},
				"hint": "잉어와 붕어, 누치가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["hollow", "dropoff", "deep"], "times": ["day"],
				"species": {"mid_latitude_carp": 1.3, "nuchi": 1.4},
				"hint": "잉어와 누치가 잘 물어요"},
			{"columns": ["bottom"], "spots": ["weedline", "edge"], "times": ["dawn", "dusk", "night"],
				"species": {"crucian_carp": 2.2, "misgurnus_mizolepis": 1.4, "misgurnus_anguillicaudatus": 1.4},
				"hint": "붕어와 미꾸라지, 미꾸리가 잘 물어요"},
			{"columns": ["mid"], "spots": ["sunken", "weedline", "edge"], "times": ["day", "dawn", "dusk"],
				"species": {"largemouth_bass": 2.4},
				"hint": "큰입배스가 잘 물어요"},
		],
	},
}


static func has_style(place: String) -> bool:
	return STYLES.has(place)


## How a place is fished, for the lodge's page, as {title, text}: its way, then
## the waters where something bites at this hour, those that say the same in one.
static func rows(place: String, time: String, tide: String = "") -> Array:
	if not has_style(place):
		return []
	var said := [{"title": STYLES[place].title, "text": STYLES[place].tip}]
	var waters := []
	for rule in STYLES[place].rules:
		for spot in rule.spots:
			if spot not in waters: waters.append(spot)
	var alike := {}
	for spot in waters:
		var bites := PackedStringArray()
		for rule in STYLES[place].rules:
			if spot in rule.spots and time in rule.get("times", PERIODS) and (not rule.has("tides") or tide in rule.tides):
				for column in rule.columns: bites.append("지금 %s: %s" % [RigGuide.COLUMN_WORDS[column], rule.hint])
		if bites.is_empty(): continue
		var text := ". ".join(bites)
		if not alike.has(text): alike[text] = PackedStringArray()
		alike[text].append(Spots.SPOTS[spot].title)
	for text: String in alike: said.append({"title": "·".join(alike[text]), "text": text})
	said.append({"title": "물고기가 솟은 자리", "text": "바로 던지면 수면과 중층 물고기가 잘 물어요"})
	return said


## The "style" condition for BiteModel: place, column, spot and time together
## (a missing time counts as day), or "" where the place has no style or the
## line is not in a named spot.
## Where the way turns with the tide, the stage comes last.
static func condition(place: String, conditions: Dictionary) -> String:
	if not has_style(place) or not conditions.has("spot"):
		return ""
	var said := "%s|%s|%s|%s" % [place, str(conditions.get("column", "")), str(conditions.spot), str(conditions.get("time", "day"))]
	return "%s|%s" % [said, str(conditions.get("tide", ""))] if turns(place) else said


## Whether the place's way changes with the tide.
static func turns(place: String) -> bool:
	return has_style(place) and STYLES[place].rules.any(func(rule: Dictionary) -> bool: return rule.has("tides"))


## species_id -> {"style": {condition: factor}} for BiteModel. Rules that
## meet at the same condition multiply; a rule without `times` fills all four.
static func bite_traits() -> Dictionary:
	var out := {}
	for place in STYLES:
		for rule in STYLES[place].rules:
			var times: Array = rule.get("times", PERIODS)
			var tides: Array = rule.get("tides", TIDES + [""]) if turns(place) else []
			for species_id in rule.species:
				var own: Dictionary = out.get(species_id, {})
				var table: Dictionary = own.get("style", {})
				for column in rule.columns:
					for spot in rule.spots:
						for time in times:
							var key := "%s|%s|%s|%s" % [place, column, spot, time]
							for one in [key] if tides.is_empty() else tides.map(func(tide): return "%s|%s" % [key, tide]):
								table[one] = float(table.get(one, 1.0)) * float(rule.species[species_id])
				own["style"] = table
				out[species_id] = own
	return out


## The rule a cast fits, or {} when it is not fished the place's way then.
static func fit(place: String, column: String, spot: String, time: String = "day", tide: String = "") -> Dictionary:
	if not has_style(place):
		return {}
	for rule in STYLES[place].rules:
		if column in rule.columns and spot in rule.spots and (not rule.has("times") or time in rule.times) and (not rule.has("tides") or tide in rule.tides):
			return rule
	return {}
