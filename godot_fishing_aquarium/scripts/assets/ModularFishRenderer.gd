class_name ModularFishRenderer
extends RefCounted

const PROFILE_ROOT := "res://assets/sprites/fish/modular"

var _profile_cache := {}
var _texture_cache := {}


func get_profile(body_group: String) -> Dictionary:
	if body_group.is_empty():
		return {}
	if _profile_cache.has(body_group):
		return _profile_cache[body_group]
	var path := "%s/%s/modular_profile.json" % [PROFILE_ROOT, body_group]
	if not FileAccess.file_exists(path):
		_profile_cache[body_group] = {}
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_profile_cache[body_group] = {}
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		_profile_cache[body_group] = {}
		return {}
	_profile_cache[body_group] = parsed
	return parsed


func layer_plan(body_group: String, genes: Dictionary) -> Array:
	var profile := get_profile(body_group)
	if profile.is_empty():
		return []
	var output := []
	_add_layer(output, profile, "base_swim", Color.WHITE)
	_add_layer(output, profile, "mask_body", color_for_gene(profile, "body_color", String(genes.get("body_color", "gold"))))
	var secondary := String(genes.get("secondary_color", "none"))
	if secondary != "none":
		_add_layer(output, profile, "mask_belly", color_for_gene(profile, "secondary_color", secondary))
	var gene_to_layer: Dictionary = profile.get("gene_to_layer", {})
	for gene_key in ["tail_type", "fin_type", "pattern", "shine"]:
		var choices: Dictionary = gene_to_layer.get(gene_key, {})
		var gene_value := String(genes.get(gene_key, "none"))
		if choices.has(gene_value):
			_add_layer(output, profile, String(choices[gene_value]), Color.WHITE)
	return output


func texture_for_layer(body_group: String, layer_key: String) -> Texture2D:
	var profile := get_profile(body_group)
	if profile.is_empty():
		return null
	var layers: Dictionary = profile.get("layers", {})
	if not layers.has(layer_key):
		return null
	var layer: Dictionary = layers[layer_key]
	var path := String(layer.get("path", ""))
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		return _texture_cache[path]
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		var resource := load(path)
		if resource is Texture2D:
			texture = resource
	if texture == null:
		var image := Image.new()
		if image.load(path) == OK:
			texture = ImageTexture.create_from_image(image)
	_texture_cache[path] = texture
	return texture


func color_for_gene(profile: Dictionary, palette_key: String, gene_value: String) -> Color:
	var palettes: Dictionary = profile.get("palettes", {})
	var palette: Dictionary = palettes.get(palette_key, {})
	return Color(String(palette.get(gene_value, "#ffffff")))


func _add_layer(output: Array, profile: Dictionary, layer_key: String, modulate: Color) -> void:
	var layers: Dictionary = profile.get("layers", {})
	if not layers.has(layer_key):
		return
	var layer: Dictionary = layers[layer_key]
	output.append({
		"layer_key": layer_key,
		"path": String(layer.get("path", "")),
		"modulate": modulate,
	})
