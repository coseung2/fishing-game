class_name WorldMapDebugEditor
extends Node2D

const TILE_SIZE := 32

@export var map_path := "res://assets/maps/fishery_overworld_tilemap_v30.json"

@onready var tile_renderer: WorldTileMapRenderer = $World/TileRenderer
@onready var prop_renderer: WorldPropRenderer = $World/PropRenderer
@onready var grid_overlay = $World/DebugGridOverlay
@onready var layer_overlay = $World/LayerDebugOverlay
@onready var prop_tool = $World/PropPlacementTool
@onready var y_sort_overlay = $World/YSortDebugOverlay
@onready var collision_overlay = $World/CollisionDebugOverlay
@onready var hotspot_overlay = $World/HotspotDebugOverlay
@onready var export_tool = $MapExportAndClipboard
@onready var camera: Camera2D = $Camera2D
@onready var panel: Label = $CanvasLayer/Panel/Readout

var editor_enabled := true
var current_tool := "inspect"
var snap_sizes := [32, 16, 8, 1]
var snap_index := 0
var selected_layer := 0
var selected_tile_id := -1
var selected_hotspot_id := ""
var warnings: Array[String] = []
var schema_warnings: Array[String] = []
var map_data := {}
var original_map_data := {}
var mouse_pixel := Vector2.ZERO
var mouse_tile := Vector2i.ZERO
var dirty := false
var dirty_reason := ""
var shoreline_validator_script := preload("res://scripts/world/debug/ShorelineValidator.gd")


func _ready() -> void:
	load_map(map_path)
	camera.make_current()
	_run_validator()
	_apply_editor_visibility()
	set_process(true)


func load_map(path: String) -> void:
	map_path = path
	tile_renderer.setup_for_path(map_path)
	map_data = tile_renderer.get_map_data()
	original_map_data = map_data.duplicate(true)
	prop_renderer.setup(map_data)
	tile_renderer.visible = true
	prop_renderer.visible = true
	grid_overlay.configure(map_data)
	layer_overlay.configure(map_data)
	prop_tool.configure(map_data)
	y_sort_overlay.configure(map_data)
	collision_overlay.configure(map_data)
	hotspot_overlay.configure(map_data)
	export_tool.configure(original_map_data, map_data, map_path)
	dirty = false
	dirty_reason = ""
	schema_warnings = export_tool.validate_schema(map_data)


func reload_map() -> void:
	load_map(map_path)
	_run_validator()


func get_tile_at_mouse() -> Vector2i:
	return mouse_tile


func get_pixel_at_mouse() -> Vector2:
	return mouse_pixel


func set_active_tool(tool_name: String) -> void:
	current_tool = tool_name
	prop_tool.enabled = current_tool == "prop"
	prop_tool.visible = prop_tool.enabled and editor_enabled


func toggle_overlay(name: String) -> void:
	match name:
		"grid":
			grid_overlay.enabled = not grid_overlay.enabled
			grid_overlay.queue_redraw()
		"layer":
			layer_overlay.enabled = not layer_overlay.enabled
			layer_overlay.queue_redraw()
		"y_sort":
			y_sort_overlay.enabled = not y_sort_overlay.enabled
			y_sort_overlay.queue_redraw()
		"collision":
			collision_overlay.enabled = not collision_overlay.enabled
			collision_overlay.queue_redraw()
		"hotspot":
			hotspot_overlay.enabled = not hotspot_overlay.enabled
			hotspot_overlay.queue_redraw()


func mark_dirty(reason: String) -> void:
	dirty = true
	dirty_reason = reason


func copy_text_to_clipboard(text: String) -> void:
	DisplayServer.clipboard_set(text)
	print(text)


func export_map_to_file(path: String = "") -> void:
	schema_warnings = export_tool.validate_schema(map_data)
	if export_tool.export_full_map(path if not path.is_empty() else map_path):
		dirty = false
		dirty_reason = ""


func validate_schema_before_export() -> bool:
	schema_warnings = export_tool.validate_schema(map_data)
	return schema_warnings.is_empty()


func _process(delta: float) -> void:
	_update_mouse_state()
	_update_camera(delta)
	_update_overlays()
	_update_panel()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		match key_event.keycode:
			KEY_F1:
				editor_enabled = not editor_enabled
				_apply_editor_visibility()
				get_viewport().set_input_as_handled()
			KEY_G:
				if editor_enabled:
					toggle_overlay("grid")
			KEY_L:
				if editor_enabled:
					toggle_overlay("layer")
			KEY_P:
				if editor_enabled:
					_toggle_prop_tool()
			KEY_Y:
				if editor_enabled:
					toggle_overlay("y_sort")
			KEY_C:
				if editor_enabled:
					if key_event.ctrl_pressed and key_event.shift_pressed:
						export_tool.copy_change_summary()
					else:
						toggle_overlay("collision")
			KEY_H:
				if editor_enabled:
					toggle_overlay("hotspot")
			KEY_V:
				if editor_enabled:
					_run_validator()
			KEY_R:
				if editor_enabled and key_event.ctrl_pressed:
					reload_map()
			KEY_S:
				if editor_enabled and key_event.ctrl_pressed:
					export_map_to_file(map_path)
			KEY_TAB:
				if editor_enabled:
					snap_index = (snap_index + 1) % snap_sizes.size()
			KEY_ENTER, KEY_KP_ENTER:
				if editor_enabled:
					_copy_current_json()
			KEY_ESCAPE:
				if editor_enabled:
					current_tool = "inspect"
					prop_tool.enabled = false
					prop_tool.visible = false
	elif event is InputEventMouseButton and editor_enabled:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom = Vector2(clampf(camera.zoom.x * 1.1, 0.4, 4.0), clampf(camera.zoom.y * 1.1, 0.4, 4.0))
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom = Vector2(clampf(camera.zoom.x / 1.1, 0.4, 4.0), clampf(camera.zoom.y / 1.1, 0.4, 4.0))


func _update_mouse_state() -> void:
	mouse_pixel = get_global_mouse_position()
	mouse_tile = Vector2i(floori(mouse_pixel.x / TILE_SIZE), floori(mouse_pixel.y / TILE_SIZE))
	selected_tile_id = layer_overlay.current_tile_id()
	hotspot_overlay.set_selected(mouse_tile)
	selected_hotspot_id = hotspot_overlay.selected_id


func _update_camera(delta: float) -> void:
	var input := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input.y += 1
	if input != Vector2.ZERO:
		camera.position += input.normalized() * 700.0 * delta / camera.zoom.x


func _update_overlays() -> void:
	var snap := int(snap_sizes[snap_index])
	grid_overlay.set_mouse(mouse_pixel, snap)
	layer_overlay.set_selection(selected_layer, mouse_tile)
	prop_tool.enabled = current_tool == "prop"
	prop_tool.visible = prop_tool.enabled and editor_enabled
	prop_tool.set_mouse(mouse_pixel, snap)


func _update_panel() -> void:
	var layer_name: String = layer_overlay.current_layer_name()
	var lines := [
		"World Map Debug Editor",
		"F1 editor: %s" % ("on" if editor_enabled else "off"),
		"tool: %s" % current_tool,
		"mouse px: %.1f, %.1f" % [mouse_pixel.x, mouse_pixel.y],
		"mouse tile: %d, %d" % [mouse_tile.x, mouse_tile.y],
		"snap: %d" % int(snap_sizes[snap_index]),
		"layer: %s (%d)" % [layer_name, selected_layer],
		"prop kind: %s" % prop_tool.selected_kind,
		"tile id: %d" % selected_tile_id,
		"hotspot: %s" % (selected_hotspot_id if not selected_hotspot_id.is_empty() else "-"),
		"dirty: %s%s" % [str(dirty), (" (" + dirty_reason + ")" if dirty and not dirty_reason.is_empty() else "")],
		"warnings: %d" % warnings.size(),
		"schema: %s" % ("OK" if schema_warnings.is_empty() else "%d issue(s)" % schema_warnings.size()),
		"",
		"G grid  L layer  P prop  Y y-sort  C collision  H hotspot",
		"V validate  Tab snap  Enter copy  Ctrl+S export  Ctrl+R reload",
		"WASD/Arrows pan  Wheel zoom",
	]
	if warnings.size() > 0:
		lines.append("")
		lines.append("latest:")
		for i in range(min(4, warnings.size())):
			lines.append("- %s" % warnings[i])
	panel.text = "\n".join(lines)


func _apply_editor_visibility() -> void:
	grid_overlay.visible = editor_enabled
	layer_overlay.visible = editor_enabled
	y_sort_overlay.visible = editor_enabled
	collision_overlay.visible = editor_enabled
	hotspot_overlay.visible = editor_enabled
	prop_tool.visible = editor_enabled and prop_tool.enabled
	$CanvasLayer.visible = editor_enabled


func _toggle_prop_tool() -> void:
	if current_tool == "prop":
		current_tool = "inspect"
	else:
		current_tool = "prop"
	prop_tool.enabled = current_tool == "prop"
	prop_tool.visible = prop_tool.enabled


func _run_validator() -> void:
	warnings = shoreline_validator_script.validate(map_data)
	schema_warnings = export_tool.validate_schema(map_data)
	print("WorldMapDebugEditor warnings: %d" % warnings.size())
	for i in range(min(12, warnings.size())):
		print(warnings[i])


func _copy_current_json() -> void:
	if current_tool == "prop":
		var item: Dictionary = prop_tool.current_item(mouse_pixel)
		export_tool.copy_selected_prop_json(item)
		return
	export_tool.copy_full_map_json()
	print("Copied current map JSON without schema changes.")
