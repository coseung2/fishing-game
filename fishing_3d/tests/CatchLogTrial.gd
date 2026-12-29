extends "res://tools/CheckedTree.gd"
## CI: (?m)^CATCH_LOG_TRIAL: [1-9]\d* checks, 0 failures$
## The catch log keeps each catch with where and how it was caught, the
## longest of each fish overall and at each place, and the conditions each
## fish was caught under. It writes whole snapshots, keeps a .bak, never
## overwrites a file it cannot read, and refuses a file changed under it.
## Every file lives in a fresh user:// folder that the test removes.
const CatchLog := preload("res://scripts/records/CatchLog.gd")

var checks := 0
var failures := 0
var notices: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CATCH_LOG_FAIL: " + name)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _run() -> void:
	var folder := "user://catch-log-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(CatchLog.FILE)

	# Paths that are not the log's own are refused.
	for bad in ["res://catch.json", "user://reservoir_demo_v1.json", "user://aquarium_decor_v1.json", "user://a/../b.json", "user://book.txt"]:
		var refused := CatchLog.new(bad)
		_check(refused.is_read_only() and refused.add({"species": "carp", "cm": 30.0}).error == ERR_INVALID_PARAMETER, "refuses the path %s" % bad)

	# A fresh book.
	var book := CatchLog.new(path)
	_check(not book.is_read_only() and book.count() == 0 and book.best("carp").is_empty() and book.notice.is_empty(), "a fresh log is empty and writable")
	_check(not FileAccess.file_exists(path), "a fresh log writes nothing until a catch")

	# Entries without a fish or a length are refused and write nothing.
	for bad in [{}, {"cm": 30.0}, {"species": "carp"}, {"species": "carp", "cm": 0.0}, {"species": "carp", "cm": -2.0},
			{"species": "Carp", "cm": 30.0}, {"species": "carp", "cm": 5000.0}, {"species": "carp", "cm": "30"}]:
		_check(book.add(bad).error == ERR_INVALID_DATA, "refuses the entry %s" % str(bad))
	_check(not FileAccess.file_exists(path) and book.count() == 0, "a refused entry writes nothing")

	# The first catch of a fish.
	var first := book.add({"species": "carp", "cm": 30.04, "place": "sanbit_reservoir", "spot": "drop_off", "rig": "bottom", "bait": "worm"})
	_check(first.error == OK and first.first and first.best and first.place_best and first.previous_cm == 0.0, "the first carp is a first catch and a record")
	_check(first.learned == ["place", "spot", "rig", "bait"], "the first carp teaches every condition it carries")
	_check(book.count() == 1 and is_equal_approx(book.best("carp").cm, 30.0) and book.best("carp").place == "sanbit_reservoir", "the best carp is kept with its place")
	_check(is_equal_approx(book.best_at("sanbit_reservoir", "carp"), 30.0) and book.best_at("solgae_bend", "carp") == 0.0, "the best carp is kept per place")
	_check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak") and not FileAccess.file_exists(path + ".tmp"), "the first write leaves one file and no stage")
	_check(CatchLog.news(first, "잉어", 30.0) == "기록: 잉어 첫 조과 30.0cm", "a first catch is told")

	# A smaller carp in the same way teaches nothing and is no record.
	var smaller := book.add({"species": "carp", "cm": 25.0, "place": "sanbit_reservoir", "spot": "drop_off", "rig": "bottom", "bait": "worm"})
	_check(smaller.error == OK and not smaller.first and not smaller.best and not smaller.place_best and smaller.learned.is_empty(), "a smaller carp is no news")
	_check(CatchLog.news(smaller, "잉어", 25.0) == "", "no news, no line")
	_check(FileAccess.file_exists(path + ".bak"), "the previous file is kept as .bak")

	# A longer carp on another bait.
	var longer := book.add({"species": "carp", "cm": 41.5, "place": "sanbit_reservoir", "spot": "drop_off", "rig": "bottom", "bait": "shrimp"})
	_check(longer.error == OK and longer.best and longer.place_best and is_equal_approx(longer.previous_cm, 30.0) and longer.learned == ["bait"], "a longer carp is a record and teaches its bait")
	_check(CatchLog.news(longer, "잉어", 41.5) == "기록: 잉어 개인 최고 41.5cm (이전 30.0cm)", "a record is told with the earlier best")

	# A carp at a new place: shorter than the best, the best of that place.
	var elsewhere := book.add({"species": "carp", "cm": 33.0, "place": "solgae_bend", "spot": "open", "rig": "float", "bait": "worm"})
	_check(elsewhere.error == OK and not elsewhere.best and elsewhere.place_best and elsewhere.learned == ["place", "spot", "rig"], "a carp at a new place is that place's best")
	_check(CatchLog.news(elsewhere, "잉어", 33.0) == "기록: 여기서 잡은 잉어 중 가장 커요 33.0cm", "a place's best is told")
	var again := book.add({"species": "carp", "cm": 20.0, "place": "solgae_bend", "spot": "open", "rig": "float", "bait": "minnow"})
	_check(CatchLog.news(again, "잉어", 20.0) == "기록: 잉어가 무는 미끼를 새로 알았어요", "a newly learned condition is told")
	var two := {"error": OK, "learned": ["spot", "rig"]}
	_check(CatchLog.news(two, "꺽지", 12.0) == "기록: 꺽지가 무는 자리와 채비를 새로 알았어요", "two learned conditions are told together")
	_check(CatchLog.news({"error": ERR_BUSY}, "잉어", 20.0) == CatchLog.SAVE_FAILED, "a failed write is told")
	_check(book.learned("carp") == {"place": ["sanbit_reservoir", "solgae_bend"], "spot": ["drop_off", "open"], "rig": ["bottom", "float"], "bait": ["worm", "shrimp", "minnow"]}, "learned conditions keep the order first seen")

	# Conditions that are not plain ids are left out, not stored.
	var odd := book.add({"species": "mandarin_fish", "cm": 22.0, "place": "<null>", "spot": "", "rig": 3, "bait": "worm", "time": "dusk", "weather": "mist"})
	_check(odd.error == OK and odd.learned == ["bait", "time", "weather"] and not odd.place_best, "odd conditions are left out")
	_check(book.best("mandarin_fish") == {"cm": 22.0}, "a best with no place has no place")

	# What was written reads back the same.
	var reread := CatchLog.new(path)
	_check(not reread.is_read_only() and reread.count() == book.count() and reread.recent() == book.recent(), "the log reads back")
	_check(reread.best("carp") == book.best("carp") and reread.learned("carp") == book.learned("carp") \
		and reread.best_at("solgae_bend", "carp") == book.best_at("solgae_bend", "carp"), "records and conditions read back")

	# A file changed under a log is not overwritten.
	_check(reread.add({"species": "carp", "cm": 10.0}).error == OK, "another log adds a catch")
	var before := _text(path)
	_check(book.add({"species": "carp", "cm": 90.0}).error == ERR_BUSY and _text(path) == before, "a stale log refuses to overwrite a newer file")
	_check(is_equal_approx(book.best("carp").cm, 41.5), "a refused catch is not adopted")

	# Recent catches are bounded; counts and records are not.
	var many := CatchLog.new(path)
	var start := many.count()
	for n in CatchLog.RECENT + 5:
		_check(many.add({"species": "pale_chub", "cm": 10.0 + n * 0.1}).error == OK, "catch %d is kept" % n)
	_check(many.count() == start + CatchLog.RECENT + 5 and many.recent().size() == CatchLog.RECENT, "recent catches stay bounded")
	_check(is_equal_approx(many.best("pale_chub").cm, 10.0 + (CatchLog.RECENT + 4) * 0.1) and is_equal_approx(many.best("carp").cm, 41.5), "records outlive the recent list")
	_check(CatchLog.new(path).recent() == many.recent(), "the bounded list reads back")

	# An unreadable file is kept as it is; the backup can still be read.
	var good_backup := _text(path)
	_write(path + ".bak", good_backup)
	_write(path, "{not json")
	var damaged := CatchLog.new(path)
	_check(damaged.is_read_only() and damaged.count() == many.count() and damaged.notice.contains("원본은 그대로"), "a damaged file turns the log read-only over its backup")
	_check(damaged.add({"species": "carp", "cm": 50.0}).error == ERR_FILE_CORRUPT and _text(path) == "{not json", "a damaged file is never overwritten")
	for broken in ['{"version":2,"count":0,"recent":[],"bests":{},"place_bests":{},"learned":{}}',
			'{"version":1,"count":-1,"recent":[],"bests":{},"place_bests":{},"learned":{}}',
			'{"version":1,"count":0,"recent":[{"species":"carp","cm":3}],"bests":{},"place_bests":{},"learned":{}}',
			'{"version":1,"count":1,"recent":[{"species":"carp","cm":3,"extra":1}],"bests":{},"place_bests":{},"learned":{}}',
			'{"version":1,"count":0,"recent":[],"bests":{"carp":{"cm":0}},"place_bests":{},"learned":{}}',
			'{"version":1,"count":0,"recent":[],"bests":{},"place_bests":{},"learned":{"carp":{"colour":["red"]}}}',
			'[]']:
		_write(path, broken)
		_check(CatchLog.new(path).is_read_only(), "a malformed file is not read: %s" % broken)

	# A missing primary with a good backup comes back from the backup.
	DirAccess.remove_absolute(path)
	var restored := CatchLog.new(path)
	_check(not restored.is_read_only() and restored.count() == many.count() and restored.notice.contains("백업"), "a missing file comes back from its backup")
	_check(restored.add({"species": "carp", "cm": 12.0}).error == OK and CatchLog.new(path).count() == many.count() + 1, "a restored log writes again")

	# Angling keeps a catch only when it has a log, and tells the news.
	var actor = load("res://Angling.gd").new()
	actor.notice.connect(func(text): notices.append(text))
	var carp_row := -1
	for i in actor.catalog.size():
		if actor.catalog[i] is Dictionary and str(actor.catalog[i].get("species_id", "")) == "crucian_carp":
			carp_row = i
	_check(carp_row >= 0, "the catalog has the crucian carp")
	actor._spot_place = "sanbit_reservoir"
	actor._cast_rig = "bottom"
	actor._cast_bait = "worm"
	actor.spot_conditions = {"spot": "drop_off"}
	actor.bite_conditions = {"weather": "mist"}
	var carp_name := str(actor.catalog[carp_row].name)
	actor._cast_spotted = true
	actor.target = Vector3(-4.2, 0, -12.3)
	var entry: Dictionary = actor._catch_entry(carp_row, 24.0)
	_check(entry == {"species": "crucian_carp", "name": carp_name, "cm": 24.0, "rig": "bottom", "bait": "worm", "spot": "drop_off", "at": "xm4_y12", "place": "sanbit_reservoir", "weather": "mist"}, "the catch entry carries how it was caught")
	actor.bite_conditions = {"weather": "mist", "tide": "flood"}
	_check(actor._catch_entry(carp_row, 24.0).get("tide", "") == "flood", "the catch entry carries the tide where there is one")
	actor.bite_conditions = {"weather": "mist"}
	actor.spot_conditions = {}
	_check(actor._catch_entry(carp_row, 24.0).spot == "open", "open water at a place with spots is kept as open water")
	actor._cast_spotted = false
	_check(not actor._catch_entry(carp_row, 24.0).has("spot"), "a place without spots keeps no spot")
	actor.spot_conditions = {"spot": "drop_off"}
	actor._cast_spotted = true
	_check(actor._catch_entry(-1, 24.0).is_empty() and actor._catch_entry(actor.catalog.size(), 24.0).is_empty(), "no fish, no entry")
	actor._log_catch(entry)
	_check(notices.is_empty(), "with no log, a catch is told nothing")
	var fresh_path := folder.path_join("angler.json")
	actor.catch_log = CatchLog.new(fresh_path)
	actor._log_catch(entry)
	_check(notices.size() == 2 and notices[0] == "기록: %s 첫 조과 24.0cm" % carp_name, "Angling tells the first crucian carp: %s" % str(notices))
	_check(notices.size() == 2 and notices[1] == "의뢰 완료: 붕어 한 마리 낚기", "the request it finished follows the record's line")
	actor._log_catch(entry)
	_check(notices.size() == 2, "the same catch again is no news")
	_check(actor.catch_log.count() == 2 and CatchLog.new(fresh_path).count() == 2, "Angling's catches reach the file")

	# A landed fish waits for its host: only the same fish, kept once, is logged.
	actor._landed_entry = entry.duplicate()
	actor.log_landed(carp_row, 25.0)
	_check(actor.catch_log.count() == 2 and actor._landed_entry.is_empty(), "another length is not the landed fish, and the wait ends")
	actor._landed_entry = entry.duplicate()
	actor.log_landed((carp_row + 1) % actor.catalog.size(), 24.0)
	_check(actor.catch_log.count() == 2, "another fish is not the landed fish")
	actor.log_landed(carp_row, 24.0)
	_check(actor.catch_log.count() == 2, "with nothing landed, nothing is logged")
	actor._landed_entry = entry.duplicate()
	actor.log_landed(carp_row, 24.04)
	_check(actor.catch_log.count() == 3, "the landed fish at its recorded tenth is logged")
	actor.log_landed(carp_row, 24.0)
	_check(actor.catch_log.count() == 3, "a fish is logged once")
	actor.free()

	# Leave nothing behind.
	var dir := DirAccess.open(folder)
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(folder)
	_check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	print("CATCH_LOG_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
