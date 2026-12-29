extends "res://tools/CheckedTree.gd"
## CI: (?m)^Baits: \d+ checks, 0 failures$
## Seven baits at Sanbit: every kind has one it mostly comes to, none is shut
## out by any, and each bait draws its own company at the school it lands on
## (Baits, Angling._taste_condition). Elsewhere worm, shrimp and live fish stay.
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/BaitsTrial.gd
const Baits := preload("res://scripts/fishing/Baits.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const PERIODS := ["dawn", "day", "dusk", "night"]
const CELL_BAIT := 6
var checks := 0
var failures := 0
var g


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BAITS_FAIL: ", what)


func _initialize() -> void: run.call_deferred()


## Each kind's share of the bites over every station and hour, and the wait.
func shares(bait: String, rig: String, hook: int, days := 5) -> Dictionary:
	var f = g.f
	f.hook_size = hook
	f._spot_place = "sanbit_reservoir"
	var out := {}
	var fits := 0.0
	var casts := 0
	# Over some days: not every kind is about on each.
	for day in range(100, 100 + days):
		f.schools.turn(day)
		for station: Array in f.schools.stations:
			for period: String in PERIODS:
				f.bite_conditions = {"time": period, "weather": "clear"}
				f.spot_conditions = f.Spots.conditions(g.w, Vector3(station[0].x, 0, station[0].y), 1 << 30)
				if f.schools.tell(f._bite_traits, station[0].x, station[0].y, period): f.spot_conditions["school"] = "here"
				var odds: Array = f._species_odds(bait, rig, true)
				var all := 0.0
				for w in odds: all += w
				fits += f._suits(odds, bait, rig)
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
	var folder := DirAccess.create_temp("baits-trial-XXXXXX")
	g = load("res://Lake.tscn").instantiate()
	g.save_path = folder.get_current_dir().path_join("journal.json")
	g.aquarium_save_path = folder.get_current_dir().path_join("decor.json")
	g._shop_profile_dir = folder.get_current_dir()
	root.add_child(g)
	# All of it bought: this is about using it (buying is PurseTrial).
	g.f.purse.bait = {"shrimp": 99, "paste": 99, "maggot": 99, "corn": 99, "minnow": 20}
	await process_frame
	var f = g.f
	f.schools.settle(g.w, f.catalog, f.species_weights, 100)

	var here := []
	for i in f.catalog.size():
		if i < f.species_weights.size() and f.species_weights[i] > 0: here.append(f.catalog[i].species_id)
	check(here.all(func(id): return Baits.TASTE.has(id)), "every kind of the reservoir has its taste")
	var creek: Array = f.catalog.filter(func(row): return f.catalog.find(row) < MapCatalog.find("tidal_flat").species.size() and MapCatalog.find("tidal_flat").species[f.catalog.find(row)] > 0).map(func(row): return row.species_id)
	check(Baits.TASTE.keys().all(func(id): return id in here or id in creek), "and no kind is told apart that no such water holds")
	check(creek.all(func(id): return Baits.TASTE.has(id)), "every kind of the creek has its taste: %s" % str(creek.filter(func(id): return not Baits.TASTE.has(id))))
	check(Baits.TASTE.values().all(func(row): return row.size() == Baits.ORDER.size() + 1) and here.all(func(id): return Baits.TASTE[id].any(func(v): return v >= 1)), "and a bait it likes best")
	for word in [Baits.WORDS, Baits.HINTS, Baits.TOLD]:
		check((Baits.ORDER + [Baits.LIVE]).all(func(id): return word.has(id)), "every bait is spoken of")

	var by := {}
	for row: Array in [["worm", "float", 5], ["paste", "bottom", 7], ["maggot", "float_deep", 3], ["shrimp", "bottom", 12], ["corn", "bottom", 9], ["minnow", "float", 12]]:
		var out := shares(row[0], row[1], row[2])
		by[row[0]] = out
		var top: Array = out.keys().filter(func(k): return k != "wait")
		top.sort_custom(func(a, b): return out[a] > out[b])
		var said := PackedStringArray()
		for id: String in top.slice(0, 6): said.append("%s %.0f%%" % [f.catalog[f.catalog.find_custom(func(r): return r.species_id == id)].name, out[id] * 100.0])
		print("BAITS %-6s %s %d: %s | wait x%.2f" % [row[0], row[1], row[2], ", ".join(said), out.wait])
		check(here.all(func(id): return out[id] > 0.0), "%s shuts none out" % row[0])
	# The same rig and hook, only the bait changed.
	var same := {}
	for bait: String in Baits.ORDER + [Baits.LIVE]: same[bait] = shares(bait, "bottom", 9)
	check(same.corn["mid_latitude_carp"] > same.worm["mid_latitude_carp"] * 1.5, "corn is for carp: %.2f to %.2f" % [same.corn["mid_latitude_carp"], same.worm["mid_latitude_carp"]])
	check(by.corn.wait > by.worm.wait + .1, "and a longer wait: x%.2f to x%.2f" % [by.corn.wait, by.worm.wait])
	var hunts := func(out: Dictionary) -> float:
		var sum := 0.0
		for id: String in ["mid_latitude_catfish", "northern_snakehead", "mandarin_fish", "largemouth_bass", "predatory_carp", "mid_latitude_bass", "mid_latitude_trout_or_salmon"]: sum += out[id]
		return sum
	check(hunts.call(same.minnow) > hunts.call(same.worm) * 1.5 and hunts.call(same.minnow) > .6, "a live fish is for hunters: %.2f to %.2f" % [hunts.call(same.minnow), hunts.call(same.worm)])
	check(same.minnow["mid_latitude_carp"] < .15, "and not for carp: %.3f" % same.minnow["mid_latitude_carp"])
	check(by.maggot["bingeo"] > by.worm["bingeo"] * 2.0, "maggots are for the small ones")

	# The giants on worms and the first hook: once in a long while.
	# Over thirty days, when every kind has had its full turns.
	var long := shares("worm", "float", 5, 30)
	var rare: float = long["mid_latitude_catfish"] + long["northern_snakehead"]
	print("BAITS catfish and snakehead on worm and first hook: one bite in %d" % roundi(1.0 / rare))
	check(rare > .0004 and rare < .005, "the giants take a worm on the first hook once in a long while: %.4f" % rare)

	# B and N open the tackle page on the bait cell and change nothing by
	# themselves; the page lists every bait at this water and the live fish,
	# and left/right plus Enter picks one.
	g.menu("play")
	await process_frame
	var was_msg: String = g.message.text
	press(KEY_B)
	check(g.screen == "gear" and g.tackle_bench.picked == CELL_BAIT and f.chosen_bait() == "worm", "B opens the bait cell and changes nothing")
	var listed: Array = g.tackle_bench.options().map(func(one): return one.id)
	check(listed == Baits.ORDER + [Baits.LIVE], "the bait list holds them all and the live fish last: %s" % [listed])
	var seen: Array = []
	for i in listed.size():
		press(KEY_RIGHT)
		press(KEY_ENTER)
		seen.append(f.chosen_bait())
	check(seen == ["shrimp", "paste", "maggot", "corn", "minnow", "worm"], "right and Enter go round them all: %s" % [seen])
	check(g.message.text == was_msg, "the bait list speaks on the page, not on the water")
	check(g.tackle_bench.options().filter(func(one): return one.chosen).map(func(one): return one.id) == ["worm"], "the chosen bait is marked")
	press(KEY_B)
	check(g.screen == "play", "B again goes back to the water")
	press(KEY_N)
	check(g.screen == "gear" and g.tackle_bench.picked == CELL_BAIT and f.chosen_bait() == "worm", "N opens the bait cell without putting the live fish on")
	press(KEY_ESCAPE)
	check(g.screen == "play", "Esc goes back to the water")
	g.menu("play")

	# At the shallow edge, past every station, a bait is still told apart.
	f.hook_size = f.Hooks.DEFAULT
	f.spot_conditions = {}
	var edge := func(bait: String) -> float:
		var odds: Array = f._species_odds(bait, "bottom", true)
		var all := 0.0
		for w in odds: all += w
		return odds[f.catalog.find_custom(func(r): return r.species_id == "bingeo")] / all
	check(edge.call("corn") < edge.call("maggot") * .1, "no smelt on corn at the edge: %.4f to %.4f" % [edge.call("corn"), edge.call("maggot")])

	# Meal feeds the water most.
	f.ground.clear()
	f.ground.feed(Vector3.ZERO, Baits.CHUM.paste)
	var meal: float = f.ground.gathered(Vector3.ZERO)
	f.ground.clear()
	f.ground.feed(Vector3.ZERO)
	check(meal > f.ground.gathered(Vector3.ZERO) * 1.5, "meal gathers more than a worm")

	# Another water has the old three, and a rod left on corn fishes a worm.
	f.bait = Baits.ORDER.find("corn")
	f.schools.forget(f._bite_traits)
	check(f.bait_count() == 2 and f.chosen_bait() == "worm", "corn stays at the reservoir: " + f.chosen_bait())
	f.next_bait()
	check(f.chosen_bait() == "shrimp", "B goes on from the worm there")
	f.spot_conditions = {}
	f.hook_size = f.Hooks.DEFAULT
	check(f._species_odds("worm", "float", true) == f._species_odds("worm", "float", false), "and the draw there is as it was")

	print("Baits: %d checks, %d failures" % [checks, failures])
	g.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
