extends RefCounted
## The legacy v1 save is an ordered array. Only a successful, verified
## same-directory promotion publishes a catch to Lake.records.
## On Web this commits to user://, not to IndexedDB: the browser may sync
## later or deny persistence. OS.is_userfs_persistent() is only a hint.

const Receipt = preload("res://scripts/save/CatchReceiptShape.gd")
const MAX_REWARD_SCAN_BYTES := 8 * 1024 * 1024

var records: Array = []
var notice := ""
## An OK retry may have acknowledged an already committed exact receipt.
var last_append_replayed := false

var _path: String
var _species_count: int
var _digest := ""
var _damaged := false
var _unreadable := false
var _restore_needed := false
# A new successful v1 row can fence earlier metadata after ambiguous recovery.
# Existing rows, including opaque fields, are preserved exactly as values.
var _needs_receipt_fence := false


func _init(path: String, species_count: int) -> void:
	_path = path
	_species_count = species_count
	var primary := _read(_path, true)
	_digest = primary.digest
	_unreadable = primary.error
	_damaged = not primary.valid and not _digest.is_empty()
	records = primary.rows
	if primary.valid:
		_needs_receipt_fence = primary.has_reward_metadata and not _verified_reward_source(primary)
		return

	# A pending .tmp is not a committed decision. Recover the last complete
	# backup if it holds more usable history; never combine unrelated rows.
	var backup := _read(_path + ".bak", true)
	var recovered_backup: bool = backup.rows.size() > records.size()
	if recovered_backup:
		records = backup.rows
		# A strictly valid backup provides prior durable history, but cannot
		# emit rewards until a later verified promotion restores the primary.
		_needs_receipt_fence = backup.has_reward_metadata and not _verified_reward_source(backup)
		notice = "백업에서 낚시 기록 %d건을 복구했어요." % records.size()
	else:
		_needs_receipt_fence = _has_reward_metadata(records)
		if _damaged or not backup.digest.is_empty():
			notice = "저장 파일이 손상되어 읽을 수 있는 기록 %d건만 불러왔어요." % records.size()
	_unreadable = _unreadable or backup.error
	if _unreadable:
		notice = "기록 파일을 읽지 못했어요."
		if recovered_backup:
			notice += " 백업에서 %d건을 불러왔어요." % records.size()
		elif not records.is_empty():
			notice += " 읽을 수 있는 기록 %d건을 불러왔어요." % records.size()


## False when a file was there but could not be read, so `records` may be short.
func readable() -> bool:
	return not _unreadable


## Display cache binding only. Salvaged/backup rows are viewable but cannot
## certify the revision of a missing or damaged primary file.
func display_snapshot_digest() -> Variant:
	if _damaged or _unreadable or _restore_needed or (_digest.is_empty() and (not records.is_empty() or not notice.is_empty())):
		return null
	return _digest


func _has_reward_metadata(rows: Array) -> bool:
	return rows.any(Receipt.carries_metadata)


func _verified_reward_source(snapshot: Dictionary) -> bool:
	return snapshot.valid and snapshot.reward_source and _typed_reward_batch(snapshot.rows).valid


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


## The receipt is allocated once per pending catch, not once per click.
## OS entropy is independent of seeded gameplay (loot, fish weights, etc.).
static func new_receipt_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode() if bytes.size() == 16 else ""


## No awards from v1 legacy rows, an unreadable/unstable primary, an uncommitted
## .tmp, or this object's backup/salvaged view. Prevalidate the whole snapshot
## before returning even one receipt to the wallet. The current completed v1
## file is the restart outbox: future trimming must acknowledge proven receipts
## in the wallet and preserve any fence (or remove its whole excluded prefix). This is optimistic verification, not a native/tab writer lock.
func read_reward_outbox() -> Dictionary:
	if _unreadable or _restore_needed:
		return _outbox(ERR_FILE_CANT_READ)
	var error := _check_current()
	if error != OK:
		return _outbox(error)
	if _digest.is_empty():
		# A missing primary with recovery artifacts isn't a new history.
		if not records.is_empty() or _exists(_path + ".bak") or _exists(_path + ".tmp"):
			return _outbox(ERR_FILE_NOT_FOUND)
		return _outbox(OK)
	if _damaged:
		return _outbox(ERR_FILE_CORRUPT)
	var primary := _read(_path, true)
	if primary.error:
		return _outbox(ERR_FILE_CANT_READ)
	if primary.digest != _digest:
		return _outbox(ERR_BUSY)
	if not primary.valid or not primary.reward_source:
		return _outbox(ERR_FILE_CORRUPT)
	var batch := _typed_reward_batch(primary.rows)
	if not batch.valid:
		return _outbox(ERR_FILE_CORRUPT)
	error = _check_current()
	return _outbox(error, batch.receipts if error == OK else [])


func _typed_reward_batch(rows: Array) -> Dictionary:
	var last_fence := 0
	for i in range(rows.size() - 1, -1, -1):
		var row: Dictionary = rows[i]
		if not row.has(Receipt.FENCE):
			continue
		# Earlier markers and receipts are covered by the latest valid fence.
		# A malformed latest marker makes eligibility ambiguous, not payable.
		if not Receipt.valid_fence(row):
			return {"valid": false}
		last_fence = i
		break
	var seen := {}
	for i in range(last_fence):
		var id: Variant = rows[i].get("receipt_id")
		if Receipt.valid_id(id):
			seen[id] = true  # An eligible suffix cannot recycle a fenced ID.
	var out: Array[Dictionary] = []
	for i in range(last_fence, rows.size()):
		var row: Dictionary = rows[i]
		if not row.has("receipt_id"):
			continue
		if not Receipt.valid_row(row) or seen.has(row["receipt_id"]):
			return {"valid": false}
		seen[row["receipt_id"]] = true
		out.append({"receipt_id": row["receipt_id"], "disposition": row["place"]})
	return {"valid": true, "receipts": out}


func _outbox(error: Error, items: Array = []) -> Dictionary:
	return {"error": error, "receipts": items, "primary_exists": FileAccess.file_exists(_path)}


func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


## Compare the original proposed row (including disposition), without writing.
## A retry can prove an already saved catch before accepting a new disposition.
## ERR_DOES_NOT_EXIST means absent in a complete current-primary snapshot.
func probe_receipt(record: Dictionary) -> Error:
	if not _valid(record) or not Receipt.valid_row(record):
		return ERR_INVALID_DATA
	if _unreadable or _restore_needed:
		return ERR_FILE_CANT_READ
	var error := _check_current()
	if error != OK:
		return error
	if _digest.is_empty():
		return ERR_DOES_NOT_EXIST if records.is_empty() and not _exists(_path + ".bak") else ERR_FILE_NOT_FOUND
	if _damaged:
		return ERR_FILE_CORRUPT
	var primary := _read(_path, true)
	if primary.error:
		return ERR_FILE_CANT_READ
	if primary.digest != _digest:
		return ERR_BUSY
	if not primary.valid or not primary.reward_source:
		return ERR_FILE_CORRUPT
	# Compare with exactly the value the JSON encoder wrote, including any
	# float precision normalization. Do not accept approximate fish lengths.
	var persisted: Dictionary = JSON.parse_string(JSON.stringify(record, "", true, true))
	var matches := 0
	for row in primary.rows:
		if row.get("receipt_id") == record["receipt_id"]:
			if not Receipt.valid_row(row) or not Receipt.same_row(row, persisted):
				return ERR_INVALID_DATA
			matches += 1
	error = _check_current()
	if error != OK:
		return error
	if matches == 0:
		return ERR_DOES_NOT_EXIST
	return OK if matches == 1 else ERR_INVALID_DATA


func append(record: Dictionary) -> Error:
	last_append_replayed = false
	var has_receipt := record.has("receipt_id")
	if record.has(Receipt.FENCE) or not _valid(record) or (has_receipt and not Receipt.valid_row(record)):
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
	if has_receipt and records.any(func(row): return row.get("receipt_id") == record["receipt_id"]):
		var replay := probe_receipt(record)
		last_append_replayed = replay == OK
		return ERR_BUSY if replay == ERR_DOES_NOT_EXIST else replay

	var stored_record := record.duplicate()
	if _needs_receipt_fence:
		stored_record[Receipt.FENCE] = true
	var reward_related := has_receipt or _needs_receipt_fence
	var candidate := records.duplicate()
	candidate.append(stored_record)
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
		if attempted_promotion and has_receipt and FileAccess.file_exists(_path) and FileAccess.get_sha256(_path) == next_digest:
			# A reported failure can still have landed. Force Lake's fresh
			# snapshot retry; only the exact receipt and catch may acknowledge it.
			return ERR_BUSY
		# On Windows a failed replace may already have removed the old file.
		# Restore only a missing destination and retry repair on the next choice.
		if attempted_promotion and not _digest.is_empty() and not FileAccess.file_exists(_path):
			_restore_needed = true
			_restore_previous()
		return error
	if reward_related and (not FileAccess.file_exists(_path) or FileAccess.get_sha256(_path) != next_digest):
		# The current primary, not only the formerly staged bytes, is the reward
		# source. Do not publish memory when another writer moved it underneath us.
		return ERR_BUSY

	_digest = next_digest
	_damaged = false
	_needs_receipt_fence = false
	records.append(stored_record.duplicate(true))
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


func _read(path: String, inspect_receipts: bool = false) -> Dictionary:
	var snapshot := {"digest": "", "rows": [], "valid": false, "error": false,
		"reward_source": true, "has_reward_metadata": false}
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
	var text := bytes.get_string_from_utf8()
	if json.parse(text) != OK or not json.data is Array:
		return snapshot
	for row in json.data:
		if row is Dictionary and _valid(row):
			snapshot.rows.append(row)
	snapshot.valid = snapshot.rows.size() == json.data.size()
	if inspect_receipts:
		snapshot.has_reward_metadata = _has_reward_metadata(snapshot.rows)
		if snapshot.valid and snapshot.has_reward_metadata:
			snapshot.reward_source = (length <= MAX_REWARD_SCAN_BYTES and text.to_utf8_buffer() == bytes
				and Receipt.unambiguous_json(text, snapshot.rows))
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
	return Receipt.valid_appearance(row) and row.get("place", "tank") in ["bag", "release", "tank"]


func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)
