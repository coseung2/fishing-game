class_name WorldPropRenderer
extends Node2D

var atlas_texture: Texture2D
var prop_count := 0


func setup(map_data: Dictionary) -> bool:
	for child in get_children():
		child.queue_free()
	prop_count = 0
	var prop_data: Dictionary = map_data.get("props", {})
	if prop_data.is_empty():
		return false
	atlas_texture = load_texture(String(prop_data.get("atlas", "")))
	if atlas_texture == null:
		return false
	var regions: Dictionary = prop_data.get("atlas_regions", {})
	for item in prop_data.get("items", []):
		if not item is Dictionary:
			continue
		var kind := String(item.get("kind", ""))
		if not regions.has(kind):
			continue
		var region_array: Array = regions[kind]
		if region_array.size() < 4:
			continue
		var sprite := Sprite2D.new()
		sprite.name = "Prop_%s_%02d" % [kind, prop_count]
		sprite.texture = atlas_texture
		sprite.region_enabled = true
		sprite.region_rect = Rect2(
			float(region_array[0]),
			float(region_array[1]),
			float(region_array[2]),
			float(region_array[3])
		)
		var position_array: Array = item.get("position", [0, 0])
		sprite.position = Vector2(float(position_array[0]), float(position_array[1]))
		sprite.offset = Vector2(0, -float(region_array[3]) * 0.5)
		var scale_value := float(item.get("scale", 1.0))
		sprite.scale = Vector2(scale_value, scale_value)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.y_sort_enabled = true
		sprite.z_index = clampi(int(float(item.get("y_sort", sprite.position.y)) / 8.0), -4096, 4096)
		add_child(sprite)
		prop_count += 1
	y_sort_enabled = true
	visible = false
	return prop_count > 0


func set_camera(camera_pos: Vector2) -> void:
	position = -camera_pos.floor()


func is_ready() -> bool:
	return prop_count > 0 and atlas_texture != null


func stats() -> Dictionary:
	return {
		"ready": is_ready(),
		"props": prop_count,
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
