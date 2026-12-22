extends SceneTree
## CI: Schools: 10 checks, 0 failures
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
	var somewhere := {}
	for period: String in PERIODS:
		for pair: Array in schools.kept(period):
			if pair[0] >= 0: somewhere[pair[0]] = true
	check(somewhere.size() == lives, "every kind keeps some water in a day: %d of %d" % [somewhere.size(), lives])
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
	for i in today.size(): same += int(today[i][0] == schools.kept("day")[i][0])
	print("SCHOOLS the next day keeps %d of %d" % [same, today.size()])
	check(same > today.size() * .25 and same < today.size(), "the next day is alike but not the same: %d of %d" % [same, today.size()])
	# A real cast reads it, and the shares end with the reservoir.
	g.menu("play")
	g._stand(g.w.spawn())
	f.bail_open = true
	f.click(true, g.p, g.w)
	f.power = .6
	f.click(false, g.p, g.w)
	check(f.phase == "flight" and f.spot_conditions.get("school") == "here", "a cast is told whose water it lands in")
	f.cancel()
	check(g.travel("fuji_lake"), "travel away")
	f.bail_open = true
	f.click(true, g.p, g.w)
	f.power = .6
	f.click(false, g.p, g.w)
	check(not f.spot_conditions.has("school"), "other places have no schools yet")
	print("Schools: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
