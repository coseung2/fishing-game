extends "res://tools/CheckedTree.gd"
## CI: (?m)^Extended collection backup: 63 checks, 0 failures$
## Only synthetic history in a new, isolated test folder. The actual store
## entry point must recover a missing primary from a canonical backup without
## overwriting a present primary, corrupt backup, or uncommitted append.
const Store := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Codec := preload("res://scripts/save/ExtendedCollectionCodec.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("EXTENDED_BACKUP_FAIL: ", what)


func put(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	var ok := file.store_string(text)
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	return ok and FileAccess.get_sha256(path) == text.sha256_text()


func unchanged(path: String, digest: String) -> bool:
	return FileAccess.file_exists(path) and FileAccess.get_sha256(path) == digest


func absent(path: String) -> bool:
	return not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)


func blocked(store: RefCounted) -> bool:
	return not store.readable() and store.rows.is_empty() and not store.notice.is_empty() \
		and store.display_snapshot_digest() == null


# Inject another writer at the exact boundary after successful staging but
# before the production freshness check. No mock of the restore algorithm.
class PrimaryAppears extends Store:
	func _stage(path: String, payload: String, digest: String) -> Error:
		var result := super._stage(path, payload, digest)
		if result == OK:
			var file := FileAccess.open(_path, FileAccess.WRITE)
			if file != null:
				file.store_string('{"format":"sanbit.collection.v2","rows":[]}')
				file.close()
		return result


class BackupChanges extends Store:
	func _stage(path: String, payload: String, digest: String) -> Error:
		var result := super._stage(path, payload, digest)
		if result == OK:
			var file := FileAccess.open(_path + ".bak", FileAccess.WRITE)
			if file != null:
				file.store_string('{"format":"sanbit.collection.v2","rows":[]}')
				file.close()
		return result


func run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var folder := "user://extended-backup-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	var keys := PackedStringArray(Codec.STOCK_PREFIX)
	keys.append("test_extended_fish")
	var row := {"id": 9, "species": keys[9], "cm10": 314, "grams": 420, "place": "tank", "appearance_seed": 77}
	var second := {"id": 9, "species": keys[9], "cm10": 290, "grams": 310, "place": "bag"}
	var empty_text: String = Codec.encode([], keys).text
	var empty_hash := empty_text.sha256_text()

	var path := folder.path_join("collection.json")
	var fresh := Store.new(path, keys)
	check(fresh.readable() and fresh.rows.is_empty() and fresh.display_snapshot_digest() == "" and fresh.notice.is_empty(), "no files is a fresh profile")
	check(absent(path) and absent(path + ".bak") and absent(path + ".restore.tmp"), "fresh read writes nothing")
	check(fresh.append(row) == OK, "actual first append")
	var first_hash := FileAccess.get_sha256(path)
	var first_text := FileAccess.get_file_as_string(path)
	check(first_text == Codec.encode([row], keys).text, "actual canonical bytes")
	check(fresh.reopen().rows == [row] and absent(path + ".bak") and unchanged(path, first_hash), "primary-only reopen writes nothing")
	check(fresh.append(second) == OK, "actual second append")
	var primary_hash := FileAccess.get_sha256(path)
	var primary_text := FileAccess.get_file_as_string(path)
	check(unchanged(path + ".bak", first_hash) and primary_hash != first_hash, "actual backup is previous revision")
	var normal := fresh.reopen()
	check(normal.readable() and normal.rows == [row, second] and normal.notice.is_empty() and normal.display_snapshot_digest() == primary_hash, "present primary wins")
	check(unchanged(path, primary_hash) and unchanged(path + ".bak", first_hash), "normal reopen doesn't rewrite")

	# Simulate the Windows failed replace gap: only prior backup is durable.
	check(DirAccess.remove_absolute(path) == OK, "remove synthetic primary")
	check(put(path + ".tmp", primary_text), "uncommitted append remains")
	var recovered := Store.new(path, keys)
	check(recovered.readable() and recovered.rows == [row] and not recovered.notice.is_empty(), "backup-only restores exact committed rows")
	check(recovered.display_snapshot_digest() == first_hash and recovered.view()[0].appearance_seed == 77, "restored revision and view usable")
	check(unchanged(path, first_hash) and unchanged(path + ".bak", first_hash), "restore produces identical primary, preserves backup")
	check(unchanged(path + ".tmp", primary_hash) and absent(path + ".restore.tmp"), "restore ignores old append temp, clears only its stage")
	var reopened := recovered.reopen()
	check(reopened.readable() and reopened.rows == [row] and reopened.notice.is_empty() and reopened.display_snapshot_digest() == first_hash, "real reopen uses restored primary")
	check(fresh.append(row) == ERR_BUSY and unchanged(path, first_hash), "older writer cannot overwrite restored revision")
	check(reopened.append(second) == OK and reopened.rows == [row, second], "append after recovery succeeds")
	check(unchanged(path, primary_hash) and unchanged(path + ".bak", first_hash) and absent(path + ".tmp"), "append bytes/backup semantics unchanged")
	check(reopened.reopen().rows == [row, second], "real subsequent reopen")

	var empty := folder.path_join("empty.json")
	check(put(empty + ".bak", empty_text), "canonical empty backup setup")
	var restored_empty := Store.new(empty, keys)
	check(restored_empty.readable() and restored_empty.rows.is_empty() and restored_empty.display_snapshot_digest() == empty_hash, "empty canonical backup is not an absent digest")
	check(unchanged(empty, empty_hash) and unchanged(empty + ".bak", empty_hash), "empty backup restored byte-identical")
	check(restored_empty.append(row) == OK and restored_empty.reopen().rows == [row], "append after empty recovery")

	# A valid backup cannot overwrite a corrupt primary.
	var damaged := folder.path_join("damaged.json")
	var noncanonical := '{"format":"sanbit.collection.v2","rows":[ ]}'
	check(put(damaged, noncanonical) and put(damaged + ".bak", first_text), "corrupt primary and valid backup setup")
	var damaged_store := Store.new(damaged, keys)
	check(blocked(damaged_store) and damaged_store.append(row) == ERR_FILE_CANT_READ, "existing noncanonical primary remains blocked")
	check(unchanged(damaged, noncanonical.sha256_text()) and unchanged(damaged + ".bak", first_hash) and absent(damaged + ".restore.tmp"), "existing damaged primary and backup untouched")

	var valid := folder.path_join("valid.json")
	check(put(valid, first_text) and put(valid + ".bak", noncanonical), "valid primary and corrupt backup setup")
	var valid_store := Store.new(valid, keys)
	check(valid_store.readable() and valid_store.rows == [row] and valid_store.notice.is_empty(), "valid primary ignores corrupt backup")
	check(unchanged(valid, first_hash) and unchanged(valid + ".bak", noncanonical.sha256_text()), "no read-side writes to present pair")

	# Reject parse errors, noncanonical bytes, version mismatch and catalog
	# mismatch using the same codec as an existing primary.
	for text: String in ["", "not json", noncanonical, first_text.replace("collection.v2", "collection.v3"), first_text.replace("test_extended_fish", "other_species")]:
		var bad := folder.path_join("bad-%d.json" % checks)
		check(put(bad + ".bak", text), "invalid backup setup")
		var bad_store := Store.new(bad, keys)
		check(blocked(bad_store) and bad_store.append(row) == ERR_FILE_CANT_READ, "invalid backup blocks new writes")
		check(absent(bad) and absent(bad + ".restore.tmp") and unchanged(bad + ".bak", text.sha256_text()), "invalid backup untouched")

	var only_tmp := folder.path_join("only-tmp.json")
	check(put(only_tmp + ".tmp", first_text), "uncommitted temp only setup")
	var tmp_store := Store.new(only_tmp, keys)
	check(tmp_store.readable() and tmp_store.rows.is_empty() and absent(only_tmp) and unchanged(only_tmp + ".tmp", first_hash), "no backup means no temp promotion")

	var primary_dir := folder.path_join("primary-dir")
	check(DirAccess.make_dir_absolute(primary_dir) == OK and put(primary_dir + ".bak", first_text), "blocked primary path setup")
	check(blocked(Store.new(primary_dir, keys)) and DirAccess.dir_exists_absolute(primary_dir) and unchanged(primary_dir + ".bak", first_hash), "primary directory preserved")
	var backup_dir := folder.path_join("backup-dir")
	check(DirAccess.make_dir_absolute(backup_dir + ".bak") == OK, "blocked backup path setup")
	check(blocked(Store.new(backup_dir, keys)) and absent(backup_dir) and DirAccess.dir_exists_absolute(backup_dir + ".bak"), "backup directory not treated as fresh")

	var failed := folder.path_join("failed.json")
	check(put(failed + ".bak", first_text) and DirAccess.make_dir_absolute(failed + ".restore.tmp") == OK, "staging failure setup")
	var failed_store := Store.new(failed, keys)
	check(blocked(failed_store) and failed_store.append(row) == ERR_FILE_CANT_READ, "write failure fail closed")
	check(absent(failed) and unchanged(failed + ".bak", first_hash) and DirAccess.dir_exists_absolute(failed + ".restore.tmp"), "failure preserves last durable backup and obstacle")
	check(DirAccess.remove_absolute(failed + ".restore.tmp") == OK, "remove synthetic obstacle")
	var retry := failed_store.reopen()
	check(retry.readable() and retry.rows == [row] and unchanged(failed, first_hash) and unchanged(failed + ".bak", first_hash), "failure can recover on next actual reopen")

	var race := folder.path_join("race.json")
	check(put(race + ".bak", first_text), "primary race setup")
	check(blocked(PrimaryAppears.new(race, keys)), "new primary during staging refuses stale restore")
	check(unchanged(race, empty_hash) and unchanged(race + ".bak", first_hash) and absent(race + ".restore.tmp"), "other writer primary preserved")
	var race_bak := folder.path_join("race-backup.json")
	check(put(race_bak + ".bak", first_text), "backup race setup")
	check(blocked(BackupChanges.new(race_bak, keys)), "changed backup refuses old snapshot")
	check(absent(race_bak) and unchanged(race_bak + ".bak", empty_hash) and absent(race_bak + ".restore.tmp"), "changed backup preserved")
	check(Store.new(race_bak, keys).readable() and unchanged(race_bak, empty_hash), "next reopen reads new canonical backup")

	_remove_tree(folder)
	if checks != 63:
		failures += 1
		printerr("EXTENDED_BACKUP_FAIL: incomplete exercise (%d checks)" % checks)
	print("Extended collection backup: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _remove_tree(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
