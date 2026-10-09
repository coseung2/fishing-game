class_name WorldMapOverlayRenderer
extends Node2D

var atlas_texture: Texture2D
var overlay_count := 0
var atlas_count := 0


func setup(map_data: Dictionary) -> bool:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	overlay_count = 0
	atlas_count = 0
	var overlay_data: Dictionary = map_data.get("water_overlays", {})
	if not overlay_data.is_empty():
		_render_overlay_group(overlay_data, "WaterOverlay")
	for group in map_data.get("water_overlay_groups", []):
		if group is Dictionary:
			_render_overlay_group(group, String(group.get("name", "WaterOverlayGroup")))
	visible = false
	return overlay_count > 0 and atlas_count > 0


func _render_overlay_group(overlay_data: Dictionary, group_name: String) -> void:
	var group_texture := load_texture(String(overlay_data.get("atlas", "")))
	if group_texture == null:
		return
	if atlas_texture == null:
		atlas_texture = group_texture
	atlas_count += 1
	var regions: Dictionary = overlay_data.get("atlas_regions", {})
	for item in overlay_data.get("items", []):
		if not item is Dictionary:
			continue
		var kind := String(item.get("kind", ""))
		if not regions.has(kind):
			continue
		var region_array: Array = regions[kind]
		if region_array.size() < 4:
			continue
		var sprite := Sprite2D.new()
		sprite.name = "%s_%s_%02d" % [group_name, kind, overlay_count]
		sprite.texture = group_texture
		sprite.region_enabled = true
		sprite.region_rect = Rect2(
			float(region_array[0]),
			float(region_array[1]),
			float(region_array[2]),
			float(region_array[3])
		)
		var position_array: Array = item.get("position", [0, 0])
		sprite.position = Vector2(float(position_array[0]), float(position_array[1]))
		var scale_value := float(item.get("scale", 1.0))
		sprite.scale = Vector2(scale_value, scale_value)
		sprite.rotation = float(item.get("rotation", 0.0))
		sprite.modulate = Color(1, 1, 1, float(item.get("alpha", 1.0)))
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.z_index = int(item.get("z_index", -205))
		add_child(sprite)
		overlay_count += 1


func set_camera(camera_pos: Vector2) -> void:
	position = -camera_pos.floor()


func is_ready() -> bool:
	return overlay_count > 0 and atlas_count > 0


func stats() -> Dictionary:
	return {
		"ready": is_ready(),
		"overlays": overlay_count,
		"atlases": atlas_count,
		"atlas_loaded": atlas_texture != null,
	}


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
