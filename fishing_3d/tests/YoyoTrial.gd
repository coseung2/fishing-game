extends SceneTree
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


func _fixture(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind
	if kind == "reel":
		for part in ["body", "spool", "trigger", "loop", "hook"]:
			var child := Node3D.new()
			child.name = part
			root.add_child(child)
	elif kind == "twine":
		var loop := Node3D.new()
		loop.name = "loop"
		root.add_child(loop)
	return root


func _use_fixtures(on: bool) -> void:
	YoyoBayou.model_override = {}
	if on:
		YoyoBayou.model_override = {"reel": _fixture("reel"), "tag": _fixture("tag"), "twine": _fixture("twine")}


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


func _set_minutes(g, minute_abs: float) -> void:
	g._midnights = int(floor(minute_abs / GameClock.MINUTES_PER_DAY))
	g.clock.set_minute(fposmod(minute_abs, GameClock.MINUTES_PER_DAY))
	g._sync_bite_conditions()


func _place(g, at: Vector3) -> void:
	g.p.position = Vector3(at.x, at.y + 0.04, at.z)
	g.p.velocity = Vector3.ZERO
	g.p.clear_walk_recovery()


func _press_e(g) -> void:
	await key(KEY_E)


## 주어진 시각(게임 분)에 걸었을 때 줄이 끊기지 않는 자리 하나.
func _pick_site(g, want_snap: bool, taken: Array = []) -> int:
	var now: float = g.game_minutes()
	for i in sites.size():
		if i in taken:
			continue
		var good := true
		for delta in [0.0, 0.1, 0.2, 0.3, 0.4]:
			var roll := Yoyo.roll(str(sites[i].key), str(sites[i].spot), snappedf(now + delta, 0.1), catalog, weights)
			if roll.is_empty() or bool(roll.snap) != want_snap:
				good = false
				break
		if good:
			return i
	return -1


func run() -> void:
	YoyoBayou.model_override = {}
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
	YoyoBayou.model_override = {}
	YoyoBayou._sites_cache = {}
	YoyoBayou._cell_cache = {}
	_remove_tree(folder)
	print("YOYO_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


# --- 규칙 -----------------------------------------------------------------------

func rules() -> void:
	check(Yoyo.PLACE == "cypress_bayou" and Yoyo.MAX_HUNG == 6 and is_equal_approx(Yoyo.LATE_AFTER, 90.0), "place, six reels, 90 game minutes late")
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

	# 물고기 하나는 자리와 걸은 시각으로 정해진다: 같은 값이면 늘 같다.
	var a := Yoyo.roll("-1:1", "edge", 1000.0, catalog, weights)
	var b := Yoyo.roll("-1:1", "edge", 1000.0, catalog, weights)
	check(not a.is_empty() and str(a) == str(b), "same spot and time roll the same fish")
	var differ := 0
	for k in 6:
		var other := Yoyo.roll("%d:1" % (k + 1), "edge", 1000.0, catalog, weights)
		if not other.is_empty() and str(other) != str(a):
			differ += 1
	check(differ >= 4, "another tree rolls another fish: %d of 6 differ" % differ)
	check(a.keys().has("row") and a.keys().has("species") and a.keys().has("cm") and a.keys().has("seed")
		and a.keys().has("hung_at") and a.keys().has("bite_at") and a.keys().has("snap") and a.keys().has("spot"), "an entry carries all it needs: %s" % str(a.keys()))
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
	check(Yoyo.outcome(snap_entry, float(a.bite_at) + 1.0) == "snap" and Yoyo.outcome(snap_entry, float(a.bite_at) + 90.0) == "late", "a big gar snaps inside the window and is gone after it")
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
	var text: String = Yoyo.tag_text(best)
	check(text.contains("채널메기") and text.contains("41.5cm"), "as the kind's name and length: %s" % text)
	check(Yoyo.tag_text({}).is_empty(), "an empty tag says nothing")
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
	var now := 1000.0
	var e1 := log.hang("a:1", "edge", now, catalog, weights)
	check(not e1.is_empty() and log.count() == 1 and FileAccess.file_exists(path), "hanging writes the log")
	check(FileAccess.get_file_as_string(journal) == other, "the save beside it is not touched")
	var second := YoyoLog.new(path)
	check(not second.locked and second.count() == 1 and second.entry("a:1").species == e1.species and is_equal_approx(float(second.entry("a:1").cm), float(e1.cm)), "a reopened log reads the hung reel back")
	check(log.hang("a:1", "edge", now, catalog, weights).is_empty(), "one tree holds one reel")
	var e2 := log.hang("b:2", "shallows", now, catalog, weights)
	check(not e2.is_empty() and log.count() == 2 and FileAccess.file_exists(path + ".bak"), "the earlier log is kept as .bak")
	check(not YoyoLog._read(path + ".bak").is_empty() and YoyoLog._read(path + ".bak").hung.size() == 1, "the backup holds the earlier state")
	# 이르게 확인: 미끼는 돌아오고 이름표는 그대로.
	var early := log.check("a:1", float(e1.bite_at) - 10.0)
	check(not early.is_empty() and early.outcome == "wait" and log.count() == 1 and not log.has("a:1") and log.tag("a:1").is_empty(), "an early check takes the reel with no tag")
	# 물린 뒤 확인: 이름표에 쌓이고 릴은 빠진다.
	var done := log.check("b:2", float(e2.bite_at) + 1.0)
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
	check(hurt.locked and hurt.count() == 0 and hurt.hang("z:9", "edge", 3000.0, catalog, weights).is_empty() and hurt.check("b:2", 3000.0).is_empty(), "both hurt locks the log and refuses changes")
	check(FileAccess.get_file_as_string(path) == bad and FileAccess.get_file_as_string(path + ".bak") == bad, "and leaves both files alone")
	# 없는 원본에 좋은 .bak은 되살아난다.
	var missing := dir.path_join("missing.yoyo-v1.json")
	_write_file(missing + ".bak", JSON.stringify({"version": 1, "hung": {}, "tags": {"a:1": {"bluegill": 17.2}}}, "", true, true))
	var revived := YoyoLog.new(missing)
	check(not revived.locked and FileAccess.file_exists(missing) and is_equal_approx(float(revived.tag("a:1").get("bluegill", 0.0)), 17.2), "a missing log is restored from its backup")
	# 잘못된 내용(음수 길이, 다른 판)은 깨진 파일이다.
	_write_file(missing, JSON.stringify({"version": 1, "hung": {}, "tags": {"a:1": {"bluegill": -1.0}}}, "", true, true))
	_write_file(missing + ".bak", JSON.stringify({"version": 1, "hung": {}, "tags": {}}, "", true, true))
	var repaired := YoyoLog.new(missing)
	check(not repaired.locked and repaired.tag("a:1").is_empty() and FileAccess.get_file_as_string(missing) == FileAccess.get_file_as_string(missing + ".bak"), "a bad record falls back to the backup")
	_write_file(missing, '{"version":2,"hung":{},"tags":{}}')
	_write_file(missing + ".bak", '{"version":2,"hung":{},"tags":{}}')
	check(YoyoLog.new(missing).locked, "another version is not read and locks")


# --- 지도에서 찾은 자리와 Walker --------------------------------------------------

func map_and_sites() -> void:
	var map: Node3D = MapCatalog.create("cypress_bayou")
	root.add_child(map)
	await process_frame
	check(map._trunks.size() == GOLDEN_TRUNKS and map._construction_rng.state == GOLDEN_RNG_STATE,
		"building the bayou still consumes the same random numbers: %d trunks, state %d" % [map._trunks.size(), map._construction_rng.state])
	check(YoyoBayou._trunks_hash(map._trunks) == GOLDEN_TRUNK_HASH, "and the same trees stand where they stood")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	var before := []
	for i in 5:
		before.append(rng.randf())
	var state_before: int = map._construction_rng.state
	sites = YoyoBayou.find_sites(map)
	check(sites.size() >= 10 and sites.size() <= 14, "the rule finds 10-14 places: %d" % sites.size())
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
	for i in sites.size():
		var site: Dictionary = sites[i]
		keys[site.key] = true
		labels[site.spot] = int(labels.get(site.spot, 0)) + 1
		var anchor: Vector3 = site.anchor
		var stand: Vector3 = site.stand
		var water: Vector3 = site.water
		check(map.height(water.x, water.z) <= -0.1 and map.height(water.x, water.z) >= -2.8, "%s is over water (%.2f m)" % [site.key, -map.height(water.x, water.z)])
		check(Spots.SPOTS.has(site.spot), "%s has an existing spot kind: %s" % [site.key, site.spot])
		check(map.shore(stand.x, stand.z) >= 0.2 and stand.y >= 0.0 and Vector2(stand.x, stand.z).length() <= map.walk_radius - 1.0, "%s has a footing on walkable ground" % site.key)
		check(anchor.y > stand.y + 1.2 and anchor.y < 4.0, "%s is a low branch" % site.key)
		check(site.tag.distance_to(anchor) < 1.5 and site.tag.y < anchor.y, "%s has its name tag by the branch" % site.key)
		if i > 0:
			if float(site.ang) < float(sites[i - 1].ang):
				sorted = false
	check(keys.size() == sites.size(), "each place has its own tree key")
	check(sorted, "places are kept in order round the lake")
	check(labels.has("edge") or labels.has("shallows"), "water is named by the existing depth and shade rule: %s" % str(labels))
	# 고른 자리들 사이의 각도 간격: 걸어 닿는 기슭에서는 12~45도로 고르게, 못 가는
	# 북쪽 물길이 끼어 있는 한 칸만 크다.
	var gaps := []
	var largest := 0.0
	for i in sites.size():
		var a := float(sites[i].ang)
		var b := float(sites[(i + 1) % sites.size()].ang)
		var gap := rad_to_deg(YoyoBayou._angdist(a, b))
		gaps.append(gap)
		largest = maxf(largest, gap)
	var small_ok := true
	for gap: float in gaps:
		if not is_equal_approx(gap, largest) and (gap < MIN_GAP_DEG - 0.01 or gap > 46.0):
			small_ok = false
	check(small_ok and largest > 90.0, "places are spread evenly along the reachable shore: %s" % str(gaps))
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
	_use_fixtures(false)
	check(not YoyoBayou.models_ready(), "with no model files the feature is off")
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
	_use_fixtures(true)
	check(YoyoBayou.models_ready(), "with the model files the feature comes on")
	var g = await _new_lake("scene")
	check(g.yoyo_log.path == folder.path_join("scene").path_join("journal.yoyo-v1.json"), "the lake keeps its own yoyo log beside the save")
	check(g.travel("cypress_bayou"), "travel to the cypress lake")
	await steps(2)
	check(g.yoyo != null and g.yoyo.sites.size() == sites.size(), "the bayou builds the yoyo places: %d" % (g.yoyo.sites.size() if g.yoyo != null else -1))
	for i in g.yoyo.sites.size():
		var view: Dictionary = g.yoyo._views[i]
		check((view.twine as Node3D).visible and not (view.reel as Node3D).visible, "an empty branch shows the twine loop, not a reel (%d)" % i)
		check((view.tag as Node3D) != null and (view.label as Label3D) != null and (view.label as Label3D).text.is_empty() and not (view.label as Label3D).visible, "and a bare wooden tag (%d)" % i)
	g.f.purse.bait[Baits.LIVE] = 4
	check(g.f.has_bait(Baits.LIVE), "the bag has live bait for hanging")

	var ia := _pick_site(g, false)
	check(ia >= 0, "one tree that will not snap the line")
	var site_a: Dictionary = g.yoyo.sites[ia]
	_place(g, site_a.stand)
	await steps(6)
	check(g.yoyo.offers(g.p.global_position), "standing by the branch, the spot offers E")
	var spec: Array = g._helm_key_spec()
	check(spec.size() == 1 and spec[0].size() == 1 and str(spec[0][0][0]) == "E", "only the short [ E ] keycap is shown, no words: %s" % str(spec))
	await process_frame
	await process_frame
	check(g.helm_keys.visible, "the existing [ E ] keycap panel is up beside the branch")
	await _press_e(g)
	await steps(2)
	var entry_a: Dictionary = g.yoyo_log.entry(str(site_a.key))
	check(not entry_a.is_empty() and g.yoyo_log.count() == 1, "E hangs a reel on the empty branch")
	check(g.f.purse.left(Baits.LIVE) == 3, "hanging spends one live bait: %d" % g.f.purse.left(Baits.LIVE))
	check(FileAccess.file_exists(g.yoyo_log.path) and YoyoLog._read(g.yoyo_log.path).hung.has(str(site_a.key)), "and it is written beside the save at once")
	check(not (g.yoyo._views[ia].twine as Node3D).visible and (g.yoyo._views[ia].reel as Node3D).visible, "the twine loop is replaced by the reel")
	check(str(g.yoyo.last_sound.get("kind")) == str(YoyoSounds.SET), "the hook and spring click as it goes on")
	check(entry_a.get("spot") == site_a.spot and int(entry_a.hung_at) >= 1070, "the entry keeps the place and the game minute: %s" % str(entry_a))

	# 아직 물리기 전에 확인: 릴을 거두고 미끼를 돌려받는다.
	await _press_e(g)
	await steps(2)
	check(g.yoyo_log.count() == 0 and g.f.purse.left(Baits.LIVE) == 4, "an early check takes the reel back and returns the bait")
	check((g.yoyo._views[ia].twine as Node3D).visible and not (g.yoyo._views[ia].reel as Node3D).visible and str(g.yoyo.last_sound.get("kind")) == str(YoyoSounds.EMPTY), "the empty loop is back")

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
	var bend: float = (g.yoyo._views[ia].bough as Node3D).transform.basis.get_rotation_quaternion().get_angle()
	check(bend > 0.04, "the branch bends down: %.3f rad" % bend)
	var found_splash := false
	for one in splashes:
		if Vector2(one[0].x - site_a.water.x, one[0].z - site_a.water.z).length() < 0.05 and float(one[1]) > 0.1:
			found_splash = true
	check(found_splash, "and a ring and splash go out where the line enters the water")
	var player: AudioStreamPlayer3D = g.yoyo._views[ia].player
	check(player.stream != null and player.stream == YoyoSounds.clip(YoyoSounds.SPRING) and player.position.distance_to(site_a.anchor) < 0.01 and player.max_distance > 40.0 and player.unit_size > 1.0,
		"a 3D sound source sits on the branch, so the ear hears distance and direction")
	g.w.splashed.disconnect(on_splash)

	# 확인: 싸움 없이 기존 조과 결과 화면으로.
	await _press_e(g)
	await steps(1)
	check(g.yoyo_log.count() == 0 and not g.yoyo_log.has(str(site_a.key)), "checking brings the reel in")
	var tag_a: Dictionary = g.yoyo_log.tag(str(site_a.key))
	check(is_equal_approx(float(tag_a.get(str(entry_a.species), 0.0)), float(entry_a.cm)), "the tree's tag holds the fish and its length: %s" % str(tag_a))
	var label: Label3D = g.yoyo._views[ia].label
	check(label.text.contains(str(catalog[int(entry_a.row)].name)) and label.text.contains("%.1fcm" % float(entry_a.cm)), "the wooden tag reads it: %s" % label.text)
	check(not (g.yoyo._views[ia].reel as Node3D).visible and (g.yoyo._views[ia].twine as Node3D).visible, "the empty twine loop is back on the branch")
	for i in 600:
		await process_frame
		if g.screen == "result":
			break
	check(g.screen == "result", "the short pull goes to the existing catch result screen: %s" % g.screen)
	check(not g.pending.is_empty() and int(g.pending.id) == int(entry_a.row) and is_equal_approx(float(g.pending.cm), snappedf(float(entry_a.cm), 0.1)), "with the same fish: %s" % str(g.pending))
	var landed_entry: Dictionary = g.f._landed_entry
	check(str(landed_entry.get("rig", "")) == "yoyo" and str(landed_entry.get("place", "")) == "cypress_bayou" and str(landed_entry.get("bait", "")) == Baits.LIVE,
		"the catch log entry says yoyo reel, cypress lake, live bait: %s" % str(landed_entry))
	check(str(landed_entry.get("spot", "")) == str(site_a.spot) and str(landed_entry.get("time", "")) == GameClock.period_at(bite), "and the spot and hour it was taken at")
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
	await steps(3)
	await process_frame
	check(not label.visible, "and hides when walked away from")
	check(not g.helm_keys.visible, "nor does the yoyo [ E ] keycap stay when far from the branch")

	# 늦음: 물린 뒤 90 게임 분이 지나면 물고기가 빠지고 빈 바늘만 남는다.
	var ib := _pick_site(g, false, [ia])
	check(ib >= 0, "another tree for the late check")
	if ib >= 0:
		var site_b: Dictionary = g.yoyo.sites[ib]
		_place(g, site_b.stand)
		await steps(6)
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
		check(g.travel("cypress_bayou"), "comes back to the bayou")
		await steps(4)
		check(g.yoyo != null, "the yoyo places are back")
		check(g.yoyo._struck.has(str(site_c.key)) and g.yoyo.last_strike.is_empty(), "the reel that bit while away is found bitten, with no new sound on arrival")
		var bend_back: float = (g.yoyo._views[ic].bough as Node3D).transform.basis.get_rotation_quaternion().get_angle()
		check(bend_back > 0.05, "its branch still bends: %.3f rad" % bend_back)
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
			check(g.travel("cypress_bayou"), "returns after too long")
			await steps(4)
			check(g.yoyo != null and g.yoyo_log.has(str(site_d.key)), "the reel is still hung where it was")
			check(not g.yoyo._struck.has(str(site_d.key)), "the fish is already gone")
			_place(g, site_d.stand)
			await steps(5)
			await _press_e(g)
			await steps(2)
			check(not g.yoyo_log.has(str(site_d.key)) and g.yoyo_log.tag(str(site_d.key)).is_empty() and g.screen == "play", "checking after the return finds it empty and writes no tag")
	await _free_lake(g)

	# 줄 끊김: 미리 적어 둔 큰 앨리게이터가아.
	await snap_case()


func snap_case() -> void:
	var dir := folder.path_join("snap")
	DirAccess.make_dir_recursive_absolute(dir)
	var journal := dir.path_join("journal.json")
	var log_path := YoyoLog.path_for(journal)
	var ia := 2
	var site: Dictionary = sites[ia]
	var gar_row := _row_of("alligator_gar")
	check(gar_row >= 0, "the bayou has its alligator gar")
	var seeded := {"version": 1, "hung": {
		str(site.key): {"row": gar_row, "species": "alligator_gar", "cm": 100.0, "seed": 11,
			"hung_at": 1070.0, "bite_at": 1090.0, "snap": true, "spot": str(site.spot)}},
		"tags": {}}
	_write_file(log_path, JSON.stringify(seeded, "", true, true))
	var g = await _new_lake("snap")
	check(g.yoyo == null, "no yoyo places before reaching the bayou")
	check(g.travel("cypress_bayou"), "travel to the bayou with a big gar already hung")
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
	await _free_lake(g)
