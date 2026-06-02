class_name FishSpawner
extends RefCounted

const RARITY_WEIGHTS := {
	"common": 7,
	"uncommon": 4,
	"rare": 2,
	"legend": 1,
}


func roll(
	spot: Dictionary,
	bait_key: String,
	bait_depth: float,
	bottom_depth: float,
	cast_distance: float,
	fish_catalog: Array,
	hook_setup: int,
	rod_tier: int
) -> Dictionary:
	var pool := []
	var habitat := String(spot.get("habitat", ""))
	var habitat_pool: Array = spot.get("habitats", [])
	for item in fish_catalog:
		var fish: Dictionary = item
		if _matches_habitat_and_bait(fish, habitat, bait_key):
			var weight := int(RARITY_WEIGHTS.get(String(fish.get("rarity", "")), 1))
			var depth_score := depth_preference_score(fish, bait_depth, bottom_depth)
			weight = max(1, int(round(float(weight) * lerpf(0.25, 1.35, depth_score))))
			if bait_depth < float(fish.get("depth_min", 0.0)) or bait_depth > float(fish.get("depth_max", bottom_depth)):
				weight = max(1, int(float(weight) * 0.35))
			if cast_distance < 28.0 and String(fish.get("rarity", "")) == "legend":
				weight = 1
			if hook_setup == 0 and float(fish.get("difficulty", 0.0)) > 55.0:
				weight = max(1, weight - 1)
			elif hook_setup == 2 and float(fish.get("difficulty", 0.0)) >= 55.0:
				weight += 2
			for _index in range(weight):
				pool.append(fish)

	# P0-8: 자유 낚시 fallback - habitat 정확 매칭 실패시 habitats 풀과 교집합
	if pool.is_empty() and not habitat_pool.is_empty():
		for item in fish_catalog:
			if not item is Dictionary:
				continue
			if _bait_match(item, bait_key) and _habitat_intersects(item, habitat_pool):
				var weight := int(RARITY_WEIGHTS.get(String(item.get("rarity", "")), 1))
				# 자유 낚시는 common/uncommon 가중치를 약간 낮춤
				if String(item.get("rarity", "")) == "legend":
					weight = 1
				elif String(item.get("rarity", "")) == "rare":
					weight = max(1, weight - 1)
				for _index in range(weight):
					pool.append(item)

	# 최종 fallback: pool 비었으면 카탈로그의 common만이라도 보장
	if pool.is_empty() and not fish_catalog.is_empty():
		for item in fish_catalog:
			if not item is Dictionary:
				continue
			if _bait_match(item, bait_key):
				var rarity := String(item.get("rarity", ""))
				if rarity == "common" or rarity == "uncommon":
					pool.append(item)

	if pool.is_empty():
		for item in fish_catalog:
			var fallback: Dictionary = item
			if _has_value(fallback.get("habitats", []), habitat):
				pool.append(fallback)

	if pool.is_empty():
		return {}

	var template: Dictionary = pool.pick_random()
	var size := randi_range(16, 64 + rod_tier * 2)
	var value := int(float(template.get("value", 1)) * (0.7 + float(size) / 82.0))
	var result := template.duplicate(true)
	result["size"] = size
	result["value"] = value
	result["habitat"] = habitat
	result["bait"] = bait_key
	result["hook_depth"] = bait_depth
	result["bottom_depth"] = bottom_depth
	result["cast_distance"] = cast_distance
	result["depth_score"] = depth_preference_score(template, bait_depth, bottom_depth)
	result["x"] = randf()
	result["dir"] = 1.0 if randf() > 0.5 else -1.0
	return result


func depth_preference_score(fish: Dictionary, bait_depth: float, bottom_depth: float) -> float:
	var min_depth: float = min(float(fish.get("depth_min", 0.0)), bottom_depth)
	var max_depth: float = min(float(fish.get("depth_max", bottom_depth)), bottom_depth)
	if bait_depth >= min_depth and bait_depth <= max_depth:
		return 1.0
	var gap: float = min(abs(bait_depth - min_depth), abs(bait_depth - max_depth))
	return clampf(1.0 - gap * 0.34, 0.12, 0.72)


func preferred_depth_center(fish: Dictionary, bottom_depth: float) -> float:
	return clampf((float(fish.get("depth_min", 0.0)) + float(fish.get("depth_max", bottom_depth))) * 0.5, 0.25, bottom_depth)


func _matches_habitat_and_bait(fish: Dictionary, habitat: String, bait_key: String) -> bool:
	return _has_value(fish.get("habitats", []), habitat) and _has_value(fish.get("baits", []), bait_key)


func _bait_match(fish: Dictionary, bait_key: String) -> bool:
	return _has_value(fish.get("baits", []), bait_key)


func _habitat_intersects(fish: Dictionary, habitat_pool: Array) -> bool:
	var fish_habitats: Array = fish.get("habitats", [])
	for h in habitat_pool:
		if _has_value(fish_habitats, String(h)):
			return true
	return false


func _has_value(values: Variant, target: String) -> bool:
	if not values is Array:
		return false
	var array_values: Array = values
	for value in array_values:
		if String(value) == target:
			return true
	return false
