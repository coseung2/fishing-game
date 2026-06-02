class_name AquariumCatalog
extends RefCounted
##
# AquariumCatalog — 장식 아이템 + 세트보너스 카탈로그 (정적 데이터)
#
# Phase 0 (Codex Merge): 확장된 장식 데이터 + 3종 세트보너스 정의.
# mesh_path는 Phase 1에서 채움.
##

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")


const ITEMS := {
	# ---- 돌 ----
	"stone_small": {
		"label": "둥근돌 (S)",
		"cat": "rock",
		"theme": "freshwater",
		"tags": ["natural", "stone"],
		"appeal": 3,
		"layer": "background",
		"size": "small",
		"cost": 50,
		"occ": Vector3(0.5, 0.4, 0.5),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "stone_small",
		"desc": "작고 둥근 강돌. 바닥 포인트용.",
	},
	"stone_medium": {
		"label": "둥근돌 (M)",
		"cat": "rock",
		"theme": "freshwater",
		"tags": ["natural", "stone"],
		"appeal": 5,
		"layer": "midground",
		"size": "medium",
		"cost": 100,
		"occ": Vector3(0.8, 0.6, 0.8),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "stone_medium",
		"desc": "중간 크기의 자연석. 수초와 잘 어울림.",
	},

	# ---- 유목 ----
	"drifwood_small": {
		"label": "드리프트우드 (S)",
		"cat": "wood",
		"theme": "freshwater",
		"tags": ["natural", "wood"],
		"appeal": 6,
		"layer": "midground",
		"size": "medium",
		"cost": 200,
		"occ": Vector3(1.2, 0.5, 0.6),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "drifwood_small",
		"desc": "작은 유목. 수초나 이끼를 붙이면 더 자연스러움.",
	},

	# ---- 수초 ----
	"plant_narrow": {
		"label": "가는잎 수초",
		"cat": "plant",
		"theme": "freshwater",
		"tags": ["natural", "plant"],
		"appeal": 4,
		"layer": "background",
		"size": "tall",
		"cost": 80,
		"occ": Vector3(0.3, 0.8, 0.3),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "plant_narrow",
		"desc": "길고 가느다란 배경 수초. 키우기 쉬움.",
	},
	"plant_broad": {
		"label": "넓은잎 수초",
		"cat": "plant",
		"theme": "freshwater",
		"tags": ["natural", "plant"],
		"appeal": 5,
		"layer": "midground",
		"size": "medium",
		"cost": 150,
		"occ": Vector3(0.5, 0.7, 0.5),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "plant_broad",
		"desc": "둥글고 넓은 잎의 수초. 중앙 포인트용.",
	},

	# ---- 장식 ----
	"coral_small": {
		"label": "인공산호 (S)",
		"cat": "deco",
		"theme": "saltwater",
		"tags": ["coral", "ocean"],
		"appeal": 7,
		"layer": "midground",
		"size": "small",
		"cost": 120,
		"occ": Vector3(0.4, 0.3, 0.4),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "coral_small",
		"desc": "작은 인공 산호. 해수어항 포인트.",
	},
	"shell": {
		"label": "조개껍질",
		"cat": "deco",
		"theme": "universal",
		"tags": ["natural", "shell"],
		"appeal": 4,
		"layer": "foreground",
		"size": "small",
		"cost": 60,
		"occ": Vector3(0.3, 0.15, 0.25),
		"surfaces": [AquariumDataRef.Surface.FLOOR, AquariumDataRef.Surface.WALL],
		"mesh": "",
		"asset_key": "shell",
		"desc": "소라껍데기. 숨는 물고기가 좋아함.",
	},
	"mini_castle": {
		"label": "미니 성",
		"cat": "deco",
		"theme": "universal",
		"tags": ["ornament", "deco"],
		"appeal": 12,
		"layer": "midground",
		"size": "large",
		"cost": 500,
		"occ": Vector3(1.2, 1.0, 1.0),
		"surfaces": [AquariumDataRef.Surface.FLOOR],
		"mesh": "",
		"asset_key": "mini_castle",
		"desc": "작은 중세 성 모형. 구경거리로 제격.",
	},
}

# 카테고리 목록 (UI 브라우저 순서)
const CATEGORIES := ["rock", "wood", "plant", "deco"]
const CATEGORY_LABELS := {
	"rock": "돌",
	"wood": "유목",
	"plant": "수초",
	"deco": "장식품",
}

# item_id 목록 (전체)
const ALL_IDS := [
	"stone_small", "stone_medium", "drifwood_small",
	"plant_narrow", "plant_broad",
	"coral_small", "shell", "mini_castle",
]


# ---- 세트 보너스 정의 ----
const SET_BONUSES := {
	"freshwater_nature": {
		"label": "민물 자연 세트",
		"decor_tag_reqs": {"natural": 3, "plant": 2},
		"decor_theme_reqs": {"freshwater": 2},
		"fish_habitat_reqs": {},
		"fish_rarity_reqs": {},
		"fish_min_count": 2,
		"_fish_habitat_any": ["river", "lake", "stream", "pond"],
		"income_multiplier": 1.12,
		"comfort_bonus": 5,
		"appeal_bonus_pct": 0.0,
		"effect_desc": "민물 자연 장식 3+ & 민물고기 2+ → x1.12 수익, +5 안락도",
	},
	"marine_coral": {
		"label": "해수 산호 세트",
		"decor_tag_reqs": {"coral": 2, "ocean": 1},
		"decor_theme_reqs": {"saltwater": 2},
		"fish_habitat_reqs": {"sea": 2},
		"fish_rarity_reqs": {},
		"fish_min_count": 2,
		"_fish_habitat_any": ["sea"],
		"income_multiplier": 1.15,
		"comfort_bonus": 0,
		"appeal_bonus_pct": 10.0,
		"effect_desc": "해수 장식 3+ & 바닷물고기 2+ → x1.15 수익, 희귀해수어 매력도 +10%",
	},
	"rare_exhibit": {
		"label": "희귀 전시 세트",
		"decor_tag_reqs": {},
		"decor_theme_reqs": {},
		"fish_habitat_reqs": {},
		"fish_rarity_reqs": {"rare": 1, "legendary": 1},
		"fish_min_count": 2,
		"_fish_habitat_any": [],
		"income_multiplier": 1.18,
		"comfort_bonus": 0,
		"appeal_bonus_pct": 0.0,
		"effect_desc": "희귀/전설 물고기 2+ → x1.18 수익, +10 방문객 매력도",
	},
}


static func get_item(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {})


static func list_category(cat: String) -> Array[String]:
	var result: Array[String] = []
	for iid in ALL_IDS:
		if ITEMS[iid].get("cat", "") == cat:
			result.append(iid)
	return result


static func item_exists(item_id: String) -> bool:
	return item_id in ITEMS


static func get_set_bonus(set_id: String) -> Dictionary:
	return SET_BONUSES.get(set_id, {})


static func get_all_set_ids() -> Array[String]:
	var ids: Array[String] = []
	for sid in SET_BONUSES:
		ids.append(sid)
	return ids
