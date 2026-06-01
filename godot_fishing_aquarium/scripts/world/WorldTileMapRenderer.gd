class_name WorldTileMapRenderer
extends Node2D

const MAP_PATH := "res://assets/maps/fishery_overworld_tilemap_v26.json"
const TILE_SIZE := Vector2i(32, 32)

var map_path := MAP_PATH
var tilemap_ready := false
var map_size := Vector2i.ZERO
var tile_set_resource: TileSet
var ground_layer: TileMapLayer
var detail_layer: TileMapLayer
var source_id := -1
var layer_count := 0
var painted_cells := 0
var map_data := {}
var tile_set_cache := {}


func setup() -> bool:
	map_data = load_map_data()
	if map_data.is_empty():
		return false
	var texture_path := String(map_data.get("tileset", ""))
	tile_set_cache = {}
	var default_tile_info := get_tile_set_info(texture_path)
	if default_tile_info.is_empty():
		return false
	tile_set_resource = default_tile_info["tile_set"]
	source_id = int(default_tile_info["source_id"])
	map_size = Vector2i(int(map_data.get("width", 0)), int(map_data.get("height", 0)))
	for child in get_children():
		child.queue_free()
	layer_count = 0
	painted_cells = 0
	for layer_data in map_data.get("layers", []):
		if not layer_data is Dictionary:
			continue
		var layer_texture_path := String(layer_data.get("tileset", texture_path))
		var tile_info := get_tile_set_info(layer_texture_path)
		if tile_info.is_empty():
			continue
		var layer := TileMapLayer.new()
		layer.name = String(layer_data.get("name", "TileLayer"))
		layer.tile_set = tile_info["tile_set"]
		layer.z_index = int(layer_data.get("z_index", -200))
		layer.y_sort_enabled = false
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.show_behind_parent = true
		add_child(layer)
		paint_layer(layer, layer_data.get("cells", []), int(tile_info["source_id"]), int(tile_info["columns"]))
		layer_count += 1
		if layer.name == "ground":
			ground_layer = layer
		elif layer.name == "detail_tiles":
			detail_layer = layer
	tilemap_ready = layer_count > 0 and painted_cells > 0
	visible = false
	return tilemap_ready


func setup_for_path(path: String) -> bool:
	map_path = path
	return setup()


func is_ready() -> bool:
	return tilemap_ready


func stats() -> Dictionary:
	return {
		"ready": tilemap_ready,
		"map_size": map_size,
		"layers": layer_count,
		"painted_cells": painted_cells,
		"source_id": source_id,
		"tilesets": tile_set_cache.size(),
	}


func get_map_data() -> Dictionary:
	return map_data


func set_camera(camera_pos: Vector2) -> void:
	position = -camera_pos.floor()


func load_map_data() -> Dictionary:
	if not FileAccess.file_exists(map_path):
		return {}
	var file := FileAccess.open(map_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func load_texture(path: String) -> Texture2D:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	if ResourceLoader.exists(path):
		var resource := load(path)
		if resource is Texture2D:
			return resource
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)


func get_tile_set_info(texture_path: String) -> Dictionary:
	if tile_set_cache.has(texture_path):
		return tile_set_cache[texture_path]
	var texture := load_texture(texture_path)
	if texture == null:
		return {}
	var tile_set := TileSet.new()
	tile_set.tile_size = TILE_SIZE
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = TILE_SIZE
	var columns := int(texture.get_width() / TILE_SIZE.x)
	var rows := int(texture.get_height() / TILE_SIZE.y)
	for y in range(rows):
		for x in range(columns):
			atlas.create_tile(Vector2i(x, y))
	var new_source_id := tile_set.add_source(atlas)
	var info := {
		"tile_set": tile_set,
		"source_id": new_source_id,
		"columns": columns,
		"rows": rows,
	}
	tile_set_cache[texture_path] = info
	return info


func paint_layer(layer: TileMapLayer, cells: Array, layer_source_id: int, atlas_columns: int) -> void:
	for y in range(cells.size()):
		var row = cells[y]
		if not row is Array:
			continue
		for x in range(row.size()):
			var tile_index := int(row[x])
			if tile_index < 0:
				continue
			var atlas_coords := Vector2i(tile_index % atlas_columns, tile_index / atlas_columns)
			layer.set_cell(Vector2i(x, y), layer_source_id, atlas_coords)
			painted_cells += 1
