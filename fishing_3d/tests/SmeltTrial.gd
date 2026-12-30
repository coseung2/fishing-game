extends "res://tools/CheckedTree.gd"
## CI: (?m)^SMELT_TRIAL: [1-9]\d* checks, 0 failures$
## Why one goes to the lake under Fuji: shoals of smelt go about in the deep
## water, a float let down among them is taken almost at once, and the branched
## rig brings up as many as three. Played in the built place through the game's
## own casts, clock and bite tables; an hour over the shoals is set against an
## hour away from them. What comes up together is kept, logged and paid for
## fish by fish, and nowhere else is anything changed. Saves live in a fresh
## user:// folder.
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Smelt := preload("res://scripts/fishing/Smelt.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const Store := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Land := preload("res://tests/Land.gd")
const PLACE := "fuji_lake"
const STEP := 1.0 / 20.0
## Winding a small fish in, lifting it out and putting it away, for the hour's
## count: seconds for each metre of line and at least (as the game's own fight
## takes, on a steady crank), and the hands' share.
const A_METRE := .84
const AT_LEAST := 6.5
const HANDS := 4.0
## The angler's walk along the shore (m/s).
const WALK := 1.6

## A collection whose disk gives out after so many fish.
class Failing extends "res://scripts/save/ExtendedCollectionStore.gd":
	var left := 0
	func append(row: Dictionary) -> Error:
		if left <= 0: return ERR_FILE_CANT_WRITE
		left -= 1
		return super(row)

var checks := 0
var failures := 0
var g
var f
var bingeo := -1


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SMELT_FAIL: ", what)


func row_of(id: String) -> int:
	return f.catalog.find_custom(func(row: Dictionary) -> bool: return row.species_id == id)


## Stands on the promenade as near as may be to a piece of water, or keeps to a
## spot already taken, and throws there.
func stand_by(at: Vector2) -> Vector3:
	var x := clampf(at.x, -44.0, 22.0)
	return Vector3(x, g.w.WALK + .62, g.w._shore_z(x) + .9)


## The nearest place to that water one can really stand, the jetty too.
var _stands: Array[Vector3] = []
func close_by(at: Vector2) -> Vector3:
	if _stands.is_empty():
		var space: PhysicsDirectSpaceState3D = g.p.get_world_3d().direct_space_state
		for x in range(-70, 71):
			for z in range(-70, 71):
				if g.w.shore(x, z) > 2.5: continue
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 8, z), Vector3(x, -2, z), g.p.collision_mask, [g.p.get_rid()]))
				if not hit.is_empty() and hit.normal.y > .75 and hit.position.y > -.1: _stands.append(hit.position)
	var best := Vector3.INF
	var how := INF
	for one in _stands:
		var far := Vector2(one.x, one.z).distance_squared_to(at)
		if far < how:
			how = far
			best = one
	return best


func throw(at: Vector2) -> bool:
	var way: Vector3 = Vector3(at.x, 0, at.y) - g.p.eye.global_position
	g.p.rotation.y = atan2(-way.x, -way.z)
	g.p.force_update_transform()
	f.bail_open = true
	f.click(true, g.p, g.w)
	var row: Dictionary = f.RigShape.of(f.rig, PLACE)
	f.power = clampf(pow(maxf(0.0, Vector2(way.x, way.z).length() - row.near) / (row.far - row.near), 1.0 / f.RigShape.CURVE), 0.0, 1.0)
	f.click(false, g.p, g.w)
	return f.phase == "flight"


func tick(dt: float) -> void:
	g.clock.advance(dt)
	g._sync_bite_conditions()
	f.tick(dt, g.p, null, g.w)


## An hour's fishing: cast after cast at a shoal, following the nearest one, or
## at deep water that no shoal is near. {fish, smelt, casts}.
func hour(among: bool, rig: String, bait: String) -> Dictionary:
	var out := {"fish": 0, "smelt": 0, "casts": 0, "walked": 0.0}
	var schools = f.schools
	g.clock.start_outing("day")
	f.cancel()
	f.set_rig(rig)
	f.minnow_equipped = false
	f.bait = f.baits.find(bait)
	g._sync_bite_conditions()
	var left := 3600.0
	var stood := Vector3.INF
	while left > 0.0:
		# Where to: the nearest shoal, or the emptiest deep water.
		var to := Vector2.INF
		var how := INF
		var tries: Array = range(Smelt.SHOALS).map(func(k: int) -> Vector2: return schools.smelt.at(k, g.clock.minute))
		if not among:
			tries = []
			for water: PackedVector2Array in schools.smelt.waters:
				for at in water:
					var near := INF
					for k in Smelt.SHOALS: near = minf(near, schools.smelt.at(k, g.clock.minute).distance_to(at))
					if near > 9.0: tries.append(at)
		for at: Vector2 in tries:
			var from := close_by(at)
			if Vector2(from.x, from.z).distance_to(at) > float(f.RigShape.of(rig, PLACE).far) + 1.0: continue
			var far := from.distance_to(stood) if stood.is_finite() else 0.0
			if far < how:
				how = far
				to = at
		if not to.is_finite():
			# None within a throw of any place to stand: one waits for them.
			left -= 20.0
			g.clock.advance(20.0)
			continue
		var there := close_by(to)
		if not stood.is_finite(): stood = there
		var walk := there.distance_to(stood)
		if walk > 4.0:
			out.walked += walk
			left -= walk / WALK
			g.clock.advance(walk / WALK)
			stood = there
		g.p.position = stood
		if f.purse != null: f.purse.bait[bait] = 50
		if not throw(to):
			left -= 2.0
			continue
		out.casts += 1
		left -= 1.5
		var gone := 0.0
		while f.phase in ["flight", "wait"] and gone < 120.0 and left > 0.0:
			if f.phase == "wait" and f.bail_open: f.toggle_bail()
			# The shoal is seen to go: the line comes in and goes after it.
			if among and f.phase == "wait" and not schools.among(f.target.x, f.target.z): break
			tick(STEP)
			gone += STEP
			left -= STEP
		if f.phase == "bite":
			while f.phase == "bite" and f.timer < f.strike_window().x + .25: tick(STEP)
			f.click(true, g.p, g.w)
		if f.phase == "fight":
			var n: int = 1 + f.strung.size()
			out.fish += n
			if f.index == bingeo: out.smelt += n
			var home := maxf(AT_LEAST, Vector2(f.target.x - f.start.x, f.target.z - f.start.z).length() * A_METRE) + HANDS
			left -= home
			g.clock.advance(home)
		else: left -= 3.0
		f.cancel()
	return out


## A string of so many on the card, as the bank hands it over.
func land(longs: Array) -> void:
	f.index = bingeo
	f._cast_rig = Rigs.STRING.rig
	f._cast_bait = "worm"
	f._spot_place = PLACE
	f._cast_spotted = true
	f.spot_conditions = {"spot": "deep"}
	f.hooked_cm = longs[0]
	f.appearance_seed = 70 + checks
	f.strung.assign(longs.slice(1).map(func(cm: float) -> Dictionary: return {"cm": cm, "seed": int(cm * 100.0)}))
	f.phase = "land"
	f.reached = 0.0
	f._landed_at_bank()
	g.landing._process(2.1)


func run() -> void:
	seed(1707)
	var folder := "user://smelt-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_absolute(folder)
	g = load("res://Lake.tscn").instantiate()
	g.save_path = folder.path_join("journal.json")
	g.aquarium_save_path = folder.path_join("tank.json")
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	g.landing.set_process(false)
	f = g.f
	bingeo = row_of("bingeo")

	elsewhere()
	check(g.travel(PLACE), "to the lake under Fuji")
	g.menu("play")
	g.pointer.mode = "drag"
	g.set_process(false)
	g.set_physics_process(false)
	await water()
	string()
	hours()
	await records(folder)
	await requests()

	g._open_travel_picker()
	g._travel_to = PLACE
	g.picker.refresh()
	for i in 4: await process_frame
	check(g.picker.way.text == Styles.STYLES[PLACE].tip and g.picker.way.get_line_count() <= 3, "the card tells it in three lines: %d" % g.picker.way.get_line_count())
	g.free()
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("SMELT_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


## At the reservoir the new rig is the deep float under another name.
func elsewhere() -> void:
	check(f.schools.smelt == null and not g.w.has_node("SmeltShoals"), "no shoals at the reservoir")
	var way := {}
	for rig: String in ["float_deep", Rigs.STRING.rig]:
		seed(99)
		f.bite_conditions = {"time": "day", "weather": "clear"}
		f.spot_conditions = {"spot": "deep"}
		f._spot_place = "sanbit_reservoir"
		f.schools.settle(g.w, f.catalog, f.species_weights, 100)
		if f.schools.tell(f._bite_traits, 0.0, 10.0, "day"): f.spot_conditions["school"] = "here"
		f._cast_rig = rig
		var told := []
		for i in 30:
			told.append(f._wait_for_bite())
			f.index = f._draw_species("maggot", rig)
			told.append(f.index)
			f.hooked_cm = 9.0
			f._string_up()
			told.append(f.strung.size())
			f.index = bingeo
			f._string_up()
			told.append([f.strung.size(), f.hook_on(), f._next_visit()])
		way[rig] = told
	check(way.float_deep == way[Rigs.STRING.rig], "there it waits, draws and lands as the deep float, dice and all")
	f.spot_conditions = {}
	f.strung.clear()
	f._cast_rig = Rigs.DEFAULT


func water() -> void:
	var smelt: Smelt = f.schools.smelt
	check(smelt != null and g.w.has_node("SmeltShoals"), "the smelt are there")
	var all := 0
	var deep := 0
	var reached := 0
	for own: PackedVector2Array in smelt.waters:
		check(own.size() >= 12, "each shoal has water to go about in: %d" % own.size())
		for at in own:
			all += 1
			deep += int(Spots.classify(g.w, Vector3(at.x, 0, at.y)) == "deep")
			var from := stand_by(at)
			reached += int(Vector2(from.x, from.z).distance_to(at) <= f.FAR_M - 2.0)
	check(deep == all, "all of it is deep, where the lake's way of fishing holds: %d of %d" % [deep, all])
	check(reached == all, "and within an ordinary cast of the promenade: %d of %d" % [reached, all])
	check(f.schools.stations.is_empty() and f.schools._rows.is_empty(), "Fuji keeps no station schools")
	var rows: Dictionary = f.schools.shares(0.0, 12.0, "day")
	check(rows.size() == 1 and rows.has(bingeo), "only the smelt share is left there: %s" % str(rows))
	for id in ["mid_latitude_carp", "mid_latitude_trout_or_salmon", "crucian_carp", "bluegill"]:
		check(not f._bite_traits[id].has("school") and not f._bite_traits[id].has("smelt"), "%s has no station weight at Fuji" % id)
	var jetty := Vector2(-24.0, -6.0)
	check(Spots.classify(g.w, Vector3(-24, 0, -9.5)) == "deep" and not g.w.cast_blocked(Vector3(-24, 0, -9.5)), "off the jetty's end it is deep and open")
	# A day of their going about.
	var stays := {}
	var fastest := 0.0
	var at_jetty := 0
	for k in Smelt.SHOALS:
		var was := smelt.at(k, 0.0)
		for i in range(1, 1440 * 5):
			var now := smelt.at(k, i / 5.0)
			fastest = maxf(fastest, now.distance_to(was))
			if now == was: stays[[k, now]] = true
			was = now
	for i in 1440: at_jetty += int(range(Smelt.SHOALS).any(func(k: int) -> bool: return smelt.at(k, i).distance_to(jetty) < 10.0))
	print("SMELT %d waters; %d places visited in a day; a shoal is within 10 m of the jetty's end %.0f%% of it; crossing at %.1f m/s at most" % [all, stays.size(), at_jetty / 14.4, fastest])
	check(stays.size() > 30, "they do not keep to one place: %d" % stays.size())
	check(fastest < 3.0, "and swim there, never jump: %.2f m in a second" % fastest)
	check(at_jetty > 144 and at_jetty < 1300, "the jetty's end sees them often, not always: %d" % at_jetty)
	var before := range(Smelt.SHOALS).map(func(k: int) -> Vector2: return smelt.at(k, 1440.0))
	var day: int = f.schools.day
	f.schools.turn(day + 1)
	check(range(Smelt.SHOALS).all(func(k: int) -> bool: return smelt.at(k, 0.0).distance_to(before[k]) < .01), "midnight does not move them")
	f.schools.turn(day)
	# What is seen is where they are.
	var seen = g.w.get_node("SmeltShoals")
	for minute: float in [600.0, 777.0, 1100.0]:
		g.clock.set_minute(minute)
		g._sync_bite_conditions()
		seen._process(.05)
		for k in Smelt.SHOALS:
			var fish: Vector3 = seen._shoals[k].nodes[0].position
			check(Vector2(fish.x, fish.z).distance_to(smelt.at(k, minute)) < 1.0 and seen._shoals[k].nodes[0].multimesh.instance_count >= 200, "shoal %d is seen where it bites" % k)
	# The table: over a shoal nearly every bite is a smelt; the others live on.
	f.bite_conditions = {"time": "day", "weather": "clear"}
	f._spot_place = PLACE
	var share := {}
	for among: bool in [true, false]:
		var at := smelt.at(0, f.schools.minute)
		if not among: at = Array(smelt.waters[0]).filter(func(one: Vector2) -> bool: return range(Smelt.SHOALS).all(func(k: int) -> bool: return smelt.at(k, f.schools.minute).distance_to(one) > 9.0))[0]
		f.spot_conditions = Spots.conditions(g.w, Vector3(at.x, 0, at.y), 1 << 30)
		f._read_schools(g.w, Vector3(at.x, 0, at.y))
		check(f.spot_conditions.has("shoal") == among and f.spot_conditions.get("smelt", "") == ("among" if among else "away"), "a cast is told whether it lies among them")
		for rig: String in [Rigs.STRING.rig, "float"]:
			var odds: Array = f._species_odds("worm", rig, true)
			share[[among, rig]] = float(odds[bingeo]) / odds.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)
			for id in ["mid_latitude_carp", "mid_latitude_trout_or_salmon", "crucian_carp", "bluegill"]: check(float(odds[row_of(id)]) > 0.0, "%s still bites" % id)
	print("SMELT share of the bites: branched rig and worm %.0f%% over a shoal, %.0f%% away; plain float and worm %.0f%%, %.0f%%" % [share[[true, Rigs.STRING.rig]] * 100.0, share[[false, Rigs.STRING.rig]] * 100.0, share[[true, "float"]] * 100.0, share[[false, "float"]] * 100.0])
	check(share[[true, Rigs.STRING.rig]] > .9 and share[[true, "float"]] > .8 and share[[false, "float"]] < .1, "a shoal is what bites where it is, and hardly anywhere else")
	# Outside a shoal the smelt's ELSEWHERE share rides on every castable cell.
	swept()
	# Fuji keeps the free worm and shrimp of other non-school waters.
	f.spot_conditions = {"spot": "deep"}
	check(not f._tells_baits() and f.bait_count() == 2 and not f.counts_bait(), "Fuji keeps other waters' free baits: %d baits" % f.bait_count())
	f.bait = f.baits.find("maggot")
	check(f.chosen_bait() == "worm", "and no bought bait is put on there: %s" % f.chosen_bait())
	f.bait = 0
	f.spot_conditions = {}
	await process_frame


## Every water cell a float can reach at Fuji: from a place the angler can
## stand within the walk radius, within an ordinary cast.
func reachable_water() -> Array:
	var bound: float = g.w.walk_radius
	var far: float = f.reach_of(1.0)
	var stands := {}
	var edge := int(ceil(bound / 2.0)) * 2
	var x := -edge
	while x <= edge:
		var z := -edge
		while z <= edge:
			if Vector2(x, z).length() <= bound and g.w.height(x, z) >= 0.0:
				stands[Vector2i(x / 2, z / 2)] = Vector2(x, z)
			z += 2
		x += 2
	for z in range(-6, 7): stands[Vector2i(-12, roundi(float(z) / 2.0))] = Vector2(-24.0, float(z))
	var out: Array[Vector2] = []
	var span := edge + int(ceil(far / 2.0)) * 2
	var reach := int(ceil(far))
	x = -span
	while x <= span:
		var zz := -span
		while zz <= span:
			if g.w.height(x, zz) <= -.12 and not g.w.cast_blocked(Vector3(x, 0, zz)):
				var ok := false
				var dx := -reach
				while dx <= reach and not ok:
					var dz := -reach
					while dz <= reach and not ok:
						var key := Vector2i((x + dx) / 2, (zz + dz) / 2)
						if stands.has(key) and (stands[key] as Vector2).distance_to(Vector2(x, zz)) <= far: ok = true
						dz += 2
					dx += 2
				if ok: out.append(Vector2(x, zz))
			zz += 2
		x += 2
	return out


## Sweep all of it: the smelt condition must be told everywhere, AMONG or
## ELSEWHERE, and ELSEWHERE must be on the smelt's odds away from shoals.
func swept() -> void:
	var water := reachable_water()
	check(water.size() > 500, "the sweep covers the lake the angler can cast on: %d cells" % water.size())
	var missed := 0
	var wrong := 0
	var beyond := 0
	for at: Vector2 in water:
		f.spot_conditions = Spots.conditions(g.w, Vector3(at.x, 0, at.y), 1 << 30)
		f._read_schools(g.w, Vector3(at.x, 0, at.y))
		var among: bool = f.schools.among(at.x, at.y)
		if f.spot_conditions.get("smelt", "") != ("among" if among else "away") or f.spot_conditions.has("shoal") != among: missed += 1
		if Vector2(at.x, at.y).length() > 60.0: beyond += 1
		if not among:
			var with_share: Array = f._species_odds("worm", "float", true)
			f.spot_conditions.erase("smelt")
			var plain: Array = f._species_odds("worm", "float", true)
			f.spot_conditions["smelt"] = "away"
			if not is_equal_approx(with_share[bingeo], plain[bingeo] * Smelt.ELSEWHERE): wrong += 1
	print("SMELT reachable water sweep: %d cells, %d beyond 60 m, %d in a shoal" % [water.size(), beyond, water.filter(func(at: Vector2) -> bool: return f.schools.among(at.x, at.y)).size()])
	check(missed == 0, "every castable cell says the smelt's shoal state: %d missed" % missed)
	check(wrong == 0, "and every cell away from a shoal takes ELSEWHERE x%.2f: %d wrong" % [Smelt.ELSEWHERE, wrong])
	check(beyond > 100, "the sweep goes past the old station grid: %d beyond 60 m" % beyond)
	f.spot_conditions = {}


func string() -> void:
	f._spot_place = PLACE
	f._cast_rig = Rigs.STRING.rig
	f.index = bingeo
	var sum := 0
	var counts := {}
	var in_order := true
	for i in 1000:
		f.hooked_cm = 9.0
		f.appearance_seed = 5
		f._string_up()
		var n: int = 1 + f.strung.size()
		sum += n
		counts[n] = int(counts.get(n, 0)) + 1
		var last: float = f.hooked_cm
		for one: Dictionary in f.strung:
			in_order = in_order and one.cm <= last and one.cm > 3.0 and one.seed > 0
			last = one.cm
	print("SMELT a thousand strings: %.3f fish on average, %s" % [sum / 1000.0, counts])
	check(sum > 1500 and sum < 1800 and counts.keys().all(func(n: int) -> bool: return n in [1, 2, 3]) and counts.size() == 3, "one to three, 1.65 on average: %d" % sum)
	check(in_order, "the longest is the one on the card")
	for id in ["mid_latitude_trout_or_salmon", "bluegill", "crucian_carp", "mid_latitude_carp"]:
		f.index = row_of(id)
		var most := 0
		for i in 60:
			f._string_up()
			most = maxi(most, f.strung.size())
		check(most == 0, "a %s comes alone" % id)
	f.index = bingeo
	for rig: String in Rigs.ORDER:
		if rig == Rigs.STRING.rig: continue
		f._cast_rig = rig
		var most := 0
		for i in 60:
			f._string_up()
			most = maxi(most, f.strung.size())
		check(most == 0, "one at a time on %s" % rig)
	f._cast_rig = Rigs.STRING.rig
	check(f.hook_on() == 3, "it has small hooks of its own")
	f.strung.clear()


func hours() -> void:
	if f.catch_log.species().is_empty(): f.catch_log.add({"species": "bluegill", "cm": 15.0, "place": PLACE})
	# Away from a shoal the wait is the plain 11~34 s, with no empty-water 1.6x.
	f._spot_place = PLACE
	f.spot_conditions = {}
	var shortest := 999.0
	var longest := 0.0
	for i in 200:
		var waited: float = f._wait_for_bite()
		shortest = minf(shortest, waited)
		longest = maxf(longest, waited)
	check(shortest >= 11.0 and longest <= 34.0 and longest > 20.0, "away from a shoal the wait is %.1f~%.1f s" % [shortest, longest])
	# Where the shoals go is drawn from the day, and the game's day is the real
	# date: on some a round of them takes twice the walking. Four days of our own.
	var today: int = f.schools.day
	var over := {}
	var away := {}
	var plain := {}
	for day: int in [101, 202, 303, 404]:
		f.schools.turn(day * 64)
		seed(day)
		var one := [hour(true, Rigs.STRING.rig, "worm"), hour(false, Rigs.STRING.rig, "worm"), hour(true, "float", "worm")]
		print("SMELT day %d: %s" % [day, one])
		for i in 3:
			for key: String in one[i]: [over, away, plain][i][key] = [over, away, plain][i].get(key, 0) + one[i][key] / 4.0
	f.schools.turn(today)
	print("SMELT an hour with the branched rig over the shoals: %s" % over)
	print("SMELT an hour with the same away from them: %s" % away)
	print("SMELT an hour over the shoals with the plain float and a worm: %s" % plain)
	check(over.smelt > 100, "over the shoals they come by the dozen: %d" % over.smelt)
	check(over.fish > away.fish * 2 and over.smelt > away.smelt * 2, "finding them is what counts: %d to %d" % [over.fish, away.fish])
	check(over.smelt > plain.smelt * 2, "and so does the rig: %d to %d" % [over.smelt, plain.smelt])
	check(away.fish > 10, "yet nobody goes home without a fish: %d" % away.fish)


func records(folder: String) -> void:
	g.menu("play")
	g._later_notices.clear()
	var purse = f.purse
	for place: String in ["bag", "tank", "release"]:
		var had := [g.ext_records.size(), f.catch_log.count(), purse.points, purse.paid.size()]
		land([12.4, 10.0, 8.6])
		check(g.screen == "result" and g.strung.size() == 2 and g.landing.more.size() == 2, "three are on the card")
		var worth: int = g._worth(place)
		var expected: int = [12.4,10.0,8.6].reduce(func(sum,cm): return sum+Purse.live_reward(f.catalog[bingeo],cm),0) if place=="bag" else 0
		check(worth==expected and (g.card._live_count==3 and g.card._live_value==expected if place=="bag" else true),"three small fish pay half only when put into the bait bucket")
		g.decide(place)
		if place == "release":
			check(g.screen == "release" and g.landing.more.size() == 2, "all three go back")
			g.landing._process(1.2)
		check(g.screen == "play" and g.pending.is_empty() and g.strung.is_empty() and g.landing.more.is_empty(), "one choice puts them all away")
		check(g.message.text.begins_with({"bag": "어망에 담음 3마리", "tank": "수족관 입수 3마리", "release": "방생 완료 3마리"}[place]), "and says how many: %s" % g.message.text)
		check(("반값 +"+Purse.won(expected) in g.message.text) if place=="bag" else "원" not in g.message.text, "only bait half-reward shown: %s" % g.message.text)
		var rows: Array = g.ext_records.slice(had[0])
		check(rows.size() == 3 and rows.map(func(row: Dictionary) -> float: return snappedf(row.cm, .1)) == [12.4, 10.0, 8.6] and rows.all(func(row: Dictionary) -> bool: return row.place == place and int(row.id) == bingeo), "three records, each its own fish: %s" % [rows])
		check(f.catch_log.count() == had[1] + 3, "three in the log")
		var asked := 0
		for id: String in purse.paid.slice(had[3]): asked += int(Purse.REQUESTS[id])
		check(purse.points == had[2] + asked + expected, "paid once each: %d, %d, %d" % [had[2], worth, purse.points])
		await process_frame
	var last: Dictionary = f.catch_log.recent()[-1]
	check(last.cm == 8.6 and last.rig == Rigs.STRING.rig and last.place == PLACE and last.bait == "worm" and last.spot == "deep", "the log knows how each was caught: %s" % last)
	# One alone is as it always was.
	land([10.4])
	g.decide("bag")
	check(g.message.text.begins_with("어망에 담음") and ("반값 +"+Purse.won(Purse.live_reward(f.catalog[bingeo],10.4))) in g.message.text, "one alone also receives the bait reward: %s" % g.message.text)
	# The file is the same kind of file: an untouched reader takes it whole.
	var again := Store.new(Store.path_for(g.save_path), Store.keys_for(f.catalog))
	check(again.readable() and again.rows.size() == g.ext_records.size() and again.rows.all(func(row: Dictionary) -> bool: return row.keys().all(func(key: String) -> bool: return key in ["id", "species", "cm10", "grams", "place", "appearance_seed"])), "the save's form is unchanged")
	# A disk that gives out in the middle loses nothing and writes nothing twice.
	var had: int = g.ext_records.size()
	var points: int = purse.points
	var bait_before:int=purse.left("minnow")
	var logged: int = f.catch_log.count()
	var failing := Failing.new(Store.path_for(g.save_path), Store.keys_for(f.catalog))
	failing.left = 1
	g.collection = failing
	land([13.0, 11.0, 9.0])
	var worth: int = g._worth("bag")
	g.decide("bag")
	check(g.screen == "result" and g.card.note != "" and snappedf(g.pending.cm, .1) == 11.0 and g.strung.size() == 1 and g.landing.more.size() == 1, "one is safe, two are still on the card")
	check(g.ext_records.size() == had + 1 and f.catch_log.count() == logged + 1, "and only that one is written down")
	failing.left = 9
	g.decide("bag")
	check(g.screen == "play" and g.ext_records.size() == had + 3 and f.catch_log.count() == logged + 3 and purse.points == points+worth and purse.left("minnow")==bait_before+3, "choosing again keeps the rest: %d %d" % [g.ext_records.size() - had, purse.points - points])
	check(worth>0 and ("반값 +"+Purse.won(worth)) in g.message.text and "미끼통" in g.message.text, "all three add bait, paid once including first partial receipt: %s" % g.message.text)
	g.collection = Store.new(Store.path_for(g.save_path), Store.keys_for(f.catalog))


func requests() -> void:
	var request := Requests.find("smelt_30")
	var path := "user://smelt-log-%d.json" % Time.get_ticks_usec()
	var book = CatchLog.new(path)
	check(Purse.REQUESTS.has("smelt_30") and request.count == 30, "thirty smelt are asked for, and paid")
	for i in 40: book.add({"species": "bingeo", "cm": 10.0, "place": "sanbit_reservoir"})
	for i in 29: book.add({"species": "bingeo", "cm": 10.0, "place": PLACE})
	check(not Requests.done(book, f.catalog, request) and Requests.so_far(book, request) == 29, "twenty-nine are not thirty, wherever else more were caught")
	check(Requests.lines(book, f.catalog)[Requests.LIST.find(request)] == "후지산 호숫가에서 빙어 30마리 낚기 (29/30마리)", "and the list counts them")
	var before := Requests.done_ids(book, f.catalog)
	book.add({"species": "bingeo", "cm": 10.0, "place": PLACE})
	check(Requests.done(book, f.catalog, request) and Requests.news(before, book, f.catalog) == "의뢰 완료: 후지산 호숫가에서 빙어 30마리 낚기", "the thirtieth finishes it")
	# Paid for, it stays done though the log lets those fish go.
	book.purse = Purse.new()
	book.purse.pay_requests(Requests.done_ids(book, f.catalog))
	for i in 200: book.add({"species": "bluegill", "cm": 15.0, "place": PLACE})
	check(book.caught("bingeo", PLACE) == 0 and Requests.done(book, f.catalog, request), "and it stays finished")
	for end in ["", ".bak"]:
		if FileAccess.file_exists(path + end): DirAccess.remove_absolute(path + end)
	await process_frame
