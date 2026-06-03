class_name SaveManager
extends RefCounted

const FishSpeciesScript := preload("res://scripts/data/FishSpecies.gd")

# 세이브/로드 직렬화 전용 유틸리티
# - Main.gd가 state 구성, SaveManager가 파일 I/O + 직렬화
# - save_path는 동적 오버라이드 가능 (Main.gd의 --save-path CLI 인자 대응)

const SAVE_PATH := "user://nakksigwang_save.json"
const SAVE_VERSION := 2


static func has_save_game(save_path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(save_path)


static func save_game(state: Dictionary, save_path: String = SAVE_PATH) -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(state))
	file.close()
	return true


static func load_game(save_path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return {}
	var data: Dictionary = parsed
	var version := int(data.get("version", 1))
	# v1 마이그레이션 플래그
	if version < SAVE_VERSION:
		data["_migrated_from_v1"] = true
	return data


# ---- 직렬화 헬퍼 ----

static func serialize_map_positions(positions: Dictionary) -> Dictionary:
	var out := {}
	for key in positions.keys():
		var v = positions[key]
		if v is Vector2:
			out[String(key)] = [v.x, v.y]
		elif v is Array and v.size() >= 2:
			out[String(key)] = [float(v[0]), float(v[1])]
	return out


static func deserialize_map_positions(positions: Dictionary) -> Dictionary:
	var out := {}
	for key in positions.keys():
		var v = positions[key]
		if v is Array and v.size() >= 2:
			out[String(key)] = Vector2(float(v[0]), float(v[1]))
		elif v is Vector2:
			out[String(key)] = v
	return out


static func serialize_fish_list(items: Array) -> Array:
	var output := []
	for fish in items:
		if fish is Dictionary:
			output.append(serialize_fish(fish))
	return output


static func serialize_fish(fish: Dictionary) -> Dictionary:
	return FishSpeciesScript.individual_save_record(
		_ensure_fish_individual_fields(fish)
	)


static func deserialize_fish_list(items: Array, fish_catalog: Array) -> Array:
	var output := []
	for item in items:
		if item is Dictionary:
			output.append(deserialize_fish(item, fish_catalog))
	return output


static func deserialize_fish(data: Dictionary, fish_catalog: Array) -> Dictionary:
	return _ensure_fish_individual_fields(
		FishSpeciesScript.hydrate_individual(data, fish_catalog)
	)


# ---- 내부 ----

static func _ensure_fish_individual_fields(fish: Dictionary) -> Dictionary:
	if not fish.has("_individual_id"):
		fish["_individual_id"] = "%s_%d" % [String(fish.get("species_id", "fish")), randi()]
	if not fish.has("_hatchery_time"):
		fish["_hatchery_time"] = Time.get_unix_time_from_system()
	return fish
