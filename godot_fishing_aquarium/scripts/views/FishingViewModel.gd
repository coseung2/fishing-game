class_name FishingViewModel
extends RefCounted


func fish_visibility(state: Dictionary) -> float:
	var fishing := _fishing_state(state)
	if fishing.is_empty():
		return 0.0
	var distance_factor: float = clampf(1.0 - float(fishing.get("distance", 190.0)) / 190.0, 0.0, 1.0)
	var bottom_depth: float = max(1.0, float(fishing.get("bottom_depth", 1.0)) + 1.2)
	var depth_factor: float = clampf(1.0 - float(fishing.get("fish_depth", 0.0)) / bottom_depth, 0.0, 1.0)
	var turbidity := _turbidity(fishing)
	return clampf((distance_factor * 0.72 + depth_factor * 0.48) * turbidity, 0.0, 1.0)


func depth_screen_ratio(state: Dictionary) -> float:
	var fishing := _fishing_state(state)
	var bottom_depth: float = max(0.8, float(fishing.get("bottom_depth", 0.8)))
	return clampf(float(fishing.get("fish_depth", 0.0)) / bottom_depth, 0.0, 1.0)


func bait_depth_screen_ratio(state: Dictionary) -> float:
	var fishing := _fishing_state(state)
	var bottom_depth: float = max(0.8, float(fishing.get("bottom_depth", 0.8)))
	return clampf(float(fishing.get("bait_depth", 0.0)) / bottom_depth, 0.0, 1.0)


func fight_side_label(side: float) -> String:
	if side < -0.22:
		return "좌"
	if side > 0.22:
		return "우"
	return "중"


func fish_scale(state: Dictionary) -> float:
	var fishing := _fishing_state(state)
	var visibility := fish_visibility(fishing)
	var distance := float(fishing.get("distance", 120.0))
	return clampf(1.28 - distance / 250.0, 0.18, 1.05) * lerpf(0.7, 1.0, visibility)


func _fishing_state(state: Dictionary) -> Dictionary:
	if state.has("current_fishing") and state["current_fishing"] is Dictionary:
		return state["current_fishing"]
	return state


func _turbidity(fishing: Dictionary) -> float:
	if fishing.has("turbidity"):
		return float(fishing["turbidity"])
	if fishing.has("spot") and fishing["spot"] is Dictionary:
		var spot: Dictionary = fishing["spot"]
		if spot.has("depth_profile") and spot["depth_profile"] is Dictionary:
			return float(spot["depth_profile"].get("turbidity", 1.0))
	return 1.0
