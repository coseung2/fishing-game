extends "res://tools/CheckedTree.gd"
## CI: Catch journal: [1-9]\d* checks, 0 failures
## Headless, no imported assets needed. Never opens the player's save path.

const Journal = preload("res://scripts/save/CatchJournal.gd")
const CATCH = {"id": 4, "cm": 39.2, "grams": 684, "place": "tank"}
const LEGACY = '[{"id":0,"cm":8.2,"future":{"skin":"청록","tags":[1,2]}}]'
# Simulate Godot/Windows deleting the old destination before a move fails.
class InterruptedJournal extends Journal:
	var fail_once := true

	func _promote(tmp: String) -> Error:
		if fail_once:
			fail_once = false
			if DirAccess.remove_absolute(_path) != OK:
				return FAILED
			return ERR_FILE_CANT_WRITE
		return super._promote(tmp)


# Change the primary after a verified backup, before the final promotion.
class ChangedWhileStagingJournal extends Journal:
	var replacement: String

	func _preserve_previous() -> Error:
		var error := super._preserve_previous()
		if error != OK:
			return error
		var file := FileAccess.open(_path, FileAccess.WRITE)
		if not file:
			return FileAccess.get_open_error()
		var stored := file.store_string(replacement)
		file.close()
		return OK if stored else ERR_FILE_CANT_WRITE


# Change only the test journal's .tmp after the verified backup.
class ChangedTempWhileStagingJournal extends Journal:
	const REPLACEMENT = '[{"id":2,"cm":61,"place":"bag"}]'

	func _preserve_previous() -> Error:
		var error := super._preserve_previous()
		if error != OK:
			return error
		var file := FileAccess.open(_path + ".tmp", FileAccess.WRITE)
		if not file:
			return FileAccess.get_open_error()
		var stored := file.store_string(REPLACEMENT)
		file.close()
		return OK if stored else ERR_FILE_CANT_WRITE


var _folder: String
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_folder = "user://test-journal-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(_folder) != OK:
		push_error("Could not create private journal test directory")
		quit(1)
		return
	_legacy()
	_invalid_rows()
	_recovery()
	_retry()
	_failed_promotion()
	_refresh()
	_late_conflict()
	_changed_staging_retry()
	_backup_notice()
	var directory := DirAccess.open(_folder)
	for filename in directory.get_files():
		_check(directory.remove(filename) == OK, "remove " + filename)
	_check(DirAccess.remove_absolute(_folder) == OK, "remove private test folder")
	print("Catch journal: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		push_error(label)


func _put(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null and file.store_string(contents), "write fixture: " + path)
	if file:
		file.close()


func _legacy() -> void:
	var path := _folder.path_join("legacy.json")
	var journal := Journal.new(path, 5)
	_check(journal.records.is_empty() and journal.notice.is_empty(), "missing save")
	_check(not FileAccess.file_exists(path), "load does not create a file")
	_put(path, "[]")
	_check(Journal.new(path, 5).notice.is_empty(), "empty array")
	_put(path, LEGACY)
	journal = Journal.new(path, 5)
	var shared := journal.records
	_check(journal.append(CATCH) == OK and shared.size() == 2, "publish to Lake only after commit")
	_check(FileAccess.get_file_as_string(path + ".bak") == LEGACY, "preserve exact old save")
	var reload := Journal.new(path, 5)
	_check(reload.records.size() == 2 and reload.notice.is_empty(), "reload both catches")
	if reload.records.size() == 2:
		var old: Dictionary = reload.records[0]
		_check(old.id == 0 and not old.has("grams") and old.get("place", "tank") == "tank", "v1 defaults")
		_check(old.future.skin == "청록" and old.future.tags.size() == 2, "preserve additional fields")
		_check(reload.records[1].id == 4 and reload.records[1].place == "tank", "upper valid ID")
	_check(reload.append({"id": 1, "cm": 24, "place": "bag"}) == OK, "bag save")
	_check(reload.append({"id": 2, "cm": 55, "place": "release"}) == OK, "release save")
	_check(Journal.new(path + ".bak", 5).records.size() == 3, "rotate last good snapshot")


func _invalid_rows() -> void:
	var path := _folder.path_join("mixed.json")
	var mixed := '[null,5,{"id":"2","cm":12},{"id":1.1,"cm":8},{"id":5,"cm":9},' + \
		'{"id":-1,"cm":4},{"id":true,"cm":12},{"id":2,"cm":"7"},{"id":1,"cm":0},' + \
		'{"id":2,"cm":-2},{"id":2,"cm":3,"grams":false},{"id":0,"cm":1,"place":"void"},' + \
		'{"id":2,"cm":5.5},{"id":3,"cm":1,"place":"bag"}]'
	_put(path, mixed)
	var journal := Journal.new(path, 5)
	_check(journal.records.size() == 2 and not journal.notice.is_empty(), "salvage valid rows with notice")
	for bad in [{"id": 1, "cm": NAN}, {"id": INF, "cm": 4}, {"id": 1, "cm": INF},
			{"id": 1, "cm": false}, {"id": 0, "cm": 1, "grams": -1}, {}, {"id": 3, "cm": null}]:
		_check(journal.append(bad) == ERR_INVALID_DATA, "reject invalid incoming catch")
	_check(FileAccess.get_file_as_string(path) == mixed and journal.records.size() == 2, "no mutation on invalid data")
	_check(journal.append(CATCH) == OK, "repair on next accepted catch")
	_check(FileAccess.get_file_as_string(path + ".corrupt-" + mixed.sha256_text()) == mixed, "preserve mixed original")
	_check(Journal.new(path, 5).records.size() == 3, "valid rows survive restart")


func _recovery() -> void:
	for raw in ["", "{", "null", "{}"]:
		var path := _folder.path_join(raw.sha256_text() + ".json")
		_put(path, raw)
		var journal := Journal.new(path, 5)
		_check(journal.records.is_empty() and not journal.notice.is_empty(), "malformed root is visible")
		_check(journal.append(CATCH) == OK, "recover malformed root")
		var quarantine: String = path + ".corrupt-" + raw.sha256_text()
		_check(FileAccess.file_exists(quarantine) and FileAccess.get_file_as_string(quarantine) == raw, "keep exact damaged bytes")

	var path := _folder.path_join("interrupted.json")
	_put(path + ".bak", LEGACY)
	_put(path + ".tmp", '[{"id":3,"cm":80}]')
	var journal := Journal.new(path, 5)
	_check(journal.records.size() == 1 and journal.records[0].id == 0, "backup wins over uncommitted tmp")
	_check(not FileAccess.file_exists(path) and not journal.notice.is_empty(), "read-only recovery")
	_check(journal.append(CATCH) == OK and Journal.new(path, 5).records.size() == 2, "commit after interrupted promotion")
	_put(path, "bad")
	journal = Journal.new(path, 5)
	_check(journal.records.size() == 1 and journal.records[0].id == 0, "backup replaces corrupt primary")
	_check(journal.append(CATCH) == OK and FileAccess.get_file_as_string(path + ".bak") == LEGACY, "never rotate corruption into backup")
	_check(FileAccess.get_file_as_string(path + ".corrupt-" + "bad".sha256_text()) == "bad", "archive before replacing")


func _retry() -> void:
	var path := _folder.path_join("retry.json")
	_put(path, LEGACY)
	var journal := Journal.new(path, 5)
	for suffix in [".tmp", ".bak"]:
		_check(DirAccess.make_dir_absolute(path + suffix) == OK, "block " + suffix)
		_check(journal.append(CATCH) != OK and journal.append(CATCH) != OK, "fail repeatedly without publishing")
		_check(journal.records.size() == 1 and FileAccess.get_file_as_string(path) == LEGACY, "failed save unchanged")
		_check(DirAccess.remove_absolute(path + suffix) == OK, "unblock " + suffix)
	_put(path, "[]")
	_check(journal.append(CATCH) == ERR_BUSY and FileAccess.get_file_as_string(path) == "[]", "refuse stale overwrite")
	_put(path, LEGACY)
	_check(journal.append(CATCH) == OK, "retry after restoring source")
	_check(journal.records.size() == 2 and Journal.new(path, 5).records.size() == 2, "only one catch committed")


func _failed_promotion() -> void:
	for previous in [LEGACY, "broken"]:
		var path := _folder.path_join(str(previous.hash()) + ".json")
		_put(path, previous)
		var journal := InterruptedJournal.new(path, 5)
		var count := journal.records.size()
		_check(journal.append(CATCH) == ERR_FILE_CANT_WRITE, "failed Windows move")
		_check(FileAccess.get_file_as_string(path) == previous, "restore original without consuming backup")
		_check(journal.records.size() == count and not FileAccess.file_exists(path + ".tmp"), "no phantom catch")
		var suffix: String = ".bak" if previous == LEGACY else ".corrupt-" + previous.sha256_text()
		_check(FileAccess.get_file_as_string(path + suffix) == previous, "retained verified copy")
		_check(journal.append(CATCH) == OK, "retry promotion")
		_check(Journal.new(path, 5).records.size() == count + 1, "successful retry exactly once")


func _refresh() -> void:
	var path := _folder.path_join("refresh.json")
	_put(path, LEGACY)
	var prior := Journal.new(path, 5)
	_check(prior.append(CATCH) == OK, "first client commits an integer ID")
	var other := Journal.new(path, 5)
	var external := {"id": 1, "cm": 51.0, "grams": 950, "place": "tank"}
	_check(other.append(external) == OK, "second client extends history")
	var current := FileAccess.get_file_as_string(path)
	_check(prior.append(CATCH) == ERR_BUSY, "old digest refuses overwrite")
	var refreshed := Journal.new(path, 5)
	_check(refreshed.continues_history(prior.records), "fresh JSON preserves exact earlier values including numeric conversions")
	_check(prior.records.size() == 2 and FileAccess.get_file_as_string(path) == current, "refresh candidate is read-only")
	_check(refreshed.append(CATCH) == OK and refreshed.records.size() == 4, "retry extends fresh snapshot once")
	_check(refreshed.records[2] == JSON.parse_string(JSON.stringify(external, "", true, true)), "other catch survives")
	for bad in ["[]", "broken", '[{"id":0,"cm":8.2},{"id":4,"cm":39.3}]']:
		_put(path, bad)
		_check(not Journal.new(path, 5).continues_history(prior.records), "refuse truncated, damaged or changed prior row")
		_check(FileAccess.get_file_as_string(path) == bad, "validation does not overwrite a refused primary")


func _late_conflict() -> void:
	var path := _folder.path_join("late-conflict.json")
	_put(path, LEGACY)
	var journal := ChangedWhileStagingJournal.new(path, 5)
	journal.replacement = '[{"id":0,"cm":8.2},{"id":1,"cm":28}]'
	_check(journal.append(CATCH) == ERR_BUSY, "recheck primary just before promotion")
	_check(FileAccess.get_file_as_string(path) == journal.replacement and journal.records.size() == 1, "leave latest primary and memory unchanged")
	_check(not FileAccess.file_exists(path + ".tmp"), "clean staging after late conflict")


func _changed_staging_retry() -> void:
	var path := _folder.path_join("changed-staging.json")
	var temp := path + ".tmp"
	_put(path, LEGACY)
	var journal := ChangedTempWhileStagingJournal.new(path, 5)
	var prior := journal.records.duplicate(true)
	_check(journal.append(CATCH) == ERR_BUSY, "refuse changed staging bytes")
	_check(FileAccess.get_file_as_string(temp) == ChangedTempWhileStagingJournal.REPLACEMENT, "leave changed temp intact for this attempt")
	_check(journal.records == prior and FileAccess.get_file_as_string(path) == LEGACY, "rejected temp never becomes primary or memory")
	_check(FileAccess.get_file_as_string(path + ".bak") == LEGACY, "retain exact verified predecessor")

	var refreshed := Journal.new(path, 5)
	_check(refreshed.continues_history(prior) and refreshed.records == prior, "retry uses the trusted primary, not the changed temp")
	_check(FileAccess.get_file_as_string(temp) == ChangedTempWhileStagingJournal.REPLACEMENT, "read-only refresh does not consume the changed temp")
	_check(refreshed.append(CATCH) == OK and refreshed.records == prior + [CATCH], "new choice stages afresh and saves once")
	_check(FileAccess.get_file_as_string(path) == JSON.stringify(prior + [CATCH], "", true, true), "publish exact retry bytes")
	_check(FileAccess.get_file_as_string(path + ".bak") == LEGACY and not FileAccess.file_exists(temp), "verified retry consumes its own staging and retains predecessor")
	_check(Journal.new(path, 5).records == JSON.parse_string(JSON.stringify(prior + [CATCH], "", true, true)), "restart sees only the trusted history and saved catch")


func _backup_notice() -> void:
	var path := _folder.path_join("blocked-read.json")
	_check(DirAccess.make_dir_absolute(path) == OK, "unreadable primary fixture")
	_put(path + ".bak", LEGACY)
	var journal := Journal.new(path, 5)
	_check(journal.notice.contains("읽지 못") and journal.notice.contains("백업에서 1건"), "report both read failure and backup count")
	_check(journal.records.size() == 1 and journal.append(CATCH) == ERR_FILE_CANT_READ, "fail closed during unreadable primary")
	_check(DirAccess.remove_absolute(path) == OK, "remove unreadable fixture only")
