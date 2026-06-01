class_name ResourceFactory
extends RefCounted


static func from_fish_dict(data: Dictionary, fallback_id: String = "") -> FishSpecies:
	var species := FishSpecies.new()
	species.id = String(data.get("id", fallback_id))
	species.display_name = String(data.get("display_name", data.get("name", "")))
	species.habitats = _to_string_array(data.get("habitats", []))
	species.bait_ids = _to_string_array(data.get("bait_ids", data.get("baits", [])))
	species.rarity = String(data.get("rarity", "common"))
	species.base_value = int(data.get("base_value", data.get("value", 0)))
	species.appeal = int(data.get("appeal", 0))
	species.color = _to_color(data.get("color", Color.WHITE))
	species.speed = float(data.get("speed", 1.0))
	species.difficulty = float(data.get("difficulty", 0.0))
	species.pattern = String(data.get("pattern", "steady"))
	species.depth_min = float(data.get("depth_min", 0.0))
	species.depth_max = float(data.get("depth_max", 0.0))
	return species


static func from_bait_dict(data: Dictionary, fallback_id: String = "") -> BaitData:
	var bait := BaitData.new()
	bait.id = String(data.get("id", fallback_id))
	bait.label = String(data.get("label", ""))
	bait.cost = int(data.get("cost", 0))
	return bait


static func from_spot_dict(data: Dictionary, fallback_id: String = "") -> FishingSpotData:
	var spot := FishingSpotData.new()
	var depth_profile := _to_dictionary(data.get("depth_profile", {}))
	spot.id = String(data.get("id", fallback_id))
	spot.display_name = String(data.get("display_name", data.get("name", "")))
	spot.habitat = String(data.get("habitat", ""))
	spot.position = _to_vector2(data.get("position", data.get("pos", Vector2.ZERO)))
	spot.dock_rect = _to_rect2(data.get("dock_rect", data.get("dock", Rect2())))
	spot.depth_near = float(data.get("depth_near", depth_profile.get("near", 0.0)))
	spot.depth_mid = float(data.get("depth_mid", depth_profile.get("mid", 0.0)))
	spot.depth_far = float(data.get("depth_far", depth_profile.get("far", 0.0)))
	spot.max_cast = float(data.get("max_cast", depth_profile.get("max_cast", 0.0)))
	spot.turbidity = float(data.get("turbidity", depth_profile.get("turbidity", 1.0)))
	return spot


static func _to_string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value:
			result.append(String(item))
	return result


static func _to_dictionary(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}


static func _to_color(value: Variant) -> Color:
	if value is Color:
		return value
	if value is String:
		return Color(String(value))
	return Color.WHITE


static func _to_vector2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	return Vector2.ZERO


static func _to_rect2(value: Variant) -> Rect2:
	if value is Rect2:
		return value
	return Rect2()
