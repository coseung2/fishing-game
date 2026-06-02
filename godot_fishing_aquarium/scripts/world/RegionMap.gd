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
var detector: FishingDetector
var last_context: Dictionary = {}
var _tile_size_cache: int = 32

# 외부 주입 또는 @onready 자동 탐색
var tile_renderer: WorldTileMapRenderer
var prop_renderer: WorldPropRenderer
var water_overlay: WorldMapOverlayRenderer


func _ready() -> void:
	_resolve_renderers()


# 외부에서 노드 주입 후 setup_from_entry() 호출
func inject_renderers(tile: WorldTileMapRenderer, prop: WorldPropRenderer, overlay: WorldMapOverlayRenderer) -> void:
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
	detector = FishingDetector.new()
	detector.setup(map_data)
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
	}


# 물/걷기 가능 판정 — Main.gd is_walkable/is_water에서 위임 수신

func _resolve_tile_size() -> void:
	_tile_size_cache = int(map_data.get("tile_size", 32))


func is_water(pos: Vector2) -> bool:
	if detector == null or detector.water_cells.is_empty():
		return false
	var threshold := float(_tile_size_cache) * 0.5
	for cell in detector.water_cells:
		if pos.distance_to(cell.world_pos) <= threshold:
			return true
	return false


func _inside_map(pos: Vector2, margin: float = 36.0) -> bool:
	var ws := world_size_px()
	return pos.x >= margin and pos.y >= 62.0 and pos.x < ws.x - margin and pos.y < ws.y - 38.0


func is_walkable(pos: Vector2) -> bool:
	return _inside_map(pos) and not is_water(pos)


# ---- 내부 ----

func _resolve_renderers() -> void:
	if tile_renderer == null:
		tile_renderer = _find_renderer([
			"TileRenderer", "WorldTilemap", "WorldTileMap",
		], "WorldTileMapRenderer")
	if prop_renderer == null:
		prop_renderer = _find_renderer([
			"PropRenderer", "WorldProps",
		], "WorldPropRenderer")
	if water_overlay == null:
		water_overlay = _find_renderer([
			"WaterOverlay", "WorldWaterOverlays", "WorldWaterOverlay",
		], "WorldMapOverlayRenderer")


func _find_renderer(candidate_names: Array, expected_class: String) -> Node:
	for name in candidate_names:
		var found := get_node_or_null(NodePath(name))
		if found != null and is_instance_of(found, expected_class):
			return found
	# 최후: 같은 expected_class인 첫 자식
	for child in get_children():
		if is_instance_of(child, expected_class):
			return child
	return null
