class_name FishingDetector
extends RefCounted

# 타일맵 데이터로 물/물가 판정 + 자유 낚시 컨텍스트 생성
# - setup(map_data) 1회 호출 후 get_fishing_context(...) 반복 호출
# - 반환 dict는 기존 spot 포맷과 호환 (start_fishing_with_cast에 바로 투입 가능)

const WATER_TILE_NAMES := [
	"water_a", "water_b", "deep_water_a", "deep_water_b",
	"water_foam", "water_detail_soft",
]
const SHORE_TILE_NAMES := [
	"shore_top", "shore_left",
	"shallow_water_transition", "deep_water_transition",
	"wet_shore_corner", "shoreline_foam_corner",
	"dock_planks", "dock_shadow", "dock_side_edge",
	"pier_end",
]
const DEEP_TILE_NAMES := ["deep_water_a", "deep_water_b", "deep_water_transition"]
const SHALLOW_TILE_NAMES := ["water_a", "water_b", "shallow_water_transition"]

const SEARCH_RADIUS_PX := 52.0
const FACING_DOT_THRESHOLD := 0.25
const FALLBACK_DEPTH := 2.0
const DEFAULT_MAX_CAST := 54.0

var map_data: Dictionary = {}
var tile_size: int = 32
var map_size := Vector2i.ZERO
var water_tile_ids: Dictionary = {}  # {tile_id: kind_string}
var shore_tile_ids: Dictionary = {}  # {tile_id: true}
var water_cells: Array = []          # [{pos: Vector2i, world_pos: Vector2, kind: String}]
var shore_cells: Array = []          # [{pos: Vector2i, world_pos: Vector2}]
var region_habitats: Array = []      # 이 맵의 habitat id들 (region_expansion.themes)
var ready := false
var _water_lookup := {}
var _shore_lookup := {}


func setup(data: Dictionary) -> bool:
	map_data = data
	water_cells.clear()
	shore_cells.clear()
	water_tile_ids.clear()
	shore_tile_ids.clear()
	_water_lookup.clear()
	_shore_lookup.clear()
	ready = false
	if data.is_empty():
		return false
	tile_size = int(data.get("tile_size", 32))
	map_size = Vector2i(int(data.get("width", 0)), int(data.get("height", 0)))
	if map_size.x <= 0 or map_size.y <= 0:
		return false
	_build_tile_indices()
	_scan_layers()
	_extract_region_habitats(data)
	ready = not water_cells.is_empty()
	return ready


func is_ready() -> bool:
	return ready


func stats() -> Dictionary:
	return {
		"ready": ready,
		"map_size": map_size,
		"water_cells": water_cells.size(),
		"shore_cells": shore_cells.size(),
	}


# player_pos: 픽셀 좌표, facing_dir: 정규화 안 된 입력도 OK
# region_key: "base" / "equatorial" / ...
# time_band: "day" / "evening" / "night" (현재는 정보 전달용)
func get_fishing_context(player_pos: Vector2, facing_dir: Vector2, region_key: String, time_band: String) -> Dictionary:
	if not ready:
		return {}
	var facing := facing_dir
	if facing.length() > 1.5:
		facing = facing.normalized()
	elif facing.length() < 0.001:
		facing = Vector2(0, 1)  # 기본 남쪽
	var search_radius := SEARCH_RADIUS_PX * 1.5
	var best_water = null
	var best_score := -INF
	for cell in _nearby_water(player_pos, search_radius):
		var wp: Vector2 = cell.world_pos
		var dist: float = player_pos.distance_to(wp)
		if dist > search_radius:
			continue
		var to_water := wp - player_pos
		var dir_to_water := to_water.normalized() if to_water.length() > 0.001 else Vector2.ZERO
		var dot: float = dir_to_water.dot(facing)
		if dot < -0.15:
			continue  # 등/측면 뒤는 제외
		var shore_bonus := 0.0
		if _is_near_shore(wp, 1.5):
			shore_bonus = 0.30
		var score := -dist * 0.012 + dot * 0.55 + shore_bonus
		if score > best_score:
			best_score = score
			best_water = cell
	if best_water == null:
		return {}
	return _build_context(best_water, region_key, time_band, facing)


# 디버그/QA용: 가장 가까운 water 셀이 거리 안에 있는지만 체크
func is_near_water(player_pos: Vector2, radius_px: float = SEARCH_RADIUS_PX) -> bool:
	if not ready:
		return false
	for cell in _nearby_water(player_pos, radius_px):
		if player_pos.distance_to(cell.world_pos) <= radius_px:
			return true
	return false


# 디버그/QA용: 반경 내 모든 water+shore 후보 좌표
func list_fishable_candidates(player_pos: Vector2, radius_px: float = SEARCH_RADIUS_PX) -> Array:
	var result := []
	if not ready:
		return result
	for cell in _nearby_water(player_pos, radius_px):
		if player_pos.distance_to(cell.world_pos) <= radius_px:
			result.append(cell.world_pos)
	return result


# ---- 내부 ----

func _build_tile_indices() -> void:
	var tile_index: Dictionary = map_data.get("tile_index", {})
	for name in WATER_TILE_NAMES:
		if tile_index.has(name):
			water_tile_ids[int(tile_index[name])] = name
	for name in SHORE_TILE_NAMES:
		if tile_index.has(name):
			shore_tile_ids[int(tile_index[name])] = true


func _scan_layers() -> void:
	for layer in map_data.get("layers", []):
		if not layer is Dictionary:
			continue
		var layer_name := String(layer.get("name", ""))
		# ground/ground_tiles 같은 메인 타일 레이어만 사용
		# (detail_tiles, water_overlay 등 중복 검출 회피)
		if layer_name != "ground" and layer_name != "ground_tiles" and layer_name != "tiles":
			continue
		_scan_row_major_cells(layer.get("cells", []))


func _scan_row_major_cells(cells: Array) -> void:
	# 행 우선 배열: cells[y][x] = tile_id
	for y in range(cells.size()):
		var row = cells[y]
		if not row is Array:
			continue
		for x in range(row.size()):
			var tile_id := int(row[x])
			if tile_id <= 0:
				continue
			var wx := float(x) * float(tile_size) + float(tile_size) * 0.5
			var wy := float(y) * float(tile_size) + float(tile_size) * 0.5
			var world_pos := Vector2(wx, wy)
			if water_tile_ids.has(tile_id):
				water_cells.append({
					"pos": Vector2i(x, y),
					"world_pos": world_pos,
					"kind": String(water_tile_ids[tile_id]),
				})
				_water_lookup[Vector2i(x, y)] = water_cells.back()
			elif shore_tile_ids.has(tile_id):
				shore_cells.append({
					"pos": Vector2i(x, y),
					"world_pos": world_pos,
				})
				_shore_lookup[Vector2i(x, y)] = world_pos


func _is_near_shore(world_pos: Vector2, tile_multiplier: float) -> bool:
	var threshold := float(tile_size) * tile_multiplier
	var cell := Vector2i(floori(world_pos.x / tile_size), floori(world_pos.y / tile_size))
	var radius := ceili(tile_multiplier)
	for y in range(cell.y - radius, cell.y + radius + 1):
		for x in range(cell.x - radius, cell.x + radius + 1):
			var p := Vector2i(x, y)
			if _shore_lookup.has(p) and world_pos.distance_to(_shore_lookup[p]) <= threshold:
				return true
	return false


func _nearby_water(position: Vector2, radius_px: float) -> Array:
	var result := []
	var center := Vector2i(floori(position.x / tile_size), floori(position.y / tile_size))
	var radius := ceili(radius_px / tile_size)
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var cell := Vector2i(x, y)
			if _water_lookup.has(cell):
				result.append(_water_lookup[cell])
	return result


func _build_context(water_cell: Dictionary, region_key: String, time_band: String, facing: Vector2) -> Dictionary:
	var wp: Vector2 = water_cell.world_pos
	var kind: String = String(water_cell.get("kind", "water_a"))
	# depth_layer가 있으면 셀 좌표로 정확한 수심 조회, 없으면 kind 기반 추정
	var cell_pos: Vector2i = water_cell.get("pos", Vector2i.ZERO)
	var depth_mid := depth_at_cell(cell_pos, kind)
	# habitat: 첫 번째 region habitat (있으면) / 없으면 한국어 라벨
	var habitat_id := ""
	if not region_habitats.is_empty():
		habitat_id = String(region_habitats[0])
	var local_habitats := region_habitats.duplicate()
	var habitat_grid: Array = map_data.get("habitat_layer", [])
	if cell_pos.y < habitat_grid.size() and cell_pos.x < habitat_grid[cell_pos.y].size():
		var local_habitat := String(habitat_grid[cell_pos.y][cell_pos.x])
		if local_habitat != "":
			habitat_id = local_habitat
			local_habitats = [local_habitat]
	return {
		"name": "%s 자유 낚시 · %s" % [_region_label(region_key), _habitat_label(kind)],
		"habitat": habitat_id,
		"habitats": local_habitats,
		"pos": wp,
		"dock": Rect2(wp - Vector2(48.0, 16.0), Vector2(96.0, 32.0)),
		"depth_profile": {
			"near": maxf(0.3, depth_mid * 0.45),
			"mid": depth_mid,
			"far": minf(8.0, depth_mid * 1.42),
			"max_cast": DEFAULT_MAX_CAST,
			"turbidity": 0.70,
		},
		"facing": facing,
		"is_free_fishing": true,
		"region_key": region_key,
		"time_band": time_band,
		"water_kind": kind,
		"tile_pos": water_cell.get("pos", Vector2i.ZERO),
		"depth_m": depth_mid,
		"is_deep": DEEP_TILE_NAMES.has(kind),
	}


func _extract_region_habitats(data: Dictionary) -> void:
	region_habitats.clear()
	var expansion: Dictionary = data.get("region_expansion", {})
	if not expansion.is_empty():
		var themes: Array = expansion.get("themes", [])
		for t in themes:
			if t is String and String(t) != "":
				region_habitats.append(String(t))
	if region_habitats.is_empty():
		# base 맵: 기본 3종 (river/lake/sea)
		region_habitats = ["river", "lake", "sea"]


func _depth_for_kind(kind: String) -> float:
	if DEEP_TILE_NAMES.has(kind):
		return 4.5
	if SHALLOW_TILE_NAMES.has(kind):
		return 1.6
	return FALLBACK_DEPTH


# depth_layer 맵 데이터에서 셀 좌표의 정확한 수심 조회
# depth_layer가 없으면 kind 기반 추정값 사용
func depth_at_cell(cell_pos: Vector2i, kind_fallback: String = "water_a") -> float:
	var depth_layer: Array = map_data.get("depth_layer", [])
	if depth_layer.is_empty() or depth_layer.size() <= cell_pos.y:
		return _depth_for_kind(kind_fallback)
	var row = depth_layer[cell_pos.y]
	if row is Array and row.size() > cell_pos.x:
		var val = row[cell_pos.x]
		if typeof(val) == TYPE_FLOAT or typeof(val) == TYPE_INT:
			if float(val) >= 0.0:
				return float(val)
	return _depth_for_kind(kind_fallback)


func _region_label(region_key: String) -> String:
	match region_key:
		"equatorial": return "적도"
		"mid_latitude": return "중위도"
		"polar": return "극지방"
		_: return "기본"


func _habitat_label(kind: String) -> String:
	if DEEP_TILE_NAMES.has(kind):
		return "깊은 물"
	if kind in ["water_a", "water_b"]:
		return "얕은 물"
	if kind == "shallow_water_transition":
		return "천이대"
	if "dock" in kind or kind == "pier_end":
		return "부두"
	return "물"
