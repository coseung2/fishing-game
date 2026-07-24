class_name WorldTileMapRenderer
extends Node2D

const MAP_PATH := "res://assets/maps/basemap_mid_lake_v01.json"
# Phase 2: v08 타일셋 (map polish 9 phases) — 24+8 alias, 새 팔레트, autotile
const MAP_PATH_V28 := "res://assets/maps/fishery_overworld_tilemap_v28.json"
const MAP_PATH_V29 := "res://assets/maps/fishery_overworld_tilemap_v29.json"
const MAP_PATH_V30 := "res://assets/maps/fishery_overworld_tilemap_v30.json"
const MAP_PATH_V31 := "res://assets/maps/fishery_overworld_tilemap_v31.json"
const TILESET_V08_PATH := "res://assets/tilesets/map_tiles_fishery_generated_v08.png"
const TILE_SIZE := Vector2i(32, 32)
const REPEATED_OVERLAY_SHADER_PATH := "res://assets/shaders/repeated_water_overlay.gdshader"

var map_path := MAP_PATH
var tile_size := TILE_SIZE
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
	var map_tile_size := int(map_data.get("tile_size", TILE_SIZE.x))
	tile_size = Vector2i(map_tile_size, map_tile_size)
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
		_apply_layer_material(layer, layer_data)
		add_child(layer)
		paint_layer(layer, layer_data.get("cells", []), int(tile_info["source_id"]), int(tile_info["columns"]), _texture_uses_v08(layer_texture_path))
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
	var cache_key := "%s@%sx%s" % [texture_path, tile_size.x, tile_size.y]
	if tile_set_cache.has(cache_key):
		return tile_set_cache[cache_key]
	var texture := load_texture(texture_path)
	if texture == null:
		return {}
	var tile_set := TileSet.new()
	tile_set.tile_size = tile_size
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = tile_size
	var columns := int(texture.get_width() / tile_size.x)
	var rows := int(texture.get_height() / tile_size.y)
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
	tile_set_cache[cache_key] = info
	return info


func _apply_layer_material(layer: TileMapLayer, layer_data: Dictionary) -> void:
	if not ["repeated_water_overlay", "repeated_texture_overlay"].has(String(layer_data.get("material", ""))):
		return
	var shader := load(REPEATED_OVERLAY_SHADER_PATH)
	if shader == null:
		return
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	var overlay_path := String(layer_data.get("overlay_texture", ""))
	var overlay_texture := load_texture(overlay_path)
	if overlay_texture != null:
		shader_material.set_shader_parameter("overlay_texture", overlay_texture)
	if layer_data.has("overlay_world_scale"):
		var scale = layer_data.get("overlay_world_scale")
		if scale is Array and scale.size() >= 2:
			shader_material.set_shader_parameter("overlay_world_scale", Vector2(float(scale[0]), float(scale[1])))
	if layer_data.has("overlay_strength"):
		shader_material.set_shader_parameter("overlay_strength", float(layer_data.get("overlay_strength", 0.20)))
	if layer_data.has("overlay_scroll_speed"):
		var speed = layer_data.get("overlay_scroll_speed")
		if speed is Array and speed.size() >= 2:
			shader_material.set_shader_parameter("overlay_scroll_speed", Vector2(float(speed[0]), float(speed[1])))
	layer.material = shader_material


func paint_layer(layer: TileMapLayer, cells: Array, layer_source_id: int, atlas_columns: int, is_v08: bool = false) -> void:
	for y in range(cells.size()):
		var row = cells[y]
		if not row is Array:
			continue
		for x in range(row.size()):
			var tile_index := int(row[x])
			if tile_index < 0:
				continue
			# Phase 2: v08 타일셋일 때 v07 인덱스를 v08 인덱스로 마이그레이션
			if is_v08:
				tile_index = _migrate_tile_index_v08(tile_index, layer.tile_set, atlas_columns)
			var atlas_coords := Vector2i(tile_index % atlas_columns, tile_index / atlas_columns)
			layer.set_cell(Vector2i(x, y), layer_source_id, atlas_coords)
			painted_cells += 1


## v08 타일셋 소스인지 검사 (source_id → texture path 매핑)
func _texture_uses_v08(texture_path: String) -> bool:
	if texture_path == TILESET_V08_PATH:
		return true
	if texture_path in [
		"res://assets/tilesets/map_tiles_fishery_equatorial_v01.png",
		"res://assets/tilesets/map_tiles_fishery_mid_latitude_v01.png",
		"res://assets/tilesets/map_tiles_fishery_polar_v01.png",
	]:
		return true
	return false


## v07 인덱스 → v08 인덱스 마이그레이션 (in-place 룩업, O(1))
func _migrate_tile_index_v08(old_id: int, _ts: TileSet, atlas_columns: int) -> int:
	# 0~23이면 그대로 (이미 v08)
	if old_id >= 0 and old_id <= 23:
		return old_id
	# alias 슬롯 (24~31) → 같은 v08 슬롯 그대로 (PIL 생성기에서 같은 이미지 복사됨)
	if old_id >= 24 and old_id < 32:
		return old_id
	# v07 안전 fallback 매핑
	return _v07_to_v08_table.get(old_id, 0)


const _v07_to_v08_table := {
	0: 0, 1: 2, 2: 6, 3: 12, 4: 14, 5: 16, 6: 20, 7: 21,
	8: 17, 9: 22, 10: 1, 11: 1, 12: 2, 13: 4, 14: 1, 15: 14,
}
