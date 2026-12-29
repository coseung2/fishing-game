extends "res://tools/CheckedTree.gd"
## CI: (?m)^Extended collection: 22 checks, 0 failures$
## Run after importing: godot --headless --audio-driver Dummy --path fishing_3d --script tests/ExtendedCollectionTrial.gd
## New species (catalog row 9+) are saved to the separate v2 file, never to the
## v1 journal, so an older nine-species build rewriting v1 cannot drop them.

const LAKE := preload("res://Lake.tscn")
const Store := preload("res://scripts/save/ExtendedCollectionStore.gd")
const CatchJournal := preload("res://scripts/save/CatchJournal.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("EXTENDED_FAIL: ", context)


func _catalog() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))


func store_checks(folder: String) -> void:
	var catalog := _catalog()
	var keys := Store.keys_for(catalog)
	var path := folder.path_join("store.collection-v2.json")
	check(Store.path_for(folder.path_join("store.json")) == path, "v2 file sits beside the v1 journal")
	var store := Store.new(path, keys)
	check(store.readable() and store.rows.is_empty() and not FileAccess.file_exists(path), "absent file starts empty without writing")
	var row := store.row_for({"id": 12, "cm": 31.4, "grams": 420, "appearance_seed": 77}, "tank")
	check(row == {"id": 12, "species": keys[12], "cm10": 314, "grams": 420, "place": "tank", "appearance_seed": 77},
		"pending catch becomes a canonical v2 row")
	check(store.append(row) == OK and store.rows.size() == 1, "first append commits")
	var text := FileAccess.get_file_as_string(path)
	check(text.begins_with('{"format":"sanbit.collection.v2"') and Store.Codec.decode(text, keys).ok,
		"file on disk is canonical v2")
	check(store.append(row.duplicate()) == OK and store.rows.size() == 2 and FileAccess.file_exists(path + ".bak")
		and not FileAccess.file_exists(path + ".tmp"), "identical separate catch is kept, backup written")
	var again := Store.new(path, keys)
	check(again.rows == store.rows and again.view()[0] == {"id": 12, "cm": snappedf(31.4, .1), "grams": 420, "place": "tank", "appearance_seed": 77},
		"reopen reads the same rows and view")
	# Another writer changed the file: refuse rather than overwrite.
	check(Store.new(path, keys).append(store.row_for({"id": 20, "cm": 9.0, "grams": 8}, "bag")) == OK, "second writer appends")
	var before := FileAccess.get_sha256(path)
	check(store.append(row) == ERR_BUSY and FileAccess.get_sha256(path) == before, "stale writer refused, file unchanged")
	check(store.reopen().rows.size() == 3, "reopen sees the other writer's row")
	# A v1 row is never accepted here.
	check(store.reopen().append({"id": 3, "cm": 20.0, "grams": 100, "place": "bag"}) == ERR_INVALID_DATA, "v1-shaped row refused")
	# Damaged file: blocked and never rewritten.
	var bad := folder.path_join("bad.collection-v2.json")
	var file := FileAccess.open(bad, FileAccess.WRITE)
	file.store_string('{"format":"sanbit.collection.v2","rows":[ ]}')
	file.close()
	var bad_hash := FileAccess.get_sha256(bad)
	var blocked := Store.new(bad, keys)
	check(not blocked.readable() and not blocked.notice.is_empty(), "noncanonical file blocks the store")
	check(blocked.append(row) == ERR_FILE_CANT_READ and FileAccess.get_sha256(bad) == bad_hash
		and not FileAccess.file_exists(bad + ".tmp"), "blocked store never touches the file")
	for name in ["store.collection-v2.json", "store.collection-v2.json.bak", "bad.collection-v2.json"]:
		DirAccess.remove_absolute(folder.path_join(name))


func _open_lake(path: String) -> Node:
	var lake: Node = LAKE.instantiate()
	lake.save_path = path
	lake.aquarium_save_path = path.get_base_dir().path_join("decor.json")
	lake._shop_profile_dir = path.get_base_dir() # Isolate storage without registering an owner.
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	return lake


func _decide(lake: Node, pending: Dictionary, place: String) -> void:
	lake.pending = pending
	lake.present()
	lake.decide(place)


func lake_checks(folder: String) -> void:
	var v1 := folder.path_join("catch.json")
	var v2 := Store.path_for(v1)
	var lake := _open_lake(v1)
	await process_frame
	check(lake.collection != null and lake.collection.readable() and lake.catch_view().is_empty(), "fresh profile opens both histories")
	check(lake.journal._species_count == 9, "v1 journal keeps the original nine species")
	_decide(lake, {"id": 12, "cm": 31.4, "grams": 420, "appearance_seed": 77}, "tank")
	check(lake.pending.is_empty() and not FileAccess.file_exists(v1) and FileAccess.file_exists(v2)
		and lake.ext_records.size() == 1, "new species kept in the aquarium goes to v2 only")
	_decide(lake, {"id": 3, "cm": 24.0, "grams": 180}, "bag")
	check(lake.pending.is_empty() and lake.records.size() == 1 and int(lake.records[0].id) == 3
		and lake.collection.rows.size() == 1, "original species still goes to v1")
	_decide(lake, {"id": 20, "cm": 9.0, "grams": 8}, "bag")
	check(lake.collection.rows.size() == 2 and lake.catch_view().size() == 3
		and lake.catch_view().filter(func(r): return r.place == "bag").size() == 2, "bag and book read both histories")
	lake.free()
	await process_frame
	# An older nine-species build rewrites the v1 file. The v2 file is not its own.
	var v2_hash := FileAccess.get_sha256(v2)
	var old := CatchJournal.new(v1, 9)
	check(old.notice.is_empty() and old.records.size() == 1, "old build reads v1 without damage")
	check(old.append({"id": 1, "cm": 40.0, "grams": 900, "place": "bag"}) == OK and FileAccess.get_sha256(v2) == v2_hash,
		"old build save leaves new-species rows intact")
	var reopened := _open_lake(v1)
	await process_frame
	check(reopened.records.size() == 2 and reopened.ext_records.size() == 2 and reopened.catch_view().size() == 4,
		"reload shows both histories")
	# The camera, backdrop and light are the tank's first three children.
	check(reopened.tank.get_child_count() == 4, "v2 aquarium resident is stocked on reload")
	reopened.free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var folder := "user://extended-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	store_checks(folder)
	await lake_checks(folder)
	_remove_tree(folder)
	if checks != 22:
		failures += 1
		printerr("EXTENDED_FAIL: incomplete exercise (%d checks)" % checks)
	print("Extended collection: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _remove_tree(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
