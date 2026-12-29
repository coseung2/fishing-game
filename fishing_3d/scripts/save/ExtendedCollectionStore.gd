extends RefCounted
## Separate save history for species past the original nine (catalog row 9+).
## The v1 CatchJournal never sees these rows, so an older nine-species build
## that rewrites the v1 file cannot drop them. Bytes on disk are always the
## canonical sanbit.collection.v2 form from ExtendedCollectionCodec.
##
## No migration or merge: v1 rows are never copied here and this file is
## never folded into v1. An unreadable or noncanonical file is left alone and
## blocks new writes; it is never repaired or overwritten. A missing primary
## alone may be restored from a separately verified canonical backup.
## Rows carry no receipt, so keeping a new species earns no shop reward yet.

const Codec := preload("res://scripts/save/ExtendedCollectionCodec.gd")
## Catalog rows below this stay in the v1 journal for every place.
const LEGACY_CAP := Codec.LEGACY_CATALOG_CAP

## Canonical v2 rows in catch order. Read-only for callers.
var rows: Array = []
## Shown once when the file exists but cannot be used.
var notice := ""
var _path: String
var _keys: PackedStringArray
var _digest := ""
var _readable := true


## The v2 file sits beside the v1 journal: catch.json -> catch.collection-v2.json.
static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".collection-v2.json"


static func keys_for(catalog: Array) -> PackedStringArray:
	var keys := PackedStringArray()
	for fish in catalog:
		keys.append(String(fish.get("species_id", "")))
	return keys


static func is_extended(id: int) -> bool:
	return id >= LEGACY_CAP


func _init(path: String, keys: PackedStringArray) -> void:
	_path = path
	_keys = keys
	if DirAccess.dir_exists_absolute(path):
		_block()
		return
	var source := path
	var recovering := not FileAccess.file_exists(path)
	if recovering:
		source = path + ".bak"
		if DirAccess.dir_exists_absolute(source):
			_block()
			return
		if not FileAccess.file_exists(source):
			return
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		_block()
		return
	var digest := _sha(bytes)
	var text := bytes.get_string_from_utf8()
	var out := Codec.decode(text, keys)
	if not out.ok or text.to_utf8_buffer() != bytes:
		_block()
		return
	if recovering:
		if not _restore_missing(source, text, digest):
			_block()
			return
		notice = "백업에서 신규 어종 기록 %d건을 복구했어요." % out.rows.size()
	_digest = digest
	rows = out.rows


## A .tmp from an interrupted append is not a committed catch. Stage the
## verified backup separately, leaving both it and any old .tmp alone.
func _restore_missing(backup: String, payload: String, digest: String) -> bool:
	var staging := _path + ".restore.tmp"
	if _stage(staging, payload, digest) != OK:
		return false
	# A different writer may have restored or changed the file meanwhile.
	# As in append(), refuse a stale snapshot before attempting promotion.
	if _check_current() != OK or not FileAccess.file_exists(backup) or FileAccess.get_sha256(backup) != digest:
		DirAccess.remove_absolute(staging)
		return false
	DirAccess.rename_absolute(staging, _path)
	if FileAccess.file_exists(staging):
		DirAccess.remove_absolute(staging)
	# Publish only verified bytes at the primary path, even if rename reported
	# an error. Never delete a mismatching primary: it may belong to another
	# writer. The backup remains available for deliberate recovery.
	return FileAccess.file_exists(_path) and FileAccess.get_sha256(_path) == digest


func readable() -> bool:
	return _readable


## Display cache binding only. An unreadable file is not a fresh profile.
func display_snapshot_digest() -> Variant:
	return _digest if _readable else null


## A fresh read of the same file, for a retry after another writer moved it.
func reopen() -> RefCounted:
	return get_script().new(_path, _keys)


func _block() -> void:
	_readable = false
	rows = []
	notice = "신규 어종 기록 파일을 읽지 못했어요. 파일은 그대로 두고 신규 어종은 기록하지 않아요."


## Appends one catch. OK only once the canonical file on disk holds it.
func append(row: Dictionary) -> Error:
	if not _readable:
		return ERR_FILE_CANT_READ
	var error := _check_current()
	if error != OK:
		return error
	var candidate := rows.duplicate(true)
	candidate.append(row)
	var encoded := Codec.encode(candidate, _keys)
	if not encoded.ok:
		return ERR_INVALID_DATA
	var payload: String = encoded.text
	var next_digest := payload.sha256_text()
	var tmp := _path + ".tmp"
	error = _stage(tmp, payload, next_digest)
	if error != OK:
		return error
	if not _digest.is_empty():
		error = _copy_verified(_path, _path + ".bak")
	if error == OK:
		error = _check_current()
	var attempted := error == OK
	if attempted:
		error = DirAccess.rename_absolute(tmp, _path)
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	var landed := FileAccess.file_exists(_path) and FileAccess.get_sha256(_path) == next_digest
	if error != OK and not (attempted and landed):
		# On Windows a failed replace may already have removed the old file.
		if attempted and not _digest.is_empty() and not FileAccess.file_exists(_path):
			_copy_verified(_path + ".bak", _path)
		return error
	if not landed:
		return ERR_BUSY
	_digest = next_digest
	rows = Codec.decode(payload, _keys).rows
	return OK


## The same keys Lake's bag, book and aquarium read from v1 rows.
## cm is cm10 * 0.1, the same float snappedf(cm, .1) gives for a fresh catch.
func view() -> Array:
	var out := []
	for row in rows:
		var rec := {"id": int(row.id), "cm": float(row.cm10) * 0.1, "grams": int(row.grams), "place": row.place}
		if row.has("appearance_seed"):
			rec.appearance_seed = int(row.appearance_seed)
		out.append(rec)
	return out


## Builds the v2 row for a pending catch from Lake ({id, cm, grams, ...}).
func row_for(pending: Dictionary, place: String) -> Dictionary:
	var id := int(pending.id)
	var row := {"id": id, "species": _keys[id] if id < _keys.size() else "",
		"cm10": roundi(float(pending.cm) * 10.0), "grams": int(pending.grams), "place": place}
	if int(pending.get("appearance_seed", 0)) > 0:
		row.appearance_seed = int(pending.appearance_seed)
	return row


func _check_current() -> Error:
	if DirAccess.dir_exists_absolute(_path):
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(_path) != (not _digest.is_empty()):
		return ERR_BUSY
	if not _digest.is_empty() and FileAccess.get_sha256(_path) != _digest:
		return ERR_BUSY
	return OK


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


func _copy_verified(source: String, dest: String) -> Error:
	var staging := dest + ".tmp"
	if DirAccess.dir_exists_absolute(dest) or DirAccess.dir_exists_absolute(staging):
		return ERR_FILE_CANT_WRITE
	var error := DirAccess.copy_absolute(source, staging)
	if error == OK and FileAccess.get_sha256(staging) != _digest:
		error = ERR_FILE_CORRUPT
	if error == OK:
		error = DirAccess.rename_absolute(staging, dest)
	if error != OK and FileAccess.file_exists(staging):
		DirAccess.remove_absolute(staging)
	return error


static func _sha(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hash.update(bytes)
	return hash.finish().hex_encode()
