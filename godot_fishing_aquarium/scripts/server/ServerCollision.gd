class_name ServerCollision
extends RefCounted
##
# ServerCollision — Lightweight server-side walkability checker
#
# Loads map JSON + FishingDetector without requiring rendering nodes (Node2D/etc).
# Used by DedicatedServer to validate player movement (anti-cheat).
#
# Usage:
#   var col := ServerCollision.new()
#   col.setup("res://assets/maps/fishery_overworld_tilemap_v29.json")
#   col.is_walkable(Vector2(300, 500))  # -> bool
##

const FishingDetectorScript := preload("res://scripts/fishing/FishingDetector.gd")

var map_data: Dictionary = {}
var detector  # FishingDetector
var _tile_size: int = 32
var _margin: float = 36.0
var _top_margin: float = 62.0
var _bottom_margin: float = 38.0
var _ready := false
var _water_cells := {}
var _blocked_cells := {}


func setup(map_path: String) -> bool:
	# Load map JSON
	var abs_path := ProjectSettings.globalize_path(map_path)
	if not FileAccess.file_exists(abs_path):
		push_error("[COLLISION] map not found: %s" % abs_path)
		return false
	var file := FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		push_error("[COLLISION] failed to open: %s" % abs_path)
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("[COLLISION] JSON parse err: %s" % json.get_error_message())
		return false
	map_data = json.data
	if map_data.is_empty():
		push_error("[COLLISION] empty map data")
		return false
	
	# Create FishingDetector (RefCounted — no rendering needed)
	_tile_size = int(map_data.get("tile_size", 32))
	detector = FishingDetectorScript.new()
	if not detector.setup(map_data):
		push_error("[COLLISION] FishingDetector setup failed")
		return false
	_water_cells.clear()
	_blocked_cells.clear()
	for cell in detector.water_cells:
		_water_cells[cell["pos"]] = true
	for cell in map_data.get("blocked_cells", []):
		_blocked_cells[Vector2i(int(cell[0]), int(cell[1]))] = true
	
	_ready = true
	print("[COLLISION] loaded %s — %d water cells, %dx%d tiles" % [
		map_path, detector.water_cells.size(),
		int(map_data.get("width", 0)), int(map_data.get("height", 0))
	])
	return true


func is_ready() -> bool:
	return _ready


## Check if position is on walkable ground (not water, within map bounds)
func is_walkable(pos: Vector2) -> bool:
	var cell := Vector2i(floori(pos.x / _tile_size), floori(pos.y / _tile_size))
	return _ready and _inside_map(pos) and not _is_water_pos(pos) and not _blocked_cells.has(cell)


## Check if position is on water surface
func is_water(pos: Vector2) -> bool:
	return _ready and _is_water_pos(pos)


## Check if position is within map boundaries (with margin)
func inside_map(pos: Vector2) -> bool:
	return _inside_map(pos)


## Check if position is near any water cell (for casting validation)
func is_near_water(pos: Vector2, radius_px: float = 52.0) -> bool:
	if not _ready or detector == null:
		return false
	return detector.is_near_water(pos, radius_px)


# --- Internal ---


func _is_water_pos(pos: Vector2) -> bool:
	return _water_cells.has(Vector2i(floori(pos.x / _tile_size), floori(pos.y / _tile_size)))


func _inside_map(pos: Vector2) -> bool:
	var ws := _world_size_px()
	return pos.x >= _margin \
		and pos.y >= _top_margin \
		and pos.x < ws.x - _margin \
		and pos.y < ws.y - _bottom_margin


func _world_size_px() -> Vector2:
	return Vector2(
		float(map_data.get("width", 72)) * float(_tile_size),
		float(map_data.get("height", 29)) * float(_tile_size),
	)
