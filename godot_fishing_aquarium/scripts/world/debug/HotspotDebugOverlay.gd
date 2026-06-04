class_name HotspotDebugOverlay
extends Node2D

const TILE_SIZE := 32
const KIND_COLORS := {
	"lake": Color(0.15, 0.55, 1.0, 1.0),
	"river": Color(0.0, 0.75, 0.95, 1.0),
	"sea": Color(0.0, 0.35, 0.9, 1.0),
	"fishing": Color(0.1, 0.9, 0.65, 1.0),
	"shop": Color(1.0, 0.72, 0.15, 1.0),
}

var enabled := false
var zones: Array = []
var selected_id := ""
var selected_index := -1
var map_width := 0
var map_height := 0


func configure(map_data: Dictionary) -> void:
	zones = map_data.get("hotspot_zones", [])
	map_width = int(map_data.get("width", 0))
	map_height = int(map_data.get("height", 0))
	selected_index = _index_for_id(selected_id)
	if selected_index == -1:
		selected_id = ""
	queue_redraw()


func set_selected(tile: Vector2i) -> void:
	selected_id = ""
	selected_index = -1
	for i in range(zones.size()):
		var zone = zones[i]
		if not zone is Dictionary:
			continue
		var rect := Rect2i(int(zone.get("x", 0)), int(zone.get("y", 0)), int(zone.get("w", 0)), int(zone.get("h", 0)))
		if rect.has_point(tile):
			selected_id = String(zone.get("id", ""))
			selected_index = i
			break
	queue_redraw()


func select_by_id(id: String) -> bool:
	selected_index = _index_for_id(id)
	selected_id = id if selected_index != -1 else ""
	queue_redraw()
	return selected_index != -1


func select_by_index(index: int) -> bool:
	if index < 0 or index >= zones.size() or not zones[index] is Dictionary:
		selected_index = -1
		selected_id = ""
		queue_redraw()
		return false
	selected_index = index
	selected_id = String((zones[index] as Dictionary).get("id", ""))
	queue_redraw()
	return true


func get_selected_hotspot() -> Dictionary:
	if selected_index < 0 or selected_index >= zones.size() or not zones[selected_index] is Dictionary:
		return {}
	return zones[selected_index]


func get_selected_json() -> String:
	var selected := get_selected_hotspot()
	if selected.is_empty():
		return "{}"
	return JSON.stringify(selected)


func move_selected(delta: Vector2i) -> bool:
	var selected := get_selected_hotspot()
	if selected.is_empty():
		return false
	selected["x"] = int(selected.get("x", 0)) + delta.x
	selected["y"] = int(selected.get("y", 0)) + delta.y
	queue_redraw()
	return true


func resize_selected(delta: Vector2i, min_size := Vector2i(1, 1)) -> bool:
	var selected := get_selected_hotspot()
	if selected.is_empty():
		return false
	selected["w"] = max(min_size.x, int(selected.get("w", 0)) + delta.x)
	selected["h"] = max(min_size.y, int(selected.get("h", 0)) + delta.y)
	queue_redraw()
	return true


func set_selected_rect(rect: Rect2i) -> bool:
	var selected := get_selected_hotspot()
	if selected.is_empty():
		return false
	selected["x"] = rect.position.x
	selected["y"] = rect.position.y
	selected["w"] = max(1, rect.size.x)
	selected["h"] = max(1, rect.size.y)
	queue_redraw()
	return true


func validate_all_hotspots(width := -1, height := -1) -> Array[String]:
	var warnings: Array[String] = []
	var bounds_width := map_width if width < 0 else width
	var bounds_height := map_height if height < 0 else height
	var seen_ids := {}
	for i in range(zones.size()):
		var zone = zones[i]
		if not zone is Dictionary:
			warnings.append("hotspot[%d] is not a Dictionary" % i)
			continue
		var id := String(zone.get("id", ""))
		var kind := String(zone.get("kind", ""))
		var rect := Rect2i(int(zone.get("x", 0)), int(zone.get("y", 0)), int(zone.get("w", 0)), int(zone.get("h", 0)))
		if id.is_empty():
			warnings.append("hotspot[%d] missing id" % i)
		elif seen_ids.has(id):
			warnings.append("hotspot duplicate id: %s" % id)
		seen_ids[id] = true
		if kind.is_empty():
			warnings.append("hotspot missing kind: %s" % (id if not id.is_empty() else "index %d" % i))
		if rect.size.x <= 0 or rect.size.y <= 0:
			warnings.append("hotspot has empty size: %s" % id)
		if bounds_width > 0 and bounds_height > 0:
			if rect.position.x < 0 or rect.position.y < 0 or rect.end.x > bounds_width or rect.end.y > bounds_height:
				warnings.append("hotspot is outside map bounds: %s" % id)
	return warnings


func _draw() -> void:
	if not enabled:
		return
	for i in range(zones.size()):
		var zone = zones[i]
		if not zone is Dictionary:
			continue
		var rect := Rect2(
			float(zone.get("x", 0)) * TILE_SIZE,
			float(zone.get("y", 0)) * TILE_SIZE,
			float(zone.get("w", 0)) * TILE_SIZE,
			float(zone.get("h", 0)) * TILE_SIZE
		)
		var base_color := _color_for_kind(String(zone.get("kind", "")))
		var is_selected := i == selected_index or (not selected_id.is_empty() and String(zone.get("id", "")) == selected_id)
		var fill := base_color
		fill.a = 0.18 if not is_selected else 0.34
		var outline := base_color
		outline.a = 0.9
		draw_rect(rect, fill, true)
		draw_rect(rect, outline, false, 2.0 if is_selected else 1.0)


func _index_for_id(id: String) -> int:
	if id.is_empty():
		return -1
	for i in range(zones.size()):
		if zones[i] is Dictionary and String((zones[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


func _color_for_kind(kind: String) -> Color:
	return KIND_COLORS.get(kind.to_snake_case(), Color(0.2, 1.0, 0.55, 1.0))
