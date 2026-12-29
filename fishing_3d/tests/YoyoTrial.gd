extends "res://tools/CheckedTree.gd"
## CI: (?m)^YOYO_TRIAL: [1-9]\d* checks, 0 failures$
## 낙우송 호수의 요요 릴: 규칙(Yoyo.gd)과 장부(YoyoLog.gd), 지형 규칙으로 찾은
## 가지 자리와 실제 Walker가 걸어 닿는지, 걸기·확인·늦음·줄 끊김, 맵을 떠났다
## 돌아왔을 때의 경과, 모델이 없을 때 기능 꺼짐, 옛 세이브 보존, 지도 건설
## 난수열 불변을 시험한다. 세이브는 user://의 새 임시 폴더에만 쓴다.

const Yoyo := preload("res://scripts/fishing/Yoyo.gd")
const YoyoLog := preload("res://scripts/records/YoyoLog.gd")
const YoyoBayou := preload("res://maps/YoyoBayou.gd")
const YoyoSounds := preload("res://scripts/audio/YoyoSounds.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const LAKE := preload("res://Lake.tscn")
const DT := 1.0 / 60.0
## 이 저장소의 지금 CypressBayou.build()가 남기는 건설 난수 상태(seed 1849)와
## 나무 목록. 요요 자리 찾기가 이 숫자를 하나라도 더 쓰면 여기서 걸린다.
const GOLDEN_RNG_STATE := -2290271542533290126
const GOLDEN_TRUNKS := 110
const GOLDEN_TRUNK_HASH := 1809674275
const MIN_GAP_DEG := 9.0

var checks := 0
var failures := 0
var folder := ""
var catalog: Array
var weights: Array
var sites: Array = []
var man


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("YOYO_FAIL: ", what)


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
	await physics_frame


func _write_file(at: String, text: String) -> void:
	var file := FileAccess.open(at, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


## 시험용 덮어쓰기와 캐시를 놓아준다. 모델이 있는 실제 상태에서는 override를 비운다.
func _clear_fixtures() -> void:
	YoyoBayou.model_override = {}
	YoyoBayou._forms_cache = []
	YoyoBayou._forms_cache_key = ""
	YoyoBayou._tree_map_id = 0
	YoyoBayou._tree_cache = {}
	YoyoBayou._scan_index = {}
	YoyoBayou._scan_index_ready = false
	YoyoBayou._scan_templates = {}


## 모델이 없는 상태를 흉내 낸다(네 파일 모두 null).
func _force_off() -> void:
	_clear_fixtures()
	YoyoBayou.model_override = {"bough": null, "reel": null, "tag": null, "twine": null}


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)


func _row_of(id: String) -> int:
	return catalog.find_custom(func(row: Dictionary) -> bool: return str(row.get("species_id", "")) == id)


## 이름표 글자가 실제 글꼴 폭·높이로 100x43 mm 면의 안쪽 여백 안에 드는가.
func _layout_fits(layout: Dictionary) -> bool:
	var font: Font = preload("res://Gowun.ttf")
	var fs := YoyoBayou.TAG_FONT_SIZE
	var text := str(layout.get("text", ""))
	var px := float(layout.get("pixel_size", 0.0))
	if text.is_empty() or px <= 0.0:
		return false
	var maxw := 0.0
	var lines := text.split("\n")
	for line in lines:
		maxw = maxf(maxw, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var ms := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	var hp := ms.y if ms.y > 0.0 else float(lines.size()) * font.get_height(fs)
	return maxw * px <= YoyoBayou.TAG_FIT.x + 0.0005 and hp * px <= YoyoBayou.TAG_FIT.y + 0.0005


func _new_lake(name: String) -> Node:
	var dir := folder.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	var g = LAKE.instantiate()
	g.save_path = dir.path_join("journal.json")
	g.aquarium_save_path = dir.path_join("tank.json")
	g._shop_profile_dir = dir
	root.add_child(g)
	await process_frame
	g.clock.start_outing("dusk")
	g._sync_bite_conditions()
	await process_frame
	g.menu("play")
	g.pointer.mode = "drag"
	return g


func _free_lake(g) -> void:
	if is_instance_valid(g):
		g.queue_free()
	await process_frame
	await process_frame


## 릴 장부의 시계를 그때까지 돌린다(그만큼 낚시한 셈).
func _set_minutes(g, at: float) -> void:
	g.yoyo_log.run(at - g.yoyo_log.clock)


func _place(g, at: Vector3) -> void:
	g.p.position = Vector3(at.x, at.y + 0.04, at.z)
	g.p.velocity = Vector3.ZERO
	g.p.clear_walk_recovery()


func _press_e(g) -> void:
	await key(KEY_E)


## Lake normally makes its CypressBayou map through Fidelity (scanned on the
## player's Forward+ renderer, unscanned in the headless trials). The yoyo rules
## must be checked against the trees the player's map really uses, so hand the
## lake a scanned-layout map even in a headless run. Game code is unchanged.
func _travel_to_bayou(g) -> bool:
	var m: Node3D = MapCatalog.create("cypress_bayou")
	m.scanned = true
	g._ahead = m
	g._ahead_id = "cypress_bayou"
	g._ahead_work = null
	return g.travel("cypress_bayou")


## 주어진 시각(게임 분)에 걸었을 때 줄이 끊기지 않는 자리 하나.
func _pick_site(g, want_snap: bool, taken: Array = []) -> int:
	var now: float = g.yoyo_log.clock
	for i in sites.size():
		if i in taken:
			continue
		var good := true
		for delta in [0.0, 0.1, 0.2, 0.3, 0.4]:
			var roll := Yoyo.roll(str(sites[i].key), str(sites[i].spot), snappedf(now + delta, 0.1), g.clock.minute + delta, catalog, weights)
			if roll.is_empty() or bool(roll.snap) != want_snap:
				good = false
				break
		if good:
			return i
	return -1


func run() -> void:
	_clear_fixtures()
	YoyoBayou._sites_cache = {}
	YoyoBayou._cell_cache = {}
	YoyoBayou._props_cache = []
	YoyoBayou._props_map = 0
	folder = "user://yoyo-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(folder)
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	weights = Yoyo.place_weights()
	rules()
	storage()
	await map_and_sites()
	await legacy_and_off()
	await scene_flow()
	_clear_fixtures()
	YoyoBayou._sites_cache = {}
	YoyoBayou._cell_cache = {}
	_remove_tree(folder)
	print("YOYO_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


# --- 규칙 -----------------------------------------------------------------------

func rules() -> void:
	check(Yoyo.PLACE == "cypress_bayou" and Yoyo.MAX_HUNG == 6 and is_equal_approx(Yoyo.LATE_AFTER, 90.0)
		and is_equal_approx(Yoyo.BAIT_LIFE, 1440.0), "place, six reels, 90 game minutes late, 24 game hours of bait")
	check(Yoyo.BAIT == Baits.LIVE and Yoyo.COLUMN == "bottom" and Yoyo.RIG == "yoyo", "live bait, bottom water, rig name")
	var cond := Yoyo.conditions("edge", "night")
	check(cond.get("time") == "night" and cond.get("spot") == "edge" and cond.get("column") == "bottom", "conditions use time, spot and column: %s" % str(cond))
	check(str(cond.get("style", "")).begins_with("cypress_bayou|bottom|edge|night"), "and the bayou's existing style rule: %s" % str(cond.get("style", "")))
	var same_odds := true
	var odds: Array = Yoyo.bite_odds(catalog, weights, "edge", "night")
	var directly: Array = preload("res://scripts/fishing/BiteModel.gd").odds(catalog, weights, Baits.LIVE, cond, Yoyo.traits())
	for i in odds.size():
		if not is_equal_approx(float(odds[i]), float(directly[i])):
			same_odds = false
	check(same_odds and not odds.is_empty(), "bite odds are the existing BiteModel's own (no new table)")
	var share := func(period: String, spot: String, test: Callable) -> float:
		var one: Array = Yoyo.bite_odds(catalog, weights, spot, period)
		var total := 0.0
		var part := 0.0
		for i in one.size():
			total += float(one[i])
			if test.call(i, str(catalog[i].get("species_id", ""))):
				part += float(one[i])
		return part / total if total > 0.0 else 0.0
	var main_four := func(i: int, id: String) -> bool:
		return id in ["channel_catfish", "blue_catfish", "flathead_catfish", "black_crappie", "white_crappie", "bluegill", "bowfin"]
	var catfish := func(i: int, id: String) -> bool:
		return id in ["channel_catfish", "blue_catfish", "flathead_catfish"]
	var night_edge: float = share.call("night", "edge", main_four)
	var day_edge: float = share.call("day", "edge", main_four)
	var night_cat: float = share.call("night", "edge", catfish)
	check(night_edge > .6 and day_edge > .45 and night_cat > .5, "the bayou's four kinds lead: night %.2f, day %.2f, night catfish %.2f" % [night_edge, day_edge, night_cat])
	check(share.call("night", "shallows", main_four) > .5 and share.call("dusk", "sunken", main_four) > .5, "in shallows and under trees too")
	check(share.call("night", "edge", catfish) > share.call("day", "edge", catfish) * 1.7, "catfish lead more by night than by day")
	var bass := func(i: int, id: String) -> bool:
		return id == "largemouth_bass"
	check(share.call("night", "edge", bass) > 0.0 and share.call("night", "edge", bass) < 0.12
		and share.call("day", "edge", bass) < 0.2, "largemouth bass is only a rare guest in the existing table: night %.2f, day %.2f" % [share.call("night", "edge", bass), share.call("day", "edge", bass)])

	# 물고기 하나는 자리와 걸은 시각으로 정해진다: 같은 값이면 늘 같다.
	var a := Yoyo.roll("-1:1", "edge", 1000.0, 1000.0, catalog, weights)
	var b := Yoyo.roll("-1:1", "edge", 1000.0, 1000.0, catalog, weights)
	check(not a.is_empty() and str(a) == str(b), "same spot and time roll the same fish")
	var differ := 0
	for k in 6:
		var other := Yoyo.roll("%d:1" % (k + 1), "edge", 1000.0, 1000.0, catalog, weights)
		if not other.is_empty() and str(other) != str(a):
			differ += 1
	check(differ >= 4, "another tree rolls another fish: %d of 6 differ" % differ)
	check(a.keys().has("row") and a.keys().has("species") and a.keys().has("cm") and a.keys().has("seed")
		and a.keys().has("hung_at") and a.keys().has("bite_at") and a.keys().has("snap") and a.keys().has("period") and a.keys().has("spot"), "an entry carries all it needs: %s" % str(a.keys()))
	var wait := float(a.bite_at) - float(a.hung_at)
	check(wait >= Yoyo.BITES_IN.x - .05 and wait <= Yoyo.BITES_IN.y + .05, "the bite comes 20-75 game minutes after setting: %.1f" % wait)
	var row := int(a.row)
	check(row >= 0 and row < catalog.size() and float(weights[row]) > 0.0 and str(catalog[row].species_id) == str(a.species), "the fish is one the bayou has: %s (%s)" % [str(a.species), str(catalog[row].name)])
	check(is_equal_approx(float(a.cm), snappedf(float(a.cm), .1)) and float(a.cm) > 0.0 and int(a.seed) > 0, "length is to 0.1 cm and has its look seed")
	check(bool(a.snap) == Yoyo.is_big_gar(str(a.species), float(a.cm)), "the line-snap flag follows the gar size")
	check(Yoyo.is_big_gar("alligator_gar", 90.0) and not Yoyo.is_big_gar("alligator_gar", 89.9), "alligator gar 90 cm and up")
	check(Yoyo.is_big_gar("spotted_gar", 40.0) and not Yoyo.is_big_gar("spotted_gar", 39.9), "spotted gar 40 cm and up")
	check(not Yoyo.is_big_gar("channel_catfish", 200.0) and not Yoyo.is_big_gar("bowfin", 120.0), "other kinds never snap the line")
	var plain := a.duplicate()
	plain["snap"] = false
	var snap_entry := a.duplicate()
	snap_entry["snap"] = true
	check(Yoyo.outcome(plain, float(a.hung_at)) == "wait" and Yoyo.outcome(plain, float(a.bite_at) - .1) == "wait", "before the bite it waits")
	check(Yoyo.outcome(plain, float(a.bite_at)) == "on" and Yoyo.outcome(plain, float(a.bite_at) + 89.9) == "on", "on the bite and until 90 minutes later it is on")
	check(Yoyo.outcome(plain, float(a.bite_at) + 90.0) == "late", "at 90 minutes after the bite it is late")
	check(Yoyo.outcome(snap_entry, float(a.bite_at) + 1.0) == "snap" and Yoyo.outcome(snap_entry, float(a.bite_at) + 90.0) == "snap"
		and Yoyo.outcome(snap_entry, float(a.hung_at) + Yoyo.BAIT_LIFE) == "snap", "a line a big gar broke is still broken however late the angler comes")
	check(Yoyo.pulling(snap_entry, float(a.bite_at) + 1.0) and not Yoyo.pulling(snap_entry, float(a.bite_at) + 90.0)
		and Yoyo.pulling(plain, float(a.bite_at) + 1.0) and not Yoyo.pulling(plain, float(a.bite_at) - .1), "the fish itself pulls for 90 minutes and no longer")
	check(Yoyo.outcome(plain, float(a.hung_at) + Yoyo.BAIT_LIFE - 0.1) == "late"
		and Yoyo.outcome(plain, float(a.hung_at) + Yoyo.BAIT_LIFE) == "eaten", "after 24 game hours the bait is gone")
	var hung := {}
	for i in 6:
		hung["k%d" % i] = a
	check(Yoyo.may_hang(hung) == false, "six reels fill the bank")
	hung.erase("k5")
	check(Yoyo.may_hang(hung), "five leave room for one more")

	# 이름표: 나무마다 종별 가장 큰 길이가 쌓인다.
	var tags := {}
	check(Yoyo.note_tag(tags, "t1", "bluegill", 17.2) and float(tags.t1.bluegill) == 17.2, "the first fish is written on the tag")
	check(not Yoyo.note_tag(tags, "t1", "bluegill", 12.0) and float(tags.t1.bluegill) == 17.2, "a smaller one does not replace it")
	check(Yoyo.note_tag(tags, "t1", "channel_catfish", 41.5) and float(tags.t1.channel_catfish) == 41.5, "another kind is kept beside it")
	check(not Yoyo.note_tag(tags, "", "bluegill", 50.0) and not Yoyo.note_tag(tags, "t1", "", 50.0) and not Yoyo.note_tag(tags, "t1", "bluegill", -1.0), "bad tag writes are ignored")
	var best: Dictionary = Yoyo.best(tags.t1, catalog)
	check(str(best.species) == "channel_catfish" and is_equal_approx(float(best.cm), 41.5), "the tag shows the longest fish of the tree: %s" % str(best))
	var text: String = Yoyo.tag_text(best, "482913")
	check(text.contains("채널메기") and text.contains("41.5cm") and text.contains("482913"), "as the kind's name, length and the player's number: %s" % text)
	check(Yoyo.tag_text({}, "482913") == "482913" and Yoyo.tag_text({}).is_empty(), "a tag with only a number says the number, and an empty tag says nothing")
	check(is_equal_approx(YoyoBayou.HANG_BEND_G, 191.0 / 255.0) and YoyoBayou.BEND_RAD > 0.05 and YoyoBayou.MIN_HANG_Y >= 0.5,
		"the bough's hang weight is the model's G (191/255) and a hooked reel may not drop below 0.5 m")
	check(YoyoBayou.BAIT_DEPTH >= 0.10 and YoyoBayou.BAIT_DEPTH <= 0.30, "the bait waits 10-30 cm below the water surface")
	YoyoBayou.model_override = {}
	var real_forms: Array = YoyoBayou._bough_forms()
	check(real_forms.size() == 2, "the delivered bough has two forms: %d" % real_forms.size())
	if real_forms.size() == 2:
		var f0: Dictionary = real_forms[0]
		var f1: Dictionary = real_forms[1]
		check((f0.hang_local as Vector3).is_equal_approx(Vector3(2.25, -0.45, 0.0)) and absf(f0.span - 3.0) < 0.01
			and (f1.hang_local as Vector3).is_equal_approx(Vector3(3.375, -0.55, 0.0)) and absf(f1.span - 4.5) < 0.01,
			"the bough's hang nodes and spans come from bough.glb: %s %s / %s %s" % [f0.hang_local, f0.span, f1.hang_local, f1.span])
		check((f0.tail as PackedVector3Array).size() > 0 and (f1.tail as PackedVector3Array).size() > 0, "and its root cap vertices are there for the bark burial check")
	var short_layout: Dictionary = YoyoBayou._tag_layout({"name": "블루길", "cm": 17.2}, "482913")
	check(not str(short_layout.text).contains("\n") and str(short_layout.text).contains("482913") and str(short_layout.text).contains("블루길") and str(short_layout.text).contains("17.2cm")
		and _layout_fits(short_layout), "a short name fits the 100x43 mm face on one line: %s (%.5f m px)" % [short_layout.text, short_layout.pixel_size])
	var long_layout: Dictionary = YoyoBayou._tag_layout({"name": "앨리게이터가아", "cm": 123.4}, "482913")
	check(str(long_layout.text).split("\n").size() == 2 and str(long_layout.text).contains("482913") and str(long_layout.text).contains("앨리게이터가아")
		and str(long_layout.text).contains("123.4cm") and _layout_fits(long_layout), "a long name breaks into two lines and still fits by real glyph widths: %s (%.5f m px)" % [str(long_layout.text).replace("\n", " / "), long_layout.pixel_size])
	var num_layout: Dictionary = YoyoBayou._tag_layout({}, "482913")
	check(str(num_layout.text) == "482913" and _layout_fits(num_layout), "a bare number also fits its face")
	var no_a := Yoyo.tag_number("user://journal.json")
	var no_b := Yoyo.tag_number("user://journal.json")
	var no_c := Yoyo.tag_number("user://other/journal.json")
	var nos := {}
	for seed_text in ["one", "two", "three", "four", "five"]:
		nos[Yoyo.tag_number(seed_text)] = true
	check(Yoyo.is_tag_number(no_a) and no_a == no_b and no_a != no_c and nos.size() >= 4,
		"the tag number is six digits, fixed per save and different for another save: %s" % no_a)
	for kind: StringName in [YoyoSounds.SPRING, YoyoSounds.SET, YoyoSounds.SNAP, YoyoSounds.EMPTY]:
		var clip: AudioStreamWAV = YoyoSounds.clip(kind)
		check(clip != null and clip.data.size() > 1000 and clip.format == AudioStreamWAV.FORMAT_16_BITS and YoyoSounds.clip(kind) == clip, "the %s sound is synthesised here: %d bytes" % [str(kind), clip.data.size() if clip != null else 0])


# --- 장부와 복구 -----------------------------------------------------------------

func storage() -> void:
	var dir := folder.path_join("log")
	DirAccess.make_dir_recursive_absolute(dir)
	var journal := dir.path_join("journal.json")
	var other := '[{"id":0,"cm":8.2}]'
	_write_file(journal, other)
	var path := YoyoLog.path_for(journal)
	check(path == dir.path_join("journal.yoyo-v1.json"), "the yoyo log sits beside the save with its own name")
	var log := YoyoLog.new(path)
	check(not log.locked and log.count() == 0 and log.tags.is_empty() and not FileAccess.file_exists(path), "a new log is empty and writes nothing")
	check(Yoyo.is_tag_number(log.tag_number) and log.tag_number == Yoyo.tag_number(path), "the log carries a six-digit fake tag number: %s" % log.tag_number)
	var now := 1000.0
	log.run(now)
	var e1 := log.hang("a:1", "edge", now, catalog, weights)
	check(not e1.is_empty() and log.count() == 1 and FileAccess.file_exists(path), "hanging writes the log")
	check(str(YoyoLog._read(path).get("number", "")) == log.tag_number, "the tag number is kept in the log file")
	check(FileAccess.get_file_as_string(journal) == other, "the save beside it is not touched")
	var second := YoyoLog.new(path)
	check(not second.locked and second.count() == 1 and second.entry("a:1").species == e1.species and is_equal_approx(float(second.entry("a:1").cm), float(e1.cm)), "a reopened log reads the hung reel back")
	check(second.tag_number == log.tag_number, "and the same tag number for the same player")
	check(log.hang("a:1", "edge", now, catalog, weights).is_empty(), "one tree holds one reel")
	var e2 := log.hang("b:2", "shallows", now, catalog, weights)
	check(not e2.is_empty() and log.count() == 2 and FileAccess.file_exists(path + ".bak"), "the earlier log is kept as .bak")
	check(not YoyoLog._read(path + ".bak").is_empty() and YoyoLog._read(path + ".bak").hung.size() == 1, "the backup holds the earlier state")
	# 이르게 확인: 미끼는 돌아오고 이름표는 그대로.
	var early := log.check("a:1")
	check(not early.is_empty() and early.outcome == "wait" and log.count() == 1 and not log.has("a:1") and log.tag("a:1").is_empty(), "an early check takes the reel with no tag")
	# 물린 뒤 확인: 이름표에 쌓이고 릴은 빠진다.
	log.run(float(e2.bite_at) + 1.0 - log.clock)
	var done := log.check("b:2")
	check(not done.is_empty() and done.outcome in ["on", "snap"] and log.count() == 0 and not log.has("b:2"), "checking a bitten reel clears it")
	if done.get("outcome") == "on":
		check(float(log.tag("b:2").get(str(e2.species), 0.0)) >= float(e2.cm), "a landed fish is written on the tree's tag")
	else:
		check(log.tag("b:2").is_empty(), "a snapped line leaves no tag")
	# 여섯 자리까지.
	var six := YoyoLog.new(dir.path_join("six.yoyo-v1.json"))
	var filled := 0
	for i in 6:
		if not six.hang("s%d" % i, "edge", 2000.0, catalog, weights).is_empty():
			filled += 1
	check(filled == 6 and six.count() == Yoyo.MAX_HUNG, "six reels hang at once")
	check(six.hang("s6", "edge", 2000.0, catalog, weights).is_empty() and six.count() == 6, "a seventh is refused")
	# 24시간(게임)이 지난 미끼는 없어지고 확인하면 빈 바늘만 걷힌다.
	var eat := YoyoLog.new(dir.path_join("eat.yoyo-v1.json"))
	var eaten_roll := eat.hang("e:1", "shallows", 4000.0, catalog, weights)
	eaten_roll.snap = false
	eat.hung["e:1"].snap = false
	check(not eaten_roll.is_empty() and Yoyo.outcome(eaten_roll, Yoyo.BAIT_LIFE - 0.1) == "late", "just before 24 hours it is only late")
	eat.run(Yoyo.BAIT_LIFE)
	var eaten_done := eat.check("e:1")
	check(not eaten_done.is_empty() and str(eaten_done.outcome) == "eaten" and eat.count() == 0
		and eat.tag("e:1").is_empty() and not bool(eaten_done.get("tag_changed", true)), "at 24 hours the bait is gone and checking writes no tag")
	# 깨진 원본은 .bak에서 되살린다.
	var kept_bak := FileAccess.get_file_as_string(path + ".bak")
	_write_file(path, "{not a yoyo log")
	var restored := YoyoLog.new(path)
	check(not restored.locked and FileAccess.get_file_as_string(path) == kept_bak and restored.count() == 1, "a hurt log is read from its backup and put back")
	# 둘 다 깨지면 잠근다.
	var bad := "{not a yoyo log"
	_write_file(path, bad)
	_write_file(path + ".bak", bad)
	var hurt := YoyoLog.new(path)
	check(hurt.locked and hurt.count() == 0 and hurt.hang("z:9", "edge", 3000.0, catalog, weights).is_empty() and hurt.check("b:2").is_empty(), "both hurt locks the log and refuses changes")
	check(FileAccess.get_file_as_string(path) == bad and FileAccess.get_file_as_string(path + ".bak") == bad, "and leaves both files alone")
	# 없는 원본에 좋은 .bak은 되살아난다.
	var missing := dir.path_join("missing.yoyo-v1.json")
	_write_file(missing + ".bak", JSON.stringify({"version": 1, "clock": 0.0, "hung": {}, "tags": {"a:1": {"bluegill": 17.2}}}, "", true, true))
	var revived := YoyoLog.new(missing)
	check(not revived.locked and FileAccess.file_exists(missing) and is_equal_approx(float(revived.tag("a:1").get("bluegill", 0.0)), 17.2), "a missing log is restored from its backup")
	# 잘못된 내용(음수 길이, 다른 판)은 깨진 파일이다.
	_write_file(missing, JSON.stringify({"version": 1, "clock": 0.0, "hung": {}, "tags": {"a:1": {"bluegill": -1.0}}}, "", true, true))
	_write_file(missing + ".bak", JSON.stringify({"version": 1, "clock": 0.0, "hung": {}, "tags": {}}, "", true, true))
	var repaired := YoyoLog.new(missing)
	check(not repaired.locked and repaired.tag("a:1").is_empty() and FileAccess.get_file_as_string(missing) == FileAccess.get_file_as_string(missing + ".bak"), "a bad record falls back to the backup")
	_write_file(missing, '{"version":2,"hung":{},"tags":{}}')
	_write_file(missing + ".bak", '{"version":2,"hung":{},"tags":{}}')
	check(YoyoLog.new(missing).locked, "another version is not read and locks")
	# 밖에서 바뀐 파일은 덮지 않고 다시 읽는다. 한 번 더 하면 된다.
	var shared := dir.path_join("shared.yoyo-v1.json")
	var mine := YoyoLog.new(shared)
	check(not mine.hang("a:1", "edge", 600.0, catalog, weights).is_empty(), "the first reel is written")
	check(not YoyoLog.new(shared).hang("b:2", "edge", 600.0, catalog, weights).is_empty(), "another copy writes the file")
	check(mine.hang("c:3", "edge", 600.0, catalog, weights).is_empty() and mine.reread and mine.has("b:2"), "a file changed outside is read again, not written over")
	check(not mine.hang("c:3", "edge", 600.0, catalog, weights).is_empty() and not mine.reread and YoyoLog.new(shared).count() == 3, "and the second try is written")
	# 시계를 적다가 물러난 일은 그다음의 다른 실패 탓으로 남지 않는다.
	check(not YoyoLog.new(shared).hang("d:4", "edge", 600.0, catalog, weights).is_empty(), "another copy writes again")
	mine.run(YoyoLog.KEEP_EVERY + 1.0)
	check(mine.reread and mine.has("d:4"), "keeping the clock steps back from a changed file")
	check(mine.hang("d:4", "edge", 600.0, catalog, weights).is_empty() and not mine.reread, "a branch already taken is not put down to the file")


# --- 지도에서 찾은 자리와 Walker --------------------------------------------------

func map_and_sites() -> void:
	# First the plain tier (unchanged placement stream): its golden RNG and
	# trunk hash must stay put. Then the scanned layout the player actually sees.
	var plain: Node3D = MapCatalog.create("cypress_bayou")
	plain.scanned = false
	root.add_child(plain)
	await process_frame
	check(plain._trunks.size() == GOLDEN_TRUNKS and plain._construction_rng.state == GOLDEN_RNG_STATE,
		"building the plain bayou still consumes the same random numbers: %d trunks, state %d" % [plain._trunks.size(), plain._construction_rng.state])
	check(YoyoBayou._trunks_hash(plain._trunks) == GOLDEN_TRUNK_HASH, "and the same plain-tier trees stand where they stood")
	plain.queue_free()
	await process_frame
	await process_frame
	var map: Node3D = MapCatalog.create("cypress_bayou")
	map.scanned = true
	root.add_child(map)
	await process_frame
	check(map._trunks.size() == GOLDEN_TRUNKS and (map.get("_tree_poses") as Array).size() == GOLDEN_TRUNKS,
		"the player's scanned bayou has the same 110 real trees: %d" % map._trunks.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	var before := []
	for i in 5:
		before.append(rng.randf())
	var state_before: int = map._construction_rng.state
	sites = YoyoBayou.find_sites(map)
	check(sites.size() == 6, "the rule finds the player's 6 places on the scanned trees: %d" % sites.size())
	check(map._construction_rng.state == state_before, "finding the places draws nothing from the map's construction stream")
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 20261226
	var after := []
	for i in 5:
		after.append(rng2.randf())
	check(before == after, "nor from the global random stream")
	var keys := {}
	var labels := {}
	var sorted := true
	var forms: Array = YoyoBayou._bough_forms()
	var eye_height: float = preload("res://Walker.gd").EYE_HEIGHT
	check(forms.size() == 2, "the delivered bough has two forms: %d" % forms.size())
	var trunks: PackedVector3Array = map.get("_trunks")
	for i in sites.size():
		var site: Dictionary = sites[i]
		keys[site.key] = true
		labels[site.spot] = int(labels.get(site.spot, 0)) + 1
		var anchor: Vector3 = site.anchor
		var stand: Vector3 = site.stand
		var water: Vector3 = site.water
		var bark: Vector3 = site.bark
		var trunk: Vector3 = site.trunk
		var dir: Vector2 = site.dir
		var trunk_key := "%d:%d" % [roundi(trunk.x * 10.0), roundi(trunk.z * 10.0)]
		check(str(site.key) == trunk_key and str(site.key) != str(i),
			"%s is identified in saves by its trunk position, not by a renderer/index order: %s" % [site.key, trunk_key])
		var span := float(site.span)
		var form_index := int(site.form)
		var form: Dictionary = {}
		for one: Dictionary in forms:
			if int(one.index) == form_index:
				form = one
				break
		check(not form.is_empty(), "%s uses one of the delivered bough forms (%d)" % [site.key, form_index])
		if form.is_empty():
			continue
		var hang_local: Vector3 = form.hang_local
		var form_pivot: Vector2 = YoyoBayou.FORM_PIVOT[clampi(form_index, 0, YoyoBayou.FORM_PIVOT.size() - 1)]
		check(float(site.pivot_y) >= form_pivot.x - 0.011 and float(site.pivot_y) <= form_pivot.y + 0.011,
			"%s plants the pivot at the form's bark height: %.2f m" % [site.key, float(site.pivot_y)])
		check(absf(span - float(form.span)) < 0.01 and span >= 2.4 and span <= 4.8,
			"%s has a 2.4-4.8 m bough (%.2f m)" % [site.key, span])
		var hit := YoyoBayou._tree_bark_point(map, trunks, int(site.trunk_index), float(site.pivot_y), dir)
		check(not hit.is_empty() and (hit.point as Vector3).distance_to(bark) < 0.005,
			"%s plants its pivot on the tree's real bark, not the proxy cylinder" % site.key)
		check(absf(bark.y - float(site.pivot_y)) < 0.001 and absf(anchor.y - (bark.y + hang_local.y)) < 0.005,
			"%s puts the reel loop at the bough's hang: %.2f m above water" % [site.key, anchor.y])
		check(anchor.y >= YoyoBayou.HANG_HEIGHT.x - 0.005 and anchor.y <= YoyoBayou.HANG_HEIGHT.y + 0.005,
			"%s hangs its reel loop 0.75-1.1 m above water (%.2f m)" % [site.key, anchor.y])
		check(map.height(water.x, water.z) <= -0.1 and map.height(water.x, water.z) >= -2.8, "%s is over water (%.2f m)" % [site.key, -map.height(water.x, water.z)])
		check(Spots.SPOTS.has(site.spot), "%s has an existing spot kind: %s" % [site.key, site.spot])
		check(map.shore(stand.x, stand.z) >= 0.2 and stand.y >= 0.0 and Vector2(stand.x, stand.z).length() <= map.walk_radius - 1.0, "%s has a footing on walkable ground" % site.key)
		check(anchor.y > stand.y + YoyoBayou.HANG_GROUND_GAP - 0.01 and anchor.y < stand.y + eye_height,
			"%s hangs above the standing ground and below eye level (ground %.2f, hang %.2f)" % [site.key, stand.y, anchor.y])
		var foot := Vector2(stand.x - anchor.x, stand.z - anchor.z).length()
		check(foot <= YoyoBayou.HAND_REACH + 0.001, "%s is within hand reach of the standing angler (%.2f m)" % [site.key, foot])
		var emb: Dictionary = site.get("embed", {})
		check(not emb.is_empty() and float(emb.min) >= 0.047 and float(emb.max) <= 0.104,
			"%s buries the bough's root 5-10 cm inside the bark all round: %.3f..%.3f m" % [site.key, float(emb.get("min", -1)), float(emb.get("max", -1))])
		var tree := YoyoBayou._tree(map, trunks, int(site.trunk_index))
		var root_xf := Transform3D(Basis(Vector3.UP, -atan2(dir.y, dir.x)), bark)
		var tail: PackedVector3Array = form.tail
		var emb2 := YoyoBayou._embed_depths(tree, root_xf, tail)
		check(not emb2.is_empty(), "%s passes the embedding check again with the model's root vertices" % site.key)
		check(site.tag.distance_to(anchor) < 3.0, "%s places its name tag on the bough" % site.key)
		var tip := Vector2(bark.x, bark.z) + dir * span
		check(YoyoBayou._seg_dist(Vector2(stand.x, stand.z), Vector2(bark.x, bark.z), tip) >= YoyoBayou.STAND_BOUGH_CLEAR - 0.01,
			"%s does not stand the angler under the low bough" % site.key)
		check(YoyoBayou._branch_clear_of_cast(map, trunk, Vector2(bark.x, bark.z), tip),
			"%s keeps the bough out of the pier and trunk casting spots" % site.key)
		if i > 0:
			if float(site.ang) < float(sites[i - 1].ang):
				sorted = false
	check(keys.size() == sites.size(), "each place has its own tree key")
	check(sorted, "places are kept in order round the lake")
	check(labels.has("edge") or labels.has("shallows"), "water is named by the existing depth and shade rule: %s" % str(labels))
	# 여섯 곳뿐이라 9° 최소 간격을 채우기 전에 걸어 닿는 후보가 끝난다. 그래도
	# 걸어 갈 수 없는 북쪽 물길의 큰 빈 칸과 기슭을 따라 흩어진 자리를 확인한다.
	var gaps := []
	var largest := 0.0
	for i in sites.size():
		var a := float(sites[i].ang)
		var b := float(sites[(i + 1) % sites.size()].ang)
		var gap := rad_to_deg(YoyoBayou._angdist(a, b))
		gaps.append(gap)
		largest = maxf(largest, gap)
	var gaps_ok := true
	for gap: float in gaps:
		if gap < MIN_GAP_DEG - 4.0 or gap > 180.0:
			gaps_ok = false
	check(gaps_ok and largest > 120.0, "the six places spread along the reachable shore with the unwalkable north gap: %s" % str(gaps))
	var again: Array = YoyoBayou.find_sites(map)
	check(again.size() == sites.size() and str(again) == str(sites), "finding them again gives the same places")

	# 실제 Walker가 부두에서 출발해 열 곳 모두의 발자리까지 걸어간다.
	man = load("res://Walker.gd").new()
	root.add_child(man)
	man.bound = map.walk_radius
	man.wade = map.wade
	man.position = map.spawn().position
	await steps(30)
	for i in 30:
		man.step(DT, true)
		await physics_frame
	# 부두 위 자리는 부두를 따라 먼저 들르고(출발지가 부두에 있다), 흙 위 자리는
	# 부두 끝에서 기슭을 따라 동쪽에서 서쪽으로 돈다. 부두는 흙에서 오르내리는
	# 턱이 있어 한 번 내려가면 걸어서 다시 오르지 못한다.
	var pier: Array = []
	var shore: Array = []
	for i in sites.size():
		if float((sites[i].stand as Vector3).y) > 0.6:
			pier.append(i)
		else:
			shore.append(i)
	pier.sort_custom(func(a: int, b: int) -> bool: return float((sites[a].stand as Vector3).z) < float((sites[b].stand as Vector3).z))
	shore.sort_custom(func(a: int, b: int) -> bool: return fposmod(float(sites[a].ang), TAU) < fposmod(float(sites[b].ang), TAU))
	var order: Array = pier + shore
	var reached := 0
	for i: int in order:
		var site: Dictionary = sites[i]
		var from := Vector2(man.position.x, man.position.z)
		var to := Vector2((site.stand as Vector3).x, (site.stand as Vector3).z)
		var path := _route(map, from, to)
		var ok := false
		if not path.is_empty():
			ok = await _walk(path, site.stand as Vector3)
		check(ok and Vector2(man.position.x - to.x, man.position.z - to.y).length() < 0.5, "the real Walker reaches %s by foot (at %.2f, %.2f)" % [site.key, man.position.x, man.position.z])
		if ok:
			reached += 1
		else:
			# 다음 자리로 이어서 걷기 위해 그 자리로 실어 준다(실패는 이미 기록).
			man.position = Vector3(to.x, (site.stand as Vector3).y + 0.04, to.y)
			await steps(5)
	check(reached == sites.size(), "all %d branches are reached on foot: %d" % [sites.size(), reached])
	_hold(false)
	man.queue_free()
	await process_frame
	man = null
	map.queue_free()
	await process_frame


func _cell_open_m(map: Node3D, x: float, z: float) -> bool:
	return YoyoBayou._cell_open(map, Vector2i(roundi(x / YoyoBayou.GRID_STEP), roundi(z / YoyoBayou.GRID_STEP)))


func _route(map: Node3D, from: Vector2, to: Vector2) -> Array:
	var step: float = YoyoBayou.GRID_STEP
	var start: Vector2i = YoyoBayou._nearest_open(map, from.x, from.y)
	var goal: Vector2i = YoyoBayou._nearest_open(map, to.x, to.y)
	if start.x > 9000 or goal.x > 9000:
		return []
	var prev := {start: start}
	var queue := [start]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal:
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var nb: Vector2i = cur + d
			if prev.has(nb):
				continue
			if absi(nb.x) > 102 or absi(nb.y) > 102:
				continue
			if not YoyoBayou._cell_open(map, nb):
				continue
			if d.x != 0 and d.y != 0:
				if not YoyoBayou._cell_open(map, Vector2i(cur.x + d.x, cur.y)) or not YoyoBayou._cell_open(map, Vector2i(cur.x, cur.y + d.y)):
					continue
			prev[nb] = cur
			queue.append(nb)
	if not prev.has(goal):
		return []
	var out := []
	var c := goal
	while prev[c] != c:
		out.push_front(Vector3(float(c.x) * step, 0.0, float(c.y) * step))
		c = prev[c]
	return out


func _hold(down: bool) -> void:
	for code in [KEY_W, KEY_SHIFT]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)


func _walk(path: Array, to: Vector3) -> bool:
	if path.is_empty():
		return false
	_hold(true)
	var idx := 0
	var stalls := 0
	var last: Vector3 = man.position
	for i in 3500:
		if Vector2(to.x - man.position.x, to.z - man.position.z).length() < 0.45:
			_hold(false)
			return true
		while idx < path.size() - 1 and Vector2(man.position.x - path[idx].x, man.position.z - path[idx].z).length() < 0.45:
			idx += 1
		var target: Vector3 = path[idx]
		var d := Vector2(target.x - man.position.x, target.z - man.position.z)
		if d.length() < 0.05:
			d = Vector2(to.x - man.position.x, to.z - man.position.z)
		man.rotation.y = atan2(-d.x, -d.y)
		for k in 6:
			man.step(DT * 1.6, true)
		await physics_frame
		if i % 10 == 0:
			if man.position.distance_to(last) < 0.08:
				stalls += 1
				if stalls >= 5:
					break
			else:
				stalls = 0
			last = man.position
	_hold(false)
	return false


# --- 옛 세이브와 모델이 없을 때 --------------------------------------------------

func legacy_and_off() -> void:
	_force_off()
	check(not YoyoBayou.models_ready(), "with no model files the feature is off")
	YoyoBayou.model_override = {"bough": null, "reel": "missing", "tag": "missing", "twine": "missing"}
	check(not YoyoBayou.models_ready(), "all four models are needed: a missing bough leaves the feature off")
	_force_off()
	var dir := folder.path_join("legacy")
	DirAccess.make_dir_recursive_absolute(dir)
	var journal_path := dir.path_join("journal.json")
	var legacy := '[{"id":0,"cm":8.2,"future":{"skin":"청록","tags":[1,2]}}]'
	_write_file(journal_path, legacy)
	var g = await _new_lake("legacy")
	check(FileAccess.get_file_as_string(journal_path) == legacy, "an old save reads as it was and is not rewritten")
	check(g.yoyo_log != null and not g.yoyo_log.locked and g.yoyo_log.count() == 0 and not FileAccess.file_exists(g.yoyo_log.path), "the yoyo log starts empty beside it and writes no file")
	check(g.travel("cypress_bayou"), "travels to the bayou without models")
	await steps(3)
	check(g.yoyo == null and g.w.get_node_or_null("YoyoBayou") == null, "without model files the bayou has no yoyo node")
	_place(g, sites[0].stand as Vector3)
	await steps(3)
	check(g.yoyo == null, "nothing to offer")
	check(g._helm_key_spec() == [], "no [ E ] shown for yoyo without models")
	await _press_e(g)
	await steps(2)
	check(g.yoyo_log.count() == 0 and not FileAccess.file_exists(g.yoyo_log.path), "E does nothing without the feature")
	check(FileAccess.get_file_as_string(journal_path) == legacy, "and the old save is still untouched")
	await _free_lake(g)


# --- 호수 안에서: 걸기·확인·늦음·줄 끊김·맵을 떠났다 돌아오기 ---------------------

func scene_flow() -> void:
	_clear_fixtures()
	check(YoyoBayou.models_ready(), "with the four delivered model files the feature comes on")
	var g = await _new_lake("scene")
	check(g.yoyo_log.path == folder.path_join("scene").path_join("journal.yoyo-v1.json"), "the lake keeps its own yoyo log beside the save")
	check(_travel_to_bayou(g), "travel to the cypress lake")
	await steps(2)
	check(g.yoyo != null and g.yoyo.sites.size() == sites.size(), "the player's bayou builds the same yoyo places as the rule: %d" % (g.yoyo.sites.size() if g.yoyo != null else -1))
	var same_keys: bool = g.yoyo != null and g.yoyo.sites.size() == sites.size()
	if same_keys:
		for i in sites.size():
			if str(g.yoyo.sites[i].key) != str(sites[i].key):
				same_keys = false
	check(same_keys, "and the same trunk-position keys in the same order")
	for i in g.yoyo.sites.size():
		var view: Dictionary = g.yoyo._views[i]
		var site_i: Dictionary = g.yoyo.sites[i]
		check((view.bough as Node3D).visible and (view.meshes as Array).size() == 2, "the bare bough is always part of the bayou (%d)" % i)
		check(view.lod0 != null and view.lod1 != null and (bool(view.lod0.visible) != bool(view.lod1.visible)), "exactly one bough LOD shows at a time (%d)" % i)
		var visible_meshes := 0
		for node in (view.bough as Node3D).find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi != null and mi.visible:
				visible_meshes += 1
		check(visible_meshes == 1, "only the chosen form and LOD are drawn, never both forms (%d)" % i)
		var form_index := int(site_i.form)
		var visible_name := ""
		for node in (view.meshes as Array):
			var mi := node as MeshInstance3D
			if mi != null and mi.visible:
				visible_name = String(mi.name).to_lower()
		check(visible_name == "%d_l0" % form_index or visible_name == "%d_l1" % form_index,
			"the visible mesh belongs to form %d (%d: %s)" % [form_index, i, visible_name])
		check(absf((view.hang as Node3D).global_position.y - float(site_i.hang_y)) < 0.03
			and absf((view.hang as Node3D).global_position.y - float(site_i.stand.y)) >= YoyoBayou.HANG_GROUND_GAP - 0.03,
			"its hang sits where the rule planted it, low above the stand (%d)" % i)
		check((view.twine as Node3D).visible and not (view.reel as Node3D).visible, "an empty branch shows the twine loop, not a reel (%d)" % i)
		check((view.tag as Node3D) != null and (view.label as Label3D) != null
			and (view.label as Label3D).text.contains(str(g.yoyo_log.tag_number))
			and not (view.label as Label3D).visible, "and a wooden tag with the player's six-digit number, hidden far off (%d)" % i)
		var shader_ok := true
		var texture_carried := false
		var beard_gone := true
		var root_ok := true
		for one in view.meshes:
			var mi := one as MeshInstance3D
			if mi == null or mi.mesh == null:
				shader_ok = false
				continue
			for s in mi.mesh.get_surface_count():
				var surface_mat: Material = mi.mesh.surface_get_material(s)
				if surface_mat != null and "BeardFiber" in str(surface_mat.resource_name):
					beard_gone = false
				var bough_mat := mi.get_surface_override_material(s) as ShaderMaterial
				if bough_mat == null or bough_mat.shader != YoyoBayou.BOUGH_SHADER:
					shader_ok = false
					continue
				if bough_mat.get_shader_parameter("albedo_tex") != null:
					texture_carried = true
				var rf: Variant = bough_mat.get_shader_parameter("root_flare")
				var rl: Variant = bough_mat.get_shader_parameter("root_flare_len")
				var rb: Variant = bough_mat.get_shader_parameter("root_blend")
				if rf == null or rl == null or rb == null or bough_mat.get_shader_parameter("trunk_tex") == null \
					or float(rf) < 1.6 or float(rf) > 1.8 or absf(float(rl) - 0.30) > 0.03 or absf(float(rb) - 0.06) > 0.01:
					root_ok = false
		check(shader_ok and texture_carried, "each bough surface wears the bending shader and the bark texture is carried over (%d)" % i)
		check(beard_gone, "the loose Spanish-moss bunch (BeardFiber) is removed from the bough so only twine marks an empty spot (%d)" % i)
		check(root_ok, "the bough shader flares the 30 cm root 1.6-1.8x and blends the touching 6 cm with the trunk bark (%d)" % i)
	check(g.yoyo.find_children("*", "CollisionShape3D", true, false).is_empty()
		and g.yoyo.find_children("*", "StaticBody3D", true, false).is_empty(),
		"the boughs and rigs add no collision to the walking path")
	g.f.purse.bait[Baits.LIVE] = 4
	check(g.f.has_bait(Baits.LIVE), "the bag has live bait for hanging")

	var ia := _pick_site(g, false)
	check(ia >= 0, "one tree that will not snap the line")
	var site_a: Dictionary = g.yoyo.sites[ia]
	_place(g, site_a.stand)
	await steps(6)
	var look_a: Dictionary = g.yoyo._views[ia]
	var spot_a: Node3D = look_a.node
	check(spot_a.position.distance_to(site_a.bark as Vector3) < 0.002
		and is_equal_approx(wrapf(spot_a.rotation.y - (-atan2((site_a.dir as Vector2).y, (site_a.dir as Vector2).x)), -PI, PI), 0.0)
		and spot_a.scale.is_equal_approx(Vector3.ONE),
		"the bough root sits on the real bark at the form's pivot height, turned along its direction and unscaled")
	check(bool(look_a.lod0.visible) and not bool(look_a.lod1.visible), "standing at the tree shows the near bough mesh")
	var tag_a_node: Node3D = look_a.tag
	check(tag_a_node != null and tag_a_node.position.distance_to(look_a.tag_local as Vector3) < 0.002
		and absf(tag_a_node.position.x - (float(site_a.span) - YoyoBayou.TAG_TIP_INSET)) < 0.02,
		"the wooden name tag hangs near the bough tip, facing the angler")
	var tag_to_stand: Vector3 = (site_a.stand as Vector3) - tag_a_node.global_position
	tag_to_stand.y = 0.0
	check(tag_a_node.global_transform.basis.z.normalized().dot(tag_to_stand.normalized()) > 0.9,
		"the tag's blank face turns toward the angler")
	var label_now: Label3D = look_a.label
	check(label_now != null and str(label_now.get_parent().name) == "label_center" and label_now.get_parent().get_parent().name == "text_zone",
		"the writing sits on the model's empty text_zone face (label_center)")
	check(_layout_fits({"text": label_now.text, "pixel_size": label_now.pixel_size}) and label_now.visibility_range_end == 0.0,
		"the tag's current text fits the 100x43 mm blank by real glyph widths: %s @ %.5f" % [label_now.text, label_now.pixel_size])
	check(g.yoyo.offers(g.p.global_position), "standing by the branch, the spot offers E")
	var far_at := Vector3(site_a.anchor.x + YoyoBayou.HAND_REACH + 0.15, g.p.global_position.y, site_a.anchor.z)
	check(not g.yoyo.offers(far_at), "and does not offer E beyond the 1.4 m hand reach")
	check(g._helm_key_spec() == [], "the yoyo feature adds no unnamed [ E ] keycap to the key guide")
	await process_frame
	await process_frame
	check(not g.helm_keys.visible, "and the key guide panel stays hidden beside the low branch")
	await _press_e(g)
	await steps(2)
	var entry_a: Dictionary = g.yoyo_log.entry(str(site_a.key))
	check(not entry_a.is_empty() and g.yoyo_log.count() == 1, "E hangs a reel on the empty branch")
	check(g.f.purse.left(Baits.LIVE) == 3, "hanging spends one live bait: %d" % g.f.purse.left(Baits.LIVE))
	check(FileAccess.file_exists(g.yoyo_log.path) and YoyoLog._read(g.yoyo_log.path).hung.has(str(site_a.key)), "and it is written beside the save at once")
	check(YoyoLog._read(g.yoyo_log.path).get("number") == g.yoyo_log.tag_number, "the player's tag number is kept in the file")
	check(not (g.yoyo._views[ia].twine as Node3D).visible and (g.yoyo._views[ia].reel as Node3D).visible, "the twine loop is replaced by the reel")
	check((g.yoyo._views[ia].bough as Node3D).visible, "the bough itself stays on the tree")
	check((g.yoyo._views[ia].reel as Node3D).global_position.distance_to(site_a.anchor) < 0.02,
		"the reel hangs from the branch's hang point")
	check((g.yoyo._views[ia].twine as Node3D).global_position.distance_to(site_a.anchor) < 0.02,
		"as does the empty twine loop")
	check(str(g.yoyo.last_sound.get("kind")) == str(YoyoSounds.SET), "the hook and spring click as it goes on")
	check(entry_a.get("spot") == site_a.spot and is_equal_approx(float(entry_a.hung_at), snappedf(float(entry_a.hung_at), .1)) and absf(float(entry_a.hung_at) - g.yoyo_log.clock) < 1.0, "the entry keeps the place and the minute it was hung: %s" % str(entry_a))
	var va: Dictionary = g.yoyo._views[ia]
	var line_a: MeshInstance3D = va.line
	var hook_a: Node3D = va.hook
	var tip_a: Node3D = va.hook_tip
	var leader_a: Node3D = va.leader_in
	var exit_a: Vector3 = (va.line_exit as Node3D).global_position
	check(line_a != null and line_a.visible and hook_a != null and hook_a.visible,
		"with a reel on, the line and hook show")
	if line_a != null and hook_a != null:
		var half_a: Vector3 = line_a.global_transform.basis.y
		var end1: Vector3 = line_a.global_position + half_a
		var end2: Vector3 = line_a.global_position - half_a
		var leader_w: Vector3 = hook_a.global_transform * leader_a.position
		check(minf(end1.distance_to(exit_a), end2.distance_to(exit_a)) < 0.01
			and minf(end1.distance_to(leader_w), end2.distance_to(leader_w)) < 0.01,
			"the line runs from body/line_exit to hook/leader_in")
		var tip_w: Vector3 = hook_a.global_transform * tip_a.position
		var swell_a: float = g.w.swell_at(tip_w.x, tip_w.z)
		var bait_depth: float = swell_a - tip_w.y
		var bed_y: float = g.w.height(tip_w.x, tip_w.z)
		check(bait_depth >= 0.099 and bait_depth <= 0.301 and tip_w.y > bed_y + 0.02,
			"the bait (hook tip) waits 10-30 cm below the surface and above the bed: %.3f m deep, bed %.2f" % [bait_depth, bed_y])
		check(Vector2(tip_w.x - site_a.anchor.x, tip_w.z - site_a.anchor.z).length() < 0.12 and exit_a.y > swell_a and tip_w.y < swell_a,
			"the line hangs down from the reel over the water and the hook reaches into it")
		var vtag: Node3D = va.tag
		var tag_world: Vector3 = vtag.global_position
		var tag_to_loop: float = Vector2(tag_world.x - site_a.anchor.x, tag_world.z - site_a.anchor.z).length()
		check(tag_to_loop > 0.5 and tag_to_loop < 1.2 and absf(tag_world.y - site_a.anchor.y) < 0.3 and vtag.visible,
			"the name tag hangs on the branch by the reel loop (%.2f m from it)" % tag_to_loop)
		check(_layout_fits({"text": (va.label as Label3D).text, "pixel_size": (va.label as Label3D).pixel_size}),
			"the hung tag's number fits its face")

	# 아직 물리기 전에 확인: 릴을 거두고 미끼를 돌려받는다.
	await _press_e(g)
	await steps(2)
	check(g.yoyo_log.count() == 0 and g.f.purse.left(Baits.LIVE) == 4, "an early check takes the reel back and returns the bait")
	check((g.yoyo._views[ia].twine as Node3D).visible and not (g.yoyo._views[ia].reel as Node3D).visible and str(g.yoyo.last_sound.get("kind")) == str(YoyoSounds.EMPTY), "the empty loop is back")
	check(not (g.yoyo._views[ia].line as MeshInstance3D).visible and g.yoyo._views[ia].get("fish") == null, "and the line and hook are stowed with the reel")

	# 다시 걸고 물리게 둔다.
	await _press_e(g)
	await steps(2)
	entry_a = g.yoyo_log.entry(str(site_a.key))
	check(not entry_a.is_empty() and not bool(entry_a.get("snap", true)), "the second hang is a fish that stays on: %s" % str(entry_a.get("species")))
	if entry_a.is_empty() or bool(entry_a.get("snap", false)):
		await _free_lake(g)
		return
	await steps(2)
	check(not g.yoyo._struck.has(str(site_a.key)), "nothing stirs before the bite time")
	var splashes := []
	var on_splash := func(at: Vector3, force: float) -> void:
		splashes.append([at, force])
	g.w.splashed.connect(on_splash)
	var bite: float = float(entry_a.bite_at)
	_set_minutes(g, bite + 0.5)
	await steps(5)
	check(str(g.yoyo.last_strike.get("key", "")) == str(site_a.key), "at the bite time the spring springs")
	check(str(g.yoyo.last_sound.get("kind")) == str(YoyoSounds.SPRING) and str(g.yoyo.last_sound.get("key")) == str(site_a.key), "the spring sound is made at that branch")
	check(g.yoyo._struck.has(str(site_a.key)), "the branch is marked struck")
	var view_a: Dictionary = g.yoyo._views[ia]
	var bend: float = float(view_a.get("bend", 0.0))
	var hang_bent: Node3D = view_a.hang
	var hang_local: Vector3 = view_a.hang_local
	check(bend > 0.04 and (view_a.bough as Node3D).transform.is_equal_approx(Transform3D.IDENTITY),
		"the bough bends through its tip shader, not by turning its pivot: %.3f rad" % bend)
	check(hang_bent.position.y < hang_local.y - 0.04,
		"the reel's hang point follows the bent tip down: %.3f m" % (hang_local.y - hang_bent.position.y))
	var mesh_bend := -1.0
	for one in view_a.meshes:
		var mi := one as MeshInstance3D
		if mi != null and mi.mesh != null:
			var mat := mi.get_surface_override_material(0) as ShaderMaterial
			if mat != null:
				mesh_bend = float(mat.get_shader_parameter("bend"))
	check(is_equal_approx(mesh_bend, bend), "the shader material receives the same bend angle: %.3f" % mesh_bend)
	check((view_a.player as AudioStreamPlayer3D).position.distance_to(site_a.anchor) < 0.6,
		"the 3D sound source stays on the bent branch")
	var found_splash := false
	for one in splashes:
		if Vector2(one[0].x - site_a.water.x, one[0].z - site_a.water.z).length() < 0.05 and float(one[1]) > 0.1:
			found_splash = true
	check(found_splash, "and a ring and splash go out where the line enters the water")
	var player: AudioStreamPlayer3D = g.yoyo._views[ia].player
	var bent_at: Vector3 = (view_a.node as Node3D).transform * hang_bent.position
	check(player.stream != null and player.stream == YoyoSounds.clip(YoyoSounds.SPRING) and player.position.distance_to(bent_at) < 0.01 and player.position.distance_to(site_a.anchor) < 0.6 and player.max_distance > 40.0 and player.unit_size > 1.0,
		"a 3D sound source rides the bending branch, so the ear hears distance and direction")
	var tag_after: Node3D = view_a.tag
	var want_tag_pos: Vector3 = YoyoBayou._bent_local(view_a.tag_local as Vector3, bend * float(view_a.tag_weight))
	check(float(view_a.tag_weight) > 0.2 and float(view_a.tag_weight) <= 1.0 and tag_after.position.distance_to(want_tag_pos) < 0.002,
		"the name tag moves with the same weighted CPU bend as the shader: weight %.3f" % float(view_a.tag_weight))
	check((hang_bent as Node3D).global_position.y >= YoyoBayou.MIN_HANG_Y - 0.002,
		"the bent hang never drops below 0.5 m above the water: %.3f m" % (hang_bent as Node3D).global_position.y)
	var fish_a = view_a.get("fish")
	check(fish_a != null and is_instance_valid(fish_a), "a hooked fish shows at the water surface")
	if fish_a != null:
		var fish3 := fish_a as Node3D
		var lip_world: Vector3 = fish3.global_transform * Vector3(0.47, 0.0, 0.0)
		var hook3: Node3D = view_a.hook
		var tip3: Node3D = view_a.hook_tip
		var tip_world: Vector3 = hook3.global_transform * tip3.position
		var swell_f: float = g.w.swell_at(lip_world.x, lip_world.z)
		check(lip_world.distance_to(tip_world) < 0.003,
			"the hook tip stays in the fish's mouth: %.4f m apart" % lip_world.distance_to(tip_world))
		check(lip_world.y <= swell_f + 0.06 and lip_world.y >= swell_f - 0.14 and absf(fish3.global_position.y - swell_f) < 0.3,
			"the fish fights at the surface instead of dangling in the air: mouth %.2f, surface %.2f" % [lip_world.y, swell_f])
		var line3: MeshInstance3D = view_a.line
		var h3: Vector3 = line3.global_transform.basis.y
		var l3a: Vector3 = line3.global_position + h3
		var l3b: Vector3 = line3.global_position - h3
		var exit3: Vector3 = (view_a.line_exit as Node3D).global_position
		var leader3: Vector3 = hook3.global_transform * (view_a.leader_in as Node3D).position
		check(line3.visible and minf(l3a.distance_to(exit3), l3b.distance_to(exit3)) < 0.01
			and minf(l3a.distance_to(leader3), l3b.distance_to(leader3)) < 0.01,
			"the line stays tied from line_exit to the hook's leader_in while the fish pulls")
	g.w.splashed.disconnect(on_splash)

	# 확인: 싸움 없이 기존 조과 결과 화면으로.
	await _press_e(g)
	await steps(1)
	check(g.yoyo_log.count() == 0 and not g.yoyo_log.has(str(site_a.key)), "checking brings the reel in")
	var tag_a: Dictionary = g.yoyo_log.tag(str(site_a.key))
	check(is_equal_approx(float(tag_a.get(str(entry_a.species), 0.0)), float(entry_a.cm)), "the tree's tag holds the fish and its length: %s" % str(tag_a))
	var label: Label3D = g.yoyo._views[ia].label
	check(label.text.contains(str(catalog[int(entry_a.row)].name)) and label.text.contains("%.1fcm" % float(entry_a.cm))
		and label.text.contains(str(g.yoyo_log.tag_number)),
		"the wooden tag reads the number and the fish: %s" % str(label.text).replace("\n", " / "))
	check(_layout_fits({"text": label.text, "pixel_size": label.pixel_size}),
		"after writing a fish the number, species and length still fit inside 100x43 mm")
	check(not (g.yoyo._views[ia].reel as Node3D).visible and (g.yoyo._views[ia].twine as Node3D).visible, "the empty twine loop is back on the branch")
	check(not (g.yoyo._views[ia].line as MeshInstance3D).visible and g.yoyo._views[ia].get("fish") == null,
		"the line, hook and hooked-fish model are cleared when the reel is taken in")
	check((g.yoyo._views[ia].bough as Node3D).visible and float(g.yoyo._views[ia].get("bend", 1.0)) == 0.0, "and the bough rests straight again")
	for i in 600:
		await process_frame
		if g.screen == "result":
			break
	check(g.screen == "result", "the short pull goes to the existing catch result screen: %s" % g.screen)
	check(not g.pending.is_empty() and int(g.pending.id) == int(entry_a.row) and is_equal_approx(float(g.pending.cm), snappedf(float(entry_a.cm), 0.1)), "with the same fish: %s" % str(g.pending))
	var landed_entry: Dictionary = g.f._landed_entry
	check(str(landed_entry.get("rig", "")) == "yoyo" and str(landed_entry.get("place", "")) == "cypress_bayou" and str(landed_entry.get("bait", "")) == Baits.LIVE,
		"the catch log entry says yoyo reel, cypress lake, live bait: %s" % str(landed_entry))
	check(str(landed_entry.get("spot", "")) == str(site_a.spot) and str(landed_entry.get("time", "")) == str(entry_a.period), "and the spot and hour it was taken at")
	check(preload("res://scripts/records/CatchLogView.gd").word("rig", "yoyo") == "요요 릴", "the log page names the yoyo reel")
	g.decide("bag")
	for i in 200:
		await process_frame
		if g.screen == "play":
			break
	await steps(2)
	check(g.screen == "play" and g.pending.is_empty(), "the keep finishes back at the water")
	var learned: Dictionary = g.f.catch_log.learned(str(entry_a.species))
	check("yoyo" in learned.get("rig", []) and "cypress_bayou" in learned.get("place", []), "the existing catch log keeps it: %s" % str(learned))
	# 이름표는 가까이 가면 보이고 멀면 숨는다.
	label = g.yoyo._views[ia].label
	check(label.visible, "the tag's writing shows while standing by the tree")
	_place(g, g.w.spawn().position)
	for i in 60:
		await physics_frame
		if not label.visible and not g.helm_keys.visible:
			break
	await process_frame
	check(not label.visible, "and hides when walked away from")
	check(not g.helm_keys.visible, "and no yoyo key guide panel appears when walking away")
	check(bool((g.yoyo._views[ia].lod1 as MeshInstance3D).visible) and not bool((g.yoyo._views[ia].lod0 as MeshInstance3D).visible),
		"walking far swaps the bough to its lighter l1 mesh")

	# 늦음: 물린 뒤 90 게임 분이 지나면 물고기가 빠지고 빈 바늘만 남는다.
	var ib := _pick_site(g, false, [ia])
	check(ib >= 0, "another tree for the late check")
	if ib >= 0:
		var site_b: Dictionary = g.yoyo.sites[ib]
		_place(g, site_b.stand)
		await steps(6)
		check(bool((g.yoyo._views[ib].lod0 as MeshInstance3D).visible) and not bool((g.yoyo._views[ib].lod1 as MeshInstance3D).visible),
			"standing at another tree swaps the bough back to its detailed l0 mesh")
		var bait_before: int = g.f.purse.left(Baits.LIVE)
		await _press_e(g)
		await steps(2)
		var entry_b: Dictionary = g.yoyo_log.entry(str(site_b.key))
		check(not entry_b.is_empty() and g.f.purse.left(Baits.LIVE) == bait_before - 1, "hangs on the second tree")
		if not entry_b.is_empty():
			_set_minutes(g, float(entry_b.bite_at) + 1.0)
			await steps(3)
			check(g.yoyo._struck.has(str(site_b.key)), "it is struck while still in time")
			_set_minutes(g, float(entry_b.bite_at) + 95.0)
			await steps(3)
			check(not g.yoyo._struck.has(str(site_b.key)), "after 95 minutes the pull is gone")
			await _press_e(g)
			await steps(2)
			check(g.screen == "play" and not g.yoyo_log.has(str(site_b.key)) and g.yoyo_log.count() == 0, "checking late leaves no fish and takes the bare hook in")
			check(g.yoyo_log.tag(str(site_b.key)).is_empty(), "and nothing new is written on that tree's tag")
			check(g.message.text.contains("빠졌"), "a short line says it got away: %s" % g.message.text)
			check((g.yoyo._views[ib].twine as Node3D).visible and not (g.yoyo._views[ib].reel as Node3D).visible, "the empty twine loop is back")
			check(not (g.yoyo._views[ib].line as MeshInstance3D).visible and g.yoyo._views[ib].get("fish") == null, "and the empty line and fish are cleared")

	# 맵을 떠났다 돌아오기: 걸어 둔 릴은 그대로 있고 지난 게임 시간만큼 셈한다.
	var ic := _pick_site(g, false, [ia, ib])
	check(ic >= 0, "a tree for leaving the lake")
	if ic >= 0:
		var site_c: Dictionary = g.yoyo.sites[ic]
		_place(g, site_c.stand)
		await steps(6)
		await _press_e(g)
		await steps(2)
		var entry_c: Dictionary = g.yoyo_log.entry(str(site_c.key))
		check(not entry_c.is_empty(), "hung at the tree before leaving")
		check(g.travel("sanbit_reservoir"), "leaves for another lake")
		await steps(2)
		check(g.yoyo == null and g.w.get_node_or_null("YoyoBayou") == null, "no yoyo places on another map")
		check(g.yoyo_log.has(str(site_c.key)), "the hung reel stays in the log while away")
		_set_minutes(g, float(entry_c.bite_at) + 0.6)
		await steps(2)
		check(_travel_to_bayou(g), "comes back to the bayou")
		await steps(4)
		check(g.yoyo != null, "the yoyo places are back")
		check(g.yoyo._struck.has(str(site_c.key)) and g.yoyo.last_strike.is_empty(), "the reel that bit while away is found bitten, with no new sound on arrival")
		var bend_back: float = float(g.yoyo._views[ic].get("bend", 0.0))
		check(bend_back > 0.05, "its bough still bends through the shader: %.3f rad" % bend_back)
		_place(g, site_c.stand)
		await steps(5)
		await _press_e(g)
		await steps(1)
		check(g.yoyo_log.count() == 0, "checking it after the return lands it")
		for i in 600:
			await process_frame
			if g.screen == "result":
				break
		check(g.screen == "result", "with the result screen after the return")
		if g.screen == "result":
			g.decide("release")
			for i in 200:
				await process_frame
				if g.screen == "play":
					break
		await steps(3)
	# 늦게 돌아오면 빠진 뒤다.
	var id := _pick_site(g, false, [ia, ib, ic])
	if id >= 0 and g.yoyo != null:
		var site_d: Dictionary = g.yoyo.sites[id]
		_place(g, site_d.stand)
		await steps(6)
		await _press_e(g)
		await steps(2)
		var entry_d: Dictionary = g.yoyo_log.entry(str(site_d.key))
		if not entry_d.is_empty() and g.travel("sanbit_reservoir"):
			await steps(2)
			_set_minutes(g, float(entry_d.bite_at) + 95.0)
			await steps(2)
			check(_travel_to_bayou(g), "returns after too long")
			await steps(4)
			check(g.yoyo != null and g.yoyo_log.has(str(site_d.key)), "the reel is still hung where it was")
			check(not g.yoyo._struck.has(str(site_d.key)), "the fish is already gone")
			_place(g, site_d.stand)
			await steps(5)
			await _press_e(g)
			await steps(2)
			check(not g.yoyo_log.has(str(site_d.key)) and g.yoyo_log.tag(str(site_d.key)).is_empty() and g.screen == "play", "checking after the return finds it empty and writes no tag")

	# 24시간(게임)이 지난 미끼: 없어지고 확인하면 빈 바늘만 걷힌다.
	var ie := _pick_site(g, false, [ia, ib, ic, id])
	check(ie >= 0, "a tree for the 24-hour bait check")
	if ie >= 0:
		var site_e: Dictionary = g.yoyo.sites[ie]
		_place(g, site_e.stand)
		await steps(6)
		g.f.purse.bait[Baits.LIVE] = 2
		await _press_e(g)
		await steps(2)
		var entry_e: Dictionary = g.yoyo_log.entry(str(site_e.key))
		check(not entry_e.is_empty() and g.f.purse.left(Baits.LIVE) == 1, "hangs with a live bait on the tree")
		if not entry_e.is_empty():
			_set_minutes(g, float(entry_e.hung_at) + Yoyo.BAIT_LIFE + 0.5)
			await steps(4)
			check(not g.yoyo._struck.has(str(site_e.key)), "after 24 hours the bait is gone and nothing pulls")
			check(g.yoyo._views[ie].get("fish") == null and (g.yoyo._views[ie].line as MeshInstance3D).visible,
				"no fish shows on the eaten site, just the bare line and hook")
			check(g.yoyo_log.has(str(site_e.key)), "the bare reel stays in the log until the angler checks it")
			await _press_e(g)
			await steps(2)
			check(g.screen == "play" and g.pending.is_empty() and not g.yoyo_log.has(str(site_e.key)), "checking takes the reel in with no fish")
			check(g.yoyo_log.tag(str(site_e.key)).is_empty(), "and writes nothing on the tag")
			check(g.f.purse.left(Baits.LIVE) == 1, "the eaten bait is not returned: %d" % g.f.purse.left(Baits.LIVE))
			check(g.message.text.contains("미끼") and g.message.text.contains("24"), "a short line says the bait is gone: %s" % g.message.text)
			check((g.yoyo._views[ie].twine as Node3D).visible and not (g.yoyo._views[ie].reel as Node3D).visible, "the empty twine loop is back")
	await _free_lake(g)

	# 껐다 켜기와 때 바꾸기.
	await clock_case()

	# 줄 끊김: 미리 적어 둔 큰 앨리게이터가아.
	await snap_case()


## 게임 시각은 켤 때마다 정해진 때로 돌아가고, 때를 고르면 앞뒤로 뛴다. 걸어 둔
## 릴의 기다림은 어느 쪽에도 흔들리지 않는다.
func clock_case() -> void:
	var g = await _new_lake("clock")
	check(_travel_to_bayou(g), "travel to the bayou for the clock check")
	await steps(3)
	var i := _pick_site(g, false)
	check(i >= 0, "a tree for the clock check")
	if i < 0:
		await _free_lake(g)
		return
	var key_i := str(g.yoyo.sites[i].key)
	g.f.purse.bait[Baits.LIVE] = 2
	_place(g, g.yoyo.sites[i].stand)
	await steps(6)
	await _press_e(g)
	await steps(2)
	var one: Dictionary = g.yoyo_log.entry(key_i)
	check(not one.is_empty() and str(one.period) in [GameClock.DUSK, GameClock.NIGHT], "a reel hung at dusk is bitten at dusk or night: %s" % str(one.get("period")))
	if one.is_empty():
		await _free_lake(g)
		return
	# 저녁에서 밤, 새벽, 낮으로: 시각은 앞으로도 뒤로도 뛴다.
	var ran: float = g.yoyo_log.clock
	for step in [1, 1, 1, -1, -1]:
		check(g.choose_outing(step), "another part of the day is chosen at rest")
	check(is_equal_approx(g.yoyo_log.clock, ran) and Yoyo.outcome(one, g.yoyo_log.clock) == "wait", "choosing the part of the day moves no hung reel on or back")
	# 플레이한 시간만 간다.
	var before: float = g.yoyo_log.clock
	g._tick_conditions(10.0)
	check(is_equal_approx(g.yoyo_log.clock - before, 10.0 * GameClock.RATE), "ten seconds of play are two game minutes for the reel: %.3f" % (g.yoyo_log.clock - before))
	g._tick_conditions(40.0)
	check(is_equal_approx(float(YoyoLog._read(g.yoyo_log.path).get("clock", -1.0)), g.yoyo_log.clock), "the reel's clock is written as it runs, in case the game stops")
	# 끄고 다시 켠다: 기본 시각(09:00)에서 시작해도 남은 만큼만 더 기다린다.
	g._tick_conditions(5.0)
	var left: float = float(one.bite_at) - g.yoyo_log.clock
	await _free_lake(g)
	g = await _new_lake("clock")
	g.clock.set_minute(GameClock.START)
	check(g.yoyo_log.has(key_i) and absf(float(g.yoyo_log.entry(key_i).bite_at) - g.yoyo_log.clock - left) < .1, "after a restart the same wait is left: %.2f and %.2f game minutes" % [float(g.yoyo_log.entry(key_i).get("bite_at", INF)) - g.yoyo_log.clock, left])
	check(_travel_to_bayou(g), "back to the bayou after the restart")
	await steps(3)
	check(not g.yoyo._struck.has(key_i), "the reel still waits")
	_set_minutes(g, float(one.bite_at) + .2)
	await steps(4)
	check(g.yoyo._struck.has(key_i), "and is bitten when the rest has passed")
	await _free_lake(g)


func snap_case() -> void:
	var dir := folder.path_join("snap")
	DirAccess.make_dir_recursive_absolute(dir)
	var journal := dir.path_join("journal.json")
	var log_path := YoyoLog.path_for(journal)
	var ia := 2
	var site: Dictionary = sites[ia]
	var gar_row := _row_of("alligator_gar")
	check(gar_row >= 0, "the bayou has its alligator gar")
	var seeded := {"version": 1, "clock": 1070.0, "hung": {
		str(site.key): {"row": gar_row, "species": "alligator_gar", "cm": 100.0, "seed": 11,
			"hung_at": 1070.0, "bite_at": 1090.0, "period": "dusk", "snap": true, "spot": str(site.spot)}},
		"tags": {}}
	_write_file(log_path, JSON.stringify(seeded, "", true, true))
	var g = await _new_lake("snap")
	check(g.yoyo == null, "no yoyo places before reaching the bayou")
	check(_travel_to_bayou(g), "travel to the bayou with a big gar already hung")
	await steps(3)
	var idx := -1
	if g.yoyo != null:
		for i in g.yoyo.sites.size():
			if str(g.yoyo.sites[i].key) == str(site.key):
				idx = i
	check(idx >= 0 and g.yoyo_log.has(str(site.key)) and g.yoyo_log.count() == 1, "the seeded reel is there")
	if idx >= 0:
		check((g.yoyo._views[idx].reel as Node3D).visible and not (g.yoyo._views[idx].twine as Node3D).visible, "its reel shows on the branch")
		check(not g.yoyo._struck.has(str(site.key)), "it has not stirred before its bite time")
		_set_minutes(g, 1090.5)
		await steps(4)
		check(g.yoyo._struck.has(str(site.key)) and bool(g.yoyo.last_strike.get("snap", false)), "the gar takes it and the spring springs")
		check(g.yoyo._views[idx].get("fish") != null and (g.yoyo._views[idx].line as MeshInstance3D).visible,
			"the big gar shows on the line before it breaks free")
		_place(g, site.stand)
		await steps(5)
		var bait_had: int = g.f.purse.left(Baits.LIVE)
		var tags_before: Dictionary = g.yoyo_log.tags.duplicate(true)
		await _press_e(g)
		await steps(2)
		check(g.screen == "play" and g.pending.is_empty(), "a big gar gives no catch card")
		check(not g.yoyo_log.has(str(site.key)) and g.yoyo_log.count() == 0, "the line is gone and the reel comes off the tree")
		check(str(g.yoyo.last_sound.get("kind")) == str(YoyoSounds.SNAP), "the line snaps with its own sharp sound")
		check(g.message.text.contains("가아"), "a short line says the gar broke the line: %s" % g.message.text)
		check(str(g.yoyo_log.tags) == str(tags_before) and g.yoyo_log.tag(str(site.key)).is_empty(), "no tag is written for it")
		check(g.f.purse.left(Baits.LIVE) == bait_had, "and no bait comes back")
		check((g.yoyo._views[idx].twine as Node3D).visible and not (g.yoyo._views[idx].reel as Node3D).visible, "the empty twine loop is back")
		check(not (g.yoyo._views[idx].line as MeshInstance3D).visible and g.yoyo._views[idx].get("fish") == null, "the broken line and gar model are cleared")
	await _free_lake(g)
