extends "res://tools/CheckedTree.gd"
## CI: (?m)^HOME_WATER_TRIAL: [1-9]\d* checks, 0 failures$
## The reservoir the angler brings back to life (HomeWater, HomeLife): a fish
## let go there is written down, grows with the days, takes the hook again as
## the same fish, says so on its card, and goes on living there or leaves. A
## file that cannot be read is not written over, and an empty household leaves
## every bite as it was. Saves live in a folder of their own, removed at the end.
const LAKE := preload("res://Lake.tscn")
const Land := preload("res://tests/Land.gd")
const HomeWater := preload("res://scripts/records/HomeWater.gd")
const HomeLife := preload("res://scripts/fishing/HomeLife.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var lake
var f


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("HOME_WATER_FAIL: ", what)


func store(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func mount(path: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = path
	lake.aquarium_save_path = path.get_base_dir().path_join("decor.json")
	lake._shop_profile_dir = path.get_base_dir()
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	f = lake.f
	f.hook_size = 12


func close() -> void:
	lake.free()
	lake = null


func row(species: String) -> int:
	return CatchLog.catalog_row(f.catalog, species)


## Throws the line out and sets the hook on a fish of this kind.
func strike(species: String) -> void:
	lake.menu("play")
	f.cancel()
	f.bail_open = true
	f.click(true, lake.p, lake.w)
	f.tick(.7, lake.p)
	f.click(false, lake.p, lake.w)
	for i in 1800:
		if f.phase not in ["flight", "wait"]: break
		if f.phase == "wait": Land.bite_soon(f)
		f.tick(DT, lake.p)
	f.bail_open = false
	f.index = row(species)
	Land.strike_ready(f)
	f.click(true, lake.p, lake.w)


## The hooked fish is brought to the bank and out of it, onto the card.
func land() -> void:
	f._to_bank(lake.p, lake.w)
	Land.finish(f, lake.p, lake.w)
	lake.landing._process(2.1)


func choose(place: String) -> void:
	lake.decide(place)
	if lake.screen == "release": lake.landing._process(1.2)


## Strikes until one of the household is on the line.
func strike_known(species: String) -> bool:
	for i in 60:
		strike(species)
		if not f.known.is_empty(): return true
	return false


func desk(tab: StringName, title: String) -> Dictionary:
	for one: Dictionary in lake._station_page(tab):
		if one.title == title: return one
	return {}


# --- The household by itself --------------------------------------------------------

func growth(folder: String) -> void:
	var carp := HomeWater.row_of("mid_latitude_carp")
	var dace := HomeWater.row_of("shiri")
	check(HomeWater.row_of("bluegill") < 0 and HomeWater.row_of("largemouth_bass") < 0 and HomeWater.row_of("bangeo") < 0, "fish from abroad and from the sea do not settle here")
	var was := 0.0
	var steady := true
	for day in 400:
		var now := HomeWater.grown(carp, 40.0, day)
		steady = steady and now >= was and now <= SizeClass.length_for(carp, 1.0) + .001
		was = now
	check(steady and was > 80.0, "a carp only grows, and in the end is as long as they get: %.1f" % was)
	var three := HomeWater.grown(HomeWater.row_of("crucian_carp"), 22.0, 3) - 22.0
	check(three >= 1.5 and three <= 4.0, "three days show on a crucian carp: +%.1f" % three)
	check(HomeWater.grown(carp, 40.0, 5) == HomeWater.grown(carp, 40.0, 5) and HomeWater.grown(carp, 200.0, 9) == 200.0, "by the days alone, and one past its kind's length stays")
	check((HomeWater.grown(dace, 11.0 * .8, 10) - 8.8) / (11.0 * .9) > (HomeWater.grown(carp, 52.0 * .8, 10) - 41.6) / (52.0 * .9), "a small kind is grown sooner")

	var water := HomeWater.new(folder.path_join("alone.json"))
	water.turn(20000, 0)
	check(water.flush(true) and not FileAccess.file_exists(water.path), "an empty household writes no file")
	check(water.settle("crucian_carp", 22.0, 77, true) and FileAccess.file_exists(water.path), "one let go is written down at once")
	check(not range(200).any(func(_i: int) -> bool: return not water.meets("crucian_carp").is_empty()), "it does not bite again the same day")
	water.turn(20000, 1)
	check(water.days == 1 and range(200).any(func(_i: int) -> bool: return not water.meets("crucian_carp").is_empty()), "after a midnight of the game it may")
	water.turn(19999, 1)
	water.turn(20000, 1)
	check(water.days == 1, "a day back and forth is not lived twice")
	var early := HomeWater.new()
	early.turn(29000, 0)
	early.turn(20000, 0)
	early.turn(20001, 0)
	check(early.days == 1, "a clock that was years ahead and is put right goes on from there")
	water.flush(true)
	water = HomeWater.new(water.path)
	water.turn(20003, 0)
	check(water.days == 4 and water.fish.size() == 1 and water.fish[0].seed == 77, "read again three days on: day %d" % water.days)
	check(water.length_of(water.fish[0]) == HomeWater.grown(water.row_of("crucian_carp"), 22.0, 4), "and four days longer")
	var hits := 0
	water._dice.seed = 5
	for i in 2000: hits += int(not water.meets("crucian_carp").is_empty())
	check(absf(hits / 2000.0 - HomeWater.EACH) < .04, "half the bites of its kind or so: %.3f" % (hits / 2000.0))
	check(water.meets("shiri").is_empty(), "never those of another")
	check(water.pull("crucian_carp") == HomeWater.PULL[1] and water.pull("shiri") == 1.0, "its kind bites more readily, no other does")

	# A full household keeps its variety and its big ones.
	water = HomeWater.new(folder.path_join("full.json"))
	water.turn(20000, 0)
	water.settle("shiri", 5.0, 1, true)
	for i in HomeWater.MOST: water.settle("crucian_carp", 20.0 + i * .1, 100 + i, true)
	check(water.fish.size() == HomeWater.MOST and water.fish[0].species == "shiri", "no more than %d, and the only one of its kind stays" % HomeWater.MOST)
	check(water.fish.all(func(one: Dictionary) -> bool: return one.seed != 100), "the smallest of the commonest kind goes")
	water.settle("crucian_carp", 8.0, 999, true)
	check(water.fish.back().seed == 999 and water.fish.size() == HomeWater.MOST, "never the one just let go")
	check(water.most == HomeWater.MOST and water.share() == 1.0, "a full household")
	water.settle("bluegill", 17.0, 5, true)
	check(water.fish.back().seed == 999, "a bluegill is let go as ever, but not taken in")

	# A hurt file stays as it is; what the copy knows is shown.
	store(water.path, "{not a household")
	var hurt := HomeWater.new(water.path)
	check(hurt.locked and hurt.notice != "" and not hurt.fish.is_empty(), "a hurt file is told of, and the copy is read")
	hurt.turn(20050, 0)
	hurt.settle("shiri", 9.0, 3, true)
	hurt.flush(true)
	check(FileAccess.get_file_as_string(water.path) == "{not a household" and hurt.meets("crucian_carp").is_empty(), "nothing is written over it and nothing bites from it")
	check(str(hurt.page()[0].text) == HomeWater.UNREAD, "the lodge says so")
	var good := {"version": 1, "date": 20000, "days": 3, "met": 0, "most": 1, "last": {}, "fish": [{"species": "shiri", "cm": 9.0, "on": 20000, "since": 1, "seed": 4, "first": 20000, "times": 0}]}
	store(water.path, JSON.stringify(good))
	check(not HomeWater._read(water.path).is_empty(), "a whole file is read")
	for bad: Dictionary in [{"version": 2}, {"days": 0}, {"met": -1}, {"date": "x"}, {"last": []}, {"last": {"species": "shiri"}}, {"fish": {}},
			{"fish": [{"species": "bangeo", "cm": 9.0, "on": 1, "since": 1, "seed": 4}]}, {"fish": [{"species": "shiri", "cm": 0.0, "on": 1, "since": 1, "seed": 4}]}]:
		store(water.path, JSON.stringify(good.merged(bad, true)))
		check(HomeWater._read(water.path).is_empty(), "not a household: %s" % bad)
	# No room to write: it stays owed until it works.
	var away := HomeWater.new(folder.path_join("away/x.json"))
	away.turn(20000, 0)
	check(not away.settle("shiri", 9.0, 3, true) and away.trouble and away.fish.size() == 1, "what could not be written is still owed")
	DirAccess.make_dir_absolute(folder.path_join("away"))
	check(not away.flush() and away.flush(true) and HomeWater.new(away.path).fish.size() == 1, "and written when it can be")


# --- On the water -------------------------------------------------------------------

## The same dice give the same fish, whoever is or is not in the household.
func same_bites() -> void:
	var full := HomeWater.new()
	full.turn(20000, 0)
	for i in 12: full.settle("crucian_carp", 20.0, 50 + i, true)
	full.turn(20009, 0)
	var rolls := []
	for home in [null, HomeWater.new(), full]:
		var got := []
		f.home = home
		for i in 60:
			seed(9000 + i)
			f.phase = "bite"
			f.timer = .1
			f.story = null
			f.bail_open = false
			f._spot_place = "sanbit_reservoir"
			f.index = row(["crucian_carp", "shiri", "mid_latitude_carp"][i % 3])
			f.click(true, lake.p, lake.w)
			got.append([f.hooked_cm, randf(), f._draw_species("worm", "float"), not f.known.is_empty()])
			f.cancel()
		rolls.append(got)
	check(rolls[0] == rolls[1], "an empty household leaves every fish as it was")
	var others := true
	var after := true
	var known := 0
	for i in 60:
		after = after and rolls[0][i][1] == rolls[2][i][1] 
		if rolls[2][i][3]: known += 1
		else: others = others and rolls[0][i][0] == rolls[2][i][0]
	check(others and after and known >= 11 and known <= 20, "a full one changes only the fish that are its own: %d of 20" % known)
	f._spot_place = "solgae_bend"
	f.home = full
	var elsewhere := 0
	for i in 40:
		f.phase = "bite"
		f.timer = .1
		f.story = null
		f.index = row("crucian_carp")
		f.click(true, lake.p, lake.w)
		elsewhere += int(not f.known.is_empty())
		f.cancel()
	check(elsewhere == 0, "none of them is met in other waters")
	f.home = lake.home


func on_the_water(folder: String) -> void:
	var path := folder.path_join("journal.json")
	await mount(path)
	check(lake.home.path == folder.path_join("journal.reservoir-v1.json") and not FileAccess.file_exists(lake.home.path), "the household is kept beside the save, once there is one")
	same_bites()
	check(str(desk(&"today", "저수지 식구").text).begins_with("아직 없음"), "the lodge has nobody to tell of yet")

	# Let go, and the game is closed.
	strike("crucian_carp")
	check(f.phase == "fight" and f.known.is_empty(), "the first is a stranger: %s" % f.phase)
	f.hooked_cm = 22.0
	var looks: int = f.appearance_seed
	land()
	check(lake.screen == "result" and lake.card.again.is_empty(), "with nothing to say of it: %s" % lake.screen)
	choose("release")
	check(lake.screen == "play" and lake.home.fish.size() == 1 and lake.home.fish[0].seed == looks and lake.home.fish[0].cm == 22.0, "let go, it stays: %s" % [lake.home.fish])
	check(desk(&"today", "저수지 식구").text == "1마리, 1종" and desk(&"today", "가장 큰 식구").text == "붕어 22.0cm", "the ledger has it")
	check(desk(&"requests", "산빛 저수지 식구 10마리로 늘리기").text == "1/10마리", "the request counts it")
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))[0] if FileAccess.file_exists(path) else {}
	check(written.keys().all(func(key: String) -> bool: return key in ["id", "cm", "grams", "appearance_seed", "place"]), "the catch journal has nothing new in it: %s" % [written])
	close()

	# Three midnights later.
	await mount(path)
	check(lake.home.fish.size() == 1 and lake.home.length_of(lake.home.fish[0]) == 22.0, "it is there when the game is opened again")
	for i in 3:
		lake.clock.set_minute(1439.95)
		lake._tick_conditions(1.0)
	var longer: float = lake.home.length_of(lake.home.fish[0])
	check(lake.home.days == 3 and longer > 23.5, "three midnights on it is longer: %.1f" % longer)
	# One fish let go is met within an outing or two, not in a season.
	f._spot_place = "sanbit_reservoir"
	f.schools.settle(lake.w, f.catalog, f.species_weights, lake._day_out())
	for bait in ["worm", "paste"]:
		var odds: Array = f.odds_now(bait)
		var share: float = odds[row("crucian_carp")] / odds.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)
		print("HOME_WATER_MEET %s: %.3f a bite" % [bait, share * HomeWater.EACH])
		check(share * HomeWater.EACH > .04, "with %s about one bite in twenty is the one let go: %.3f" % [bait, share * HomeWater.EACH])
	check(strike_known("crucian_carp"), "it takes the hook again")
	check(f.hooked_cm == longer and f.appearance_seed == looks, "the same fish, as long as it is now")
	f.cancel()
	check(lake.home.fish.size() == 1, "lost, it is still in the lake")
	strike_known("crucian_carp")
	lake._later_notices.clear()
	var points: int = f.purse.points
	land()
	check(lake.screen == "result" and lake.card.again.get("seed") == looks and not lake.card.first_species, "the card knows it")
	var story := HomeWater.story(lake.card.again)
	check("22.0cm로 놓아줌" in story and "3일 동안 %.1fcm 자람" % (longer - 22.0) in story, "when it was let go, and what it has grown: " + story)
	check(not lake.pending.has("cm_was") and lake.pending.keys().all(func(key: String) -> bool: return key in ["id", "cm", "grams", "appearance_seed"]), "nothing of it goes into the save's own rows")
	choose("release")
	check(lake.home.fish.size() == 1 and lake.home.fish[0].seed == looks and lake.home.fish[0].cm == longer and lake.home.met == 1, "let go once more it is one fish still: %s" % [lake.home.fish])
	check(lake._later_notices.has("의뢰 완료: 산빛에서 놓아준 물고기 다시 만나기  +5,000원") and f.purse.points == points + 50, "the request is done and paid: %s" % [lake._later_notices])
	check(lake.home.fish[0].times == 1 and lake.home.fish[0].first == lake.home._date and "2번째 만남" in HomeWater.story({"on": 20000, "was": 22.0, "cm": 23.0, "days": 2, "times": 2}), "and the meetings are counted: %s" % [lake.home.fish[0]])
	check("22.0cm에서 %.1fcm로" % longer in str(desk(&"today", "최근에 다시 만남").text), "the ledger tells of the meeting: %s" % desk(&"today", "최근에 다시 만남"))
	close()

	# Kept, it has left the water.
	await mount(path)
	lake.home.turn(lake.home._date + 5, 0)
	var ledger := FileAccess.get_file_as_string(lake.home.path)
	check(strike_known("crucian_carp") and f.hooked_cm > longer, "five days on it is longer again")
	land()
	choose("bag")
	check(lake.home.fish.is_empty() and lake.home.met == 2, "kept, it is gone from the lake")
	check(desk(&"requests", "산빛에서 놓아준 물고기 다시 만나기").done, "what was done stays done")
	close()
	store(folder.path_join("journal.reservoir-v1.json"), ledger)
	await mount(path)
	check(lake.home.fish.is_empty(), "nor is it in two places when the game closed before the ledger was told")

	# Ten of them; one released without a record counts as well.
	lake._later_notices.clear()
	for i in 10:
		f.index = row("shiri")
		f.hooked_cm = 9.0 + i * .1
		f.appearance_seed = 500 + i
		lake.menu("play")
		lake.landed(f.index, f.hooked_cm)
		lake.landing._process(2.1)
		if i == 4:
			lake.card.can_release_unrecorded = true
			lake.card.confirming_unrecorded = true
			lake.release_unrecorded()
			lake.landing._process(1.2)
		else: choose("release")
	check(lake.home.fish.size() == 10 and lake._later_notices.has("의뢰 완료: 산빛 저수지 식구 10마리로 늘리기  +8,000원"), "ten make a household: %d %s" % [lake.home.fish.size(), lake._later_notices])
	# Elsewhere a fish let go is only let go.
	check(lake.travel("fuji_lake"), "travel away")
	f.index = row("crucian_carp")
	f.hooked_cm = 20.0
	f.appearance_seed = 900
	lake.menu("play")
	lake.landed(f.index, f.hooked_cm)
	lake.landing._process(2.1)
	choose("release")
	check(lake.home.fish.size() == 10 and desk(&"today", "저수지 식구").is_empty(), "another lake's fish does not come here")
	lake._process(DT)
	check(lake.travel("sanbit_reservoir"), "and home again")
	shores()
	close()

	# A hurt ledger: fishing goes on, and the file is left alone.
	var at := folder.path_join("journal.reservoir-v1.json")
	store(at, "hurt")
	await mount(path)
	check(lake._later_notices.has(HomeWater.UNREAD), "a hurt ledger is told of once")
	strike("crucian_carp")
	check(f.phase == "fight" and f.known.is_empty(), "the fishing goes on")
	land()
	choose("release")
	check(lake.screen == "play" and FileAccess.get_file_as_string(at) == "hurt", "and nothing is written over it")
	close()


## More of the household, more life on the shore; without one, as before.
func shores() -> void:
	var life = lake.w.life
	life.set_process(false)
	# Explicitly opt in to test the optional released-fish decoration.
	life.decorative_shoals = true
	life._set_shoals()
	var usual: int = life._shoals.size()
	var help := HomeLife.new()
	var rise: float = life._rise_in
	var calls: Dictionary = life._next.duplicate()
	for i in 200: help.tick(.1, life, 0, 0.0)
	check(life._shoals.size() == usual and life._rise_in == rise and life._next == calls, "with nobody let go the shore is as it was")
	check(HomeLife.schools(0) == 0 and HomeLife.schools(1) == 1 and HomeLife.schools(HomeWater.MOST) == HomeLife.WHERE.size(), "schools come one by one")
	for i in 200: help.tick(.1, life, 10, .25)
	check(life._shoals.size() == usual + 2, "ten fish bring two schools: %d" % (life._shoals.size() - usual))
	check(life._rise_in < rise and life._next.heron < calls.heron and life._next.woodpecker == calls.woodpecker, "rises, frogs and the heron come sooner, the wood keeps its hours")
	var slips := 0
	for one: Dictionary in life._shoals.slice(usual):
		for at: Vector3 in one.path: slips += int(at.y > -.04 or lake.w.height(at.x, at.z) > at.y - .02)
	check(slips == 0, "the new schools swim under the surface and off the bed: %d" % slips)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path): remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func run() -> void:
	var folder := "user://home-water-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(folder)
	growth(folder)
	await on_the_water(folder)
	remove_tree(folder)
	check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	print("HOME_WATER_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
