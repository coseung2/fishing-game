extends RefCounted
## 기존 어획 기록과 독립된 마지막 낚시 자리. 교체 전 끊긴 임시 파일은 읽지 않는다.

static func path_for(journal: String) -> String:
	return journal.get_basename() + ".position-v1.json"


static func store(journal: String, place: String, at: Vector3, yaw: float, pitch: float) -> bool:
	if not at.is_finite() or not is_finite(yaw) or not is_finite(pitch): return false
	var path := path_for(journal)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	var data := {"place": place, "x": at.x, "y": at.y, "z": at.z, "yaw": yaw, "pitch": pitch}
	var text := JSON.stringify(data, "", true, true)
	var wrote := file.store_string(text)
	file.close()
	if not wrote or FileAccess.get_sha256(tmp) != text.sha256_text(): return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func read(journal: String) -> Dictionary:
	var path := path_for(journal)
	if not FileAccess.file_exists(path): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if not data.get("place") is String: return {}
	for key in ["x", "y", "z", "yaw", "pitch"]:
		if not data.get(key) is float or not is_finite(data[key]): return {}
	var at := Vector3(data.x, data.y, data.z)
	if not at.is_finite() or absf(data.pitch) > 1.43: return {}
	return {"place": data.place, "position": at, "yaw": wrapf(data.yaw, -PI, PI), "pitch": data.pitch}
