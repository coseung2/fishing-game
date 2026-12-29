extends "res://tools/CheckedTree.gd"
## CI: Schools: 22 checks, 0 failures
## The reservoir's schools: the same water at the same hour gives the same few
## kinds, another bank or hour gives others, and no kind is shut out.
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/SchoolsTrial.gd
const Schools := preload("res://scripts/fishing/Schools.gd")
const PERIODS := ["dawn", "day", "dusk", "night"]
var checks := 0
var failures := 0
var g


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SCHOOLS_FAIL: ", what)


func _initialize() -> void: run.call_deferred()


## The kinds of ten bites at a point, as the game draws them.
func ten(at: Vector2, period: String, rig := "float", bait := "worm") -> Array:
	var f = g.f
	f.bite_conditions = {"time": period, "weather": "clear"}
	f.spot_conditions = f.Spots.conditions(g.w, Vector3(at.x, 0, at.y), 1 << 30)
	f._spot_place = "sanbit_reservoir"
	if f.schools.tell(f._bite_traits, at.x, at.y, period): f.spot_conditions["school"] = "here"
	var out := []
	for i in 10: out.append(f._draw_species(bait, rig))
	return out


func kinds(rows: Array) -> int:
	var seen := {}
	for row in rows: seen[row] = true
	return seen.size()


func most(rows: Array) -> int:
	var best := -1
	for row in rows:
		if best < 0 or rows.count(row) > rows.count(best): best = row
	return best


func run() -> void:
	seed(4711)
	g = load("res://Lake.tscn").instantiate()
	g.save_path = "user://schools-trial/journal.json"
	root.add_child(g)
	await process_frame
	var f = g.f
	var schools = f.schools
	schools.settle(g.w, f.catalog, f.species_weights, 100)
	var lives := 0
	for w in f.species_weights: lives += int(float(w) > 0.0)
	check(schools.stations.size() >= lives, "%d stations for %d kinds" % [schools.stations.size(), lives])
	# Who is about: some of them each day, all of them before long.
	var met := {}
	var fewest := 99
	var fullest := 0
	var sum := 0
	var days_to_all := 0
	var away := 0
	for day in range(100, 130):
		schools.turn(day)
		var somewhere := {}
		for period: String in PERIODS:
			for pair: Array in schools.kept(period):
				if pair[0] >= 0:
					somewhere[pair[0]] = true
					if not schools.about(pair[0], period): away += 1
		fewest = mini(fewest, somewhere.size())
		fullest = maxi(fullest, somewhere.size())
		sum += somewhere.size()
		for row: int in somewhere: met[row] = true
		if days_to_all == 0 and met.size() == lives: days_to_all = day - 99
	print("SCHOOLS %d to %d kinds a day, %.1f on average; all %d within %d days" % [fewest, fullest, sum / 30.0, lives, days_to_all])
	check(fewest >= 11 and fullest <= 26 and sum / 30.0 > 15.0 and sum / 30.0 < 19.0, "about half of them each day")
	check(away == 0, "only kinds about at this hour keep water: %d" % away)
	check(schools._rows.filter(func(row): return f.catalog[row].rarity == "rare").all(func(row): return schools.Feeding.group_of(f.catalog[row].species_id) == "twilight"), "the rare ones hunt at dawn and dusk")
	check(days_to_all > 1 and days_to_all <= 10, "and every kind in its turn: %d days" % days_to_all)
	schools.turn(100)
	# Ten casts at one place and hour.
	var total := 0
	var worst := 0
	var hosts := {}
	var moved := 0
	var tried := 0
	for s in range(0, schools.stations.size(), 3):
		var at: Vector2 = schools.stations[s][0]
		var before := -1
		for period: String in PERIODS:
			var got := ten(at, period)
			total += kinds(got)
			worst = maxi(worst, kinds(got))
			tried += 1
			hosts[most(got)] = true
			if before >= 0 and most(got) != before: moved += 1
			before = most(got)
	var mean := float(total) / tried
	print("SCHOOLS ten casts give %.2f kinds on average, %d at most, over %d places and hours; %d hosts" % [mean, worst, tried, hosts.size()])
	check(mean > 1.6 and mean < 4.2, "ten casts in one spot give a few kinds: %.2f" % mean)
	check(hosts.size() >= 12, "and other spots give others: %d" % hosts.size())
	check(moved > tried / 4, "the hour changes who is there: %d of %d" % [moved, tried])
	# The same tomorrow, but not quite.
	var today: Array = schools.kept("day").duplicate(true)
	schools.settle(g.w, f.catalog, f.species_weights, 100)
	check(schools.kept("day") == today, "one day has one lay-out")
	schools.settle(g.w, f.catalog, f.species_weights, 101)
	var same := 0
	var could := 0
	for i in today.size():
		if today[i][0] < 0 or not schools.about(today[i][0]): continue
		could += 1
		same += int(today[i][0] == schools.kept("day")[i][0])
	print("SCHOOLS the next day keeps %d of the %d whose fish are still about" % [same, could])
	check(same > could * .3 and same < today.size(), "a kind comes back to much the same water: %d of %d" % [same, could])
	# A real cast reads it, and the shares end with the reservoir.
	g.menu("play")
	g._stand(g.w.spawn())
	f.bail_open = true
	f.click(true, g.p, g.w)
	f.power = .6
	f.click(false, g.p, g.w)
	check(f.phase == "flight" and f.spot_conditions.get("school") == "here", "a cast is told whose water it lands in")
	f.cancel()
	# The outing's own midnight brings other fish; the keeper has seen them.
	var before: int = schools.day
	g.clock.set_minute(1439.95)
	g._tick_conditions(1.0)
	check(schools.day != before and schools.day == g._day_out() and g.clock.minute < 1.0, "midnight turns the day")
	schools.turn(100)
	while schools.today(["uncommon"]).is_empty(): schools.turn(schools.day + 1)
	var told: Array = g._station_page(&"today").filter(func(row: Dictionary) -> bool: return row.title == "오늘 본 물고기")
	check(told.size() == 1 and "처음 보는 물고기 %d종" % schools.today(["uncommon"]).size() in told[0].text, "the keeper tells of them, and not their names: %s" % [told])
	# Neither a lure nor the shallow edge gets round it.
	var bass: int = f.catalog.find_custom(func(r): return r.species_id == "largemouth_bass")
	while schools.about(bass): schools.turn(schools.day + 1)
	f.bite_conditions = {"time": "dawn", "weather": "clear"}
	f.spot_conditions = {}
	var out_of_day := [f._species_odds("lure", "lure", true)[bass], f._species_odds("minnow", "float", true)[bass]]
	while not schools.about(bass): schools.turn(schools.day + 1)
	var on_the_day := [f._species_odds("lure", "lure", true)[bass], f._species_odds("minnow", "float", true)[bass]]
	for i in 2: check(out_of_day[i] > 0.0 and out_of_day[i] < on_the_day[i] * .1, "a bass that is away seldom takes %s: %.3f to %.3f" % [["a lure", "a bait at the edge"][i], out_of_day[i], on_the_day[i]])
	# The lake under Fuji has its own: its few kinds are all about every day, and
	# the reservoir comes back from there as it was.
	schools.settle(g.w, f.catalog, f.species_weights, 100)
	var home := [schools.stations.duplicate(true), schools.kept("day").duplicate(true), schools.shares(0.0, 12.0, "day")]
	check(g.travel("fuji_lake") and schools.smelt != null, "travel to the lake under Fuji")
	var five: Array = range(f.species_weights.size()).filter(func(row): return f.species_weights[row] > 0)
	var missing := 0
	for day in range(100, 110):
		schools.turn(day)
		for row in five: missing += int(not schools.about(row, "night"))
	check(five.size() == 5 and missing == 0, "its five kinds are there on any day")
	check(g.travel("sanbit_reservoir") and schools.smelt == null, "and back")
	schools.settle(g.w, f.catalog, f.species_weights, 100)
	check([schools.stations, schools.kept("day"), schools.shares(0.0, 12.0, "day")] == home, "the reservoir keeps its own schools")
	check(g.travel("mist_valley"), "travel away")
	check(schools.about(0) and schools.about(0, "night"), "new maps do not inherit the reservoir daily closure")
	f.bail_open = true
	f.click(true, g.p, g.w)
	f.power = .6
	f.click(false, g.p, g.w)
	check(not f.spot_conditions.has("school"), "new maps never opt into the reservoir default-hook condition")
	print("Schools: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
