class_name CollisionDebugOverlay
extends Node2D

const TILE_SIZE := 32
const DEFAULT_FOOTPRINT := [Vector2i(0, 0)]
const FOOTPRINT_TABLE := {
	"pine_tree": [Vector2i(0, 0)],
	"leafy_tree": [Vector2i(0, 0)],
	"small_bush": [Vector2i(0, 0)],
	"large_bush": [Vector2i(0, 0)],
	"small_rock": [Vector2i(0, 0)],
	"large_boulder": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, -1)],
	"fallen_log": [Vector2i(0, 0), Vector2i(1, 0)],
	"tackle_stall": [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)],
	"fish_crate": [Vector2i(0, 0)],
	"bait_bucket": [Vector2i(0, 0)],
	"barrel": [Vector2i(0, 0)],
	"wooden_sign": [Vector2i(0, 0)],
	"fishing_rod_rack": [Vector2i(0, 0)],
	"dock_post": [Vector2i(0, 0)],
}
const RISKY_SOLID_KIND_TOKENS := ["pier_rail", "bridge_rail", "foot_bridge", "reed", "water_lily", "lily"]

var enabled := false
var solid_props: Array = []
var water_cells: Array[Vector2i] = []
var map_data := {}


func configure(map_data: Dictionary) -> void:
	self.map_data = map_data
	solid_props = map_data.get("collision", {}).get("solid_props", [])
	water_cells.clear()
	var water_ids: Array = map_data.get("collision", {}).get("water_tiles", [])
	for layer in map_data.get("layers", []):
		if not layer is Dictionary:
			continue
		var cells: Array = layer.get("cells", [])
		for y in range(cells.size()):
			if not cells[y] is Array:
				continue
			var row: Array = cells[y]
			for x in range(row.size()):
				if water_ids.has(int(row[x])):
					water_cells.append(Vector2i(x, y))
	queue_redraw()


func get_solid_kind(prop: Dictionary) -> String:
	var kind := String(prop.get("solid_kind", prop.get("kind", ""))).strip_edges()
	return kind.to_snake_case()


func get_prop_footprint_tiles(prop: Dictionary) -> Array[Vector2i]:
	if prop.has("x") and prop.has("y"):
		return [Vector2i(int(prop.get("x", 0)), int(prop.get("y", 0)))]
	var position: Array = prop.get("position", [])
	if position.size() < 2:
		return []
	var bottom_center := Vector2(float(position[0]), float(position[1]))
	var anchor := Vector2i(floori(bottom_center.x / TILE_SIZE), floori((bottom_center.y - 1.0) / TILE_SIZE))
	var kind := get_solid_kind(prop)
	var offsets: Array = FOOTPRINT_TABLE.get(kind, DEFAULT_FOOTPRINT)
	var tiles: Array[Vector2i] = []
	for offset in offsets:
		if offset is Vector2i:
			tiles.append(anchor + offset)
	return tiles


func get_footprint_table() -> Dictionary:
	return FOOTPRINT_TABLE.duplicate(true)


func is_risky_solid_kind(kind: String) -> bool:
	var normalized := kind.to_snake_case()
	for token in RISKY_SOLID_KIND_TOKENS:
		if normalized.contains(token):
			return true
	return false


func get_solid_kind_warnings() -> Array[String]:
	var warnings: Array[String] = []
	for item in solid_props:
		if not item is Dictionary:
			continue
		var kind := get_solid_kind(item)
		if is_risky_solid_kind(kind):
			warnings.append("risky solid kind may block fishing/water traversal: %s at %s" % [kind, _format_tiles(get_prop_footprint_tiles(item))])
	return warnings


func get_spawn_block_candidate_warnings(spawn_tile := Vector2i(-99999, -99999), radius := 2) -> Array[String]:
	var warnings: Array[String] = []
	var center := spawn_tile
	if center.x == -99999:
		var spawn: Dictionary = map_data.get("spawn", {})
		center = Vector2i(int(spawn.get("x", 0)), int(spawn.get("y", 0)))
	for item in solid_props:
		if not item is Dictionary:
			continue
		for tile in get_prop_footprint_tiles(item):
			if abs(tile.x - center.x) <= radius and abs(tile.y - center.y) <= radius:
				warnings.append("solid prop near spawn candidate: %s at %d,%d around spawn %d,%d" % [get_solid_kind(item), tile.x, tile.y, center.x, center.y])
				break
	return warnings


func _draw() -> void:
	if not enabled:
		return
	for cell in water_cells:
		draw_rect(Rect2(Vector2(cell * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE)), Color(0.1, 0.35, 1.0, 0.12), true)
	for item in solid_props:
		if not item is Dictionary:
			continue
		var tile := Vector2i(int(item.get("x", 0)), int(item.get("y", 0)))
		var rect := Rect2(Vector2(tile * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
		draw_rect(rect, Color(1.0, 0.1, 0.1, 0.26), true)
		var outline := Color(1.0, 0.75, 0.1, 0.95) if is_risky_solid_kind(get_solid_kind(item)) else Color(1.0, 0.1, 0.1, 0.8)
		draw_rect(rect, outline, false, 2.0)


func _format_tiles(tiles: Array[Vector2i]) -> String:
	var parts: Array[String] = []
	for tile in tiles:
		parts.append("%d,%d" % [tile.x, tile.y])
	return "[" + ", ".join(parts) + "]"
