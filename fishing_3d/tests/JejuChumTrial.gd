extends SceneTree
## CI: (?m)^JejuChum: [1-9]\d* checks, 0 failures$
## The Jeju rocks' own way (Chum): chum goes in with the float and runs with the
## tide, the next float meets it down the tide and half a minute on, the
## opaleye rise to a band that is kept up, a short throw keeps the fry at the
## feet, too much at once sends the fish down again, slack water brings the big
## ones. The share of opaleye is weighed on the real bite tables for an angler
## who follows the band and for one who does not, and printed. Every save lives
## in a fresh user:// folder that the trial removes.
const Chum := preload("res://scripts/fishing/Chum.gd")
const Groundbait := preload("res://scripts/fishing/Groundbait.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const Shelf := preload("res://ui/ShopShelf.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const PLACE := "jeju_rocks"
## Game minutes of the day at the rocks: the flood before it runs hard and at
## its hardest, high water, the ebb and low water.
const FLOOD := 400.0
const HARD := 540.0
const HIGH := 710.0
const EBB := 760.0
const LOW := 340.0
const FAKE_WORLD := """extends RefCounted
var place_id := "jeju_rocks"
var last_rise := {}
var spot := "dropoff"
func spot_at(_x: float, _z: float) -> String:
	return spot
func shore(_x: float, _z: float) -> float:
	return -12.0
func height(_x: float, _z: float) -> float:
	return -8.0
func cast_blocked(_p: Vector3) -> bool:
	return false
"""
const FAKE_ANGLER := """extends Node3D
var eye := Node3D.new()
func _init() -> void:
	eye.position = Vector3(0, 1.6, 0)
	add_child(eye)
"""

var checks := 0
var failures := 0
var world: Object
var angler: Node3D
var actor: Node
var rows := {}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("JEJU_CHUM_FAIL: " + what)


func made(code: String) -> Object:
	var script := GDScript.new()
	script.source_code = code
	check(script.reload() == OK, "a stand-in compiles")
	return script.new()


func run() -> void:
	var folder := "user://jeju-chum-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	world = made(FAKE_WORLD)
	angler = made(FAKE_ANGLER)
	root.add_child(angler)
	actor = load("res://Angling.gd").new()
	root.add_child(actor)
	for i in actor.catalog.size(): rows[str(actor.catalog[i].species_id)] = i
	actor.species_weights = MapCatalog.find(PLACE).species
	actor.learn_baits(Baits.at_place(PLACE))
	actor.catch_log = null
	drift()
	step_by_step()
	casting(folder)
	layers()
	fry()
	sizes()
	anglers()
	words()
	purses(folder)
	actor.free()
	angler.free()
	await at_the_rocks(folder)
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("JejuChum: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


## The water by itself for a while, as Lake ticks it.
static func pass_time(chum: Chum, seconds: float, minute := FLOOD) -> void:
	for i in roundi(seconds * 10.0): chum.tick(.1, Chum.flow(PLACE, minute))


static func sea(p: Vector2) -> Vector3:
	return Vector3(p.x, 0, p.y)


## R2: bands run with the tide and stand still at slack water.
func drift() -> void:
	check(Groundbait.PLACES == ["sanbit_reservoir"] and Chum.FLOWING.keys() == [PLACE], "the reservoir keeps its own still chum")
	for place in MapCatalog.ids():
		if place != PLACE: check(Chum.flow(place, FLOOD) == Vector2.ZERO, "nothing runs at %s" % place)
	check(Tides.stage_at(PLACE, FLOOD) == "flood" and Tides.stage_at(PLACE, HARD) == "flood" and Tides.stage_at(PLACE, HIGH) == "high" and Tides.stage_at(PLACE, EBB) == "ebb" and Tides.stage_at(PLACE, LOW) == "low", "the hours of this trial")
	var went := func(minute: float) -> Vector2:
		var chum := Chum.new()
		chum.feed(Vector3(3, 0, -20))
		pass_time(chum, 30.0, minute)
		return chum.bands[0].at - Vector2(3, -20)
	check(went.call(FLOOD).length() >= 4.0 and went.call(FLOOD).length() <= 6.0, "thirty seconds of flood take it 4 to 6 m: %s" % went.call(FLOOD))
	check(is_equal_approx(went.call(HARD).length(), 1.5 * went.call(FLOOD).length()), "half as far again where it runs hard: %s" % went.call(HARD))
	check(went.call(EBB).dot(went.call(FLOOD)) < 0.0, "the ebb takes it the other way")
	check(went.call(FLOOD).x < -4.0 and absf(went.call(FLOOD).y) < .5, "the flood takes it west along the rocks: %s" % went.call(FLOOD))
	check(went.call(EBB).x > 4.0 and absf(went.call(EBB).y) < .5, "and the ebb east: %s" % went.call(EBB))
	check(went.call(HIGH).length() < .5 and went.call(LOW).length() < .5, "slack water leaves it")
	var chum := Chum.new()
	chum.feed(Vector3(0, 0, -20))
	pass_time(chum, 80.0)
	check(chum.bands.is_empty(), "nothing is left of a band that has gone by")


## R3 and R6: in step with the band, or not, and too much of it.
func step_by_step() -> void:
	var chum := Chum.new()
	var from := Vector3(0, 0, -20)
	check(chum.read(from).is_empty(), "nothing in the water yet")
	chum.feed(from)
	check(chum.read(from).is_empty(), "a cast does not meet its own chum")
	pass_time(chum, 10.0)
	check(chum.read(sea(chum.bands[0].at)).is_empty(), "at ten seconds it is still on top")
	pass_time(chum, 20.0)
	var on := Vector3(-5, 0, -20)
	var strength: float = chum.bands[0].strength
	check(Chum.gathered(chum.read(on)) >= .5 * strength, "five metres down the tide is in it: %.3f of %.3f" % [Chum.gathered(chum.read(on)), strength])
	check(Chum.gathered(chum.read(from)) < .1 * strength, "where it was thrown is not")
	check(is_equal_approx(chum.read(sea(chum.bands[0].at + Vector2(0, 1.9))).near, 1.0) and chum.read(sea(chum.bands[0].at + Vector2(0, 4.1))).is_empty(), "wholly in within two metres, out of it at four")
	pass_time(chum, 40.0)
	check(chum.read(sea(chum.bands[0].at)).is_empty(), "at seventy it has gone by the fish")
	# Fed on by floats kept in it.
	chum.clear()
	var at := from
	var held := []
	for i in 5:
		var seen := chum.read(at)
		held.append(Chum.gathered(seen))
		chum.feed(at, false, seen)
		pass_time(chum, 30.0)
		at = sea(chum.bands[-1].at)
	check(held[0] == 0.0 and held[1] > .18 and held[2] > .35 and held[3] > .5 and held[4] > .7, "each float kept in it makes it more: %s" % [held])
	# The same place over and over, at the pace of the ordinary cast.
	chum.clear()
	for i in 4:
		check(chum.read(from).is_empty(), "the same place never meets it on the flood")
		chum.feed(from, false, chum.read(from))
		pass_time(chum, 30.0)
	chum.clear()
	for i in 4:
		chum.feed(from, false, chum.read(from))
		pass_time(chum, 30.0, HIGH)
	check(Chum.gathered(chum.read(from)) > .5, "at slack water the same place is right: %.2f" % Chum.gathered(chum.read(from)))
	# In a hurry.
	chum.clear()
	for i in 3:
		chum.feed(from)
		pass_time(chum, 4.0)
	check(chum.bands.size() == 1 and not Chum.too_much(chum.bands[0]), "two more ladlings are not too much")
	var before: float = chum.bands[0].strength
	chum.feed(from)
	check(chum.bands.size() == 1 and Chum.too_much(chum.bands[0]) and chum.bands[0].strength <= before, "a third is, and adds nothing")
	pass_time(chum, 10.0)
	var rich := chum.read(sea(chum.bands[0].at))
	check(rich.over and rich.strength < .55 * before and Chum.risen(rich) == 0.0, "it holds half as many, and they are down: %s" % [rich])


func cast(at: Vector3, seed_value: int, rig := "float_deep", minute := FLOOD, power := .6) -> void:
	actor.cancel()
	actor.rig = rig
	actor.bite_conditions = {"time": "day", "tide": Tides.stage_at(PLACE, minute)}
	actor.bail_open = true
	actor.click(true, angler, world)
	actor.power = power
	actor.click(false, angler, world)
	if at != Vector3.INF: actor.target = at
	seed(seed_value)
	actor.tick(actor.FLIGHT_S, angler, null, world)


## R1 and R9: it goes in with the float, by the cast.
func casting(folder: String) -> void:
	var purse := Purse.new()
	purse.bait = {"chum": 2}
	actor.purse = purse
	check(actor.baits == ["worm", "shrimp", "chum"] and actor.bait_count() == 3, "three baits at the rocks: %s" % [actor.baits])
	var told := []
	var listen := func(text: String) -> void: told.append(text)
	actor.notice.connect(listen)
	actor.bait = 2
	check(actor.chosen_bait() == "chum" and actor._bite_bait("chum") == "shrimp", "krill is taken as shrimp is")
	cast(Vector3(0, 0, -20), 1)
	check(actor.phase == "wait" and purse.left("chum") == 1 and actor._cast_bait == "shrimp", "a cast takes one: %s %d %s" % [actor.phase, purse.left("chum"), actor._cast_bait])
	check(actor.chum.bands.size() == 1 and actor.chum.bands[0].age == 0.0 and actor.chum.bands[0].at == Vector2(0, -20) and not actor.chum.bands[0].feet, "and lays a band where the float came down")
	check(actor.gathered == 0.0 and actor.chum_read.is_empty() and actor.ground.spots.is_empty(), "which this cast does not meet")
	actor.reel_up()
	actor.tick(5.0, angler, null, world)
	check(actor.phase == "idle" and purse.left("chum") == 1, "what is in the water does not come back with the hook")
	check(told.is_empty(), "nothing is said of it: %s" % [told])
	cast(Vector3(0, 0, -20), 2)
	check(purse.left("chum") == 0 and actor.chosen_bait() == "chum" and told == ["크릴과 밑밥 미끼를 다 썼어요"], "the last is told like any bait: %s" % [told])
	actor.cancel()
	check(actor.chosen_bait() == "worm", "and then there is the worm")
	actor.next_bait()
	var turned: String = actor.chosen_bait()
	actor.next_bait()
	check(turned == "shrimp" and actor.chosen_bait() == "worm", "B passes over the empty tub")
	actor.chum.clear()
	for id in ["worm", "shrimp"]:
		actor.bait = actor.baits.find(id)
		cast(Vector3(0, 0, -20), 3)
		check(actor.phase == "wait" and actor.chum.bands.is_empty(), "%s lays no band, and fishes" % id)
	purse.bait = {"chum": 5}
	actor.bait = 2
	cast(Vector3.INF, 4, "lure")
	check(actor.chum.bands.is_empty() and purse.left("chum") == 5, "nor does a lure")
	# R4: a throw at the feet.
	actor.cancel()
	cast(Vector3.INF, 5, "float", FLOOD, .1)
	check(actor.chum.bands.size() == 1 and actor.chum.bands[0].feet, "a short throw stays at the feet")
	var lies: Vector2 = actor.chum.bands[0].at
	pass_time(actor.chum, 60.0)
	check(actor.chum.bands.size() == 1 and actor.chum.bands[0].at == lies, "and does not run")
	check(Chum.FEET_M == 7.5 and Chum.at_feet(Vector3(0, 0, -7.4), Vector3.ZERO) and not Chum.at_feet(Vector3(0, 0, -7.6), Vector3.ZERO) and Chum.at_feet(Vector3(0, 0, -8), Vector3.ZERO, 3.0), "seven and a half metres, or a short throw carried to the water")
	check(actor.reach_of(.3 / actor.CHARGE_S) <= Chum.FEET_M and actor.reach_of(.33 / actor.CHARGE_S) > Chum.FEET_M, "holding the cast a third of a second reaches the feet: %.2f m" % [actor.reach_of(.3 / actor.CHARGE_S)])
	actor.chum.clear()
	actor.chum.feed(Vector3(0, 0, -20))
	actor.chum.bands[0].age = 30.0
	actor.target = Vector3(0, 0, -20)
	actor._chum_in("worm")
	check(actor.chum.synced.size() == 1 and actor.chum.synced[0] == actor.target, "a cast in step is noted for a wordless reply")
	actor.chum.clear()
	actor.notice.disconnect(listen)
	actor.cancel()
	actor.chum.clear()
	actor.purse = null


## The share of its bites each kind has for a cast that met `seen`.
func share(seen: Dictionary, rig: String, kinds: Array, minute := FLOOD, spot := "dropoff") -> float:
	actor.cancel()
	actor.rig = rig
	actor._spot_place = PLACE
	actor.spot_conditions = {"spot": spot}
	actor.bite_conditions = {"time": "day", "tide": Tides.stage_at(PLACE, minute)}
	actor.chum_read = seen
	var all := 0.0
	var own := 0.0
	var odds: Array = actor._species_odds("shrimp", rig, true)
	for i in odds.size():
		all += odds[i]
		if str(actor.catalog[i].species_id) in kinds: own += odds[i]
	actor.cancel()
	return own / all


static func met(strength: float, held := 0.0, over := false) -> Dictionary:
	return {"kind": "band", "near": 1.0, "strength": strength, "over": over, "held": held}


## R5, R6 and R7: who comes, at what depth.
func layers() -> void:
	var opal := ["bengedom"]
	for tide in [FLOOD, HIGH]:
		check(share(met(.22), "float_deep", opal, tide) > share(met(.22), "float_shallow", opal, tide), "at first they are in midwater")
		check(share(met(.44), "float_deep", opal, tide) > share(met(.44), "float_shallow", opal, tide), "and after a second float")
		check(share(met(.62), "float_shallow", opal, tide) > share(met(.62), "float_deep", opal, tide), "after three they are on top")
		check(share(met(.62, 0.0, true), "float_deep", opal, tide) > share(met(.62, 0.0, true), "float_shallow", opal, tide), "too much sends them down")
	check(Chum.factors(met(.5), "surface", "dropoff").bengedom * 1.0 > Chum.factors(met(.5), "mid", "dropoff").bengedom * Rigs.SAME_COLUMN * 1.8, "from half strength on, by the weights")
	for strength in [.22, .5, 1.0]:
		check(share(met(strength), "float_deep", opal) > share({}, "float_deep", opal), "a float in the band has more of them at %.2f" % strength)
		check(share(met(strength), "float", opal) > share({}, "float", opal), "on the plain float too")
		check(Chum.factors(met(strength), "bottom", "dropoff").gamseongdom > 1.0, "black bream under it")
	check(share(met(.22), "bottom", ["gamseongdom"]) > 1.5 * share({}, "bottom", ["gamseongdom"]), "and they bite there")
	check(Chum.factors({}, "bottom", "dropoff").is_empty() and not Chum.factors(met(.5), "bottom", "deep").has("gamseongdom"), "only in the band, only down the drop")


## R4: the fry, and what they steal.
func fry() -> void:
	var small := Chum.FRY
	for rig in ["float", "float_deep", "float_shallow"]:
		check(share(met(.66, 1.0), rig, small) < .5 * share(met(.66), rig, small), "chum at the feet takes the fry off the band on %s: %.2f against %.2f" % [rig, share(met(.66, 1.0), rig, small), share(met(.66), rig, small)])
		check(share(met(.66), rig, small) > 0.0, "though some always come")
	check(share({"kind": "feet", "near": 1.0, "strength": .22, "over": false, "held": 1.0}, "float_deep", small) > 1.6 * share({}, "float_deep", small), "a float at the feet has the fry")
	check(Chum.robbing(met(.88)) > Chum.robbing(met(.22)) and Chum.robbing(met(.88, 1.0)) == 0.0 and Chum.robbing({}) == 0.0, "a stronger band is robbed more, and not with chum at the feet")
	check(is_equal_approx(Chum.wait_share({"kind": "feet", "near": 1.0, "strength": .66, "over": false, "held": 1.0}), 1.0), "chum at the feet shortens no wait")
	var bare := func(held: float) -> float:
		var stolen := 0
		for i in 1200:
			cast(Vector3(i % 7, 0, -20), 20000 + i, "float_shallow")
			actor.chum_read = met(.88, held)
			seed(30000 + i)
			actor.index = actor._draw_species("shrimp", "float_shallow")
			actor._tell_bite(0)
			stolen += int(actor.story.ends == FloatBite.STRIP)
		return stolen / 1200.0
	actor.bait = 0
	var loose: float = bare.call(0.0)
	var kept: float = bare.call(1.0)
	print("JEJU bare hooks in a full band: %.1f%%, with chum at the feet %.1f%%" % [loose * 100.0, kept * 100.0])
	check(kept < .6 * loose, "fewer bare hooks with chum at the feet: %.3f against %.3f" % [kept, loose])


## R8, and the top of R5: which fish are drawn for size twice.
func sizes() -> void:
	var twice := func(seen: Dictionary, minute: float, id: String, rig: String) -> bool:
		actor.cancel()
		actor._spot_place = PLACE
		actor._cast_rig = rig
		actor.index = rows[id]
		actor.bite_conditions = {"tide": Tides.stage_at(PLACE, minute)}
		actor.chum_read = seen
		var out: bool = actor._size_reward()
		actor.cancel()
		return out
	for minute in [HIGH, LOW]:
		check(twice.call(met(.44), minute, "bengedom", "float_deep") and twice.call(met(.44), minute, "gamseongdom", "bottom"), "at slack water in step, the big ones")
		check(not twice.call({}, minute, "bengedom", "float_deep") and not twice.call(met(.44), minute, "jaridom", "float_deep"), "not out of step, nor other kinds")
		check(not twice.call({"kind": "band", "near": .5, "strength": .44, "over": false, "held": 0.0}, minute, "bengedom", "float_deep"), "nor beside the band")
	check(not twice.call(met(.44), FLOOD, "bengedom", "float_deep") and not twice.call(met(.6), HARD, "bengedom", "float_shallow"), "on the flood once")
	check(twice.call(met(.93), FLOOD, "bengedom", "float_shallow") and not twice.call(met(.93), FLOOD, "bengedom", "float_deep"), "but on top of a full band")
	actor._spot_place = "sanbit_reservoir"
	actor._cast_rig = "bottom"
	actor.spot_conditions = {"spot": "deep"}
	actor.bite_conditions = {"time": "night"}
	check(actor._size_reward(), "the reservoir's own reward stands")
	actor.cancel()


## Two anglers at the same drop for a day of the flood's first hour, on the
## real cast, wait and draw. Each waits out his bite, then has twenty seconds
## with the line in. One lets the float down where the band has gone, going
## back up the tide when it has run out of reach; the other keeps to one place.
func angle(how: String, minute: float, count: int) -> Dictionary:
	actor.cancel()
	actor.chum.clear()
	actor.bait = 2 if how != "shrimp" else 1
	var out := {"opal": 0, "bare": 0, "taken": 0, "seconds": 0.0, "met": 0, "strength": 0.0}
	var home := Vector2(8, -20)
	var at := home
	var feet_at := -1.0e6
	for i in count:
		if how == "feet" and out.seconds - feet_at > 240.0:
			feet_at = out.seconds
			actor.chum.feed(Vector3(0, 0, -4), true)
		at = home
		var rig := "float_deep"
		if how in ["follow", "feet"]:
			var best := {}
			for band in actor.chum.bands:
				if not band.feet and band.age >= Chum.SYNC.x - 2.0 and band.age < Chum.SYNC.y - 4.0 and band.at.x > -16.0 and (best.is_empty() or band.strength > best.strength): best = band
			if not best.is_empty():
				at = best.at
				if best.strength >= .5: rig = "float_shallow"
		cast(sea(at), 50000 + i, rig, minute)
		out.met += int(not actor.chum_read.is_empty())
		out.strength += actor.gathered
		var ends: StringName = actor.story.ends
		var wait: float = -actor.timer + actor.story.lead
		if ends == FloatBite.TAKE:
			out.taken += 1
			out.opal += int(actor.index == rows.bengedom)
		elif ends == FloatBite.STRIP: out.bare += 1
		out.seconds += wait + 20.0 + actor.FLIGHT_S
		pass_time(actor.chum, wait + 20.0 + actor.FLIGHT_S, minute)
	actor.cancel()
	return out


func anglers() -> void:
	actor.purse = null
	print("JEJU share of opaleye in a bite, on the tables (drop-off, flood, by day):")
	for row: Array in [["no chum, deep float", {}, "float_deep"], ["no chum, shallow float", {}, "float_shallow"], ["1st in step, deep", met(.21), "float_deep"], ["2nd, deep", met(.40), "float_deep"],
			["3rd, shallow", met(.58), "float_shallow"], ["4th, shallow", met(.75), "float_shallow"], ["full, shallow", met(.93), "float_shallow"], ["full, shallow, chum at the feet", met(.93, 1.0), "float_shallow"], ["too much, shallow", met(.40, 0.0, true), "float_shallow"]]:
		print("JEJU   %-32s %4.1f%%  fry %4.1f%%" % [row[0], share(row[1], row[2], ["bengedom"]) * 100.0, share(row[1], row[2], Chum.FRY) * 100.0])
	var plain := share({}, "float_deep", ["bengedom"])
	var risen := share(met(.93, 1.0), "float_shallow", ["bengedom"])
	check(risen > 2.5 * plain and risen < .85, "kept up to the full it is worth learning, and not a certainty: %.3f against %.3f" % [risen, plain])
	var seen := {}
	for how in ["shrimp", "still", "follow", "feet"]:
		seen[how] = angle(how, FLOOD, 700)
		var one: Dictionary = seen[how]
		print("JEJU   %-7s met the band %3.0f%%, opaleye %4.1f%% of casts, %4.1f%% of fish that took, bare %4.1f%%, %.1f s a cast, %.1f opaleye an hour" % [how, one.met / 7.0, one.opal / 7.0, 100.0 * one.opal / one.taken, one.bare / 7.0, one.seconds / 700.0, one.opal * 3600.0 / one.seconds])
	var slack := angle("feet", HIGH, 700)
	print("JEJU   at slack water, kept to one place with chum at the feet: %.1f%% of fish that took, %.1f opaleye an hour" % [100.0 * slack.opal / slack.taken, slack.opal * 3600.0 / slack.seconds])
	var an_hour := func(how: String) -> float: return seen[how].opal * 3600.0 / seen[how].seconds
	check(seen.still.met == 0 and seen.follow.met > 420, "one never meets it, the other mostly does: %d, %d" % [seen.still.met, seen.follow.met])
	check(absf(float(seen.still.opal) - seen.shrimp.opal) < 40.0, "chum thrown and not followed is no better than shrimp")
	check(an_hour.call("follow") > 2.0 * an_hour.call("still"), "following it brings more than twice the opaleye: %.1f against %.1f an hour" % [an_hour.call("follow"), an_hour.call("still")])
	check(an_hour.call("feet") > an_hour.call("follow"), "and more again with chum at the feet: %.1f" % an_hour.call("feet"))
	# The wait.
	var waits := func(read: Dictionary) -> float:
		var sum := 0.0
		actor._spot_place = PLACE
		actor.chum_read = read
		for i in 400: sum += actor._wait_for_bite()
		return sum / 400.0
	seed(77)
	var alone: float = waits.call({})
	seed(77)
	check(absf(waits.call(met(.22)) / alone - (1.0 - lerpf(.35, .60, .22))) < .001 and is_equal_approx(Chum.wait_share(met(1.0)), .4), "a third to two thirds less to wait")
	check(alone > 21.0 and alone < 24.0, "and out of step no change: %.1f" % alone)
	actor.cancel()


## 5-3 and what the places say.
func words() -> void:
	var style: Dictionary = Styles.STYLES[PLACE]
	var said := PackedStringArray([style.tip, MapCatalog.find(PLACE).about])
	for rule in style.rules:
		said.append(rule.hint)
		if "mid" in rule.columns: check(rule.species.has("bengedom") and not rule.species.has("jaridom"), "the midwater way is for opaleye")
	check(not "".join(said).contains("자리돔"), "damselfish are not what one comes for: %s" % [said])
	check(style.tip.contains("밑밥") and style.tip.length() < 130, "the card says how, shortly: %d" % style.tip.length())
	for place in MapCatalog.ids():
		check(Baits.at_place(place) == (["worm", "shrimp", "chum"] if place == PLACE else Baits.ORDER), "the baits of %s" % place)
	check("chum" in Shelf.BAGS and Shelf.ABOUT.has("chum") and Purse.BAG_PRICES.chum == 15, "the lodge sells it")
	check(ResourceLoader.exists("res://ui/art/icon_chum.png") and Baits.WORDS.has("chum") and Baits.HINTS.has("chum"), "with a picture and a word")


## R9: the purse, old and new.
func purses(folder: String) -> void:
	var at := folder.path_join("old.json")
	var old := '{"bait":{"corn":3,"minnow":2,"shrimp":7},"hooks":[5,7],"paid":["crucian_first"],"points":61,"settled":{"v1":"0123abcd"},"version":1}'
	var file := FileAccess.open(at, FileAccess.WRITE)
	file.store_string(old)
	file.close()
	var purse := Purse.new(at)
	check(not purse.locked and purse.notice == "" and purse.points == 61 and purse.bait == {"corn": 3, "minnow": 2, "shrimp": 7} and purse.hooks == [5, 7] and purse.paid == ["crucian_first"] and purse.settled == {"v1": "0123abcd"}, "a purse from before is read whole")
	check(FileAccess.get_file_as_string(at) == old, "and left as it was")
	check(purse.buy_bag("chum") == "" and purse.left("chum") == 10 and purse.points == 46, "a tub is ten casts for fifteen")
	var again := Purse.new(at)
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(at))
	check(again.left("chum") == 10 and again.left("corn") == 3 and kept.version == 1 and kept.keys().size() == 6, "written in the same shape: %s" % [kept.keys()])
	again.use("chum")
	again.give_back("chum")
	check(again.left("chum") == 9, "thrown is thrown")


## The game itself at the rocks.
func at_the_rocks(folder: String) -> void:
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = folder.path_join("journal.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await process_frame
	lake.set_physics_process(false)
	lake.set_process(false)
	lake.menu("play")
	lake.pointer.mode = "drag"
	var f = lake.f
	f.purse.bait = {"chum": 30, "paste": 5}
	f.bait = 2
	check(f.chosen_bait() == "paste" and f.bait_count() == 5, "paste at the reservoir")
	var laid = f.LaidCast.of(lake.camp._kept())
	laid.kept.bait = 1
	lake.camp.casts[1] = laid
	check(lake.travel(PLACE), "to the rocks")
	check(f.baits == Baits.SEA and f.chosen_bait() == "worm" and laid.kept.bait == 1, "another water's baits: %s" % f.chosen_bait())
	laid.kept.bait = 2
	var ids: Array = lake.tackle_bench._options(&"bait").map(func(o: Dictionary) -> String: return "%s:%s" % [o.id, o.extra])
	check(ids == ["worm:", "shrimp:", "chum:남음 30번", "minnow:"], "what the bait cell holds: %s" % [ids])
	f.bait = 2
	check(lake.chrome._bait_now() == ["chum", "크릴과 밑밥 30"], "and the chip below: %s" % [lake.chrome._bait_now()])
	lake.clock.set_minute(FLOOD)
	lake._sync_bite_conditions()
	lake._stand(lake.w.reset_point())
	var said := []
	f.notice.connect(func(text: String) -> void: said.append(text))
	var step := 1.0 / 60.0
	var throw := func(power: float) -> void:
		f.cancel()
		f.bail_open = true
		f.click(true, lake.p, lake.w)
		f.power = power
		f.click(false, lake.p, lake.w)
	var rest := func(seconds: float) -> void:
		for i in roundi(seconds / step): lake._physics_process(step)
	# From where one stands first, a touch of the button drops it at the feet.
	throw.call(.05)
	check(f.phase == "flight", "a short throw is let out")
	rest.call(4.0)
	check(f.chum.bands.size() == 1 and f.chum.bands[0].feet, "and stays at the feet: %s" % [f.chum.bands])
	var fell: Vector2 = f.chum.bands[0].at
	rest.call(8.0)
	check(f.chum.bands[0].at.distance_to(fell) < 4.0 and lake.w.height(f.chum.bands[0].at.x, f.chum.bands[0].at.y) < -3.0, "the backwash holds it just off the rocks: %s from %s" % [f.chum.bands[0].at, fell])
	var drift: Node3D = lake.chum_drift
	check(drift.schools.feet.shown > .5 and Vector2(drift.schools.feet.at.x, drift.schools.feet.at.z).distance_to(f.chum.bands[0].at) < 1.0 and drift.schools.feet.at.y < 0.0, "the fry gather there: %s" % [drift.schools.feet])
	check(drift.schools.risen.shown == 0.0, "and no opaleye yet")
	throw.call(.8)
	rest.call(3.5)
	var band: Dictionary = f.chum.bands[-1]
	check(not band.feet and f.purse.left("chum") == 28, "a long one lays a band")
	var start: Vector2 = band.at
	rest.call(8.0)
	check(drift.schools.risen.shown == 0.0, "while it sinks nothing comes")
	rest.call(18.0)
	check(band.at.distance_to(start) > 3.5 and is_equal_approx(band.at.y, start.y), "it runs along the shore: %s" % [band.at - start])
	check(lake.w.height(band.at.x, band.at.y) < -.5, "over open water")
	check(drift.schools.risen.shown > 0.0 and drift.schools.risen.at.y < -1.0, "then they are under it, deep: %s" % [drift.schools.risen])
	band.strength = 1.0
	rest.call(4.0)
	check(drift.schools.risen.at.y > -1.2 and Vector2(drift.schools.risen.at.x, drift.schools.risen.at.z).distance_to(band.at) < 1.5, "and up over a full one, going with it: %s" % [drift.schools.risen])
	band.adds = 3
	rest.call(8.0)
	check(drift.schools.risen.want == 0.0 and drift.schools.risen.at.y < -2.0, "and gone down from too much: %s" % [drift.schools.risen])
	drift._touches.clear()
	f.chum.synced.append(Vector3(0, 0, -16))
	lake._physics_process(step)
	check(drift._touches.size() == 2, "a synced cast queues two small replies round the float")
	drift._touches.clear()
	check(said.is_empty(), "nothing of it is written: %s" % [said])
	check(lake.travel("sanbit_reservoir"), "home again")
	check(f.baits == Baits.ORDER and f.chosen_bait() == "worm" and laid.kept.bait == 0 and f.chum.bands.is_empty(), "with the reservoir's baits, and no chum")
	lake._physics_process(step)
	check(not drift.visible, "nor anything shown of it")
	lake.free()
