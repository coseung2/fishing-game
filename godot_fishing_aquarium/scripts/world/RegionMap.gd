class_name RegionMap
extends Node2D

# 단일 지역 맵 컨테이너
# - .tscn root로 사용 가능 (TileRenderer/PropRenderer/WaterOverlay 자식 노드)
# - 외부에서 노드 주입 가능 (Main.tscn 통합 시)
# - FishingDetector 소유 → 자유 낚시 컨텍스트 제공

signal ready_for_play(region_key: String)
signal context_changed(context: Dictionary)

@export var region_key: String = "base"
@export var map_path: String = "res://assets/maps/fishery_overworld_tilemap_v26.json"
@export var spawn_position: Vector2 = Vector2(260.0, 420.0)
@export var time_band: String = "day"

var map_data: Dictionary = {}
var detector
var last_context: Dictionary = {}
var _tile_size_cache: int = 32

const FishingDetectorScript := preload("res://scripts/fishing/FishingDetector.gd")
var tile_renderer
var prop_renderer
var water_overlay

# Phase 3: spatial indices (water_set, water_zones, hotspot_candidates)
# - build_indices()가 setup_from_entry() 끝에 1회 호출
# - Phase 5 (큰 맵 hot reload) / Phase 6 (HotspotManager)에서 활용
const HOTSPOT_GRID_SIZE := 8              # water_zones 분할 단위 (8x8 tiles)
const MAX_HOTSPOT_CANDIDATES_PER_ZONE := 4
var _water_set: Dictionary = {}            # "x,y" -> true (cell 좌표, 빠른 lookup)
var _water_zones: Array = []               # [{origin: Vector2i, size: Vector2i, cells: Array}]
var _hotspot_candidates: Array = []        # Array[Vector2i] (zone 중심 + 코너)
var _indices_built := false
var _blocked_cells := {}


func _ready() -> void:
	_resolve_renderers()


# 외부에서 노드 주입 후 setup_from_entry() 호출
func inject_renderers(tile, prop, overlay) -> void:
	tile_renderer = tile
	prop_renderer = prop
	water_overlay = overlay


func setup_from_entry(entry: Dictionary) -> bool:
	if entry.is_empty():
		return false
	region_key = String(entry.get("key", region_key))
	map_path = String(entry.get("map_path", map_path))
	var spawn_array: Array = entry.get("spawn", [spawn_position.x, spawn_position.y])
	if spawn_array.size() >= 2:
		spawn_position = Vector2(float(spawn_array[0]), float(spawn_array[1]))
	_resolve_renderers()
	if tile_renderer == null:
		push_error("RegionMap.setup_from_entry: tile_renderer not found for %s" % region_key)
		return false
	if not tile_renderer.setup_for_path(map_path):
		push_error("RegionMap.setup_from_entry: tile_renderer.setup_for_path failed: %s" % map_path)
		return false
	map_data = tile_renderer.get_map_data()
	_resolve_tile_size()
	if prop_renderer != null:
		prop_renderer.setup(map_data)
	if water_overlay != null:
		water_overlay.setup(map_data)
	detector = FishingDetectorScript.new()
	detector.setup(map_data)
	# Phase 3: spatial indices (water_set, water_zones, hotspot_candidates)
	build_indices()
	_blocked_cells.clear()
	for cell in map_data.get("blocked_cells", []):
		_blocked_cells[Vector2i(int(cell[0]), int(cell[1]))] = true
	ready_for_play.emit(region_key)
	return true


func set_camera(camera_pos: Vector2) -> void:
	if tile_renderer != null:
		tile_renderer.set_camera(camera_pos)
	if prop_renderer != null:
		prop_renderer.set_camera(camera_pos)
	if water_overlay != null:
		water_overlay.set_camera(camera_pos)


func world_size_px() -> Vector2:
	return Vector2(
		float(map_data.get("width", 72)) * float(map_data.get("tile_size", 32)),
		float(map_data.get("height", 29)) * float(map_data.get("tile_size", 32)),
	)


# player_pos/facing_dir는 Main.gd의 player_pos, player_move_dir
func get_fishing_context(player_pos: Vector2, facing_dir: Vector2, time_band: String) -> Dictionary:
	if detector == null:
		last_context = {}
		context_changed.emit(last_context)
		return last_context
	last_context = detector.get_fishing_context(player_pos, facing_dir, region_key, time_band)
	context_changed.emit(last_context)
	return last_context


func is_near_water(player_pos: Vector2, radius_px: float = 52.0) -> bool:
	if detector == null:
		return false
	return detector.is_near_water(player_pos, radius_px)


func is_ready() -> bool:
	return detector != null and detector.is_ready()


func stats() -> Dictionary:
	return {
		"region_key": region_key,
		"map_path": map_path,
		"ready": is_ready(),
		"detector": detector.stats() if detector != null else {},
		"water_cells": detector.water_cells.size() if detector != null else 0,
		"water_zones": _water_zones.size(),
		"hotspot_candidates": _hotspot_candidates.size(),
	}


# === Phase 3: Spatial indices ===

## build_indices: water cells를 set/zone/hotspot으로 인덱스화
## - setup_from_entry() 끝에 1회 호출
## - 맵 hot reload / region 전환 시 재호출 가능
func build_indices() -> void:
	_water_set.clear()
	_water_zones.clear()
	_hotspot_candidates.clear()
	_indices_built = false
	if detector == null or detector.water_cells.is_empty():
		return
	# water_cells 원소 구조: {"pos": Vector2i, "world_pos": Vector2, "kind": ...} (FishingDetector.gd)
	for cell in detector.water_cells:
		var pos: Vector2i = cell.get("pos", Vector2i.ZERO) if cell is Dictionary else (cell if cell is Vector2i else Vector2i.ZERO)
		_water_set["%d,%d" % [pos.x, pos.y]] = true
	var mw := int(map_data.get("width", 0))
	var mh := int(map_data.get("height", 0))
	if mw <= 0 or mh <= 0:
		return
	var gsz := HOTSPOT_GRID_SIZE
	for gz in range(0, mh, gsz):
		for gx in range(0, mw, gsz):
			var zone_w := mini(gsz, mw - gx)
			var zone_h := mini(gsz, mh - gz)
			var cells: Array = []
			for y in range(gz, gz + zone_h):
				for x in range(gx, gx + zone_w):
					if _water_set.has("%d,%d" % [x, y]):
						cells.append(Vector2i(x, y))
			if cells.is_empty():
				continue
			_water_zones.append({
				"origin": Vector2i(gx, gz),
				"size": Vector2i(zone_w, zone_h),
				"cells": cells,
			})
	# hotspot_candidates: 각 zone의 중심 + 4코너 중 water cell을 최대 MAX_HOTSPOT_CANDIDATES_PER_ZONE개 선택
	for zone in _water_zones:
		var origin: Vector2i = zone["origin"]
		var size: Vector2i = zone["size"]
		var picked: Array = []
		var center := Vector2i(origin.x + size.x / 2, origin.y + size.y / 2)
		if _water_set.has("%d,%d" % [center.x, center.y]):
			picked.append(center)
		var corners: Array = [
			origin,
			Vector2i(origin.x + size.x - 1, origin.y),
			Vector2i(origin.x, origin.y + size.y - 1),
			Vector2i(origin.x + size.x - 1, origin.y + size.y - 1),
		]
		for c in corners:
			if picked.size() >= MAX_HOTSPOT_CANDIDATES_PER_ZONE:
				break
			if _water_set.has("%d,%d" % [c.x, c.y]) and not picked.has(c):
				picked.append(c)
		# Fallback: 비정형 호수(zone 내 water가 코너/중심에 없는 경우) → 중심에 가장 가까운 water cell 1개 추가
		if picked.is_empty() and not zone["cells"].is_empty():
			var zone_cells: Array = zone["cells"]
			var best: Vector2i = zone_cells[0]
			var best_dist: int = 2147483647
			for c in zone_cells:
				var d: int = abs(int(c.x) - center.x) + abs(int(c.y) - center.y)
				if d < best_dist:
					best_dist = d
					best = c
			picked.append(best)
		for p in picked:
			_hotspot_candidates.append(p)
	_indices_built = true


# --- read-only accessors (Phase 6 HotspotManager에서 사용) ---
## Note: outer array/dictionary는 .duplicate()로 안전하게 반환. 단, zone["cells"]는
## reference 그대로 (deep copy 비용 큼) — 컨벤션상 read-only. mutate 금지.

func water_set() -> Dictionary:
	return _water_set.duplicate()


func water_zones() -> Array:
	return _water_zones.duplicate()


func hotspot_candidates() -> Array:
	return _hotspot_candidates.duplicate()


func indices_built() -> bool:
	return _indices_built


# 물/걷기 가능 판정 — Main.gd is_walkable/is_water에서 위임 수신

func _resolve_tile_size() -> void:
	_tile_size_cache = int(map_data.get("tile_size", 32))


func is_water(pos: Vector2) -> bool:
	var cell := Vector2i(floori(pos.x / _tile_size_cache), floori(pos.y / _tile_size_cache))
	return _water_set.has("%d,%d" % [cell.x, cell.y])


func _inside_map(pos: Vector2, margin: float = 36.0) -> bool:
	var ws := world_size_px()
	return pos.x >= margin and pos.y >= 62.0 and pos.x < ws.x - margin and pos.y < ws.y - 38.0


func is_walkable(pos: Vector2) -> bool:
	var cell := Vector2i(floori(pos.x / _tile_size_cache), floori(pos.y / _tile_size_cache))
	return _inside_map(pos) and not is_water(pos) and not _blocked_cells.has(cell)


# ---- 내부 ----

func _resolve_renderers() -> void:
	if tile_renderer == null:
		tile_renderer = _find_renderer([
			"TileRenderer", "WorldTilemap", "WorldTileMap",
		], preload("res://scripts/world/WorldTileMapRenderer.gd"))
	if prop_renderer == null:
		prop_renderer = _find_renderer([
			"PropRenderer", "WorldProps",
		], preload("res://scripts/world/WorldPropRenderer.gd"))
	if water_overlay == null:
		water_overlay = _find_renderer([
			"WaterOverlay", "WorldWaterOverlays", "WorldWaterOverlay",
		], preload("res://scripts/world/WorldMapOverlayRenderer.gd"))


func _find_renderer(candidate_names: Array, expected_class: Script) -> Node:
	for name in candidate_names:
		var found := get_node_or_null(NodePath(name))
		if found != null and is_instance_of(found, expected_class):
			return found
	# 최후: 같은 expected_class인 첫 자식
	for child in get_children():
		if is_instance_of(child, expected_class):
			return child
	return null
