class_name PropPlacementCursor
extends Node2D

const TILE_SIZE := 32

@export var kind := "large_boulder"
@export var scale_value := 1.0
@export var snap_size := 16
@export var enabled := false

var preview := Sprite2D.new()
var label := Label.new()
var grid_color := Color(1.0, 1.0, 1.0, 0.18)
var half_grid_color := Color(0.4, 0.85, 1.0, 0.12)
var was_toggle_pressed := false
var was_copy_pressed := false


func _ready() -> void:
	name = "PropPlacementCursor"
	z_index = 2000
	visible = enabled
	preview.name = "Preview"
	preview.modulate = Color(1.0, 1.0, 1.0, 0.65)
	add_child(preview)
	label.name = "Readout"
	label.position = Vector2(12, -50)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)
	set_process(true)


func configure_from_map(map_data: Dictionary) -> void:
	var prop_data: Dictionary = map_data.get("props", {})
	var atlas_path := String(prop_data.get("atlas", ""))
	var regions: Dictionary = prop_data.get("atlas_regions", {})
	if atlas_path.is_empty() or not regions.has(kind):
		return
	var texture := load_texture(atlas_path)
	if texture == null:
		return
	var region: Array = regions[kind]
	if region.size() < 4:
		return
	preview.texture = texture
	preview.region_enabled = true
	preview.region_rect = Rect2(float(region[0]), float(region[1]), float(region[2]), float(region[3]))
	preview.offset = Vector2(0, -float(region[3]) * 0.5)
	preview.scale = Vector2(scale_value, scale_value)
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func set_camera(camera_pos: Vector2) -> void:
	position = -camera_pos.floor()


func _process(_delta: float) -> void:
	var toggle_pressed := Input.is_key_pressed(KEY_CTRL) and Input.is_key_pressed(KEY_P)
	if toggle_pressed and not was_toggle_pressed:
		enabled = not enabled
		visible = enabled
		queue_redraw()
	was_toggle_pressed = toggle_pressed
	if not enabled:
		return
	if Input.is_key_pressed(KEY_G):
		snap_size = TILE_SIZE
	elif Input.is_key_pressed(KEY_SHIFT):
		snap_size = 16
	var world_mouse := get_global_mouse_position() - position
	var snapped := Vector2(
		round(world_mouse.x / float(snap_size)) * float(snap_size),
		round(world_mouse.y / float(snap_size)) * float(snap_size)
	)
	preview.position = snapped
	var tile := Vector2i(
		int(floor(snapped.x / float(TILE_SIZE))),
		int(floor(snapped.y / float(TILE_SIZE)))
	)
	label.position = snapped + Vector2(12, -50)
	label.text = "kind=%s\npx=(%.0f, %.0f)\ntile=(%d, %d)\nsnap=%d" % [
		kind,
		snapped.x,
		snapped.y,
		tile.x,
		tile.y,
		snap_size,
	]
	var copy_pressed := Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)
	if copy_pressed and not was_copy_pressed:
		var item := {
			"kind": kind,
			"position": [snapped.x, snapped.y],
			"scale": scale_value,
			"y_sort": snapped.y,
			"label": "%s_%d_%d" % [kind, tile.x, tile.y],
		}
		var text := JSON.stringify(item)
		DisplayServer.clipboard_set(text)
		print(text)
	was_copy_pressed = copy_pressed
	queue_redraw()


func _draw() -> void:
	if not enabled:
		return
	var viewport_size := get_viewport_rect().size
	var start := -position
	var end := start + viewport_size
	var left := int(floor(start.x / TILE_SIZE)) * TILE_SIZE
	var top := int(floor(start.y / TILE_SIZE)) * TILE_SIZE
	for x in range(left, int(end.x) + TILE_SIZE, TILE_SIZE):
		draw_line(Vector2(x, start.y), Vector2(x, end.y), grid_color, 1.0)
	for y in range(top, int(end.y) + TILE_SIZE, TILE_SIZE):
		draw_line(Vector2(start.x, y), Vector2(end.x, y), grid_color, 1.0)
	if snap_size == 16:
		for x in range(left + 16, int(end.x) + TILE_SIZE, TILE_SIZE):
			draw_line(Vector2(x, start.y), Vector2(x, end.y), half_grid_color, 1.0)
		for y in range(top + 16, int(end.y) + TILE_SIZE, TILE_SIZE):
			draw_line(Vector2(start.x, y), Vector2(end.x, y), half_grid_color, 1.0)


func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var resource := load(path)
		if resource is Texture2D:
			return resource
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)
