extends SceneTree
## Narrow native file-replacement fixture. Never launch the game or open a player profile.
const Journal := preload("res://scripts/save/CatchJournal.gd")
const Collection := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Order := preload("res://scripts/aquarium/AquariumResidentOrder.gd")
const PROJECT := "Sanbit Aquarium Native Rename Fixture"
const PLACE := "user://replace-fixture/"
const CATCH := PLACE + "source-v1.json"
const EXPECTED_ENGINE_HASH := "14d19694e0c88a3f9e82d899a0400f27a24c176e"
var extended_path := Collection.path_for(CATCH)
var order_path := Order.path_for(CATCH)
var journal: Journal
var collection: Collection


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> bool:
	if not ok:
		push_error("AQUARIUM_NATIVE_RENAME_FAIL " + note)
	return ok


func _path(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/")


func _guard(args: PackedStringArray) -> bool:
	var build := Engine.get_version_info()
	return (args.size() == 3 and args[0] in ["seed", "reopen"] and args[2] in ["Windows", "Linux"]
		and OS.get_name() == args[2] and build.major == 4 and build.minor == 6 and build.patch == 1
		and build.status == "stable" and build.build == "official" and build.hash == EXPECTED_ENGINE_HASH
		and ProjectSettings.get_setting("application/config/name") == PROJECT
		and OS.get_environment("SANBIT_RENAME_FIXTURE") == "aquarium-order-91"
		and _path(ProjectSettings.globalize_path("user://")) == _path(args[1])
		and _path(OS.get_user_data_dir()) == _path(args[1]))


func _digest() -> Array:
	return [journal.display_snapshot_digest(), collection.display_snapshot_digest()]


func _row(id: int, cm: float) -> Dictionary:
	return {"id": id, "cm": cm, "grams": 525, "place": "tank", "appearance_seed": 5416 + id}


func _source_paths() -> Array:
	return [CATCH, CATCH + ".bak", extended_path, extended_path + ".bak"]


func _bytes() -> Array:
	var copies := []
	for file in _source_paths():
		copies.append(FileAccess.get_file_as_bytes(file) if FileAccess.file_exists(file) else PackedByteArray())
	return copies


func _hashes() -> Array:
	var hashes := []
	for file in _source_paths():
		hashes.append(FileAccess.get_sha256(file) if FileAccess.file_exists(file) else "")
	return hashes


func _read_cache() -> Dictionary:
	if not FileAccess.file_exists(order_path):
		return {}
	var p := JSON.new()
	if p.parse(FileAccess.get_file_as_string(order_path)) != OK or not p.data is Dictionary:
		return {}
	return p.data


func _marks(expected: String) -> bool:
	var cache := _read_cache()
	return cache.get("format") == Order.FORMAT and cache.get("order") == expected \
		and cache.get("legacy") == journal.display_snapshot_digest() \
		and cache.get("extended") == collection.display_snapshot_digest()


func _check_projection() -> bool:
	var model := Order.new(order_path, _digest(), journal.records, collection.view())
	var list := model.project(journal.records, collection.view())
	var ids: Array = list.fish.map(func(r): return int(r.id))
	# Earlier pre-cache catches are still of unknown relative age. The last
	# two must be the proven v1 -> v2 decisions from this fixture.
	return ids == [0, 9, 1, 10] and list.uncertain


func _directory_exact() -> bool:
	var names := Array(DirAccess.get_files_at(PLACE))
	names.sort()
	var expected := _source_paths().map(func(p): return String(p).get_file())
	expected.append(order_path.get_file())
	expected.sort()
	return names == expected and DirAccess.get_directories_at(PLACE).is_empty()


func _seed() -> Dictionary:
	if not _check(journal.append(_row(0, 18.0)) == OK, "initial v1 journal append"):
		return {}
	if not _check(collection.append(collection.row_for(_row(9, 20.0), "tank")) == OK, "initial v2 journal append"):
		return {}
	var initial := _bytes()
	var display := Order.new(order_path, _digest(), journal.records, collection.view())
	if not _check(not FileAccess.file_exists(order_path), "opening did not write an order file"):
		return {}

	if not _check(journal.append(_row(1, 38.0)) == OK, "first new v1 tank append"):
		return {}
	var first_sources := _bytes()
	if not _check(first_sources[1] == initial[0] and first_sources[2] == initial[2], "first decision created exact v1 backup and kept v2"):
		return {}
	display.committed(_digest(), Order.LEGACY, false)
	if not _check(_marks("1") and _bytes() == first_sources, "first cache created with one mark and no journal writes"):
		return {}
	var first := FileAccess.get_sha256(order_path)

	if not _check(collection.append(collection.row_for(_row(10, 23.0), "tank")) == OK, "second new v2 tank append"):
		return {}
	var second_sources := _bytes()
	if not _check(FileAccess.get_sha256(order_path) == first and second_sources[0] == first_sources[0]
		and second_sources[1] == first_sources[1] and second_sources[3] == first_sources[2], "existing cache before replacement and exact v2 backup"):
		return {}
	display.committed(_digest(), Order.EXTENDED, false)
	if not _check(_marks("12") and FileAccess.get_sha256(order_path) != first, "replacement of the existing cache, not merely first creation"):
		return {}
	if not _check(_bytes() == second_sources and _directory_exact(), "replacement did not alter either primary/backup or leave temporary files"):
		return {}
	return {"first": first, "second": FileAccess.get_sha256(order_path), "authority": _hashes()}


func _reopen() -> Dictionary:
	var prior := _bytes()
	if not _check(prior.all(func(raw): return not raw.is_empty()), "expected two primary files and two backups"):
		return {}
	if not _check(_marks("12") and _check_projection(), "confirmed suffix survives process restart, no old global chronology"):
		return {}
	if not _check(_directory_exact() and _bytes() == prior, "reopening leaves both journals and backups alone"):
		return {}
	return {"second": FileAccess.get_sha256(order_path), "authority": _hashes()}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _check(_guard(args), "isolated profile, platform or exact engine identity not established"):
		quit(1)
		return
	var seeding := args[0] == "seed"
	if seeding:
		if not _check(not DirAccess.dir_exists_absolute(PLACE) and not FileAccess.file_exists(PLACE)
			and DirAccess.make_dir_absolute(PLACE) == OK, "will not write an existing test profile"):
			quit(1)
			return
	elif not _check(_directory_exact(), "will not open a foreign/incomplete fixture"):
		quit(1)
		return
	var catalogue: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	journal = Journal.new(CATCH, Collection.LEGACY_CAP)
	collection = Collection.new(extended_path, Collection.keys_for(catalogue))
	var result := _seed() if seeding else _reopen()
	if result.is_empty():
		quit(1)
		return
	result.phase = args[0]
	result.os = OS.get_name()
	result.pid = OS.get_process_id()
	result.order = _read_cache().order
	print("AQUARIUM_NATIVE_RENAME ", JSON.stringify(result))
	quit(0)
