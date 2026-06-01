class_name AssetDB
extends RefCounted

const DEFAULT_MANIFEST := {
	"fish_golden_carp_swim": "res://assets/sprites/fish/fish_golden_carp_swim_ltx_96x48_4f_v03.json",
	"fish_golden_carp_turn": "res://assets/sprites/fish/fish_golden_carp_turn_128x96_8f_v01.json",
	"fish_carp_swim": "res://assets/sprites/fish/fish_carp_swim_64x32_4f_v06.json",
	"fish_carp_turn": "res://assets/sprites/fish/fish_carp_turn_128x96_8f_v02.json",
	"bobber_basic_bite": "res://assets/sprites/bobber/bobber_basic_bite_32x32_4f_v02.json",
	"aquarium_plant_idle": "res://assets/sprites/aquarium/aquarium_plant_idle_48x48_4f_v02.json",
	"char_player_cast": "res://assets/sprites/character/char_player_cast_64x64_8f_v02.json",
	"fish_minnow_swim": "res://assets/sprites/fish/fish_minnow_swim_96x64_4f_v01.json",
	"fish_minnow_turn": "res://assets/sprites/fish/fish_minnow_turn_128x96_8f_v01.json",
	"fish_catfish_swim": "res://assets/sprites/fish/fish_catfish_swim_96x64_4f_v01.json",
	"fish_catfish_turn": "res://assets/sprites/fish/fish_catfish_turn_128x96_8f_v01.json",
	"fish_bass_swim": "res://assets/sprites/fish/fish_bass_swim_96x64_4f_v01.json",
	"fish_bass_turn": "res://assets/sprites/fish/fish_bass_turn_128x96_8f_v01.json",
	"fish_tuna_swim": "res://assets/sprites/fish/fish_tuna_swim_128x64_4f_v01.json",
	"fish_tuna_turn": "res://assets/sprites/fish/fish_tuna_turn_160x96_8f_v01.json",
	"fish_sea_bream_swim": "res://assets/sprites/fish/fish_sea_bream_swim_96x64_4f_v01.json",
	"fish_sea_bream_turn": "res://assets/sprites/fish/fish_sea_bream_turn_128x96_8f_v01.json",
	"fish_ayu_swim": "res://assets/sprites/fish/fish_ayu_swim_96x64_4f_v01.json",
	"fish_ayu_turn": "res://assets/sprites/fish/fish_ayu_turn_128x96_8f_v01.json",
	"fish_jellyfish_pulse": "res://assets/sprites/fish/fish_jellyfish_pulse_96x96_4f_v01.json",
	"fish_jellyfish_turn": "res://assets/sprites/fish/fish_jellyfish_turn_128x128_8f_v01.json",
	"fish_minnow_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_sea_bream_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_ayu_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_catfish_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_jellyfish_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_bass_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_tuna_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_trout_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
	"fish_halibut_icon": "res://assets/sprites/fish/fish_species_icons_v01.json",
}
const MANIFEST_PATH := "res://assets/sprites/ASSET_MANIFEST.json"

var _cache := {}
var _manifest := {}


func get_asset(asset_key: String) -> Dictionary:
	if asset_key.is_empty():
		return {}
	if _cache.has(asset_key):
		return _cache[asset_key]
	var metadata_path: String = String(_asset_manifest().get(asset_key, ""))
	if metadata_path.is_empty() or not FileAccess.file_exists(metadata_path):
		_cache[asset_key] = {}
		return {}
	var file := FileAccess.open(metadata_path, FileAccess.READ)
	if file == null:
		_cache[asset_key] = {}
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		_cache[asset_key] = {}
		return {}
	var metadata: Dictionary = parsed
	var texture_path: String = String(metadata.get("path", ""))
	if texture_path.is_empty() or not FileAccess.file_exists(texture_path):
		_cache[asset_key] = {}
		return {}
	var texture: Texture2D = _load_texture(texture_path)
	if texture == null:
		_cache[asset_key] = {}
		return {}
	metadata["texture"] = texture
	metadata["asset_key"] = asset_key
	if metadata.has("cells"):
		var cells: Dictionary = metadata.get("cells", {})
		if cells.has(asset_key):
			metadata["frame_offset"] = int(cells[asset_key])
			metadata["frames"] = 1
	_cache[asset_key] = metadata
	return metadata


func has_asset(asset_key: String) -> bool:
	return not get_asset(asset_key).is_empty()


func _asset_manifest() -> Dictionary:
	if not _manifest.is_empty():
		return _manifest
	_manifest = DEFAULT_MANIFEST.duplicate(true)
	if FileAccess.file_exists(MANIFEST_PATH):
		var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
		if file != null:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				_manifest = parsed
	return _manifest


func _load_texture(texture_path: String) -> Texture2D:
	if ResourceLoader.exists(texture_path):
		var resource := load(texture_path)
		if resource is Texture2D:
			return resource
	var image := Image.new()
	var error := image.load(texture_path)
	if error != OK:
		return null
	return ImageTexture.create_from_image(image)
