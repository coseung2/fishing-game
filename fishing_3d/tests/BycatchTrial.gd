extends SceneTree
## CI: (?m)^BYCATCH_TRIAL: [1-9]\d* checks, 0 failures$
## What comes up that is no fish (Bycatch): how often it does, that the fish's
## own dice are left alone, that the fish kept waiting is there on the next
## cast, and that it is looked at, used, let go or kept, and written down.
const LAKE := preload("res://Lake.tscn")
const Bycatch := preload("res://scripts/fishing/Bycatch.gd")
const Book := preload("res://scripts/records/BycatchBook.gd")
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
		printerr("BYCATCH_FAIL: ", what)


func dice(from := 1) -> RandomNumberGenerator:
	var out := RandomNumberGenerator.new()
	out.seed = from
	return out


# --- The rules by themselves --------------------------------------------------------

func rates() -> void:
	var d := dice()
	for place: String in Bycatch.WALKS:
		var came := 0
		for i in 20000: came += int(Bycatch.walk(place, "bottom", "worm", "edge", 40.0, d) != null)
		check(came / 200.0 > .8 and came / 200.0 <= 6.0, "%s: %.1f in a hundred casts" % [place, came / 200.0])
	var plain := 0
	var fine := 0
	for i in 20000:
		plain += int(Bycatch.walk("tidal_flat", "bottom", "corn", "open", 40.0, d) != null)
		fine += int(Bycatch.walk("tidal_flat", "bottom", "worm", "edge", 40.0, d) != null)
	check(plain * 4 < fine, "corn on open ground draws few: %d against %d" % [plain, fine])
	for i in 2000:
		check_quiet(Bycatch.walk("tidal_flat", "bottom", "worm", "edge", 12.0, d) == null and Bycatch.walk("tidal_flat", "wakasagi", "worm", "edge", 40.0, d) == null
			and Bycatch.walk("mist_valley", "bottom", "worm", "edge", 40.0, d) == null and Bycatch.cling("solgae_bend", "bottom", "edge", d) == null, "none where it has no business")
	for place: String in Bycatch.CLINGS:
		var up := 0
		for i in 20000: up += int(Bycatch.cling(place, "bottom", "edge", d) != null)
		check(up / 200.0 >= 5.0 and up / 200.0 <= 20.0, "%s: %.1f in a hundred empty rigs" % [place, up / 200.0])
	for id: String in Bycatch.KINDS:
		var row: Dictionary = Bycatch.KINDS[id]
		var gone := 0
		for i in 400:
			var one: Bycatch = Bycatch.of(id, d)
			check_quiet(one.size >= row.size.x and one.size <= row.size.y and one.kg >= row.kg.x and one.kg <= row.kg.y, id + " is of its own size")
			check_quiet(row.seed < 0 or posmod(one.seed_, row.every) == row.seed, id + " wears its own shape")
			gone += int(one.goes < 1.0)
			one.t = i * .07
			check_quiet(one.load_now() >= 0.0 and one.load_now() < 1.2 and one.moved().is_finite() and one.pulls() >= 0.0 and one.pulls() <= 1.0, id + " pulls within reason")
		check(absf(gone / 400.0 - row.lets_go) < .07, "%s lets go %.2f of the time" % [id, gone / 400.0])
		check(Bycatch.of(id, d).choices(true).size() >= 1, id + " has something to be done with it")


var _said := {}
func check_quiet(ok: bool, what: String) -> void:
	if ok and _said.has(what): return
	_said[what] = true
	check(ok, what)


func book(folder: String) -> void:
	var path := folder.path_join("one.bycatch-v1.json")
	var one := Book.new(path)
	check(one.flush(true) and not FileAccess.file_exists(path), "nothing up, nothing written")
	var crab: Bycatch = Bycatch.of("mud_crab", dice())
	check(one.note(crab) and not one.note(crab), "only the first of a kind is news")
	one.keep(Bycatch.of("slider", dice()), "cypress_bayou", 20000)
	check(one.flush(true), "it is written")
	var again := Book.new(path)
	check(again.seen == one.seen and again.kept == one.kept and not again.locked, "and read back the same")
	var bad := FileAccess.open(path, FileAccess.WRITE)
	bad.store_string("{\"version\": 1, \"seen\": 3}")
	bad.close()
	var broken := Book.new(path)
	broken.note(crab)
	check(broken.locked and broken.notice != "" and broken.flush(true) and FileAccess.get_file_as_string(path) == "{\"version\": 1, \"seen\": 3}", "a file that cannot be read is left as it is")


# --- In the game ----------------------------------------------------------------------

func throw(seed_value: int) -> void:
	lake.menu("play")
	f.cancel()
	f.bail_open = true
	f.click(true, lake.p, lake.w)
	f.tick(.7, lake.p)
	f.click(false, lake.p, lake.w)
	seed(seed_value)
	for i in 600:
		if f.phase != "flight": break
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)


func step(n: int) -> void:
	for i in n:
		if lake.screen != "play": return
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		lake.gear.update_gear(f, DT)
		lake.haul.follow(DT)


func reel_in(id: String) -> void:
	throw(5)
	f.visitor = Bycatch.of(id, dice(3))
	f.visitor.goes = 2.0
	f._visit_in = 0.0
	# What only clings is met as the rig is wound in.
	if float(Bycatch.KINDS[id].stays) > 0.0: step(60)
	f.reel_up()


func play() -> void:
	f.set_rig("bottom")
	lake._landed_once = true
	# A visitor stands the fish's clock still, and then the fish is as near as it was.
	throw(7)
	check(f.phase == "wait", "the line is out")
	f.visitor = null
	var due: float = -f.timer
	f.visitor = Bycatch.of("swimming_crab", dice())
	f._visit_in = 1.0
	f.coming = 0.0
	step(120)
	check(f.visitor != null and f.visitor.t > .9 and absf(-f.timer - (due - 1.0)) < .1, "the fish waits while something is at the bait: %.2f of %.2f" % [-f.timer, due])
	check(f.phase == "wait" and f.bob.is_finite(), "and no bite comes of it")
	step(60 * 16)
	check(f.visitor == null and f.phase in ["wait", "bite"], "left alone it goes away again")

	for id: String in Bycatch.KINDS:
		reel_in(id)
		var fish: int = f.index
		check(f.phase == "retrieve" and f.clung != null and f.in_s >= 2.2 and f.in_s <= 10.0, "%s is on, %.1f s to the bank" % [id, f.in_s])
		step(5)
		# Another thread makes it; the headless trial does not wait at sixty a second.
		for i in 100:
			if lake.haul.body != null: break
			OS.delay_msec(100)
			RenderingServer.force_sync()
			lake.haul.follow(DT)
		check(lake.haul.body != null, id + " is seen on the line")
		var bent: float = lake.gear.nod
		step(40)
		check(lake.gear.nod > .12, "%s bends the rod: %.2f" % [id, maxf(bent, lake.gear.nod)])
		step(60 * 12)
		check(lake.screen == "haul" and f.phase == "idle" and lake.haul.card.visible, id + " is held up to be looked at")
		for i in 40: lake.haul._process(DT)
		var held: Vector3 = lake.haul.body.position
		check(held.z < -.1 and held.z > -1.6 and absf(held.x) < 1.0, "%s is before the eyes: %s" % [id, held])
		var kept_before: int = lake.odd_book.kept.size()
		var shrimp: int = f.purse.left("shrimp") if f.purse != null else 0
		var what: Array = lake.haul._choices
		lake.haul._choose(1 if what.size() > 1 else 0)
		check(lake.screen == "play" and lake.haul.body == null and not lake.haul.card.visible, id + " is put away and the water is back")
		if what.size() > 1 and what[1][0] == "keep": check(lake.odd_book.kept.size() == kept_before + 1, id + " is taken home")
		elif what.size() > 1: check(f.purse.left("shrimp") == shrimp + int(Bycatch.KINDS[id].bait), id + " gives bait")
		check(lake.odd_book.seen[id].times == 1, id + " is written down")
		# The fish it kept from the bait has the next cast.
		check(f._owed.index == fish, "the fish is owed the next cast")
		var left: float = f._owed.left
		throw(99)
		check(f.index == fish and -f.timer <= left + .01 and f._owed.is_empty(), "and has it")

	# One that lets go leaves an empty line, not a card.
	reel_in("mud_crab")
	f.clung.goes = .6
	step(60 * 14)
	check(lake.screen == "play" and f.phase == "idle" and lake.haul.body == null, "one that lets go is gone")

	# With the dice loaded the fish are the ones they were without them.
	var fish_of := func(odd: bool) -> Array:
		var out := []
		for i in 12:
			f._odd_cast = -99 if odd else f.casts_made + 99
			f._owed = {}
			throw(500 + i)
			out.append([f.index, snappedf(f.timer, .001)])
		return out
	check(fish_of.call(true) == fish_of.call(false), "the fish's own dice are left alone")

	# None while the first fish is still to come.
	lake._landed_once = false
	var log = f.catch_log
	f.catch_log = load("res://scripts/records/CatchLog.gd").new("")
	f._odd_cast = -99
	check(f.learning() and not f._odd_may(), "none before the first fish")
	f.catch_log = log


func run() -> void:
	var folder := OS.get_user_data_dir().path_join("bycatch-trial-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	rates()
	book(folder)
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	lake.haul.set_process(false)
	await process_frame
	f = lake.f
	f.log_landed(5, 20.0)
	play()
	lake.free()
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("BYCATCH_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(mini(failures, 1))
