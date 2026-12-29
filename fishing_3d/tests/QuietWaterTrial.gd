extends "res://tools/CheckedTree.gd"
## CI: (?m)^QUIET_WATER_TRIAL: [1-9]\d* checks, 0 failures$
## The water is left quiet: through whole rounds of fishing, before and after a
## first fish, over changes of rig, hour, weather, tide and place, nothing is
## written on the play screen but what was lost, what could not be saved, why a
## thing was refused, and what a catch brought. The torch is told of by the key
## guide, by night and only while it is out. Every save lives in a fresh user://
## folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const Angler := preload("res://Angling.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const STEP := 1.0 / 60.0
const BARE := "빈 바늘이에요. 미끼를 뺏겼어요"

## What may be written over the water, by kind.
const ALLOWED := {
	"lost": ["^빈 바늘이에요", "끊어졌", "터졌", "부러졌", "놓쳤", "줄이 다 풀렸", "수명이 끝났", "파손 · ", "미끼를 다 썼어요$"],
	"unsaved": ["저장하지 못했", "저장 실패", "읽지 못", "열 수 없어요"],
	"refused": ["^릴이 잠겨 있어요", "^물가에서 탁 트인 수면을", "^릴을 잠가 투척을 취소", "교체 필요", "자리가 없어요$", "자리가 아니에요$", "물고기가 없어요$", "확인하세요"],
	"result": ["^기록: ", "^의뢰 완료: ", "^보관 완료", "^어망에 담음", "^수족관 입수", "^방생 완료", "^밀린 돈 "],
	"swapped": ["^상점 미끼라 이번에는 루어 대신 기본 찌로 낚아요$"],
}

var lake: Node
var checks := 0
var failures := 0
## Everything written on the play screen since it was last cleared.
var said: Array = []
var _shown := 0.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("QUIET_WATER_FAIL: ", description)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


static func kind_of(text: String) -> String:
	for kind: String in ALLOWED:
		for pattern: String in ALLOWED[kind]:
			if RegEx.create_from_string(pattern).search(text) != null: return kind
	return ""


## One step of play, and what it wrote: a new notice starts its time again.
func step() -> void:
	lake._physics_process(STEP)
	lake._process(STEP)
	look()


func look() -> void:
	if lake.expire > _shown: said.append(lake.message.text)
	_shown = lake.expire


func until(done: Callable, most: int) -> bool:
	for i in most:
		if done.call(): return true
		step()
		if i % 240 == 239: await process_frame
	return done.call()


func rest(seconds: float) -> void:
	await until(func() -> bool: return false, int(seconds / STEP))


func button(down: bool) -> void:
	lake.f.click(down, lake.p, lake.w)
	look()


func throw() -> bool:
	if not lake.f.bail_open: lake._toggle_bail()
	button(true)
	await rest(.8)
	button(false)
	if lake.f.phase != "flight": return false
	return await until(func() -> bool: return lake.f.phase != "flight", 400) and lake.f.phase == "wait"


## The fish the float waits for takes it now.
func take() -> bool:
	var f = lake.f
	if f.bail_open: lake._toggle_bail()
	f.index = 5
	f._tell_bite(0)
	f.story.ends = FloatBite.TAKE
	f.coming = 0.0
	f.timer = -.02
	return await until(func() -> bool: return f.phase == "bite" and f.timer > f.strike_window().x + .1, 400)


## Strikes, winds it in, lifts or nets it, and keeps it.
func bring_home() -> bool:
	var f = lake.f
	button(true)
	if f.phase != "fight": return false
	f.hooked_cm = 24.0
	if not await until(func() -> bool: return f.phase != "fight", 60 * 240) or f.phase != "land": return false
	f.held = true
	if not await until(func() -> bool:
		preload("res://tests/Land.gd").step_to_edge(f, lake.p, STEP)
		f.pulling = f.gap <= f.WITHIN
		if f.needs_net(): f.use_net()
		return lake.screen != "play", 60 * 60): return false
	lake.landing._process(2.1)
	if lake.screen != "result": lake.present()
	lake.decide("bag")
	look()
	return lake.screen == "play"


## All that was written is of a kind that may be; says which kinds there were.
func all_allowed(where: String) -> Dictionary:
	var kinds := {}
	for text: String in said:
		var kind := kind_of(text)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		check(kind != "", "%s: nothing else is written on the water: %s" % [where, text])
	return kinds


func fishing(folder: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("catch.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	seed(11)
	lake.menu("play")
	lake.pointer.mode = "drag"
	lake._stand(lake.w.reset_point())
	var f = lake.f
	check(lake.needs_lesson(), "a new angler")

	# A press on a locked reel is told why nothing happens.
	button(true)
	button(false)
	check(said == [Angler.OPEN_BAIL_HINT], "a refused cast says why: %s" % [said])
	said.clear()

	# The first fish, from the cast to the bag.
	check(await throw(), "a first cast")
	check(await take(), "a first bite")
	check(said.is_empty(), "the cast, the landing, the wait and the bite say nothing: %s" % [said])
	check(await bring_home(), "a first fish kept: %s %s" % [f.phase, lake.screen])
	await rest(12.0)
	var kinds := all_allowed("the first fish")
	check(int(kinds.get("result", 0)) >= 3 and kinds.size() == 1, "what it brought is told: %s" % [said])
	check(not lake.needs_lesson(), "the lesson is over")

	# Another round: every rig, a landing on each, brought in with the bait on.
	said.clear()
	for id: String in Rigs.ORDER:
		check(f.set_rig(id), "%s is picked" % id)
		look()
		if id == "lure": continue
		check(await throw(), "%s is thrown" % id)
		await rest(1.0)
		f.reel_up()
		check(await until(func() -> bool: return f.phase == "idle", 600) and not f.robbed, "%s comes in whole" % id)
		await rest(4.0)
	f.set_rig(Rigs.DEFAULT)
	check(said.is_empty(), "rigs, waters and a bait still on the hook say nothing: %s" % [said])

	# A hook picked bare is a loss, and is told.
	check(await throw(), "one more cast")
	f.robbed = true
	f.reel_up()
	await until(func() -> bool: return f.phase == "idle", 600)
	look()
	check(said == [BARE], "a stolen bait is told once: %s" % [said])
	await rest(4.0)

	# The whole day goes by at rest, with its weathers.
	said.clear()
	var hours := {}
	var skies := {}
	lake.clock.set_minute(GameClock.OUTING_STARTS.dawn)
	for i in 300:
		lake._tick_conditions(.5)
		hours[lake.clock.period()] = true
		skies[lake.weather.current] = true
		lake.clock.set_minute(lake.clock.minute + 5.0)
		step()
	check(hours.size() == 4, "the day goes round: %s" % [hours.keys()])
	for i in 40:
		lake.weather.advance(200.0)
		lake._tick_conditions(.5)
		skies[lake.weather.current] = true
		step()
	check(skies.size() > 1, "and the weather with it: %s" % [skies.keys()])
	await rest(4.0)
	check(said.is_empty(), "no hour or weather is announced: %s" % [said])

	# The torch: a line in the key guide, by night, while it is out.
	var torch := func() -> bool: return lake.chrome.guide.now_lines().has(lake.chrome.guide.TORCH)
	lake.clock.start_outing(GameClock.DAY)
	check(not torch.call(), "no word of a torch by day")
	lake.clock.start_outing(GameClock.NIGHT)
	check(torch.call(), "by night the key guide lists the torch")
	check(lake.chrome.guide.TORCH == [["5"], "손전등"], "as key 5")
	lake.press_slot(4)
	check(lake.p.torch.on and not torch.call(), "and no more once it is lit")
	lake.press_slot(4)
	check(torch.call(), "and again when it is put out")
	await rest(1.0)
	check(said.is_empty(), "the torch is not written of on the water: %s" % [said])

	# A new place by the sea, a tide, and its first landing.
	check(lake.travel("tidal_flat"), "to the creek")
	var tides := {}
	for i in 24:
		lake.clock.set_minute(i * 60.0)
		lake._tick_conditions(.5)
		tides[lake.tide_here()] = true
		step()
	check(tides.size() == Tides.STAGES.size(), "the tide turns there: %s" % [tides.keys()])
	lake._stand(lake.w.reset_point())
	check(await throw(), "a first cast at a new place")
	await rest(1.0)
	f.reel_up()
	await until(func() -> bool: return f.phase == "idle", 600)
	await rest(4.0)
	check(said.is_empty(), "a new place, its water and its tide say nothing: %s" % [said])
	lake.free()
	lake = null


## What went from the water is on the lodge's page.
func lodge(folder: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("lodge.json")
	lake.aquarium_save_path = folder.path_join("lodge-decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await process_frame
	lake.set_process(false)
	lake.set_physics_process(false)
	var rows: Array = lake._station_page(&"today")
	var text := "\n".join(PackedStringArray(rows.map(func(row: Dictionary) -> String: return "%s | %s" % [row.title, row.text])))
	var styles: Dictionary = lake.f.Styles.STYLES
	check(text.contains(styles[lake.map_id].tip), "the lodge says how its own water is fished")
	for spot: String in ["hollow", "dropoff", "deep", "weedline", "edge", "sunken"]:
		check(text.contains(lake.f.Spots.SPOTS[spot].title), "and tells of its water: %s" % spot)
	check(rows.size() <= 20, "in a page short enough to read: %d rows" % rows.size())
	# Every other place says it on its own card, chosen before going there.
	for place: String in styles: check(lake.picker._way_text(place).contains(styles[place].tip), "the card of %s says how it is fished" % place)
	for place: String in lake.f.Tides.PLACES:
		var stage: String = lake.f.Tides.stage_at(place, lake.clock.minute)
		check(lake.picker._way_text(place).contains(lake.f.Tides.ABOUT[stage]), "and by the sea what the tide means: %s" % place)
	check(text.contains("물고기가 솟은 자리"), "and of a fish that rises")
	lake.free()
	lake = null


func run() -> void:
	# The list itself lets through no line that was taken off the water.
	for gone: String in ["저녁이에요. 입질이 살아나는 시간이에요", "날씨가 바뀌었어요: 비", "물이 들어와요(들물). 물살을 타고 입질이 살아나요",
			"깊은 곳. 바닥에 붙어 사는 물고기가 많아요", "저수지 바닥낚시. 밤에는 바닥 채비를 같은 자리에 거듭 던져요", "물고기가 솟은 자리 근처예요. 수면과 중층 물고기가 잘 물어요",
			"채비: 바닥 채비. 바닥에 붙어 사는 물고기가 잘 물어요", "채비 회수", "미끼는 그대로예요", "어두우면 F 키로 손전등을 켜요", "정확한 챔질", "방향 전환 성공", "펌핑 회수"]:
		check(kind_of(gone) == "", "not to be written: %s" % gone)
	for text: String in Angler.TUG_LOST.values() + [Angler.FRAYED]: check(kind_of(text) == "lost", "a loss: %s" % text)
	check(kind_of(Angler.SHOP_BAIT_ON_LURE) == "swapped", "the shop's bait on a lure")
	var folder := "user://quiet-water-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK: check(false, "make a fresh folder")
	else:
		await fishing(folder)
		await lodge(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake): lake.free()
	print("QUIET_WATER_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
