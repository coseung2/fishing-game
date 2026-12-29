extends "res://tools/CheckedTree.gd"
## CI: Hooks: 15 checks, 0 failures
## The hook's size leans who bites and shuts nobody out (scripts/fishing/Hooks.gd),
## measured over the reservoir's own water, hours and schools.
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/HooksTrial.gd
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const PERIODS := ["dawn", "day", "dusk", "night"]
var checks := 0
var failures := 0
var g


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("HOOKS_FAIL: ", what)


func _initialize() -> void: run.call_deferred()


## Each kind's share of the bites over every station and hour on worms, and
## how long a cast waits against one whose hook suits everything there.
func shares(size: int) -> Dictionary:
	var f = g.f
	f.hook_size = size
	f._spot_place = "sanbit_reservoir"
	var out := {}
	var fits := 0.0
	var casts := 0
	# Over some days: not every kind is about on each.
	for day in range(100, 105):
		f.schools.turn(day)
		for station: Array in f.schools.stations:
			for period: String in PERIODS:
				f.bite_conditions = {"time": period, "weather": "clear"}
				f.spot_conditions = f.Spots.conditions(g.w, Vector3(station[0].x, 0, station[0].y), 1 << 30)
				if f.schools.tell(f._bite_traits, station[0].x, station[0].y, period): f.spot_conditions["school"] = "here"
				var odds: Array = f._species_odds("worm", "float", true)
				var all := 0.0
				for w in odds: all += w
				fits += f._suits(odds, "worm", "float")
				casts += 1
				for i in odds.size():
					if odds[i] > 0.0:
						var id: String = f.catalog[i].species_id
						out[id] = out.get(id, 0.0) + odds[i] / all
	for id: String in out: out[id] /= casts
	out["wait"] = 1.0 + f.HOOK_WAIT * (1.0 - fits / casts)
	return out


func press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)


func run() -> void:
	seed(4711)
	var folder := DirAccess.create_temp("hooks-trial-XXXXXX")
	g = load("res://Lake.tscn").instantiate()
	g.save_path = folder.get_current_dir().path_join("journal.json")
	g.aquarium_save_path = folder.get_current_dir().path_join("decor.json")
	g._shop_profile_dir = folder.get_current_dir()
	root.add_child(g)
	# All of it bought: this is about using it (buying is PurseTrial).
	g.f.purse.hooks.assign(g.f.Hooks.ORDER)
	await process_frame
	var f = g.f
	f.schools.settle(g.w, f.catalog, f.species_weights, 100)

	# The curve: smooth, never shut, and at its best near the fish's own size.
	var least := 1.0
	var humps := 0
	for row: Dictionary in f.catalog:
		var turns := 0
		var before := 0.0
		var rising := true
		for size: int in Hooks.ORDER:
			var s := Hooks.share(row, size)
			least = minf(least, s)
			if rising and s < before - 1e-9: rising = false
			elif not rising and s > before + 1e-9: turns += 1
			before = s
		humps += turns
	check(least >= Hooks.LEAST, "no kind is shut out at any size: %f" % least)
	check(humps == 0, "each kind's share rises to one size and falls from it")

	var by := {}
	for size: int in Hooks.ORDER:
		by[size] = shares(size)
		var top: Array = by[size].keys().filter(func(k): return k != "wait")
		top.sort_custom(func(a, b): return by[size][a] > by[size][b])
		var said := PackedStringArray()
		for id: String in top.slice(0, 6): said.append("%s %.0f%%" % [f.catalog[f.catalog.find_custom(func(r): return r.species_id == id)].name, by[size][id] * 100.0])
		print("HOOKS %2d: %s | wait x%.2f" % [size, ", ".join(said), by[size].wait])
	var big := ["mid_latitude_catfish", "northern_snakehead"]
	var rare := 0.0
	for id: String in big: rare += by[5][id]
	print("HOOKS catfish and snakehead on the first hook: %.3f%% of bites, one in %d" % [rare * 100.0, roundi(1.0 / rare)])
	check(rare > .0004 and rare < .005, "the giants take the first hook once in a long while: %.4f" % rare)
	check(by[12][big[0]] > by[5][big[0]] * 50.0, "and a hook of their size often: %.3f" % by[12][big[0]])
	check(by[3]["huinjul"] > by[5]["huinjul"] * 5.0, "the smallest hook is for the smallest mouths")
	var crucian: Dictionary = f.catalog[f.catalog.find_custom(func(r): return r.species_id == "crucian_carp")]
	check(Hooks.share(crucian, 5) > Hooks.share(crucian, 12) * 3.0, "a crucian carp likes the first hook over the largest")
	check(by[12]["mid_latitude_carp"] > by[5]["mid_latitude_carp"] * 3.0, "a carp the other way round")
	check(by[12].wait > by[5].wait, "the largest hook waits longer: x%.2f to x%.2f" % [by[12].wait, by[5].wait])

	# On the tackle page (U) the hook cell turns the sizes over, on land only, each rod its own.
	f.hook_size = Hooks.DEFAULT
	g.menu("play")
	await process_frame
	press(KEY_U)
	check(g.screen == "gear" and f.hook_size == Hooks.DEFAULT, "U opens the tackle page and changes nothing: %s" % g.screen)
	g.tackle_bench.pick(4)
	g.tackle_bench.turn(1)
	check(f.hook_size == 7, "the hook cell puts on the next hook: %d" % f.hook_size)
	f.phase = "wait"
	g.tackle_bench.turn(1)
	check(f.hook_size == 7, "not while the line is out")
	f.phase = "idle"
	g.menu("play")
	check("hook_size" in g.camp.OF_THE_ROD, "each rod keeps its own hook")
	f._spot_place = "sanbit_reservoir"
	f.hook_size = 12
	check(f._hook_condition("lure").is_empty(), "a lure wears its own hook")
	f._spot_place = "mist_valley"
	f.spot_conditions = {}
	f.hook_size = Hooks.DEFAULT
	check(f._hook_condition("float").is_empty(), "elsewhere the first hook leaves the bites as they were")
	f.hook_size = 9
	check(f._hook_condition("float") == {"hook": "9"}, "and another size leans them there too")
	print("Hooks: %d checks, %d failures" % [checks, failures])
	g.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
