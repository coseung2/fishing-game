extends RefCounted
## The legacy v1 save is an ordered array. Only a successful, verified
## same-directory promotion publishes a catch to Lake.records.
## On Web this commits to user://, not to IndexedDB: the browser may sync
## later or deny persistence. OS.is_userfs_persistent() is only a hint.

var records: Array = []
var notice := ""

var _path: String
var _species_count: int
var _digest := ""
var _damaged := false
var _unreadable := false
var _restore_needed := false


func _init(path: String, species_count: int) -> void:
	_path = path
	_species_count = species_count
	var primary := _read(_path)
	_digest = primary.digest
	_unreadable = primary.error
	_damaged = not primary.valid and not _digest.is_empty()
	records = primary.rows
	if primary.valid:
		return

	# A pending .tmp is not a committed decision. Recover the last complete
	# backup if it holds more usable history; never combine unrelated rows.
	var backup := _read(_path + ".bak")
	var recovered_backup: bool = backup.rows.size() > records.size()
	if recovered_backup:
		records = backup.rows
		notice = "백업에서 낚시 기록 %d건을 복구했어요." % records.size()
	elif _damaged or not backup.digest.is_empty():
		notice = "저장 파일이 손상되어 읽을 수 있는 기록 %d건만 불러왔어요." % records.size()
	_unreadable = _unreadable or backup.error
	if _unreadable:
		notice = "기록 파일을 읽지 못했어요."
		if recovered_backup:
			notice += " 백업에서 %d건을 불러왔어요." % records.size()
		elif not records.is_empty():
			notice += " 읽을 수 있는 기록 %d건을 불러왔어요." % records.size()


func continues_history(previous: Array) -> bool:
	# A conflict retry may adopt only a complete current primary with the
	# history we already showed intact. Never use salvage as replacement.
	if _unreadable or _damaged or _digest.is_empty() or records.size() < previous.size():
		return false
	# Compare persisted JSON values, not in-memory int/float Variant tags.
	var prior = JSON.parse_string(JSON.stringify(previous, "", true, true))
	return records.slice(0, previous.size()) == prior


func _check_current() -> Error:
	if DirAccess.dir_exists_absolute(_path):
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(_path) != (not _digest.is_empty()):
		return ERR_BUSY
	if not _digest.is_empty() and FileAccess.get_sha256(_path) != _digest:
		return ERR_BUSY
	return OK


func append(record: Dictionary) -> Error:
	if not _valid(record):
		return ERR_INVALID_DATA
	if _unreadable:
		return ERR_FILE_CANT_READ
	if _restore_needed:
		var repair := _restore_previous()
		if repair != OK:
			return repair
	# Optimistic conflict detection; this is not a cross-process/tab lock.
	var error := _check_current()
	if error != OK:
		return error

	var candidate := records.duplicate()
	candidate.append(record)
	var payload := JSON.stringify(candidate, "", true, true)
	var next_digest := payload.sha256_text()
	var tmp := _path + ".tmp"
	error = _stage(tmp, payload, next_digest)
	if error != OK:
		return error
	if not _digest.is_empty():
		error = _preserve_previous()
	if error == OK and FileAccess.get_sha256(tmp) != next_digest:
		# Leave changed staging bytes alone on this attempt. A later
		# append can reuse this path after checking the current primary.
		return ERR_BUSY
	if error == OK:
		error = _check_current()
	var attempted_promotion := error == OK
	if attempted_promotion:
		error = _promote(tmp)
	if error != OK:
		DirAccess.remove_absolute(tmp)
		# On Windows a failed replace may already have removed the old file.
		# Restore only a missing destination and retry repair on the next choice.
		if attempted_promotion and not _digest.is_empty() and not FileAccess.file_exists(_path):
			_restore_needed = true
			_restore_previous()
		return error

	_digest = next_digest
	_damaged = false
	records.append(record.duplicate(true))
	return OK


func _promote(tmp: String) -> Error:
	return DirAccess.rename_absolute(tmp, _path)


func _previous_path() -> String:
	return _path + (".corrupt-" + _digest if _damaged else ".bak")


func _restore_previous() -> Error:
	if FileAccess.file_exists(_path):
		_restore_needed = false
		return OK  # append() will check the digest again.
	var error := _copy_verified(_previous_path(), _path, false)
	_restore_needed = error != OK
	return error


func _preserve_previous() -> Error:
	# Keep damaged bytes out of the good backup. Content-addressing means
	# failed retries never create a trail of identical quarantine files.
	var dest := _previous_path()
	if _damaged and FileAccess.file_exists(dest):
		return OK if FileAccess.get_sha256(dest) == _digest else ERR_FILE_CORRUPT
	return _copy_verified(_path, dest, not _damaged)


func _copy_verified(source: String, dest: String, replace: bool) -> Error:
	var staging := dest + ".tmp"
	if DirAccess.dir_exists_absolute(dest) or DirAccess.dir_exists_absolute(staging):
		return ERR_FILE_CANT_WRITE
	var error := DirAccess.copy_absolute(source, staging)
	if error == OK and FileAccess.get_sha256(staging) != _digest:
		error = ERR_FILE_CORRUPT
	if error == OK and not replace and FileAccess.file_exists(dest):
		error = ERR_BUSY
	if error == OK:
		error = DirAccess.rename_absolute(staging, dest)
	if error != OK and FileAccess.file_exists(staging):
		DirAccess.remove_absolute(staging)
	return error


func _stage(path: String, payload: String, digest: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return ERR_FILE_CANT_WRITE
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK or FileAccess.get_sha256(path) != digest:
		DirAccess.remove_absolute(path)
		return ERR_FILE_CANT_WRITE
	return OK


func _read(path: String) -> Dictionary:
	var snapshot := {"digest": "", "rows": [], "valid": false, "error": false}
	if DirAccess.dir_exists_absolute(path):
		snapshot.error = true
		return snapshot
	if not FileAccess.file_exists(path):
		return snapshot
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		snapshot.error = true
		return snapshot
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length:
		snapshot.error = true
		return snapshot
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hash.update(bytes)
	snapshot.digest = hash.finish().hex_encode()
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Array:
		return snapshot
	for row in json.data:
		if row is Dictionary and _valid(row):
			snapshot.rows.append(row)
	snapshot.valid = snapshot.rows.size() == json.data.size()
	return snapshot


func _valid(row: Dictionary) -> bool:
	var id = row.get("id")
	if not _number(id) or id < 0 or id >= _species_count or floorf(id) != id:
		return false
	var cm = row.get("cm")
	if not _number(cm) or cm <= 0:
		return false
	# Older entries may have neither weight nor disposition (tank by default).
	if row.has("grams") and (not _number(row.grams) or row.grams <= 0):
		return false
	return row.get("place", "tank") in ["bag", "release", "tank"]


func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)
