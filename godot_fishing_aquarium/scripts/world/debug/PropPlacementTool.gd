class_name PropPlacementTool
extends Node2D

const TILE_SIZE := 32
const SNAP_SIZES := [32, 16, 8, 1]
const DEFAULT_SELECTION_RADIUS := 24.0

# Internal visual anchor nudges by prop kind. These never serialize into map JSON.
const PROP_OFFSETS := {}

var enabled := false
var selected_kind := ""
var scale_value := 1.0
var snap_size := 32
var preview := Sprite2D.new()
var map_data := {}
var selected_prop_index := -1


func _ready() -> void:
	preview.name = "PropPreview"
	preview.modulate = Color(1, 1, 1, 0.65)
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(preview)
	visible = enabled


func configure(data: Dictionary) -> void:
	map_data = data
	var regions: Dictionary = map_data.get("props", {}).get("atlas_regions", {})
	if selected_kind.is_empty() and not regions.is_empty():
		selected_kind = String(regions.keys()[0])
	selected_prop_index = -1
	_update_preview()


func set_kind(kind: String) -> void:
	var regions: Dictionary = map_data.get("props", {}).get("atlas_regions", {})
	if regions.has(kind):
		selected_kind = kind
		_update_preview()


func get_prop_kinds() -> Array[String]:
	var result: Array[String] = []
	var regions: Dictionary = map_data.get("props", {}).get("atlas_regions", {})
	for key in regions.keys():
		result.append(String(key))
	result.sort()
	return result


func next_kind() -> String:
	return _cycle_kind(1)


func previous_kind() -> String:
	return _cycle_kind(-1)


func set_snap_size(value: int) -> void:
	if SNAP_SIZES.has(value):
		snap_size = value


func next_snap_size() -> int:
	var index := SNAP_SIZES.find(snap_size)
	if index < 0:
		index = 0
	else:
		index = (index + 1) % SNAP_SIZES.size()
	snap_size = int(SNAP_SIZES[index])
	return snap_size


func previous_snap_size() -> int:
	var index := SNAP_SIZES.find(snap_size)
	if index < 0:
		index = 0
	else:
		index = (index - 1 + SNAP_SIZES.size()) % SNAP_SIZES.size()
	snap_size = int(SNAP_SIZES[index])
	return snap_size


func set_mouse(pixel: Vector2, snap: int) -> void:
	set_snap_size(snap)
	var snapped := snapped_position(pixel)
	preview.position = snapped
	queue_redraw()


func snapped_position(pixel: Vector2) -> Vector2:
	if snap_size == 32:
		var tile := Vector2i(floori(pixel.x / TILE_SIZE), floori(pixel.y / TILE_SIZE))
		return Vector2(tile.x * TILE_SIZE + 16, tile.y * TILE_SIZE + 32)
	return Vector2(round(pixel.x / float(snap_size)) * snap_size, round(pixel.y / float(snap_size)) * snap_size)


func current_item(pixel: Vector2) -> Dictionary:
	var snapped := snapped_position(pixel)
	return preview_item_at(snapped)


func preview_item_at(bottom_center: Vector2) -> Dictionary:
	var tile := Vector2i(floori(bottom_center.x / TILE_SIZE), floori((bottom_center.y - 1.0) / TILE_SIZE))
	return {
		"kind": selected_kind,
		"position": [bottom_center.x, bottom_center.y],
		"scale": scale_value,
		"y_sort": bottom_center.y,
		"label": "%s_%d_%d" % [selected_kind, tile.x, tile.y],
	}


func selected_item() -> Dictionary:
	var items := _prop_items()
	if selected_prop_index < 0 or selected_prop_index >= items.size():
		return {}
	var item = items[selected_prop_index]
	if item is Dictionary:
		return item
	return {}


func selected_item_json() -> String:
	var item := selected_item()
	if item.is_empty():
		return "{}"
	return JSON.stringify(_schema_item(item))


func preview_item_json(pixel: Vector2) -> String:
	return JSON.stringify(current_item(pixel))


func find_closest_prop(pixel: Vector2, max_distance := DEFAULT_SELECTION_RADIUS) -> int:
	var closest_index := -1
	var closest_distance := max_distance
	var items := _prop_items()
	for i in range(items.size()):
		var item = items[i]
		if not item is Dictionary:
			continue
		var pos: Vector2 = _item_position(item)
		if pos == Vector2.INF:
			continue
		var distance := pixel.distance_to(pos)
		if distance <= closest_distance:
			closest_index = i
			closest_distance = distance
	return closest_index


func select_closest_prop(pixel: Vector2, max_distance := DEFAULT_SELECTION_RADIUS) -> Dictionary:
	selected_prop_index = find_closest_prop(pixel, max_distance)
	queue_redraw()
	return selected_item()


func select_prop(index: int) -> Dictionary:
	var items := _prop_items()
	selected_prop_index = index if index >= 0 and index < items.size() else -1
	queue_redraw()
	return selected_item()


func clear_selection() -> void:
	selected_prop_index = -1
	queue_redraw()


func move_selected_prop(pixel: Vector2, snap := -1) -> Dictionary:
	if snap > 0:
		set_snap_size(snap)
	var item := selected_item()
	if item.is_empty():
		return {}
	var snapped := snapped_position(pixel)
	item["position"] = [snapped.x, snapped.y]
	item["y_sort"] = snapped.y
	queue_redraw()
	return _schema_item(item)


func delete_selected_prop() -> Dictionary:
	var items := _prop_items()
	if selected_prop_index < 0 or selected_prop_index >= items.size():
		return {}
	var removed = items[selected_prop_index]
	items.remove_at(selected_prop_index)
	selected_prop_index = -1
	queue_redraw()
	if removed is Dictionary:
		return _schema_item(removed)
	return {}


func duplicate_selected_prop(offset := Vector2(TILE_SIZE, 0)) -> Dictionary:
	var items := _prop_items()
	var item := selected_item()
	if item.is_empty():
		return {}
	var copy: Dictionary = item.duplicate(true)
	var pos: Vector2 = _item_position(copy)
	if pos == Vector2.INF:
		return {}
	var new_pos: Vector2 = pos + offset
	copy["position"] = [new_pos.x, new_pos.y]
	copy["y_sort"] = new_pos.y
	copy["label"] = _unique_label(String(copy.get("label", String(copy.get("kind", "prop")))))
	items.append(copy)
	selected_prop_index = items.size() - 1
	queue_redraw()
	return _schema_item(copy)


func _draw() -> void:
	if not enabled:
		return
	var p := preview.position
	draw_line(Vector2(p.x - 24, p.y), Vector2(p.x + 24, p.y), Color(1, 0.9, 0.1, 0.95), 2.0)
	draw_line(Vector2(p.x, p.y - 24), Vector2(p.x, p.y + 8), Color(1, 0.9, 0.1, 0.7), 1.0)
	draw_circle(p, 4.0, Color(1, 0.9, 0.1, 0.95))


func _update_preview() -> void:
	var prop_data: Dictionary = map_data.get("props", {})
	var regions: Dictionary = prop_data.get("atlas_regions", {})
	if not regions.has(selected_kind):
		return
	var texture := _load_texture(String(prop_data.get("atlas", "")))
	if texture == null:
		return
	var region: Array = regions[selected_kind]
	if region.size() < 4:
		return
	preview.texture = texture
	preview.region_enabled = true
	preview.region_rect = Rect2(float(region[0]), float(region[1]), float(region[2]), float(region[3]))
	preview.offset = _visual_offset_for_kind(selected_kind, float(region[3]))
	preview.scale = Vector2(scale_value, scale_value)


func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var resource := load(path)
		if resource is Texture2D:
			return resource
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)


func _cycle_kind(step: int) -> String:
	var kinds := get_prop_kinds()
	if kinds.is_empty():
		selected_kind = ""
		return selected_kind
	var index := kinds.find(selected_kind)
	if index < 0:
		index = 0
	else:
		index = (index + step + kinds.size()) % kinds.size()
	set_kind(kinds[index])
	return selected_kind


func _prop_items() -> Array:
	return map_data.get("props", {}).get("items", [])


func _item_position(item: Dictionary) -> Vector2:
	var pos_array: Array = item.get("position", [])
	if pos_array.size() < 2:
		return Vector2.INF
	return Vector2(float(pos_array[0]), float(pos_array[1]))


func _schema_item(item: Dictionary) -> Dictionary:
	var pos: Vector2 = _item_position(item)
	if pos == Vector2.INF:
		pos = Vector2.ZERO
	var kind := String(item.get("kind", selected_kind))
	return {
		"kind": kind,
		"position": [pos.x, pos.y],
		"scale": float(item.get("scale", scale_value)),
		"y_sort": float(item.get("y_sort", pos.y)),
		"label": String(item.get("label", kind)),
	}


func _unique_label(base_label: String) -> String:
	var labels := {}
	for item in _prop_items():
		if item is Dictionary:
			labels[String(item.get("label", ""))] = true
	var root := "%s_copy" % base_label
	var candidate := root
	var suffix := 2
	while labels.has(candidate):
		candidate = "%s_%d" % [root, suffix]
		suffix += 1
	return candidate


func _visual_offset_for_kind(kind: String, region_height: float) -> Vector2:
	return Vector2(0, -region_height * 0.5) + Vector2(PROP_OFFSETS.get(kind, Vector2.ZERO))
