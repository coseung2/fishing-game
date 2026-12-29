extends "res://tools/CheckedTree.gd"
## CI: (?m)^Collection recovery notice: 54 checks, 0 failures$
## Exercise actual Lake startup, catch retry and idle notice delivery using
## only a new isolated history. No real profile or new save format.
const LAKE := preload("res://Lake.tscn")
const Store := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Journal := preload("res://scripts/save/CatchJournal.gd")
const RECOVERY := "백업에서 신규 어종 기록 1건을 복구했어요."
const LEGACY_RECOVERY := "백업에서 낚시 기록 1건을 복구했어요."
var checks := 0
var failures := 0
var keys: PackedStringArray


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("COLLECTION_NOTICE_FAIL: ", what)


func _open_lake(path: String) -> Node:
	var lake: Node = LAKE.instantiate()
	lake.save_path = path
	lake.aquarium_save_path = path.get_base_dir().path_join("decor.json")
	lake._shop_profile_dir = path.get_base_dir()
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	return lake


func _seed(path: String, legacy := false) -> void:
	var record := {"id": 12, "species": keys[12], "cm10": 314, "grams": 420, "place": "tank", "appearance_seed": 77}
	var store := Store.new(Store.path_for(path), keys)
	check(store.append(record) == OK and store.append(record.duplicate()) == OK, "actual extended primary and previous backup seeded")
	if legacy:
		var old := Journal.new(path, 9)
		var row := {"id": 1, "cm": 21.0, "grams": 123, "place": "release"}
		check(old.append(row) == OK and old.append(row.duplicate()) == OK, "actual legacy backup seeded")
		check(DirAccess.remove_absolute(path) == OK, "isolated legacy primary missing")


func _count(lake: Node) -> int:
	return lake._later_notices.count(RECOVERY)


func _deliver(lake: Node) -> void:
	check(_count(lake)==1, "exactly one recovery queued")
	var original: String = lake.message.text
	lake.screen = "result"
	lake.f.phase = "idle"
	lake.expire = 0
	lake._next_later_notice()
	check(_count(lake)==1 and lake.message.text==original, "result card not interrupted")
	lake.screen = "play"
	lake.f.phase = "wait"
	lake._next_later_notice()
	check(_count(lake)==1 and lake.message.text==original, "active fishing does not show notice")
	lake.f.phase = "idle"
	lake.expire = 1.0
	lake._next_later_notice()
	check(_count(lake)==1 and lake.message.text==original, "previous catch line not interrupted")
	var shown := 0
	# Keep the existing FIFO for any other legitimate notices.
	while not lake._later_notices.is_empty():
		lake.expire = 0
		lake._next_later_notice()
		if lake.message.text==RECOVERY: shown+=1
	check(shown==1 and _count(lake)==0, "safe idle HUD delivers recovery once")
	lake.message.text = "sentinel"
	lake.expire = 0
	lake._next_later_notice()
	check(lake.message.text=="sentinel", "later idle frame doesn't repeat")


func startup(folder: String) -> void:
	var path := folder.path_join("catch.json")
	_seed(path, true)
	var v2 := Store.path_for(path)
	var old_hash := FileAccess.get_sha256(path+".bak")
	var new_hash := FileAccess.get_sha256(v2+".bak")
	check(DirAccess.remove_absolute(v2)==OK, "isolated extended primary missing")
	var lake := _open_lake(path)
	await process_frame
	check(lake.status.text==LEGACY_RECOVERY and lake.journal.notice==LEGACY_RECOVERY, "legacy notice remains on startup title")
	check(lake.collection.notice==RECOVERY and _count(lake)==1 and lake._later_notices.front()==RECOVERY, "second history notice queued, not lost")
	check(FileAccess.get_sha256(v2)==new_hash and FileAccess.get_sha256(v2+".bak")==new_hash and FileAccess.get_sha256(path+".bak")==old_hash, "both backups preserved")
	lake.start_from_title()
	check(lake.screen=="play" and _count(lake)==1,"actual title transition retains second history notice")
	_deliver(lake)
	lake.set_audio(false)
	await let_sounds_go()
	lake.free()
	await process_frame
	var again := _open_lake(path)
	await process_frame
	check(again.collection.notice.is_empty() and _count(again)==0, "normal reopened extended primary has no duplicate recovery notice")
	again.set_audio(false)
	await let_sounds_go()
	again.free()
	await process_frame


func single_startup(folder: String) -> void:
	var path := folder.path_join("catch.json")
	_seed(path)
	var v2 := Store.path_for(path)
	check(DirAccess.remove_absolute(v2)==OK, "single recovery fixture")
	var lake := _open_lake(path)
	await process_frame
	check(lake.status.text==RECOVERY and _count(lake)==0, "v2 alone uses original title notice, not duplicated in HUD")
	lake.set_audio(false)
	await let_sounds_go()
	lake.free()
	await process_frame


func retry(folder: String, obstruct := false, corrupt := false) -> void:
	var path := folder.path_join("catch.json")
	_seed(path)
	var v2 := Store.path_for(path)
	var backup_hash := FileAccess.get_sha256(v2+".bak")
	var lake := _open_lake(path)
	await process_frame
	lake._later_notices.clear() # isolate this retry from unrelated startup notices
	check(lake.collection.notice.is_empty() and lake.collection.rows.size()==2, "normal loaded primary before competing removal")
	check(DirAccess.remove_absolute(v2)==OK, "simulate missing primary while current store is stale")
	if corrupt:
		var bad := FileAccess.open(v2+".bak",FileAccess.WRITE)
		bad.store_string("not a canonical collection")
		bad.close()
		backup_hash = FileAccess.get_sha256(v2+".bak")
	if obstruct:
		check(DirAccess.make_dir_absolute(v2+".tmp")==OK, "new append staging obstruction")
	lake.pending={"id":12,"cm":29.0,"grams":310,"appearance_seed":78}
	lake.present()
	lake.decide("tank")
	check(lake._retry_from_disk and not lake.pending.is_empty() and _count(lake)==0, "first stale append fails without false recovery")
	lake.decide("tank")
	if corrupt:
		check(not lake.pending.is_empty() and _count(lake)==0 and not FileAccess.file_exists(v2), "corrupt backup retry has no success notice or primary")
		check(FileAccess.get_sha256(v2+".bak")==backup_hash, "corrupt backup preserved")
		lake.decide("tank")
		check(_count(lake)==0 and not FileAccess.file_exists(v2), "repeat corrupt retry stays blocked")
	else:
		check(_count(lake)==1 and FileAccess.get_sha256(v2+".bak")==backup_hash, "fresh successful reopen queues recovery and preserves backup")
		if obstruct:
			check(not lake.pending.is_empty() and FileAccess.get_sha256(v2)==backup_hash, "recovery succeeded even though new append failed")
			check(DirAccess.remove_absolute(v2+".tmp")==OK, "remove only synthetic obstruction")
			lake.decide("tank")
			check(lake.pending.is_empty() and _count(lake)==1, "retry append doesn't duplicate prior recovery notice")
		else:
			check(lake.pending.is_empty(), "retry append succeeds")
		check(lake.collection.rows.size()==2 and lake.collection.reopen().notice.is_empty(), "adopted rows and later ordinary reopen correct")
		_deliver(lake)
	lake.set_audio(false)
	await let_sounds_go()
	lake.free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var room:=DirAccess.create_temp("collection-notice-XXXXXX")
	if room==null:
		quit(2)
		return
	keys=Store.keys_for(JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json")))
	for sub in ["startup","single","retry","obstruct","corrupt"]:
		if room.make_dir(sub)!=OK:
			quit(2)
			return
	var folder:=room.get_current_dir()
	await startup(folder.path_join("startup"))
	await single_startup(folder.path_join("single"))
	await retry(folder.path_join("retry"))
	await retry(folder.path_join("obstruct"),true)
	await retry(folder.path_join("corrupt"),false,true)
	if checks!=54:
		failures+=1
		printerr("COLLECTION_NOTICE_FAIL: incomplete exercise (%d)" % checks)
	print("Collection recovery notice: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
