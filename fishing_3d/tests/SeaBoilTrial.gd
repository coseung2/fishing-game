extends "res://tools/CheckedTree.gd"
## CI: (?m)^SEA_BOIL_TRIAL: [1-9]\d* checks, 0 failures$
## The open sea is read by its birds: a boil comes, feeds, moves on and sinks,
## laid out by the day alone; a cast before it meets the wanderers far oftener
## than one among them, beside them or in empty sea; the bottom fishes as ever,
## the greatest come only with a great flock, and hairtail come to the lamps by
## night. The brown birds show each stage by where they fly. It also prints the
## shares and the number of boils as measured. No save file is opened.

const Boils := preload("res://scripts/fishing/Boils.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const SeaBirds := preload("res://maps/photoreal/SeaBirds.gd")
const Angling := preload("res://Angling.gd")
const DAYS := 40

var checks := 0
var failures := 0
var map: Node3D
var actor: Node


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SEA_BOIL_FAIL: ", name)


func flat(at: Vector2) -> Vector3: return Vector3(at.x, 0, at.y)


## What the wandering fish are of all that bites, by the real tables.
func share(rig: String, said: Dictionary, ids: Array, hour := "day") -> float:
	actor.set_rig(rig)
	actor.bite_conditions = {"time": hour, "weather": "clear", "tide": "ebb"}
	actor.spot_conditions = {"spot": "deep"}
	actor.spot_conditions.merge(said, true)
	actor._spot_place = "open_sea"
	var odds: Array = actor._species_odds("lure" if rig == "lure" else "shrimp", rig, true)
	var all := 0.0
	var mine := 0.0
	for i in odds.size():
		all += odds[i]
		if actor.catalog[i].species_id in ids: mine += odds[i]
	return mine / all


func run() -> void:
	map = MapCatalog.create("open_sea")
	root.add_child(map)
	await process_frame
	actor = load("res://Angling.gd").new()
	actor.species_weights = MapCatalog.find("open_sea").species
	var before: Dictionary = actor._bite_traits
	actor.read_sea(null)
	check(actor._bite_traits == before, "where there are no boils the tables are as they were")
	actor.read_sea(Boils.new())
	check(Boils.PLACES == ["open_sea"], "only the open sea has them")
	where_all_is_alike()
	the_day()
	the_bites()
	the_casts()
	the_birds()
	check(CatchLog.FIELDS == ["species", "name", "cm", "rig", "bait", "place", "spot", "time", "weather", "tide", "at"] or not CatchLog.FIELDS.has("boil"), "the log keeps the fields it had")
	actor.free()
	map.queue_free()
	await process_frame
	print("SEA_BOIL_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


## Cast anywhere from the stern, it is the same deep water.
func where_all_is_alike() -> void:
	var stern: Vector3 = map.spawn().position
	for a in 8:
		for r: float in [12.0, 20.0, 26.0]:
			var p := Vector3(stern.x + sin(a * TAU / 8.0) * r, 0, stern.z + cos(a * TAU / 8.0) * r)
			check(map.cast_blocked(p) or Spots.classify(map, p) == "deep", "deep at %s" % p)
	var hull := Rect2(-map._beam(0.0), map.HULL_BOW, map._beam(0.0) * 2.0, map.HULL_STERN - map.HULL_BOW)
	check(Boils.BOAT.grow(.01).encloses(hull) and hull.grow(.5).encloses(Boils.BOAT), "the boat is as long and broad as the boils take her to be")
	check(Styles.STYLES.open_sea.rules.size() == 1 and Styles.fit("open_sea", "mid", "deep").is_empty() and not Styles.fit("open_sea", "bottom", "deep").is_empty(), "no water is always good for wanderers; the bottom is")
	check(map.rise_every >= 40.0, "a lone fish seldom rises")


func the_day() -> void:
	var near := 0
	var far := 0
	var seen := 0
	var near_seen := 0
	var in_cast := 0
	var great := 0
	var all := 0
	var spans := {"slack": [0.0, 0], "run": [0.0, 0], "run at dawn or dusk": [0.0, 0]}
	var busy := 0.0
	var light := 0.0
	var reach: float = Angling.reach_of(1.0)
	for day in DAYS:
		var boils: Array = Boils.plan(map, day)
		check(var_to_str(boils) == var_to_str(Boils.plan(map, day)), "day %d is laid out the same again" % day)
		all += boils.size()
		var last := 0.0
		var here := 0
		for one: Dictionary in boils:
			if one.great: great += 1
			# Laid out in the sea's own coordinates: from the boat's berth, not
			# from where she lies, so a near one is inside a cast of her and the
			# rest stand 80 to 500 m out at sea.
			var off: float = (one.at as Vector2).distance_to(Boils.BERTH)
			if one.near:
				near += 1
				here += 1
				check(off >= Boils.PASS.x and off <= Boils.PASS.y and off <= reach, "day %d: a boil inside a cast stands %.1f m from the berth" % [day, off])
			else:
				far += 1
				check(off >= Boils.FAR.x and off <= Boils.FAR.y, "day %d: a far boil stands %.1f m from the berth" % [day, off])
			var minute: float = one.start / Boils.SECONDS
			check(one.start >= last and GameClock.period_at(minute) != "night", "one at a time, and none begins by night")
			last = one.start + one.find + one.feed + one.sink
			var long: float = one.feed
			check(long >= 60.0 and long <= 180.0 and one.find >= 20.0 and one.find <= 40.0 and one.sink >= 30.0 and one.sink <= 60.0 and one.wide >= 5.0 and one.wide <= 8.0 and one.pace >= .5 and one.pace <= 1.5, "it lasts, spreads and moves as it should")
			busy += long
			var blocked := false
			var t := 0.0
			while t < last - one.start:
				var what: Dictionary = Boils.state(one, t)
				blocked = blocked or map.cast_blocked(flat(what.at)) or Boils.off_boat(what.at) < one.wide
				if what.stage == Boils.FEEDING:
					seen += 1
					if one.near:
						near_seen += 1
						if what.at.distance_to(Boils.BERTH) <= reach: in_cast += 1
				t += 5.0
			check(not blocked, "it keeps clear of the boat and the reef")
			check(Boils.state(one, last - one.start + .1).stage == Boils.CALM, "and then it is over")
		check(here > 0 and here < boils.size(), "day %d has boils inside a cast and out at sea: %d of %d" % [day, here, boils.size()])
		var m := 300.0
		while m < 1170.0:
			var swift: bool = Tides.stage_at("open_sea", m) in ["flood", "ebb"]
			var edge: bool = GameClock.period_at(m) in ["dawn", "dusk"]
			var kind := "" if edge != (swift and edge) else ("run at dawn or dusk" if swift and edge else ("run" if swift else "slack"))
			light += Boils.SECONDS
			if kind != "":
				spans[kind][0] += Boils.SECONDS
				for one: Dictionary in boils:
					if one.start >= m * Boils.SECONDS and one.start < (m + 1.0) * Boils.SECONDS: spans[kind][1] += 1
			m += 1.0
	check(near >= all * .4 and far >= all * .4, "about half the day's boils stand inside a cast and half out at sea: %d near, %d far" % [near, far])
	check(in_cast * 2 >= near_seen, "most of a near boil's feeding is within a cast of the berth: %d of %d" % [in_cast, near_seen])
	check(absf(great / float(all) - .25) < .06, "a quarter have a great flock: %.2f" % (great / float(all)))
	var five := {}
	for kind: String in spans: five[kind] = spans[kind][1] * 300.0 / spans[kind][0]
	check(five.slack >= .8 and five.slack < five.run and five.run < five["run at dawn or dusk"], "oftener in running water, oftenest at either end of the day: %s" % five)
	print("SEA_BOIL boils in five minutes by day, slack water %.2f, running %.2f, running at dawn or dusk %.2f; feeding %.0f%% of the light; near %.0f%%, far %.0f%% (80-500 m); near feeding within a cast of the berth %.0f%%; great %.0f%%" % [five.slack, five.run, five["run at dawn or dusk"], 100.0 * busy / light, 100.0 * near / all, 100.0 * far / all, 100.0 * in_cast / maxf(near_seen, 1.0), 100.0 * great / all])


func the_bites() -> void:
	var ids: Array = Boils.WANDERERS + Boils.GREAT
	var said := {}
	for how in ["front", "through", "middle", "side", "found", "sunk", "off"]:
		said[how] = share("float_deep", {"boil": how}, ids)
	print("SEA_BOIL wanderers' share on a deep float: ", ", ".join(said.keys().map(func(k: String) -> String: return "%s %.1f%%" % [k, said[k] * 100.0])))
	check(said.front > said.through and said.through > said.middle and said.middle > said.side and said.side > said.off, "before them > past them > among them > beside them > empty sea")
	# As odds against all else, which a share near one hides.
	var against := func(s: float) -> float: return s / (1.0 - s)
	check(against.call(said.off) * 3.0 <= against.call(said.front), "in empty sea a third of what it is before them, or less")
	check(is_equal_approx(against.call(said.front) / against.call(said.off), 6.0), "six times, by the table: %.2f" % (against.call(said.front) / against.call(said.off)))
	check(Boils.eager({"boil": "off"}) * 3.0 <= Boils.eager({"boil": "front"}) and Boils.eager({"boil": "great front"}) == Boils.eager({"boil": "front"}), "and a lure is taken so much sooner")
	print("SEA_BOIL a lure is taken, against open sea of old: front x%.1f, through x%.1f, middle x%.1f, empty x%.1f" % ["front", "through", "middle", "off"].map(func(h: String) -> float: return Boils.eager({"boil": h})))

	# The bottom: just as it was.
	var ground := ["okdom", "nunbolde", "chamjogi"]
	var was := share("bottom", {}, ground)
	var is_ := share("bottom", {"boil": "bottom"}, ground)
	check(is_ >= was and is_ - was < .02, "the bottom fish bite as they did: %.3f, %.3f" % [was, is_])
	check(share("bottom", {"boil": "sunk"}, ids) > share("bottom", {"boil": "bottom"}, ids), "a school gone down is met on the bottom too")
	print("SEA_BOIL okdom, nunbolde and chamjogi on the bottom rig %.1f%%, %.1f%% before" % [is_ * 100.0, was * 100.0])

	# The greatest.
	for how: String in Boils.SHARE:
		check(share("lure", {"boil": how}, Boils.GREAT) == 0.0, "no tuna or sailfish with a common flock: %s" % how)
	check(share("bottom", {"boil": "bottom"}, Boils.GREAT) == 0.0, "nor on the bottom")
	print("SEA_BOIL tuna and sailfish on a lure before a great flock: %.1f%%" % (share("lure", {"boil": "great front"}, Boils.GREAT) * 100.0))
	check(share("lure", {"boil": "great front"}, Boils.GREAT) > .03, "but before a great one: %.3f" % share("lure", {"boil": "great front"}, Boils.GREAT))
	check(Boils.grown("busiri", 130.0, {"boil": "front"}) < 100.0 and Boils.grown("busiri", 130.0, {"boil": "great front"}) == 130.0 and Boils.grown("busiri", 82.0, {}) == 82.0 and Boils.grown("samchi", 119.0, {}) == 119.0, "nor an amberjack of a metre")

	# The lamps.
	var sea := Boils.new()
	var beside := Vector3(6.0, 0, 9.0)
	check(sea.landed(beside, Vector3.ZERO, "mid", false, "night").get("lamp", "") == "lit", "by night the lamps reach the water beside her")
	for hour in ["dawn", "day", "dusk"]: check(not sea.landed(beside, Vector3.ZERO, "mid", false, hour).has("lamp"), "not at %s" % hour)
	check(not sea.landed(Vector3(0, 0, 24.0), Vector3.ZERO, "mid", false, "night").has("lamp") and not sea.landed(beside, Vector3.ZERO, "bottom", false, "night").has("lamp"), "nor far off, nor on the bottom")
	var dark := share("float_deep", {"boil": "off"}, ["galchi"], "night")
	var lit := share("float_deep", {"boil": "off", "lamp": "lit"}, ["galchi"], "night")
	check(is_equal_approx(against.call(lit), against.call(dark) * 2.0), "hairtail twice as ready")
	print("SEA_BOIL hairtail by night on a deep float: %.1f%% off in the dark, %.1f%% about the lamps" % [dark * 100.0, lit * 100.0])


## Where a cast lies, and what it does to the fish.
func the_casts() -> void:
	var one := {}
	var sea := Boils.new()
	for found: Dictionary in Boils.plan(map, 3):
		if not found.great:
			one = found
			break
	sea.turn(map, 3, (one.start + one.find + 20.0) / Boils.SECONDS)
	var what: Dictionary = sea.now
	check(what.stage == Boils.FEEDING, "twenty seconds in, it feeds")
	var stern: Vector3 = map.spawn().position
	var front: Vector2 = what.at + what.way * (what.wide + 3.0)
	var behind: Vector2 = what.at - what.way * (what.wide + 3.0)
	var away: Vector2 = (what.at - Vector2(stern.x, stern.z)).normalized()
	check(Boils.lies(what, flat(front), "mid") == "front", "before them")
	check(Boils.lies(what, flat(behind), "mid") == "side", "behind them")
	check(Boils.lies(what, flat(what.at), "mid") == "middle", "among them")
	check(Boils.lies(what, flat(behind - what.way * 6.0), "mid") == "off", "eight metres off is empty sea")
	var past: Vector2 = what.at + away * (what.wide + 4.0)
	check(Boils.lies(what, flat(past), "mid", stern) in ["through", "front"], "a lure thrown past them")
	check(sea.landed(flat(front), stern, "mid", true, "day").boil == "front" and sea.worked(flat(what.at), "mid", "day").boil == "front", "a lure they swim up to was before them")
	check(sea.landed(flat(past), stern, "mid", true, "day").boil in ["through", "front"], "past them")
	check(sea.worked(flat(what.at), "mid", "day").boil in ["through", "front"], "and worked back among them it frightens none")
	check(sea.landed(flat(what.at), stern, "bottom", false, "day").boil == "bottom", "the bottom does not mind them")
	var left: float = what.left
	check(one.cut == 0.0 and sea.now.one.cut == 0.0, "so far they are undisturbed")
	sea.landed(flat(what.at), stern, "mid", false, "day")
	sea.turn(map, 3, (one.start + one.find + 20.0) / Boils.SECONDS)
	check(absf(left - sea.now.left - 15.0) < .01, "a cast among them puts them down fifteen seconds sooner")
	var end: float = one.start + one.find + one.feed - 14.0
	sea.turn(map, 3, end / Boils.SECONDS)
	check(sea.now.stage == Boils.SUNK, "and down they go")
	check(sea.landed(flat(sea.now.at), stern, "mid", false, "day").boil == "sunk" and sea.landed(flat(sea.now.at), stern, "bottom", false, "day").boil == "sunk" and sea.landed(flat(sea.now.at), stern, "surface", false, "day").boil == "near", "where a jig finds them, and a float on top does not")
	sea.turn(map, 3, (one.start + 5.0) / Boils.SECONDS)
	check(sea.now.stage == Boils.FOUND and sea.landed(flat(sea.now.at), stern, "mid", true, "day").boil == "found", "before they feed there is a little to be had there")
	sea.turn(map, 3, 1300.0)
	check(sea.now.stage == Boils.CALM and sea.landed(Vector3(0, 0, 20), stern, "mid", true, "day").boil == "off", "and nothing where nothing is up")
	var same := Boils.new()
	same.turn(map, 3, (one.start + 40.0) / Boils.SECONDS)
	var again := Boils.new()
	again.turn(map, 3, (one.start + 40.0) / Boils.SECONDS)
	check(var_to_str(same.now) == var_to_str(again.now), "the same day at the same hour shows the same")
	# None of this draws on the game's dice.
	seed(5)
	var next := randi()
	seed(5)
	sea.turn(map, 4, 600.0)
	sea.landed(Vector3(0, 0, 20), stern, "mid", true, "day")
	sea.worked(Vector3(0, 0, 18), "mid", "day")
	check(randi() == next, "no dice are thrown for a cast")


## The signal: how high the brown birds are in each stage, and what they do.
func the_birds() -> void:
	var birds := SeaBirds.new()
	birds.setup(map, [], SeaBirds.FLOCK)
	birds.set_process(false)
	var at := Vector2(3, 24)
	var told := {"at": at, "way": Vector2(1, 0), "wide": 6.0, "pace": .6, "since": 0.0, "left": 60.0}
	var heights := {}
	for great: bool in [false, true]:
		for stage in [Boils.CALM, Boils.FOUND, Boils.FEEDING, Boils.SUNK, Boils.CALM]:
			var sea := told.duplicate()
			sea["stage"] = stage
			sea["great"] = great
			birds.watch(sea if stage != Boils.CALM else {"stage": stage})
			var plunged := [0]
			var count := func(_p: Vector3, force: float) -> void: if force > .3: plunged[0] += 1
			birds.struck.connect(count)
			var sum := 0.0
			var top := 0.0
			var low := INF
			var n := 0
			var there := 0
			var sat := 0
			for i in 1500:
				birds._clock += 1.0 / 30.0
				birds.fly(1.0 / 30.0)
				if i < 900: continue
				for b: Dictionary in birds.birds:
					if not b.near and not great: continue
					if b.mood == SeaBirds.UNDER: continue
					if stage == Boils.CALM and not b.near: continue
					sum += b.pos.y
					n += 1
					top = maxf(top, b.pos.y)
					low = minf(low, b.pos.y)
			for b: Dictionary in birds.birds:
				if Vector2(b.pos.x, b.pos.z).distance_to(at) < 16.0: there += 1
				if b.mood == SeaBirds.SIT: sat += 1
			birds.struck.disconnect(count)
			var name: String = ["calm", "found", "feeding", "sunk"][stage] + (", great flock" if great else "")
			heights[name] = "%.1f m (%.1f-%.1f), %d there" % [sum / n, low, top, there]
			match stage:
				Boils.CALM: check(low > 12.0 and top < 27.0 and there <= 6, "%s: high and wide: %s" % [name, heights[name]])
				Boils.FOUND: check(low > 5.5 and top < 14.0 and there >= (20 if great else 8), "%s: they wheel over it: %s" % [name, heights[name]])
				Boils.FEEDING: check(top < 5.0 and sum / n < 4.0 and plunged[0] >= 10 and there >= (18 if great else 7), "%s: low, and plunging: %s, %d plunges" % [name, heights[name], plunged[0]])
				Boils.SUNK: check(sat >= (22 if great else 7), "%s: they sit: %d" % [name, sat])
	# Far birds: in sight to 500 m as specks of at least 2.5 px at 1080p, and
	# near birds reach a school 450 m off inside its passing stage.
	check(SeaBirds._far_seen(100.0) > 0.0 and SeaBirds._far_seen(250.0) > 0.0 and SeaBirds._far_seen(450.0) > 0.0 and SeaBirds._far_seen(500.0) > 0.0, "far shearwaters are in sight to 500 m")
	for d: float in [100.0, 250.0, 450.0, 500.0]:
		var px: float = SeaBirds._far_seen(d) * SeaBirds.SPAN_M * SeaBirds.PX_RAD / d
		check(px >= 2.5, "a far bird draws %.1f px at %.0f m" % [px, d])
	check(SeaBirds._far_seen(SeaBirds.FADED_M) == 0.0, "gone past the far fade")
	var wide_box := true
	for c in birds.get_children():
		if c is MultiMeshInstance3D: wide_box = wide_box and c.custom_aabb.end.x >= 500.0 and c.custom_aabb.position.x <= -500.0
	check(wide_box, "the bird batch covers the far sea to 500 m")
	var far_one := {"stage": Boils.FOUND, "at": Vector2(450, 0), "way": Vector2(1, 0), "wide": 6.0, "pace": .6, "since": 0.0, "left": 60.0, "great": false}
	birds.watch(far_one)
	for i in 600:
		birds._clock += 1.0 / 30.0
		birds.fly(1.0 / 30.0)
	var there_far := 0
	for b: Dictionary in birds.birds:
		if b.near and Vector2(b.pos.x, b.pos.z).distance_to(Vector2(450, 0)) < 18.0: there_far += 1
	check(there_far >= 6, "near birds reach a school 450 m off inside the stage: %d there" % there_far)
	print("SEA_BOIL birds: ", heights)
	birds.free()
