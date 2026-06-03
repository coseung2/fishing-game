class_name DecorV01
extends RefCounted

## Phase 4: 장식 오브젝트 정의 (50개, map polish 9 phases).
## tools/generate_v01_decor.py 가 만든 atlas + JSON 사용.
## docs/map-polish/reference-screen-spec.md §3 팔레트 기준.

const ATLAS_PATH := "res://assets/decor/map_decor_v01.png"
const MANIFEST_PATH := "res://assets/decor/map_decor_v01.manifest.json"

# === 섹션 ===
const SMALL_CELL := Vector2i(32, 32)
const LARGE_CELL := Vector2i(64, 64)
const SMALL_COLS := 8
const LARGE_COLS := 4
const SMALL_GRID_OFFSET := Vector2i(0, 0)
const LARGE_GRID_OFFSET := Vector2i(0, 160)  # small 5 rows * 32 = 160

# === 카테고리 ===
enum Category {
	SHORELINE,  # 15 (수변)
	GRASS,      # 10 (잔디)
	FACILITY,   # 15 (시설)
	AQUARIUM,   # 10 (수족관)
}

# === Prop 이름 → 인덱스 ===
const PROP_INDEX := {
	# 수변 15
	"lily_pad": {"idx": 0, "kind": "small", "category": "shoreline"},
	"lily_pad_flower": {"idx": 1, "kind": "small", "category": "shoreline"},
	"reed_cluster": {"idx": 2, "kind": "small", "category": "shoreline"},
	"reed_tall": {"idx": 3, "kind": "small", "category": "shoreline"},
	"cattail": {"idx": 4, "kind": "small", "category": "shoreline"},
	"shore_rock": {"idx": 5, "kind": "small", "category": "shoreline"},
	"shore_rock_small": {"idx": 6, "kind": "small", "category": "shoreline"},
	"shore_pebbles": {"idx": 7, "kind": "small", "category": "shoreline"},
	"driftwood": {"idx": 8, "kind": "small", "category": "shoreline"},
	"waterlily_white": {"idx": 9, "kind": "small", "category": "shoreline"},
	"waterlily_pink": {"idx": 10, "kind": "small", "category": "shoreline"},
	"foam_pile": {"idx": 11, "kind": "small", "category": "shoreline"},
	"ripple_stone": {"idx": 12, "kind": "small", "category": "shoreline"},
	"mossy_rock": {"idx": 13, "kind": "small", "category": "shoreline"},
	"fishing_buoy": {"idx": 14, "kind": "small", "category": "shoreline"},
	# 잔디 10
	"grass_tuft": {"idx": 15, "kind": "small", "category": "grass"},
	"flower_yellow": {"idx": 16, "kind": "small", "category": "grass"},
	"flower_pink": {"idx": 17, "kind": "small", "category": "grass"},
	"flower_white": {"idx": 18, "kind": "small", "category": "grass"},
	"flower_purple": {"idx": 19, "kind": "small", "category": "grass"},
	"mushroom_red": {"idx": 20, "kind": "small", "category": "grass"},
	"mushroom_brown": {"idx": 21, "kind": "small", "category": "grass"},
	"small_bush": {"idx": 22, "kind": "small", "category": "grass"},
	"fallen_leaves": {"idx": 23, "kind": "small", "category": "grass"},
	"acorn": {"idx": 24, "kind": "small", "category": "grass"},
	# 시설 15 (large, atlas_index 1000+)
	"wood_fence_h": {"idx": 1000, "kind": "large", "category": "facility"},
	"wood_fence_v": {"idx": 1001, "kind": "large", "category": "facility"},
	"lantern_standing": {"idx": 1002, "kind": "large", "category": "facility"},
	"sign_wood": {"idx": 1003, "kind": "large", "category": "facility"},
	"barrel_fish": {"idx": 1004, "kind": "large", "category": "facility"},
	"crate_wood": {"idx": 1005, "kind": "large", "category": "facility"},
	"anvil": {"idx": 1006, "kind": "large", "category": "facility"},
	"workbench": {"idx": 1007, "kind": "large", "category": "facility"},
	"chest": {"idx": 1008, "kind": "large", "category": "facility"},
	"net_drying": {"idx": 1009, "kind": "large", "category": "facility"},
	"mailbox": {"idx": 1010, "kind": "large", "category": "facility"},
	"well": {"idx": 1011, "kind": "large", "category": "facility"},
	"stone_path_marker": {"idx": 1012, "kind": "large", "category": "facility"},
	"flag_pole": {"idx": 1013, "kind": "large", "category": "facility"},
	"signboard": {"idx": 1014, "kind": "large", "category": "facility"},
	# Phase 5 시설 건물 6개 (명시적 atlas_pos: row, col)
	"bait_shop": {"idx": 1015, "kind": "large", "category": "facility", "_row": 4, "_col": 0},
	"hatchery": {"idx": 1016, "kind": "large", "category": "facility", "_row": 4, "_col": 1},
	"feed_storage": {"idx": 1017, "kind": "large", "category": "facility", "_row": 4, "_col": 2},
	"research_equipment": {"idx": 1018, "kind": "large", "category": "facility", "_row": 4, "_col": 3},
	"pier": {"idx": 1019, "kind": "large", "category": "facility", "_row": 5, "_col": 0},
	"bridge_wood": {"idx": 1020, "kind": "large", "category": "facility", "_row": 5, "_col": 1},
	# 수족관 10
	"small_tank_a": {"idx": 25, "kind": "small", "category": "aquarium"},
	"small_tank_b": {"idx": 26, "kind": "small", "category": "aquarium"},
	"tank_filter": {"idx": 27, "kind": "small", "category": "aquarium"},
	"tank_plant_a": {"idx": 28, "kind": "small", "category": "aquarium"},
	"tank_plant_b": {"idx": 29, "kind": "small", "category": "aquarium"},
	"tank_decor_castle": {"idx": 30, "kind": "small", "category": "aquarium"},
	"tank_decor_shipwreck": {"idx": 31, "kind": "small", "category": "aquarium"},
	"tank_decor_cave": {"idx": 32, "kind": "small", "category": "aquarium"},
	"tank_substrate_gravel": {"idx": 33, "kind": "small", "category": "aquarium"},
	"tank_substrate_sand": {"idx": 34, "kind": "small", "category": "aquarium"},
}

# === 카테고리별 prop 이름 목록 ===
const CATEGORY_NAMES := {
	"shoreline": ["lily_pad", "lily_pad_flower", "reed_cluster", "reed_tall", "cattail",
		"shore_rock", "shore_rock_small", "shore_pebbles", "driftwood",
		"waterlily_white", "waterlily_pink", "foam_pile", "ripple_stone",
		"mossy_rock", "fishing_buoy"],
	"grass": ["grass_tuft", "flower_yellow", "flower_pink", "flower_white", "flower_purple",
		"mushroom_red", "mushroom_brown", "small_bush", "fallen_leaves", "acorn"],
	"facility": ["wood_fence_h", "wood_fence_v", "lantern_standing", "sign_wood", "barrel_fish",
		"crate_wood", "anvil", "workbench", "chest", "net_drying", "mailbox", "well",
		"stone_path_marker", "flag_pole", "signboard",
		# Phase 5
		"bait_shop", "hatchery", "feed_storage", "research_equipment", "pier", "bridge_wood"],
	"aquarium": ["small_tank_a", "small_tank_b", "tank_filter", "tank_plant_a", "tank_plant_b",
		"tank_decor_castle", "tank_decor_shipwreck", "tank_decor_cave",
		"tank_substrate_gravel", "tank_substrate_sand"],
}


## prop 이름의 atlas 좌표 (32x32 또는 64x64 섹션 내) 반환.
## 결과: Vector2i (col, row) + 사이즈 (Vector2i)
static func get_atlas_pos(prop_name: String) -> Dictionary:
	if not PROP_INDEX.has(prop_name):
		return {"pos": Vector2i.ZERO, "size": SMALL_CELL}
	var entry: Dictionary = PROP_INDEX[prop_name]
	var idx: int = entry.idx
	if entry.kind == "large":
		# 명시적 atlas_pos (Phase 5+) 가 있으면 우선 사용
		if entry.has("_row"):
			return {
				"pos": Vector2i(entry._col, 5 + entry._row),
				"size": LARGE_CELL,
			}
		# 레거시: idx 1000+ → LARGE_COLS=4 연속 배치 (row 0-3)
		var large_idx: int = idx - 1000
		var col: int = large_idx % LARGE_COLS
		var row: int = large_idx / LARGE_COLS
		return {
			"pos": Vector2i(col, 5 + row),  # 5 = SMALL_ROWS
			"size": LARGE_CELL,
		}
	else:
		var col: int = idx % SMALL_COLS
		var row: int = idx / SMALL_COLS
		return {
			"pos": Vector2i(col, row),
			"size": SMALL_CELL,
		}


## 픽셀 오프셋 (atlas 내 시작 좌표)
static func get_pixel_offset(prop_name: String) -> Vector2i:
	var d: Dictionary = get_atlas_pos(prop_name)
	var p: Vector2i = d.pos
	var s: Vector2i = d.size
	return Vector2i(p.x * s.x, p.y * s.y)


## prop이 large(64x64)인지 확인
static func is_large(prop_name: String) -> bool:
	if not PROP_INDEX.has(prop_name):
		return false
	return PROP_INDEX[prop_name].kind == "large"


## 카테고리 일치 여부
static func matches_category(prop_name: String, cat: String) -> bool:
	if not PROP_INDEX.has(prop_name):
		return false
	return PROP_INDEX[prop_name].category == cat


## 전체 prop 이름 목록
static func list_all() -> Array:
	return PROP_INDEX.keys()


## 카테고리별 prop 이름 목록
static func list_by_category(cat: String) -> Array:
	if not CATEGORY_NAMES.has(cat):
		return []
	return CATEGORY_NAMES[cat]
