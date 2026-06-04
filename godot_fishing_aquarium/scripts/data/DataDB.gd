class_name DataDB
extends RefCounted

const BAIT_KEYS := ["worm", "shrimp", "minnow", "lure"]
const KEY_HINT := "WASD 이동/낚싯대  F 투척/훅셋  Space 릴  Q/E 미끼  C/Shift+C 찌수심  Z 줄  X 바늘"
const LINE_SETUPS := [
	{"label": "1.5호", "strength": 84.0, "control": 1.18, "cost": 0},
	{"label": "2.5호", "strength": 104.0, "control": 1.0, "cost": 24},
	{"label": "4호", "strength": 126.0, "control": 0.84, "cost": 42},
]
const HOOK_SETUPS := [
	{"label": "작은 바늘", "bite": 1.18, "hold": 0.82},
	{"label": "표준 바늘", "bite": 1.0, "hold": 1.0},
	{"label": "대물 바늘", "bite": 0.78, "hold": 1.28},
]
const MIN_FLOAT_DEPTH := 0.5
const MAX_FLOAT_DEPTH := 8.0

const _BAIT_CATALOG := {
	"worm": {"label": "지렁이", "cost": 25},
	"shrimp": {"label": "새우", "cost": 38},
	"minnow": {"label": "작은 생미끼", "cost": 55},
	"lure": {"label": "스푼 루어", "cost": 70},
}

const _FISH_CATALOG := [
	{"name": "송사리", "habitats": ["river", "lake"], "baits": ["worm"], "rarity": "common", "value": 7, "appeal": 1, "color": Color("#f3d46b"), "speed": 0.9, "difficulty": 18, "pattern": "steady", "depth_min": 0.3, "depth_max": 1.2},
	{"name": "붕어", "habitats": ["lake"], "baits": ["worm", "shrimp"], "rarity": "common", "value": 12, "appeal": 2, "color": Color("#bd9a57"), "speed": 0.65, "difficulty": 24, "pattern": "steady", "depth_min": 1.0, "depth_max": 2.5},
	{"name": "청줄돔", "habitats": ["sea"], "baits": ["shrimp", "lure"], "rarity": "common", "value": 14, "appeal": 2, "color": Color("#4da3c7"), "speed": 1.1, "difficulty": 28, "pattern": "dash", "depth_min": 1.0, "depth_max": 3.5},
	{"name": "비단잉어", "habitats": ["lake"], "baits": ["worm", "shrimp"], "rarity": "uncommon", "value": 28, "appeal": 5, "color": Color("#df6b57"), "speed": 0.72, "difficulty": 38, "pattern": "steady", "depth_min": 1.0, "depth_max": 2.8},
	{"name": "은어", "habitats": ["river"], "baits": ["lure", "worm"], "rarity": "uncommon", "value": 32, "appeal": 5, "color": Color("#c9d8dd"), "speed": 1.35, "difficulty": 44, "pattern": "dash", "depth_min": 0.4, "depth_max": 1.6},
	{"name": "메기", "habitats": ["river", "lake"], "baits": ["minnow", "shrimp"], "rarity": "rare", "value": 58, "appeal": 9, "color": Color("#5b5547"), "speed": 0.55, "difficulty": 58, "pattern": "dive", "depth_min": 2.0, "depth_max": 5.0},
	{"name": "야광해파리", "habitats": ["sea"], "baits": ["shrimp"], "rarity": "rare", "value": 68, "appeal": 12, "color": Color("#9d8cff"), "speed": 0.45, "difficulty": 48, "pattern": "erratic", "depth_min": 2.0, "depth_max": 6.5},
	{"name": "대물 농어", "habitats": ["lake", "sea"], "baits": ["lure", "minnow"], "rarity": "rare", "value": 82, "appeal": 14, "color": Color("#4f8070"), "speed": 1.2, "difficulty": 70, "pattern": "dash", "depth_min": 1.0, "depth_max": 4.0},
	{"name": "황금참치", "habitats": ["sea"], "baits": ["minnow", "lure"], "rarity": "legend", "value": 150, "appeal": 24, "color": Color("#f2a93b"), "speed": 1.45, "difficulty": 88, "pattern": "dive", "depth_min": 5.0, "depth_max": 9.0},
]

const _FISHING_SPOTS := [
	{"name": "강 상류", "habitat": "river", "pos": Vector2(470, 410), "dock": Rect2(350, 374, 180, 76), "depth_profile": {"near": 0.6, "mid": 1.2, "far": 2.0, "max_cast": 34.0, "turbidity": 0.88}},
	{"name": "숲 호수", "habitat": "lake", "pos": Vector2(1080, 355), "dock": Rect2(950, 320, 210, 72), "depth_profile": {"near": 1.0, "mid": 2.6, "far": 4.0, "max_cast": 52.0, "turbidity": 0.72}},
	{"name": "남쪽 방파제", "habitat": "sea", "pos": Vector2(1790, 480), "dock": Rect2(1600, 440, 310, 76), "depth_profile": {"near": 3.0, "mid": 5.8, "far": 8.8, "max_cast": 68.0, "turbidity": 0.56}},
	{"name": "해안 암초", "habitat": "sea", "pos": Vector2(1990, 230), "dock": Rect2(1660, 194, 410, 68), "depth_profile": {"near": 2.4, "mid": 4.8, "far": 7.4, "max_cast": 58.0, "turbidity": 0.62}},
]
const REGION_KEYS := ["equatorial", "mid_latitude", "polar"]
const REGION_CATALOG_DIR := "res://assets/data/regions"
const REGION_MAP_DIR := "res://assets/maps"

# 맵 선택 시스템 (P0 추가)
const MAP_SELECTION_KEYS := ["base", "equatorial", "mid_latitude", "polar"]
const MAP_SELECTION_ENTRIES := {
	"base": {
		"label": "기본 낚시터",
		"subtitle": "강·호수·바다 기본 연습 맵",
		"scene_path": "res://scenes/maps/BaseRegionMap.tscn",
		"map_path": "res://assets/maps/fishery_overworld_tilemap_v31.json",
		"catalog_path": "",
		"spawn": [912.0, 2096.0],
		"is_base": true,
	},
	"equatorial": {
		"label": "적도 지역",
		"subtitle": "정글 강·맹그로브·산호 라군",
		"scene_path": "res://scenes/maps/EquatorialRegionMap.tscn",
		"map_path": "%s/region_equatorial_map_v01.json" % REGION_MAP_DIR,
		"catalog_path": "%s/equatorial_fish_catalog_v01.json" % REGION_CATALOG_DIR,
		"spawn": [520.0, 420.0],
		"is_base": false,
	},
	"mid_latitude": {
		"label": "중위도 지역",
		"subtitle": "계곡천·대형 호수·갈대 습지",
		"scene_path": "res://scenes/maps/MidLatitudeRegionMap.tscn",
		"map_path": "%s/region_mid_latitude_map_v01.json" % REGION_MAP_DIR,
		"catalog_path": "%s/mid_latitude_fish_catalog_v01.json" % REGION_CATALOG_DIR,
		"spawn": [520.0, 420.0],
		"is_base": false,
	},
	"polar": {
		"label": "극지방",
		"subtitle": "빙하 해안·얼음 호수·설원 강",
		"scene_path": "res://scenes/maps/PolarRegionMap.tscn",
		"map_path": "%s/region_polar_map_v01.json" % REGION_MAP_DIR,
		"catalog_path": "%s/polar_fish_catalog_v01.json" % REGION_CATALOG_DIR,
		"spawn": [520.0, 420.0],
		"is_base": false,
	},
}


static func get_bait_catalog() -> Dictionary:
	return _BAIT_CATALOG.duplicate(true)


static func get_fish_catalog() -> Array:
	return _FISH_CATALOG.duplicate(true)


static func get_region_fish_catalog(region_key: String) -> Array:
	var data := get_region_fish_catalog_data(region_key)
	return data.get("species", []).duplicate(true)


static func get_region_fish_catalog_data(region_key: String) -> Dictionary:
	if not REGION_KEYS.has(region_key):
		return {}
	var path := "%s/%s_fish_catalog_v01.json" % [REGION_CATALOG_DIR, region_key]
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return {}
	return parsed


static func get_all_region_fish_catalogs() -> Dictionary:
	var catalogs := {}
	for region_key in REGION_KEYS:
		var data := get_region_fish_catalog_data(region_key)
		if not data.is_empty():
			catalogs[region_key] = data
	return catalogs


static func get_region_map_data(region_key: String) -> Dictionary:
	if not REGION_KEYS.has(region_key):
		return {}
	var path := "%s/region_%s_map_v01.json" % [REGION_MAP_DIR, region_key]
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return {}
	return parsed


static func get_region_map_path(region_key: String) -> String:
	if not REGION_KEYS.has(region_key):
		return ""
	return "%s/region_%s_map_v01.json" % [REGION_MAP_DIR, region_key]


static func get_all_region_maps() -> Dictionary:
	var maps := {}
	for region_key in REGION_KEYS:
		var data := get_region_map_data(region_key)
		if not data.is_empty():
			maps[region_key] = data
	return maps


# ---- 맵 선택 시스템 (P0) ----

static func get_map_selection_keys() -> Array:
	return MAP_SELECTION_KEYS.duplicate()


static func get_map_selection_entry(key: String) -> Dictionary:
	if not MAP_SELECTION_ENTRIES.has(key):
		return {}
	return MAP_SELECTION_ENTRIES[key].duplicate(true)


static func get_all_map_selection_entries() -> Dictionary:
	var result := {}
	for key in MAP_SELECTION_KEYS:
		result[key] = MAP_SELECTION_ENTRIES[key].duplicate(true)
	return result


static func get_map_selection_spawn(key: String) -> Vector2:
	var entry := get_map_selection_entry(key)
	if entry.is_empty():
		return Vector2.ZERO
	var spawn: Array = entry.get("spawn", [0, 0])
	if spawn.size() < 2:
		return Vector2.ZERO
	return Vector2(float(spawn[0]), float(spawn[1]))


static func is_map_selection_key(key: String) -> bool:
	return MAP_SELECTION_ENTRIES.has(key)


static func get_fishing_spots() -> Array:
	return _FISHING_SPOTS.duplicate(true)


static func get_line_setups() -> Array:
	return LINE_SETUPS.duplicate(true)


static func get_hook_setups() -> Array:
	return HOOK_SETUPS.duplicate(true)
