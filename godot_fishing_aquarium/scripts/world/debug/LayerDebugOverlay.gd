class_name LayerDebugOverlay
extends Node2D

const TILE_SIZE := 32

var enabled := false
var map_data := {}
var selected_layer := 0
var selected_tile := Vector2i.ZERO
var solo_layer_index := -1
var layer_visibility := {}
var tile_id_aliases := {}


func configure(data: Dictionary) -> void:
	map_data = data
	_rebuild_tile_reverse_lookup()
	_prune_layer_visibility()
	queue_redraw()


func set_selection(layer_index: int, tile: Vector2i) -> void:
	selected_layer = layer_index
	selected_tile = tile
	queue_redraw()


func current_layer_name() -> String:
	var layers: Array = map_data.get("layers", [])
	if selected_layer >= 0 and selected_layer < layers.size() and layers[selected_layer] is Dictionary:
		return String(layers[selected_layer].get("name", "layer_%d" % selected_layer))
	return ""


func get_layer_count() -> int:
	var layers: Array = map_data.get("layers", [])
	return layers.size()


func get_layer_names() -> Array:
	var names := []
	var layers: Array = map_data.get("layers", [])
	for i in range(layers.size()):
		if layers[i] is Dictionary:
			names.append(String(layers[i].get("name", "layer_%d" % i)))
		else:
			names.append("layer_%d" % i)
	return names


func get_layer_info() -> Array:
	var result := []
	var layers: Array = map_data.get("layers", [])
	for i in range(layers.size()):
		var info := {
			"index": i,
			"name": "layer_%d" % i,
			"visible": is_layer_visible(i),
			"solo": solo_layer_index == i,
		}
		if layers[i] is Dictionary:
			info["name"] = String(layers[i].get("name", info["name"]))
			info["z_index"] = int(layers[i].get("z_index", 0))
		result.append(info)
	return result


func solo_layer(layer_index: int) -> bool:
	if not _is_valid_layer_index(layer_index):
		return false
	solo_layer_index = layer_index
	queue_redraw()
	return true


func clear_solo_layer() -> void:
	solo_layer_index = -1
	queue_redraw()


func toggle_layer(layer_index: int) -> bool:
	if not _is_valid_layer_index(layer_index):
		return false
	var next_visible := not bool(layer_visibility.get(layer_index, true))
	layer_visibility[layer_index] = next_visible
	queue_redraw()
	return next_visible


func set_layer_visible(layer_index: int, value: bool) -> bool:
	if not _is_valid_layer_index(layer_index):
		return false
	layer_visibility[layer_index] = value
	queue_redraw()
	return true


func is_layer_visible(layer_index: int) -> bool:
	if not _is_valid_layer_index(layer_index):
		return false
	if solo_layer_index >= 0:
		return layer_index == solo_layer_index
	return bool(layer_visibility.get(layer_index, true))


func current_tile_id() -> int:
	return tile_id_at(selected_layer, selected_tile)


func tile_id_at(layer_index: int, tile: Vector2i) -> int:
	var layers: Array = map_data.get("layers", [])
	if layer_index < 0 or layer_index >= layers.size() or not layers[layer_index] is Dictionary:
		return -1
	var cells: Array = layers[layer_index].get("cells", [])
	if tile.y < 0 or tile.y >= cells.size() or not cells[tile.y] is Array:
		return -1
	var row: Array = cells[tile.y]
	if tile.x < 0 or tile.x >= row.size():
		return -1
	return int(row[tile.x])


func current_tile_name() -> String:
	return tile_name_for_id(current_tile_id())


func current_tile_aliases() -> Array:
	return tile_aliases_for_id(current_tile_id())


func tile_name_for_id(tile_id: int) -> String:
	var aliases := tile_aliases_for_id(tile_id)
	if aliases.is_empty():
		return ""
	return String(aliases[0])


func tile_aliases_for_id(tile_id: int) -> Array:
	if not tile_id_aliases.has(tile_id):
		return []
	return (tile_id_aliases[tile_id] as Array).duplicate()


func invalid_tile_warning_for(layer_index: int, tile: Vector2i) -> String:
	var tile_id := tile_id_at(layer_index, tile)
	if tile_id < 0 or tile_id_aliases.has(tile_id):
		return ""
	var layer_name := _layer_name_at(layer_index)
	return "invalid tile id %d at %s[%d] (%d, %d)" % [tile_id, layer_name, layer_index, tile.x, tile.y]


func get_invalid_tile_warnings(limit: int = 64) -> Array:
	var warnings := []
	var layers: Array = map_data.get("layers", [])
	for layer_index in range(layers.size()):
		if not layers[layer_index] is Dictionary:
			continue
		var cells: Array = layers[layer_index].get("cells", [])
		for y in range(cells.size()):
			if not cells[y] is Array:
				continue
			var row: Array = cells[y]
			for x in range(row.size()):
				var tile_id := int(row[x])
				if tile_id >= 0 and not tile_id_aliases.has(tile_id):
					warnings.append("invalid tile id %d at %s[%d] (%d, %d)" % [tile_id, _layer_name_at(layer_index), layer_index, x, y])
					if warnings.size() >= limit:
						return warnings
	return warnings


func _draw() -> void:
	if not enabled:
		return
	var layers: Array = map_data.get("layers", [])
	for layer_index in range(layers.size()):
		if not is_layer_visible(layer_index):
			continue
		if not layers[layer_index] is Dictionary:
			continue
		_draw_layer_cells(layer_index, layers[layer_index])
	draw_rect(Rect2(Vector2(selected_tile * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE)), Color(1, 1, 1, 0.8), false, 2.0)


func _draw_layer_cells(layer_index: int, layer: Dictionary) -> void:
	var cells: Array = layer.get("cells", [])
	var selected_boost := 0.1 if layer_index == selected_layer else 0.0
	for y in range(cells.size()):
		if not cells[y] is Array:
			continue
		var row: Array = cells[y]
		for x in range(row.size()):
			var tile_id := int(row[x])
			if tile_id < 0:
				continue
			var fill := color_for_tile_id(tile_id)
			fill.a = clampf(fill.a + selected_boost, 0.0, 0.45)
			draw_rect(Rect2(x * TILE_SIZE, y * TILE_SIZE, TILE_SIZE, TILE_SIZE), fill, true)
			if not tile_id_aliases.has(tile_id):
				draw_rect(Rect2(x * TILE_SIZE, y * TILE_SIZE, TILE_SIZE, TILE_SIZE), Color(1.0, 0.0, 0.25, 0.8), false, 1.0)


func color_for_tile_id(tile_id: int) -> Color:
	var text := " ".join(tile_aliases_for_id(tile_id)).to_lower()
	if text.contains("water") or text.contains("foam") or text.contains("submerged"):
		return Color(0.1, 0.45, 1.0, 0.2)
	if text.contains("shore") or text.contains("bank") or text.contains("edge") or text.contains("wet") or text.contains("lip"):
		return Color(0.95, 0.78, 0.25, 0.22)
	if text.contains("sand") or text.contains("beach"):
		return Color(1.0, 0.86, 0.45, 0.22)
	if text.contains("dock") or text.contains("wood") or text.contains("ledge"):
		return Color(0.55, 0.32, 0.12, 0.24)
	if text.contains("grass") or text.contains("moss"):
		return Color(0.2, 0.85, 0.35, 0.2)
	if text.is_empty():
		return Color(1.0, 0.0, 0.25, 0.24)
	return Color(0.95, 0.7, 0.2, 0.18)


func _rebuild_tile_reverse_lookup() -> void:
	tile_id_aliases.clear()
	var tile_index: Dictionary = map_data.get("tile_index", {})
	for tile_name in tile_index.keys():
		var tile_id := int(tile_index[tile_name])
		if not tile_id_aliases.has(tile_id):
			tile_id_aliases[tile_id] = []
		(tile_id_aliases[tile_id] as Array).append(String(tile_name))
	for tile_id in tile_id_aliases.keys():
		(tile_id_aliases[tile_id] as Array).sort()


func _prune_layer_visibility() -> void:
	var layers: Array = map_data.get("layers", [])
	for key in layer_visibility.keys():
		var layer_index := int(key)
		if layer_index < 0 or layer_index >= layers.size():
			layer_visibility.erase(key)
	if solo_layer_index >= layers.size():
		solo_layer_index = -1


func _is_valid_layer_index(layer_index: int) -> bool:
	var layers: Array = map_data.get("layers", [])
	return layer_index >= 0 and layer_index < layers.size() and layers[layer_index] is Dictionary


func _layer_name_at(layer_index: int) -> String:
	var layers: Array = map_data.get("layers", [])
	if layer_index >= 0 and layer_index < layers.size() and layers[layer_index] is Dictionary:
		return String(layers[layer_index].get("name", "layer_%d" % layer_index))
	return "layer_%d" % layer_index
