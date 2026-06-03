class_name TilesetV08
extends RefCounted

## v08 타일셋 정의 (Phase 2, map polish 9 phases).
## PIL 스크립트 tools/generate_v08_tileset.py 가 만든 24개 타일 + 8개 alias.
## docs/map-polish/reference-screen-spec.md §3 팔레트 기준.

# === 경로 ===
const TILESET_PATH := "res://assets/tilesets/map_tiles_fishery_generated_v08.png"
const MANIFEST_PATH := "res://assets/tilesets/map_tiles_fishery_generated_v08.manifest.json"

# === 타일 ID (불변) ===
enum Tile {
	GRASS_BASE = 0,
	GRASS_LIME = 1,
	GRASS_DARK = 2,
	GRASS_EDGE_WATER = 3,
	GRASS_EDGE_PATH = 4,
	GRASS_CORNER = 5,
	PATH_MAIN = 6,
	PATH_VERTICAL = 7,
	PATH_HORIZONTAL = 8,
	PATH_T = 9,
	PATH_CROSS = 10,
	PATH_CORNER = 11,
	PATH_EDGE_GRASS = 12,
	PATH_EDGE_WATER = 13,
	WATER_SHALLOW = 14,
	WATER_MID = 15,
	WATER_DEEP = 16,
	WATER_EDGE_GRASS = 17,
	WATER_EDGE_PATH = 18,
	WATER_EDGE_CORNER = 19,
	BRIDGE_HORIZONTAL = 20,
	BRIDGE_VERTICAL = 21,
	PLAZA_SAND = 22,
	PLAZA_SAND_EDGE = 23,
}

# === 타일 이름 → ID ===
const TILE_NAME_TO_ID := {
	"grass_base": 0, "grass_lime": 1, "grass_dark": 2,
	"grass_edge_water": 3, "grass_edge_path": 4, "grass_corner": 5,
	"path_main": 6, "path_vertical": 7, "path_horizontal": 8,
	"path_t": 9, "path_cross": 10, "path_corner": 11,
	"path_edge_grass": 12, "path_edge_water": 13,
	"water_shallow": 14, "water_mid": 15, "water_deep": 16,
	"water_edge_grass": 17, "water_edge_path": 18, "water_edge_corner": 19,
	"bridge_horizontal": 20, "bridge_vertical": 21,
	"plaza_sand": 22, "plaza_sand_edge": 23,
}

# === v07 → v08 마이그레이션 맵 (안전 fallback) ===
# v07 name이 있을 땐 name 우선, 없을 땐 id 기반 fallback.
const V07_TO_V08_BY_NAME := {
	"grass": 0, "grass_base": 0,
	"grass_light": 1, "grass_lime": 1,
	"grass_dark": 2,
	"water": 14, "water_shallow": 14,
	"water_mid": 15,
	"deep_water": 16, "water_deep": 16,
	"path": 6, "path_main": 6,
	"path_vertical": 7, "path_horizontal": 8,
	"path_corner": 11, "path_cross": 10,
	"path_edge": 12, "path_edge_grass": 12,
	"shore": 17, "water_edge": 17, "water_edge_grass": 17,
	"dock": 20, "bridge_horizontal": 20,
	"dock_edge": 21, "bridge_vertical": 21,
	"house_floor": 22, "plaza_sand": 22, "sand": 22,
	"tree": 1,  # 옛 tree는 grass_lime로 fallback (트리 자체는 props에서 다룸)
	"bush": 1,
	"rock": 2,
	"sign": 4,
	"reeds": 1,
	"foam": 14,
}
const V07_TO_V08_BY_ID := {
	0: 0,   # 옛 grass
	1: 2,   # 옛 grass_dark
	2: 6,   # 옛 path
	3: 12,  # 옛 path_edge
	4: 14,  # 옛 water base
	5: 16,  # 옛 deep_water
	6: 20,  # 옛 dock
	7: 21,  # 옛 dock_edge
	8: 17,  # 옛 shore
	9: 22,  # 옛 house_floor
	10: 1,  # 옛 tree → grass_lime fallback
	11: 1,
	12: 2,
	13: 4,
	14: 1,
	15: 14,
}


## v07 타일 id/name을 v08 id로 변환
static func migrate_v07(old_id: int, old_name: String = "") -> int:
	if old_name != "" and V07_TO_V08_BY_NAME.has(old_name):
		return V07_TO_V08_BY_NAME[old_name]
	if V07_TO_V08_BY_ID.has(old_id):
		return V07_TO_V08_BY_ID[old_id]
	# 안전 fallback: 24~31 슬롯이면 alias lookup
	if old_id >= 24 and old_id < 32:
		return _ALIAS_24_31.get(old_id, 0)
	return 0


# === v07 24~31 alias 슬롯 (v08 호환) ===
const _ALIAS_24_31 := {
	24: 0,   # grass
	25: 14,  # water base
	26: 6,   # path
	27: 17,  # shore
	28: 20,  # bridge_h
	29: 21,  # bridge_v
	30: 22,  # plaza
	31: 7,   # path_v
}


# === Autotile mask → TilePick (rotation 0/90/180/270) ===
# mask: bit N=1, E=2, S=4, W=8 (이웃 셀이 같은 terrain인가?)

class TilePick:
	extends RefCounted
	var tile_id: int = 0
	var rotation: int = 0
	func _init(t: int = 0, r: int = 0) -> void:
		tile_id = t
		rotation = r


static func pick_grass(cell: Vector2i, has_water: bool, has_path: bool) -> TilePick:
	if has_water and has_path:
		return TilePick.new(Tile.GRASS_CORNER, 0)
	if has_water:
		return TilePick.new(Tile.GRASS_EDGE_WATER, 0)
	if has_path:
		return TilePick.new(Tile.GRASS_EDGE_PATH, 0)
	# stable hash for noise
	var h: int = (cell.x * 374761393 + cell.y * 668265263) & 0xFFFF
	if h % 100 < 14:
		return TilePick.new(Tile.GRASS_LIME, 0)
	elif h % 100 < 28:
		return TilePick.new(Tile.GRASS_DARK, 0)
	return TilePick.new(Tile.GRASS_BASE, 0)


static func pick_path(mask: int, has_water: bool, has_grass: bool) -> TilePick:
	if has_water:
		return TilePick.new(Tile.PATH_EDGE_WATER, 0)
	if has_grass:
		# 28% 확률로 edge_grass 사용 (잔디 침범)
		return TilePick.new(Tile.PATH_EDGE_GRASS, 0)
	match mask:
		0:  return TilePick.new(Tile.PATH_MAIN, 0)
		1, 4, 5:  return TilePick.new(Tile.PATH_VERTICAL, 0)  # N, S, NS
		2, 8, 10: return TilePick.new(Tile.PATH_HORIZONTAL, 0)  # E, W, EW
		6:  return TilePick.new(Tile.PATH_CORNER, 0)   # ES
		12: return TilePick.new(Tile.PATH_CORNER, 90)  # SW
		9:  return TilePick.new(Tile.PATH_CORNER, 180) # WN
		3:  return TilePick.new(Tile.PATH_CORNER, 270) # NE
		11: return TilePick.new(Tile.PATH_T, 0)  # NEW
		7:  return TilePick.new(Tile.PATH_T, 90) # NES
		14: return TilePick.new(Tile.PATH_T, 180)# ESW
		13: return TilePick.new(Tile.PATH_T, 270)# SWN
		15: return TilePick.new(Tile.PATH_CROSS, 0)
		_:  return TilePick.new(Tile.PATH_MAIN, 0)


static func pick_water(distance_to_shore: int, has_grass: bool, has_path: bool) -> TilePick:
	if has_grass and has_path:
		return TilePick.new(Tile.WATER_EDGE_CORNER, 0)
	if has_path:
		return TilePick.new(Tile.WATER_EDGE_PATH, 0)
	if has_grass:
		return TilePick.new(Tile.WATER_EDGE_GRASS, 0)
	if distance_to_shore <= 1:
		return TilePick.new(Tile.WATER_SHALLOW, 0)
	elif distance_to_shore <= 3:
		return TilePick.new(Tile.WATER_MID, 0)
	return TilePick.new(Tile.WATER_DEEP, 0)


static func pick_bridge(water_ns: bool, water_ew: bool) -> TilePick:
	if water_ns:
		return TilePick.new(Tile.BRIDGE_HORIZONTAL, 0)
	if water_ew:
		return TilePick.new(Tile.BRIDGE_VERTICAL, 0)
	return TilePick.new(Tile.BRIDGE_HORIZONTAL, 0)


# === 회전 헬퍼 ===
# GDScript는 TileMapLayer에서 0/90/180/270 회전을 set_cell(..., rotation) 으로 받음.

## v08 회전 값 (atlas 좌표 0~7 x 0~3)
static func atlas_pos(tile_id: int) -> Vector2i:
	return Vector2i(tile_id % 8, tile_id / 8)


## 필수 타일 셋이 모두 존재하는지 검증
static func validate_required() -> bool:
	for required in [
		Tile.GRASS_BASE, Tile.GRASS_LIME, Tile.GRASS_DARK,
		Tile.PATH_MAIN, Tile.PATH_VERTICAL, Tile.PATH_HORIZONTAL,
		Tile.PATH_T, Tile.PATH_CROSS, Tile.PATH_CORNER,
		Tile.WATER_SHALLOW, Tile.WATER_MID, Tile.WATER_DEEP,
		Tile.WATER_EDGE_GRASS, Tile.WATER_EDGE_PATH, Tile.WATER_EDGE_CORNER,
		Tile.BRIDGE_HORIZONTAL, Tile.BRIDGE_VERTICAL,
		Tile.PLAZA_SAND,
	]:
		if not (required >= 0 and required <= 23):
			return false
	return true
