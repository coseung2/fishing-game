class_name ShorelineValidator
extends RefCounted

const TILE_SIZE := 32
const NEIGHBORS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var data := {}
var classes := {}


static func validate(map_data: Dictionary) -> Array[String]:
	var validator := new()
	var structured := validator.run_validation(map_data)
	return warnings_to_strings(structured)


static func validate_detailed(map_data: Dictionary) -> Array:
	var validator := new()
	return validator.run_validation(map_data)


static func validate_as_strings(map_data: Dictionary) -> Array[String]:
	return validate(map_data)


static func warnings_to_strings(warnings: Array) -> Array[String]:
	var messages: Array[String] = []
	for warning in warnings:
		if warning is Dictionary:
			messages.append(String(warning.get("message", "")))
		else:
			messages.append(String(warning))
	return messages


static func build_tile_category_table(tile_index: Dictionary) -> Dictionary:
	var validator := new()
	return validator.classify_tiles(tile_index)


static func tile_has_category(tile_id: int, category: String, category_table: Dictionary) -> bool:
	return category_table.has(category) and (category_table[category] as Array).has(tile_id)


func run_validation(map_data: Dictionary) -> Array:
	data = map_data
	classes = classify_tiles(data.get("tile_index", {}))
	var warnings: Array = []
	warnings.append_array(validate_schema_shape())
	warnings.append_array(validate_prop_y_sort())
	warnings.append_array(validate_water_edges())
	warnings.append_array(validate_deep_water_edges())
	warnings.append_array(validate_long_straight_edges())
	warnings.append_array(validate_dock_connections())
	warnings.append_array(validate_fishing_points())
	warnings.append_array(validate_hotspot_alignment())
	return warnings


func classify_tiles(tile_index: Dictionary) -> Dictionary:
	var result := {
		"water": [],
		"deep": [],
		"shallow": [],
		"shore": [],
		"sand": [],
		"dock": [],
		"grass": [],
	}
	for tile_name in tile_index.keys():
		var id := int(tile_index[tile_name])
		var name := String(tile_name).to_lower()
		if name.contains("water") or name.contains("foam") or name.contains("submerged"):
			_add_unique(result["water"], id)
		if name.contains("deep"):
			_add_unique(result["deep"], id)
		if name.contains("shallow"):
			_add_unique(result["shallow"], id)
		if name.contains("shore") or name.contains("wet") or name.contains("foam") or name.contains("bank") or name.contains("edge") or name.contains("lip"):
			_add_unique(result["shore"], id)
		if name.contains("sand") or name.contains("dirt"):
			_add_unique(result["sand"], id)
		if name.contains("dock") or name.contains("pier") or name.contains("bridge") or name.contains("wood") or name.contains("ledge"):
			_add_unique(result["dock"], id)
		if name.contains("grass"):
			_add_unique(result["grass"], id)
	return result


func validate_schema_shape() -> Array:
	var warnings: Array = []
	var width := int(data.get("width", 0))
	var height := int(data.get("height", 0))
	var layers: Array = data.get("layers", [])
	for i in range(layers.size()):
		if not layers[i] is Dictionary:
			warnings.append(_warning("error", "LAYER_NOT_DICTIONARY", Vector2i.ZERO, "layer %d is not a Dictionary" % i))
			continue
		var cells: Array = layers[i].get("cells", [])
		if cells.size() != height:
			warnings.append(_warning("warning", "LAYER_HEIGHT_MISMATCH", Vector2i.ZERO, "layer %d height %d != map height %d" % [i, cells.size(), height]))
		for y in range(cells.size()):
			if not cells[y] is Array:
				warnings.append(_warning("error", "ROW_NOT_ARRAY", Vector2i(0, y), "layer %d row %d is not an Array" % [i, y]))
				continue
			var row: Array = cells[y]
			if row.size() != width:
				warnings.append(_warning("warning", "LAYER_WIDTH_MISMATCH", Vector2i(0, y), "layer %d row %d width %d != map width %d" % [i, y, row.size(), width]))
	return warnings


func validate_prop_y_sort() -> Array:
	var warnings: Array = []
	for item in data.get("props", {}).get("items", []):
		if not item is Dictionary:
			continue
		var kind := String(item.get("kind", ""))
		var pos: Array = item.get("position", [])
		if pos.size() < 2:
			warnings.append(_warning("warning", "PROP_MISSING_POSITION", Vector2i.ZERO, "prop missing position: %s" % kind))
			continue
		var pixel := Vector2(float(pos[0]), float(pos[1]))
		var tile := _pixel_to_tile(pixel)
		if abs(float(item.get("y_sort", pixel.y)) - pixel.y) > 1.0:
			warnings.append(_warning("warning", "PROP_YSORT_DELTA", tile, "prop y_sort differs from position.y: %s" % kind))
		if abs(fmod(pixel.x - 16.0, 32.0)) > 0.01 and abs(fmod(pixel.x - 16.0, 32.0)) < 31.99:
			warnings.append(_warning("info", "PROP_X_OFF_GRID", tile, "prop x is not bottom-center tile aligned: %s %.1f" % [kind, pixel.x]))
		if abs(fmod(pixel.y, 32.0)) > 0.01 and abs(fmod(pixel.y, 32.0)) < 31.99:
			warnings.append(_warning("info", "PROP_Y_OFF_GRID", tile, "prop y is not foot-line tile aligned: %s %.1f" % [kind, pixel.y]))
	return warnings


func validate_water_edges() -> Array:
	var warnings: Array = []
	for cell in _cells_matching("water"):
		for neighbor in NEIGHBORS:
			var other: Vector2i = cell + neighbor
			if _cell_has_class(other, "grass") and not _cell_has_any_class(cell, ["shore", "shallow"]):
				warnings.append(_warning("warning", "WATER_TOUCHES_GRASS", cell, "water touches grass without visible shore transition at %d,%d" % [cell.x, cell.y]))
				break
	return _limit(warnings, 48)


func validate_deep_water_edges() -> Array:
	var warnings: Array = []
	for cell in _cells_matching("deep"):
		for neighbor in NEIGHBORS:
			var other: Vector2i = cell + neighbor
			if _cell_has_any_class(other, ["grass", "sand", "dock"]) and not _neighbor_has_any_class(cell, ["shallow", "shore", "water"]):
				warnings.append(_warning("warning", "DEEP_WATER_TOUCHES_LAND", cell, "deep water touches land without shallow/shore transition at %d,%d" % [cell.x, cell.y]))
				break
	return _limit(warnings, 32)


func validate_long_straight_edges() -> Array:
	var warnings: Array = []
	var edge_cells := {}
	for cell in _cells_matching("water"):
		for neighbor in NEIGHBORS:
			if _cell_has_any_class(cell + neighbor, ["grass", "sand", "shore"]):
				edge_cells[cell] = true
				break
	var run_start := Vector2i.ZERO
	var run_length := 0
	var last_y := -999999
	var last_x := -999999
	var cells := edge_cells.keys()
	cells.sort()
	for cell in cells:
		if cell.y == last_y and cell.x == last_x + 1:
			run_length += 1
		else:
			if run_length >= 8:
				warnings.append(_warning("info", "LONG_STRAIGHT_SHORE", run_start, "long straight shoreline run near %d,%d length %d" % [run_start.x, run_start.y, run_length]))
			run_start = cell
			run_length = 1
		last_y = cell.y
		last_x = cell.x
	if run_length >= 8:
		warnings.append(_warning("info", "LONG_STRAIGHT_SHORE", run_start, "long straight shoreline run near %d,%d length %d" % [run_start.x, run_start.y, run_length]))
	return _limit(warnings, 24)


func validate_dock_connections() -> Array:
	var warnings: Array = []
	for cell in _cells_matching("dock"):
		if not _neighbor_has_any_class(cell, ["water", "shore"]):
			warnings.append(_warning("warning", "DOCK_NOT_NEAR_WATER", cell, "dock/bridge tile is not near water at %d,%d" % [cell.x, cell.y]))
	for item in data.get("props", {}).get("items", []):
		if not item is Dictionary:
			continue
		var kind := String(item.get("kind", "")).to_snake_case()
		if not (kind.contains("bridge") or kind.contains("dock")):
			continue
		var pos: Array = item.get("position", [])
		if pos.size() < 2:
			continue
		var tile := _pixel_to_tile(Vector2(float(pos[0]), float(pos[1])))
		if not _cell_has_any_class(tile, ["dock", "shore"]):
			warnings.append(_warning("warning", "BRIDGE_PROP_OFF_DOCK_TILE", tile, "bridge/dock prop is not over dock/shore tile: %s" % kind))
	return _limit(warnings, 48)


func validate_fishing_points() -> Array:
	var warnings: Array = []
	for zone in data.get("hotspot_zones", []):
		if not zone is Dictionary:
			continue
		var kind := String(zone.get("kind", "")).to_snake_case()
		if not ["lake", "river", "sea", "fishing"].has(kind):
			continue
		var candidates := _fishing_candidates_for_zone(zone)
		if candidates.size() < 3:
			warnings.append(_warning("warning", "LOW_FISHING_CANDIDATES", Vector2i(int(zone.get("x", 0)), int(zone.get("y", 0))), "fishing hotspot has fewer than 3 standable water-edge candidates: %s" % String(zone.get("id", ""))))
	return warnings


func validate_hotspot_alignment() -> Array:
	var warnings: Array = []
	var props: Array = data.get("props", {}).get("items", [])
	for zone in data.get("hotspot_zones", []):
		if not zone is Dictionary:
			continue
		var id := String(zone.get("id", ""))
		var kind := String(zone.get("kind", "")).to_snake_case()
		var rect := Rect2i(int(zone.get("x", 0)), int(zone.get("y", 0)), int(zone.get("w", 0)), int(zone.get("h", 0)))
		if rect.size.x <= 0 or rect.size.y <= 0:
			warnings.append(_warning("warning", "HOTSPOT_EMPTY", rect.position, "hotspot has empty size: %s" % id))
		if rect.position.x < 0 or rect.position.y < 0 or rect.end.x > int(data.get("width", 0)) or rect.end.y > int(data.get("height", 0)):
			warnings.append(_warning("warning", "HOTSPOT_OUT_OF_BOUNDS", rect.position, "hotspot is outside map bounds: %s" % id))
		if kind == "shop" and not _zone_contains_prop_token(rect, props, "tackle"):
			warnings.append(_warning("warning", "SHOP_WITHOUT_TACKLE_PROP", rect.position, "shop hotspot does not contain a tackle prop: %s" % id))
		if ["lake", "river", "sea", "fishing"].has(kind) and _fishing_candidates_for_zone(zone).is_empty():
			warnings.append(_warning("warning", "HOTSPOT_NO_FISHING_EDGE", rect.position, "water hotspot has no standable fishing edge: %s" % id))
	return warnings


func build_report(warnings: Array) -> String:
	var critical := 0
	var warning_count := 0
	var info := 0
	for item in warnings:
		if not item is Dictionary:
			continue
		match String(item.get("severity", "")):
			"critical", "error":
				critical += 1
			"warning":
				warning_count += 1
			_:
				info += 1
	var lines := [
		"Shoreline Validation Report",
		"Total Warnings: %d" % warnings.size(),
		"Critical: %d" % critical,
		"Warning: %d" % warning_count,
		"Info: %d" % info,
	]
	for item in warnings:
		if item is Dictionary:
			lines.append("[%s] %s" % [String(item.get("severity", "info")).to_upper(), String(item.get("message", ""))])
	return "\n".join(lines)


func _cells_matching(category: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var seen := {}
	for layer in data.get("layers", []):
		if not layer is Dictionary:
			continue
		var layer_name := String(layer.get("name", "")).to_lower()
		var layer_is_water := category == "water" and layer_name.contains("water")
		var layer_is_dock := category == "dock" and (layer_name.contains("dock") or layer_name.contains("bridge"))
		var rows: Array = layer.get("cells", [])
		for y in range(rows.size()):
			if not rows[y] is Array:
				continue
			var row: Array = rows[y]
			for x in range(row.size()):
				var id := int(row[x])
				if id < 0:
					continue
				var matches := layer_is_water or layer_is_dock or (classes.has(category) and (classes[category] as Array).has(id))
				if matches:
					var cell := Vector2i(x, y)
					if not seen.has(cell):
						seen[cell] = true
						cells.append(cell)
	return cells


func _cell_has_class(cell: Vector2i, category: String) -> bool:
	return _cell_has_any_class(cell, [category])


func _cell_has_any_class(cell: Vector2i, categories: Array) -> bool:
	for layer in data.get("layers", []):
		if not layer is Dictionary:
			continue
		var layer_name := String(layer.get("name", "")).to_lower()
		var id := _tile_id_at(layer.get("cells", []), cell)
		if id < 0:
			continue
		for category in categories:
			var text := String(category)
			if text == "water" and layer_name.contains("water"):
				return true
			if text == "dock" and (layer_name.contains("dock") or layer_name.contains("bridge")):
				return true
			if classes.has(text) and (classes[text] as Array).has(id):
				return true
	return false


func _neighbor_has_any_class(cell: Vector2i, class_names: Array) -> bool:
	for neighbor in NEIGHBORS:
		if _cell_has_any_class(cell + neighbor, class_names):
			return true
	return false


func _fishing_candidates_for_zone(zone: Dictionary) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var rect := Rect2i(int(zone.get("x", 0)), int(zone.get("y", 0)), int(zone.get("w", 0)), int(zone.get("h", 0)))
	var search := rect.grow(1)
	search.position.x = maxi(0, search.position.x)
	search.position.y = maxi(0, search.position.y)
	search.size.x = mini(int(data.get("width", 0)) - search.position.x, search.size.x)
	search.size.y = mini(int(data.get("height", 0)) - search.position.y, search.size.y)
	for y in range(search.position.y, search.end.y):
		for x in range(search.position.x, search.end.x):
			var cell := Vector2i(x, y)
			if rect.has_point(cell) and _cell_has_any_class(cell, ["water"]):
				continue
			if _cell_has_any_class(cell, ["grass", "sand", "dock", "shore"]) and _neighbor_has_any_class(cell, ["water"]):
				candidates.append(cell)
	return candidates


func _zone_contains_prop_token(rect: Rect2i, props: Array, token: String) -> bool:
	for item in props:
		if not item is Dictionary:
			continue
		var kind_label := "%s %s" % [String(item.get("kind", "")), String(item.get("label", ""))]
		if not kind_label.to_lower().contains(token):
			continue
		var pos: Array = item.get("position", [])
		if pos.size() < 2:
			continue
		if rect.has_point(_pixel_to_tile(Vector2(float(pos[0]), float(pos[1])))):
			return true
	return false


func _tile_id_at(cells: Array, tile: Vector2i) -> int:
	if tile.y < 0 or tile.y >= cells.size() or not cells[tile.y] is Array:
		return -1
	var row: Array = cells[tile.y]
	if tile.x < 0 or tile.x >= row.size():
		return -1
	return int(row[tile.x])


func _pixel_to_tile(pixel: Vector2) -> Vector2i:
	return Vector2i(floori(pixel.x / TILE_SIZE), floori((pixel.y - 1.0) / TILE_SIZE))


func _warning(severity: String, code: String, tile: Vector2i, message: String) -> Dictionary:
	return {
		"severity": severity,
		"code": code,
		"tile": tile,
		"message": message,
	}


func _limit(items: Array, max_items: int) -> Array:
	if items.size() <= max_items:
		return items
	return items.slice(0, max_items)


func _add_unique(values: Array, value: int) -> void:
	if not values.has(value):
		values.append(value)
