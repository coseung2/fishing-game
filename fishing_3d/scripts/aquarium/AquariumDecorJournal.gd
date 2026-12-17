extends RefCounted
## Separate from the catch journal. One complete, bounded v1 snapshot is committed
## before the UI adopts anything. Conflict checks are optimistic, not a process lock.

const DEFAULT_PATH := "user://aquarium_decor_v1.json"
const CORRUPT_BACKUP_NOTICE := "꾸미기 백업을 읽을 수 없어요. 확인된 배치는 볼 수 있지만 지금은 편집할 수 없어요."
const VERSION := 1
const GRID := 0.36
const MIN_CELL := Vector2i(-5, -2)
const MAX_CELL := Vector2i(5, 3)
const MAX_ITEMS := 10
const MAX_ID := 1000000
const MAX_BYTES := 8192
const KINDS := ["plant", "stone", "wood"]
const TURNS := [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1)]

var notice := ""
var load_error: Error = OK
var _path: String
var _data := _blank()
var _primary_digest := ""
var _backup_digest := ""
var _corrupt_backup_with_valid_primary := false


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	if not path.begins_with("user://") or path != path.simplify_path() or not path.ends_with(".json") \
			or path.get_file() == "reservoir_demo_v1.json":
		load_error = ERR_INVALID_PARAMETER
		notice = "꾸미기 저장 위치를 열 수 없어요."
		return
	var primary := _read(_path)
	var backup := _read(_path + ".bak")
	_primary_digest = primary.digest
	_backup_digest = backup.digest
	if primary.present and primary.error == OK:
		_data = primary.data
	elif backup.present and backup.error == OK:
		_data = backup.data
		notice = "마지막으로 확인된 꾸미기 백업을 불러왔어요."
	# Malformed/unreadable is not 'empty'. No implicit rewriting or salvage.
	load_error = primary.error if primary.error != OK else backup.error
	if load_error != OK:
		notice = "꾸미기 저장 파일을 읽지 못했어요. 원본은 그대로 두었어요."
		if not _data.items.is_empty():
			notice += " 확인된 배치만 볼 수 있어요."
		_corrupt_backup_with_valid_primary = primary.present and primary.error == OK \
			and backup.present and backup.error == ERR_FILE_CORRUPT
		if _corrupt_backup_with_valid_primary:
			notice = CORRUPT_BACKUP_NOTICE


func is_read_only_due_to_corrupt_backup() -> bool:
	return _corrupt_backup_with_valid_primary


static func _blank() -> Dictionary:
	return {"version": VERSION, "next_id": 1, "items": []}


static func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= MIN_CELL.x and cell.x <= MAX_CELL.x and cell.y >= MIN_CELL.y and cell.y <= MAX_CELL.y


static func cells(kind: String, anchor: Vector2i, turn: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if kind not in KINDS or turn < 0 or turn >= TURNS.size():
		return result
	result.append(anchor)
	if kind == "wood":
		result.append(anchor + TURNS[turn])
	return result


static func _integer(x: Variant, lo: int, hi: int) -> bool:
	return (x is int or x is float) and is_finite(x) and x >= lo and x <= hi and floorf(x) == x


static func _normal(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != 3 or not _integer(raw.get("version"), VERSION, VERSION) \
			or not _integer(raw.get("next_id"), 1, MAX_ID) or not raw.get("items") is Array \
			or raw.items.size() > MAX_ITEMS:
		return {}
	var result := {"version": VERSION, "next_id": int(raw.next_id), "items": []}
	var used := {}
	var ids := {}
	for row: Variant in raw.items:
		if not row is Dictionary or row.size() != 5 or not row.get("kind") is String \
				or row.kind not in KINDS or not _integer(row.get("id"), 1, result.next_id - 1) \
				or not _integer(row.get("x"), MIN_CELL.x, MAX_CELL.x) \
				or not _integer(row.get("z"), MIN_CELL.y, MAX_CELL.y) or not _integer(row.get("turn"), 0, 3):
			return {}
		var id := int(row.id)
		var turn := int(row.turn)
		var anchor := Vector2i(int(row.x), int(row.z))
		if ids.has(id):
			return {}
		ids[id] = true
		for cell: Vector2i in cells(row.kind, anchor, turn):
			if not in_bounds(cell) or used.has(cell):
				return {}
			used[cell] = true
		result.items.append({"id": id, "kind": row.kind, "x": anchor.x, "z": anchor.y, "turn": turn})
	return result


func snapshot() -> Array:
	return (_data.items as Array).duplicate(true)


func item_at(cell: Vector2i) -> Dictionary:
	for item: Dictionary in _data.items:
		if cell in cells(item.kind, Vector2i(item.x, item.z), item.turn):
			return item.duplicate(true)
	return {}


func placement_error(kind: String, anchor: Vector2i, turn: int, moving_id: int = 0) -> String:
	if load_error != OK:
		return notice
	var area := cells(kind, anchor, turn)
	if area.is_empty():
		return "선택한 장식을 놓을 수 없어요."
	for cell: Vector2i in area:
		if not in_bounds(cell):
			return "표시된 모래 바닥 안에 놓아 주세요."
	if moving_id == 0 and (_data.items.size() >= MAX_ITEMS or _data.next_id >= MAX_ID):
		return "장식은 최대 %d개까지 둘 수 있어요." % MAX_ITEMS
	for item: Dictionary in _data.items:
		if item.id == moving_id:
			continue
		for cell: Vector2i in cells(item.kind, Vector2i(item.x, item.z), item.turn):
			if cell in area:
				return "이미 장식이 있는 자리예요."
	return ""


func place(kind: String, anchor: Vector2i, turn: int) -> Error:
	if load_error != OK:
		return load_error
	if not placement_error(kind, anchor, turn).is_empty():
		return ERR_INVALID_DATA
	var next := _data.duplicate(true)
	next.items.append({"id": next.next_id, "kind": kind, "x": anchor.x, "z": anchor.y, "turn": turn})
	next.next_id += 1
	return _commit(next)


func move(id: int, anchor: Vector2i, turn: int) -> Error:
	if load_error != OK:
		return load_error
	var next := _data.duplicate(true)
	for item: Dictionary in next.items:
		if item.id != id:
			continue
		if not placement_error(item.kind, anchor, turn, id).is_empty():
			return ERR_INVALID_DATA
		if Vector2i(item.x, item.z) == anchor and item.turn == turn:
			return _check_current() # An unchanged placement never churns storage.
		item.x = anchor.x
		item.z = anchor.y
		item.turn = turn
		return _commit(next)
	return ERR_DOES_NOT_EXIST


func remove(id: int) -> Error:
	if load_error != OK:
		return load_error
	var next := _data.duplicate(true)
	for i: int in range(next.items.size()):
		if next.items[i].id == id:
			next.items.remove_at(i) # No tombstones, stable IDs for remaining objects.
			return _commit(next)
	return ERR_DOES_NOT_EXIST


func _commit(value: Dictionary) -> Error:
	var next := _normal(value)
	if next.is_empty():
		return ERR_INVALID_DATA
	var error := _check_current()
	if error != OK:
		return error
	var proposed := JSON.stringify(next, "", true, true)
	var pending := _path + ".tmp"
	var digest := proposed.sha256_text()
	error = _stage(pending, proposed, digest)
	if error != OK:
		return error
	# Protect the last valid primary before Godot's same-directory rename. A
	# failed replacement on some filesystems can otherwise remove that primary.
	if not _primary_digest.is_empty() and _backup_digest != _primary_digest:
		error = _copy_previous()
	if error == OK:
		error = _check_current()
	if error == OK and FileAccess.get_sha256(pending) != digest:
		error = ERR_BUSY
	if error == OK:
		error = _promote(pending, _path)
		if error == OK and FileAccess.get_sha256(_path) != digest:
			error = ERR_BUSY
		if error != OK and not FileAccess.file_exists(_path) and not _primary_digest.is_empty():
			_restore_missing()
	_remove_ours(pending, digest)
	if error != OK:
		return error
	_primary_digest = digest
	_data = next
	return OK


func _promote(source: String, dest: String) -> Error:
	return DirAccess.rename_absolute(source, dest)


func _check_current() -> Error:
	for file: String in [_path, _path + ".bak"]:
		var seen := _read(file)
		if seen.error != OK:
			return seen.error
		var expected := _primary_digest if file == _path else _backup_digest
		if seen.digest != expected:
			return ERR_BUSY
	return OK


func _copy_previous() -> Error:
	var current := _read(_path)
	if current.error != OK or current.digest != _primary_digest:
		return ERR_BUSY
	var pending := _path + ".bak.tmp"
	var error := _stage(pending, current.text, current.digest)
	if error != OK:
		return error
	error = _check_current()
	if error == OK and FileAccess.get_sha256(pending) != current.digest:
		error = ERR_BUSY
	if error == OK:
		error = _promote(pending, _path + ".bak")
	if error == OK and FileAccess.get_sha256(_path + ".bak") != current.digest:
		error = ERR_BUSY
	if error == OK:
		_backup_digest = current.digest
	_remove_ours(pending, current.digest)
	return error


func _restore_missing() -> void:
	var backup := _read(_path + ".bak")
	if backup.error != OK or backup.digest != _primary_digest:
		return
	var pending := _path + ".restore.tmp"
	if _stage(pending, backup.text, backup.digest) != OK:
		return
	if not DirAccess.dir_exists_absolute(_path) and not FileAccess.file_exists(_path) \
			and FileAccess.get_sha256(pending) == backup.digest:
		_promote(pending, _path)
	_remove_ours(pending, backup.digest)


func _stage(path: String, content: String, digest: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return ERR_FILE_CANT_WRITE
	# Do not truncate unknown/crash-recovery staging bytes from a different run.
	if FileAccess.file_exists(path):
		return ERR_BUSY
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK or FileAccess.get_sha256(path) != digest:
		_remove_ours(path, digest)
		return ERR_FILE_CANT_WRITE
	return OK


func _remove_ours(path: String, digest: String) -> void:
	if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == digest:
		DirAccess.remove_absolute(path)


func _read(path: String) -> Dictionary:
	var result := {"present": false, "error": OK, "digest": "", "data": {}, "text": ""}
	if DirAccess.dir_exists_absolute(path):
		result.error = ERR_FILE_CANT_READ
		return result
	if not FileAccess.file_exists(path):
		return result
	result.present = true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.error = ERR_FILE_CANT_READ
		return result
	var length := file.get_length()
	if length <= 0 or length > MAX_BYTES:
		file.close()
		result.error = ERR_FILE_CORRUPT
		return result
	var raw := file.get_buffer(length)
	file.close()
	if raw.size() != length:
		result.error = ERR_FILE_CANT_READ
		return result
	var txt := raw.get_string_from_utf8()
	var parser := JSON.new()
	if txt.to_utf8_buffer() != raw or parser.parse(txt) != OK:
		result.error = ERR_FILE_CORRUPT
		return result
	var data := _normal(parser.data)
	if data.is_empty():
		result.error = ERR_FILE_CORRUPT
		return result
	result.digest = txt.sha256_text()
	result.text = txt
	result.data = data
	return result
