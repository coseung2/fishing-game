class_name DebugGridOverlay
extends Node2D

const TILE_SIZE := 32
const SUPPORTED_SNAP_SIZES := [32, 16, 8, 1]

var enabled := true
var map_size := Vector2i.ZERO
var spawn_tile := Vector2i(-1, -1)
var mouse_pixel := Vector2.ZERO
var snap_size := 32
var half_grid_enabled := false
var map_bounds_enabled := true
var spawn_marker_enabled := true
var mouse_pixel_crosshair_enabled := true
var override_zoom := 0.0


func configure(map_data: Dictionary) -> void:
	map_size = Vector2i(int(map_data.get("width", 0)), int(map_data.get("height", 0)))
	spawn_tile = _extract_spawn_tile(map_data.get("spawn", {}))
	queue_redraw()


func set_mouse(pixel: Vector2, snap: int) -> void:
	mouse_pixel = pixel
	set_snap_size(snap)


func set_snap_size(snap: int) -> void:
	snap_size = snap if is_supported_snap_size(snap) else 32
	queue_redraw()


func is_supported_snap_size(snap: int) -> bool:
	return SUPPORTED_SNAP_SIZES.has(snap)


func set_half_grid_enabled(value: bool) -> void:
	half_grid_enabled = value
	queue_redraw()


func set_map_bounds_enabled(value: bool) -> void:
	map_bounds_enabled = value
	queue_redraw()


func set_spawn_marker_enabled(value: bool) -> void:
	spawn_marker_enabled = value
	queue_redraw()


func set_mouse_pixel_crosshair_enabled(value: bool) -> void:
	mouse_pixel_crosshair_enabled = value
	queue_redraw()


func set_debug_zoom(zoom_value: float) -> void:
	override_zoom = maxf(zoom_value, 0.0)
	queue_redraw()


func calculate_line_width_for_zoom(zoom_value: float, target_screen_width: float = 1.0) -> float:
	var safe_zoom := maxf(zoom_value, 0.01)
	return clampf(target_screen_width / safe_zoom, 0.35, 4.0)


func _draw() -> void:
	if not enabled:
		return
	var world_size := Vector2(map_size * TILE_SIZE)
	var zoom_value := _current_zoom()
	var thin_width := calculate_line_width_for_zoom(zoom_value, 1.0)
	var medium_width := calculate_line_width_for_zoom(zoom_value, 2.0)
	var strong_width := calculate_line_width_for_zoom(zoom_value, 3.0)
	var grid_color := Color(1.0, 1.0, 1.0, 0.16)
	var half_color := Color(1.0, 1.0, 1.0, 0.08)
	var major_color := Color(0.4, 0.85, 1.0, 0.22)
	if half_grid_enabled:
		for x in range(0, int(world_size.x) + 16, 16):
			if x % TILE_SIZE != 0:
				draw_line(Vector2(x, 0), Vector2(x, world_size.y), half_color, thin_width)
		for y in range(0, int(world_size.y) + 16, 16):
			if y % TILE_SIZE != 0:
				draw_line(Vector2(0, y), Vector2(world_size.x, y), half_color, thin_width)
	for x in range(0, int(world_size.x) + TILE_SIZE, TILE_SIZE):
		var color := major_color if x % 256 == 0 else grid_color
		draw_line(Vector2(x, 0), Vector2(x, world_size.y), color, thin_width)
	for y in range(0, int(world_size.y) + TILE_SIZE, TILE_SIZE):
		var color := major_color if y % 256 == 0 else grid_color
		draw_line(Vector2(0, y), Vector2(world_size.x, y), color, thin_width)
	if map_bounds_enabled and map_size != Vector2i.ZERO:
		draw_rect(Rect2(Vector2.ZERO, world_size), Color(0.1, 0.85, 1.0, 0.9), false, strong_width)
	if spawn_marker_enabled and spawn_tile.x >= 0 and spawn_tile.y >= 0:
		_draw_spawn_marker(spawn_tile, medium_width)
	var tile := Vector2i(floori(mouse_pixel.x / TILE_SIZE), floori(mouse_pixel.y / TILE_SIZE))
	var rect := Rect2(Vector2(tile * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
	draw_rect(rect, Color(1.0, 1.0, 0.2, 0.22), false, medium_width)
	if snap_size != TILE_SIZE:
		var snap_tile := Rect2(
			Vector2(floori(mouse_pixel.x / float(snap_size)) * snap_size, floori(mouse_pixel.y / float(snap_size)) * snap_size),
			Vector2(snap_size, snap_size)
		)
		draw_rect(snap_tile, Color(0.3, 1.0, 1.0, 0.25), false, thin_width)
	if mouse_pixel_crosshair_enabled:
		_draw_mouse_pixel_crosshair(thin_width)


func _current_zoom() -> float:
	if override_zoom > 0.0:
		return override_zoom
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		return maxf(camera.zoom.x, 0.01)
	return 1.0


func _extract_spawn_tile(raw_spawn: Variant) -> Vector2i:
	if raw_spawn is Dictionary:
		return Vector2i(int(raw_spawn.get("x", -1)), int(raw_spawn.get("y", -1)))
	if raw_spawn is Array and raw_spawn.size() >= 2:
		return Vector2i(floori(float(raw_spawn[0]) / TILE_SIZE), floori(float(raw_spawn[1]) / TILE_SIZE))
	return Vector2i(-1, -1)


func _draw_spawn_marker(tile: Vector2i, width: float) -> void:
	var rect := Rect2(Vector2(tile * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
	var center := rect.get_center()
	draw_rect(rect, Color(1.0, 0.45, 0.1, 0.18), true)
	draw_rect(rect, Color(1.0, 0.45, 0.1, 0.95), false, width)
	draw_line(Vector2(center.x - TILE_SIZE * 0.45, center.y), Vector2(center.x + TILE_SIZE * 0.45, center.y), Color(1.0, 0.9, 0.2, 0.95), width)
	draw_line(Vector2(center.x, center.y - TILE_SIZE * 0.45), Vector2(center.x, center.y + TILE_SIZE * 0.45), Color(1.0, 0.9, 0.2, 0.95), width)


func _draw_mouse_pixel_crosshair(width: float) -> void:
	var color := Color(1.0, 1.0, 1.0, 0.88)
	var gap := 2.0
	var length := 10.0
	draw_line(Vector2(mouse_pixel.x - length, mouse_pixel.y), Vector2(mouse_pixel.x - gap, mouse_pixel.y), color, width)
	draw_line(Vector2(mouse_pixel.x + gap, mouse_pixel.y), Vector2(mouse_pixel.x + length, mouse_pixel.y), color, width)
	draw_line(Vector2(mouse_pixel.x, mouse_pixel.y - length), Vector2(mouse_pixel.x, mouse_pixel.y - gap), color, width)
	draw_line(Vector2(mouse_pixel.x, mouse_pixel.y + gap), Vector2(mouse_pixel.x, mouse_pixel.y + length), color, width)
