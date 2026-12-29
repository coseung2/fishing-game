extends "res://tools/CheckedTree.gd"
## CI: (?m)^CYPRESS_THREE_RODS_TRIAL: [1-9]\d* checks, 0 failures$
## Why one goes to the cypress lake: after dark three rods lie out from one
## place on the pier, on the shallow ledge, beside a flooded trunk and in the
## deep channel, and a different catfish comes to each. By day the same trees
## hold crappie. Fished in the built place, through the game's own casts, rod
## stands and bite tables. Saves live in a fresh user:// folder.
const Styles := preload("res://scripts/fishing/Styles.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const PLACE := "cypress_bayou"
const CATS := {"edge": "channel_catfish", "sunken": "flathead_catfish", "deep": "blue_catfish"}
## How many bites are drawn at each water to try the table.
const DRAWS := 500

var checks := 0
var failures := 0
var g


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CYPRESS_THREE_RODS_FAIL: ", what)


func row_of(id: String) -> int:
	return g.f.catalog.find_custom(func(row: Dictionary) -> bool: return row.species_id == id)


## What bites on a rig in a kind of water at an hour: share by species id, from
## the very table a cast draws from.
func shares(rig: String, spot: String, period: String) -> Dictionary:
	var f = g.f
	f.bite_conditions = {"time": period, "weather": "clear"}
	f.spot_conditions = {"spot": spot}
	f._spot_place = PLACE
	var odds: Array = f._species_odds("worm", rig, true)
	var all := 0.0
	for one in odds: all += float(one)
	var out := {}
	for i in odds.size():
		if odds[i] > 0.0: out[str(f.catalog[i].species_id)] = float(odds[i]) / all
	return out


## The same water, bitten: the share of so many draws that one kind took.
func drawn(rig: String, spot: String, period: String, id: String) -> float:
	shares(rig, spot, period)
	var row := row_of(id)
	var n := 0
	for i in DRAWS: n += int(g.f._draw_species("worm", rig) == row)
	return float(n) / DRAWS


func most(among: Array, from: Dictionary) -> String:
	var best := ""
	for id: String in among:
		if best == "" or float(from.get(id, 0.0)) > float(from.get(best, 0.0)): best = id
	return best


## The nearest water of a kind to stand off from, reached by a cast from here.
func water(from: Vector3, spot: String) -> Vector3:
	var best := Vector3.INF
	for ix in range(-26, 27):
		for iz in range(-26, 27):
			var at := Vector3(from.x + ix, 0, from.z + iz)
			var far := Vector2(ix, iz).length()
			if far < 5.0 or far > 24.0 or g.w.cast_blocked(at) or g.w.height(at.x, at.z) > -.4: continue
			if Spots.classify(g.w, at) != spot: continue
			if far < Vector2(best.x - from.x, best.z - from.z).length() or not best.is_finite(): best = at
	return best


func cast(at: Vector3) -> bool:
	var f = g.f
	var way: Vector3 = at - g.p.eye.global_position
	g.p.rotation.y = atan2(-way.x, -way.z)
	g.p.force_update_transform()
	f.bail_open = true
	f.click(true, g.p, g.w)
	var far := Vector2(way.x, way.z).length()
	f.power = pow(maxf(0.0, far - f.NEAR_M) / (f.FAR_M - f.NEAR_M), 1.0 / 1.15)
	f.click(false, g.p, g.w)
	if f.phase != "flight": return false
	f.timer = f.FLIGHT_S - .02
	for i in 3: await physics_frame
	return f.phase == "wait"


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
	await physics_frame


func run() -> void:
	seed(20261224)
	var folder := "user://cypress-rods-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_absolute(folder)
	g = load("res://Lake.tscn").instantiate()
	g.save_path = folder.path_join("journal.json")
	g.aquarium_save_path = folder.path_join("tank.json")
	root.add_child(g)
	await process_frame
	check(g.travel(PLACE), "to the cypress lake")
	var world = g.w
	# The bayou's own shares: its catfish raised, the sunfish kept for the day.
	var shares_table := {"channel_catfish": 4, "blue_catfish": 2, "flathead_catfish": 2, "bluegill": 4, "redear_sunfish": 4,
		"largemouth_bass": 3, "black_crappie": 3, "white_crappie": 3, "warmouth": 3, "mid_latitude_carp": 2,
		"alligator_gar": 1, "bowfin": 2, "chain_pickerel": 2, "freshwater_drum": 2, "spotted_gar": 2}
	var wrong_shares: Array = shares_table.keys().filter(func(id: String) -> bool: return int(g.f.species_weights[row_of(id)]) != int(shares_table[id]))
	check(wrong_shares.is_empty() and g.f.species_weights.filter(func(w): return int(w) > 0).size() == shares_table.size(),
		"the bayou weights match the table: %s" % str(wrong_shares))

	# The water by its trees.
	var around := {"sunken": 0, "other": 0}
	var ledge := 0
	var by_hand := 0
	for trunk: Vector3 in world._trunks:
		for i in 12:
			var way := Vector2.from_angle(TAU * i / 12.0)
			for off: float in [1.0, 2.2]:
				var at := Vector3(trunk.x + way.x * (trunk.y + off), 0, trunk.z + way.y * (trunk.y + off))
				if world.height(at.x, at.z) > -world.TREE_DEEP: continue
				around["sunken" if Spots.classify(world, at) == "sunken" else "other"] += 1
	for i in 240:
		var a := TAU * i / 240.0
		for off in range(1, 20):
			var r: float = world.radius_at(a) - off
			var at := Vector3(world.CENTER.x + cos(a) * r, 0, world.CENTER.z + sin(a) * r)
			var deep: float = -world.height(at.x, at.z)
			var near := false
			for trunk: Vector3 in world._trunks: near = near or Vector2(at.x - trunk.x, at.z - trunk.z).length() <= trunk.y + world.TREE_RING
			if near: continue
			if deep >= world.LEDGE.x and deep <= world.LEDGE.y:
				ledge += 1
				by_hand += int(Spots.classify(world, at) == "edge")
			elif deep > 0.0 and deep < world.LEDGE.x: check(Spots.classify(world, at) == "shallows", "the margin itself is shallows: %.2f m" % deep)
	check(around.sunken > 300 and around.other == 0, "water round a flooded trunk is a drowned tree: %s" % around)
	check(ledge > 300 and by_hand == ledge, "the bank's foot is the ledge: %d of %d" % [by_hand, ledge])
	var end := Vector3(0, 0, world.spawn().position.z - 4.0)
	check(Spots.classify(world, end) == "deep", "off the pier's end it is deep: %s" % Spots.classify(world, end))

	# Night: a catfish of its own in each water, and all three worth a rod.
	var kinds := {}
	for period in ["day", "dusk", "night"]:
		for spot: String in CATS:
			var got := shares("bottom", spot, period)
			print("CYPRESS %-5s %-6s channel %4.1f%%  blue %4.1f%%  flathead %4.1f%%" % [period, spot, got.get("channel_catfish", 0.0) * 100.0, got.get("blue_catfish", 0.0) * 100.0, got.get("flathead_catfish", 0.0) * 100.0])
			if period == "day": continue
			var top := most(CATS.values(), got)
			if period == "night": kinds[top] = true
			check(top == CATS[spot], "%s at %s: the catfish there is %s, not %s" % [spot, period, CATS[spot], top])
			check(most(got.keys(), got) == CATS[spot], "%s at %s: and nothing bites oftener: %s" % [spot, period, most(got.keys(), got)])
	check(kinds.size() == 3, "three rods, three catfish: %s" % [kinds.keys()])
	for spot: String in CATS:
		var told: float = shares("bottom", spot, "night")[CATS[spot]]
		var took := drawn("bottom", spot, "night", CATS[spot])
		print("CYPRESS night %-6s %s took %.1f%% of %d bites, %.1f%% by the table" % [spot, CATS[spot], took * 100.0, DRAWS, told * 100.0])
		check(absf(told - took) < .08, "and the bites follow the table: %.3f, %.3f" % [told, took])
	var by_night := shares("bottom", "edge", "night")
	var by_day := shares("bottom", "edge", "day")
	check(float(by_night.channel_catfish) > .30 and float(by_day.channel_catfish) < float(by_night.channel_catfish) * .5, "the ledge is for the night: %.3f to %.3f" % [by_day.channel_catfish, by_night.channel_catfish])
	check(Styles.fit(PLACE, "bottom", "edge", "day").is_empty() and Styles.fit(PLACE, "bottom", "sunken", "day").is_empty(), "by day neither rule holds")

	# Day: the same trees, another fishing.
	var float_day := shares("float_deep", "sunken", "day")
	var float_night := shares("float_deep", "sunken", "night")
	var crappie := func(got: Dictionary) -> float: return float(got.get("black_crappie", 0.0)) + float(got.get("white_crappie", 0.0))
	print("CYPRESS crappie by the trees on the deep float: day %.1f%%, night %.1f%%" % [crappie.call(float_day) * 100.0, crappie.call(float_night) * 100.0])
	check(crappie.call(float_day) > .28 and crappie.call(float_night) < crappie.call(float_day) * .8, "crappie hold by the trees in daylight")

	# One place on the pier from which all three can be laid.
	g.clock.start_outing("night")
	g._sync_bite_conditions()
	g.menu("play")
	g.pointer.mode = "drag"
	var stood := Vector3.INF
	var targets := {}
	for z in range(20, 6, -1):
		var from := Vector3(0, world.DECK + .7, z)
		targets = {}
		for spot: String in CATS:
			var at := water(from, spot)
			if at.is_finite(): targets[spot] = at
		if targets.size() == 3:
			stood = from
			break
	check(stood.is_finite(), "somewhere on the pier all three waters are in reach")
	if stood.is_finite():
		g.p.position = stood
		for i in 30: await physics_frame
		var codes := [KEY_1, KEY_2, KEY_3]
		var landed := {}
		for slot in 3:
			var spot: String = CATS.keys()[slot]
			if g.camp.hand != slot: await key(codes[slot])
			g.f.set_rig("bottom")
			check(await cast(targets[spot]), "rod %d is cast to the %s" % [slot + 1, spot])
			landed[slot] = g.f.spot_conditions.get("spot", "open")
			g.f.timer = -200.0
			await key(codes[slot])
		print("CYPRESS from the pier at z=%.0f: %s, lying in %s" % [stood.z, targets, landed])
		check(g.camp.laid_count() == 3 and g.camp.hand == -1, "three rods lie out on the pier: %d" % g.camp.laid_count())
		for slot in 3:
			var spot: String = CATS.keys()[slot]
			check(landed[slot] == spot and g.camp.casts[slot].kept.spot_conditions.get("spot") == spot and g.camp.casts[slot].kept.rig == "bottom", "rod %d fishes the %s: %s" % [slot + 1, spot, landed[slot]])
			check(g.camp.stands[slot].global_position.y > world.DECK - .1, "stand %d is on the planks" % (slot + 1))
		# Each bell is its own, so the ear knows which catfish it is.
		var notes := {}
		for slot in 3: notes[g.camp.BiteAlarm.NOTES[slot]] = true
		check(notes.size() == 3, "three bells, three notes")

	# The request.
	var book = g.f.catch_log
	var request := Requests.find("channel_night")
	check(Purse.REQUESTS.has("channel_night") and not request.is_empty(), "the request is there and pays")
	book.add({"species": "channel_catfish", "cm": 45.0, "place": PLACE, "rig": "bottom", "bait": "worm", "time": "day"})
	check(not Requests.done(book, g.f.catalog, request), "a channel catfish by day does not count")
	book.add({"species": "channel_catfish", "cm": 44.0, "place": PLACE, "rig": "bottom", "bait": "worm", "time": "night"})
	check(Requests.done(book, g.f.catalog, request), "one at night does")
	var homes: Array = load("res://maps/MapCatalog.gd").PLACES.filter(func(place: Dictionary) -> bool: return place.species.size() > row_of("channel_catfish") and int(place.species[row_of("channel_catfish")]) > 0)
	check(homes.size() == 1 and homes[0].id == PLACE, "and it lives nowhere else, so the title is true")

	# The way it is fished, on the card, whole.
	g._open_travel_picker()
	g._travel_to = PLACE
	g.picker.refresh()
	for i in 4: await process_frame
	check(g.picker.way.text == Styles.STYLES[PLACE].tip and g.picker.way.get_line_count() <= 3, "the card tells it in three lines: %d" % g.picker.way.get_line_count())

	g.free()
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("CYPRESS_THREE_RODS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
