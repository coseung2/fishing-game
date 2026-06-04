class_name YSortDebugOverlay
extends Node2D

var enabled := false
var props: Array = []
var selected_prop_index := -1


func configure(map_data: Dictionary) -> void:
	props = map_data.get("props", {}).get("items", [])
	selected_prop_index = -1
	queue_redraw()


func set_selected_prop(index: int) -> void:
	selected_prop_index = index if index >= 0 and index < props.size() else -1
	queue_redraw()


func clear_selection() -> void:
	selected_prop_index = -1
	queue_redraw()


func get_y_sort_warnings() -> Array[String]:
	var warnings: Array[String] = []
	for i in range(props.size()):
		var item = props[i]
		if not item is Dictionary:
			continue
		var pos: Vector2 = _item_position(item)
		if pos == Vector2.INF:
			continue
		var y_sort := float(item.get("y_sort", pos.y))
		if not is_equal_approx(y_sort, pos.y):
			var label := String(item.get("label", "prop_%d" % i))
			warnings.append("%s y_sort %.2f != position.y %.2f" % [label, y_sort, pos.y])
	return warnings


func align_selected_y_sort_to_position() -> Dictionary:
	var item := _selected_item()
	if item.is_empty():
		return {}
	var pos: Vector2 = _item_position(item)
	if pos == Vector2.INF:
		return {}
	item["y_sort"] = pos.y
	queue_redraw()
	return item


func align_all_y_sort_to_position() -> int:
	var changed := 0
	for item in props:
		if not item is Dictionary:
			continue
		var pos: Vector2 = _item_position(item)
		if pos == Vector2.INF:
			continue
		var y_sort := float(item.get("y_sort", pos.y))
		if not is_equal_approx(y_sort, pos.y):
			item["y_sort"] = pos.y
			changed += 1
	queue_redraw()
	return changed


func offset_selected_y_sort(delta_y: float) -> Dictionary:
	var item := _selected_item()
	if item.is_empty():
		return {}
	var pos: Vector2 = _item_position(item)
	if pos == Vector2.INF:
		return {}
	item["y_sort"] = float(item.get("y_sort", pos.y)) + delta_y
	queue_redraw()
	return item


func offset_all_y_sort(delta_y: float) -> int:
	var changed := 0
	for item in props:
		if not item is Dictionary:
			continue
		var pos: Vector2 = _item_position(item)
		if pos == Vector2.INF:
			continue
		item["y_sort"] = float(item.get("y_sort", pos.y)) + delta_y
		changed += 1
	queue_redraw()
	return changed


func _draw() -> void:
	if not enabled:
		return
	for i in range(props.size()):
		var item = props[i]
		if not item is Dictionary:
			continue
		var pos: Vector2 = _item_position(item)
		if pos == Vector2.INF:
			continue
		var y_sort := float(item.get("y_sort", pos.y))
		var is_selected := i == selected_prop_index
		var line_color := Color(0.2, 0.85, 1.0, 0.95) if is_selected else Color(1.0, 0.35, 0.2, 0.8)
		var point_color := Color(0.2, 0.85, 1.0, 1.0) if is_selected else Color(1.0, 1.0, 0.1, 0.9)
		var half_width := 38.0 if is_selected else 28.0
		var line_width := 3.0 if is_selected else 2.0
		draw_line(Vector2(pos.x - half_width, y_sort), Vector2(pos.x + half_width, y_sort), line_color, line_width)
		draw_circle(pos, 5.0 if is_selected else 3.0, point_color)
		if not is_equal_approx(y_sort, pos.y):
			draw_line(pos, Vector2(pos.x, y_sort), Color(1.0, 0.15, 0.1, 0.65), 1.0)


func _selected_item() -> Dictionary:
	if selected_prop_index < 0 or selected_prop_index >= props.size():
		return {}
	var item = props[selected_prop_index]
	if item is Dictionary:
		return item
	return {}


func _item_position(item: Dictionary) -> Vector2:
	var pos_array: Array = item.get("position", [])
	if pos_array.size() < 2:
		return Vector2.INF
	return Vector2(float(pos_array[0]), float(pos_array[1]))
