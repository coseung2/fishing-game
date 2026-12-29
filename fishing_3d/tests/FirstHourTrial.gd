extends SceneTree
## CI: (?m)^FirstHourTrial: [1-9]\d* checks, 0 failures$

const Lake := preload("res://Lake.tscn")
const Maps := preload("res://maps/MapCatalog.gd")
const Position := preload("res://scripts/save/FishingPosition.gd")
const LakePurse := preload("res://scripts/shop/Purse.gd")
const Land := preload("res://tests/Land.gd")
const DT := 1.0 / 60.0

# 엔진이 경고로만 알리는 잘못된 접근도 실패로 센다.
class Diagnostics extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, _type: int,
			_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1

var checks := 0
var failures := 0
var lake
var folder := "user://first-hour-" + Crypto.new().generate_random_bytes(12).hex_encode()


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRST_HOUR_FAIL: ", detail)
	return ok


func open_game(profile: String) -> void:
	lake = Lake.instantiate()
	lake.save_path = profile.path_join("catch.json")
	lake.aquarium_save_path = profile.path_join("decor.json")
	lake._shop_profile_dir = profile
	lake.persist_position = true
	lake.calendar_day = func() -> int: return 20500
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	lake.start_from_title()
	check(lake.screen == "play" and lake.f.phase == "idle", profile + " 플레이 시작")


func close_game() -> void:
	lake.free()
	await process_frame
	await process_frame


func catch_one(species: int, choice: String) -> bool:
	var f = lake.f
	var before: int = lake.catch_view().size()
	seed(301 + before)
	f._odd_dice.seed = 411
	f.tug_seed = 215
	if not f.bail_open: f.toggle_bail()
	f.click(true, lake.p, lake.w)
	f.tick(.7, lake.p)
	f.click(false, lake.p, lake.w)
	if not check(f.phase == "flight", "캐스팅 " + lake.map_id): return false
	for step in 1800:
		if f.phase not in ["flight", "wait"]: break
		if f.phase == "wait" and f.timer < -.1: Land.bite_soon(f)
		f.tick(DT, lake.p)
	if not check(f.phase == "bite", "입질 " + f.phase): return false
	# CatchTrial과 같이 어종과 크기를 정하고 실제 챔질과 겨루기를 거친다.
	f.index = species
	if f.bail_open: f.toggle_bail()
	Land.strike_ready(f)
	f.click(true, lake.p, lake.w)
	if not check(f.phase == "fight", "챔질 " + f.phase): return false
	f.hooked_cm = {5: 28, 0: 8, 74: 15}[species]
	f.appearance_seed = 710 + before
	var easing := 0
	for step in 6000:
		if f.phase != "fight": break
		if easing > 0:
			easing -= 1
			if easing == 0: f.click(true, lake.p, lake.w)
		elif f.state.tension > 84.0:
			f.click(false, lake.p, lake.w)
			easing = 30
		lake._physics_process(DT)
	if not check(f.phase == "land", "겨루기 종료 %s %s" % [f.phase, f.state]): return false
	Land.finish(f, lake.p, lake.w)
	if not check(lake.screen == "lift", "끌어올리기"): return false
	lake.landing._process(2.1)
	if not check(lake.screen == "result" and lake.card.visible and lake.pending.id == species,
			"잡은 물고기 카드"): return false
	lake.decide(choice)
	if choice == "release":
		check(lake.screen == "release", "놓아주기 연출")
		lake.landing._process(1.2)
	return check(lake.screen == "play" and lake.catch_view().size() == before + 1
		and lake.catch_view().back().place == choice, choice + " 기록")


func shop() -> void:
	lake._stand({"position": Vector3(3.5, .72, 42), "yaw": -PI / 2})
	for step in 20:
		await physics_frame
		lake.p.step(DT, true)
	lake._open_shop()
	if not check(lake.screen == "shop", "매점 입장"): return
	var purse = lake.f.purse
	lake.station_shop.show_tab(&"sell")
	await process_frame
	var sales = lake.station_shop._sales
	var quote: int = purse.sale_total(lake.f.catalog)
	var balance: int = purse.points
	if not check(sales.is_visible_in_tree() and not sales._all.disabled and quote > 0, "어망 판매 가능"): return
	sales._all.pressed.emit()
	await process_frame
	check(purse.keepnet.is_empty() and purse.points == balance + quote, "판매 대금 정산")
	check(lake.catch_view().size() == 2, "판매 후 어획 이력 유지")
	lake.station_shop.show_tab(&"goods")
	await process_frame
	await process_frame
	var button: Button = lake.station_shop.shelf._rows["paste"].buy
	var money: int = purse.points
	if check(button.is_visible_in_tree() and not button.disabled, "떡밥 구매 가능"):
		button.pressed.emit()
		check(purse.points == money - 15 and purse.left("paste") == 10, "떡밥 한 봉지 결제")
	lake._leave_shop()


func inventory() -> Dictionary:
	lake.menu("book")
	var counts: Dictionary = lake.fish_book._counts.duplicate()
	lake.menu("play")
	# JSON은 정수도 실수로 읽으므로 모든 필드를 같은 저장 표현으로 비교한다.
	var records: Array = JSON.parse_string(JSON.stringify(lake.catch_view(), "", true, true))
	var bag := records.filter(func(row): return row.place == "bag")
	return {"돈": lake.f.purse.points, "미끼": lake.f.purse.bait.duplicate(),
		"어망": lake.f.purse.keepnet.duplicate(true), "가방": bag, "도감": counts, "전체 기록": records}


func exercise() -> void:
	await open_game(folder)
	check(lake.map_id == Maps.DEFAULT and lake.catch_view().is_empty()
		and lake.f.purse.points == 0, "빈 폴더에서 첫 출조")
	if not catch_one(5, "bag"): return
	check(lake.f.purse.keepnet.size() == 1 and lake.f.purse.keepnet[0].id == 5, "어망에 붕어 한 마리")
	if not catch_one(0, "release"): return
	check(lake.f.purse.keepnet.size() == 1, "방생한 물고기는 어망에서 제외")
	await shop()
	if not check(lake.travel("mist_valley"), "물안개 계곡 이동"): return
	await physics_frame
	if not catch_one(74, "bag"): return
	check(lake.f.purse.keepnet.size() == 1 and lake.f.purse.keepnet[0].id == 74, "판매 후 새 어획만 어망에 남음")
	var expected := inventory()
	check(expected["도감"] == {5: 1, 0: 1, 74: 1}, "방생과 확장 어종도 도감에 등록")
	check(lake.records.size() == 2 and lake.ext_records.size() == 1, "기본·확장 기록")
	var position: Vector3 = lake.p.position
	var position_path := Position.path_for(lake.save_path)
	check(FileAccess.file_exists(position_path), "어획 결정과 함께 위치 저장")
	check(position.distance_to(lake.w.spawn().position) > .1, "이동한 자리에서 저장")
	await close_game()
	write_fixture(position_path + ".tmp", '{"place":"sanbit_reservoir","x":0,"y":0,"z":0,"yaw":0,"pitch":0}')
	await open_game(folder)
	var actual := inventory()
	for key in expected:
		check(actual[key] == expected[key], "%s 복원 %s → %s" % [key, expected[key], actual[key]])
	check(lake.map_id == "mist_valley" and lake.w.place_id == "mist_valley", "낚시터 복원 " + lake.map_id)
	check(lake.p.position.is_equal_approx(position), "좌표 복원 %s → %s" % [position, lake.p.position])


func write_fixture(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not check(file != null, path + " 열기"): return
	check(file.store_string(contents), path + " 쓰기")
	file.close()


func remove_tree(path: String) -> void:
	for file in DirAccess.get_files_at(path):
		check(DirAccess.remove_absolute(path.path_join(file)) == OK, file + " 삭제")
	for child in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(child))
	check(DirAccess.remove_absolute(path) == OK, path + " 삭제")


func run() -> void:
	if not check(DirAccess.make_dir_absolute(folder) == OK, "시험 폴더 생성"):
		quit(1)
		return
	var diagnostics := Diagnostics.new()
	OS.add_logger(diagnostics)
	var orphans := Node.get_orphan_node_ids()
	await exercise()
	if is_instance_valid(lake): await close_game()
	for id in Node.get_orphan_node_ids():
		if id not in orphans:
			check(false, "종료 후 고아 노드 %s" % instance_from_id(id))
	remove_tree(folder)
	OS.remove_logger(diagnostics)
	check(diagnostics.count == 0, "엔진 오류·경고 %d건" % diagnostics.count)
	print("%s: %d checks, %d failures" % [get_script().resource_path.get_file().get_basename(), checks, failures])
	quit(1 if failures else 0)
