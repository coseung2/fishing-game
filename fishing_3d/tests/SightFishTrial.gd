extends "res://tools/CheckedTree.gd"
## CI: (?m)^SIGHT_FISH_TRIAL: [1-9]\d* checks, 0 failures$
## The pure state behind Casimbu's sight casting (rules 2, 3, 4 and 7): the
## visible fish and their counts, alarm distance and recovery, the forward
## window, the shoal, a single fish taken, footsteps, the shadow, and that
## time and random numbers are supplied by the caller. No scene is opened.
const SightFish := preload("res://scripts/fishing/SightFish.gd")

var checks := 0
var failures := 0
var tracks: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SIGHT_FISH_FAIL: " + name)


func _tracks() -> Array:
	return [
		{"species_id": "red_piranha", "center": Vector3(0, 0, 0), "radius": Vector2(2.0, 1.0), "deep": Vector3(-2, 0, 0)},
		{"species_id": "peacock_bass", "center": Vector3(10, 0, 0), "radius": Vector2(2.0, 1.0), "deep": Vector3(8, 0, 0)},
		{"species_id": "tambaqui", "center": Vector3(20, 0, 0), "radius": Vector2(2.0, 1.0), "deep": Vector3(18, 0, 0)},
		{"species_id": "aimara", "pos": Vector3(30, 0, 0), "heading": Vector3(1, 0, 0), "deep": Vector3(28, 0, 0)},
	]


func _fresh(seed_value: int = -1, sun: Vector3 = Vector3.ZERO) -> RefCounted:
	var state := SightFish.new()
	var rng: RandomNumberGenerator = null
	if seed_value >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = seed_value
	state.setup(_tracks(), rng, sun)
	return state


func _perp(forward: Vector3) -> Vector3:
	return Vector3(-forward.z, 0, forward.x)


func _run() -> void:
	_species_and_counts()
	_alarm_and_return()
	_ahead_window()
	_shoal_and_payara()
	_caught_single()
	_footsteps()
	_shadow()
	_external_time_and_random()
	print("SIGHT_FISH_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _species_and_counts() -> void:
	var state := _fresh()
	_check(state.fish.size() == 7, "one shoal, two peacock bass, three tambaqui and one aimara: %d" % state.fish.size())
	_check(state.of("red_piranha").size() > 0 and bool(state.of("red_piranha").shoal), "the piranha are one shoal entity")
	_check(state.of("peacock_bass", 1).size() > 0 and state.of("peacock_bass", 2).is_empty(), "two peacock bass")
	_check(state.of("tambaqui", 2).size() > 0 and state.of("tambaqui", 3).is_empty(), "three tambaqui")
	_check(not state.of("aimara").is_empty() and state.of("aimara", 1).is_empty(), "one aimara")
	_check(SightFish.SPECIES.red_piranha.speed == .6 and SightFish.SPECIES.peacock_bass.speed == .5 and SightFish.SPECIES.tambaqui.speed == .3 and SightFish.SPECIES.aimara.speed == 0.0, "the four paces")
	for pair in [["red_piranha", 1.0, 10.0], ["peacock_bass", 1.2, 20.0], ["tambaqui", 1.8, 25.0], ["aimara", .5, 8.0]]:
		_check(SightFish.SPECIES[pair[0]].alarm == pair[1] and SightFish.SPECIES[pair[0]].recover == pair[2], "%s alarm %.1f m and recovery %.0f s" % [pair[0], pair[1], pair[2]])
	_check(SightFish.PAYARA.alarm == 1.0 and SightFish.PAYARA.recover == 10.0, "payara alarm and recovery")
	var before: Vector3 = state.of("peacock_bass").pos
	state.tick(.5)
	var moved: float = before.distance_to(state.of("peacock_bass").pos)
	_check(moved > .15 and moved < .35, "the peacock bass swims about half a metre a second: %.2f m in .5 s" % moved)
	_check(state.of("aimara").pos == Vector3(30, 0, 0), "the aimara holds still")


func _alarm_and_return() -> void:
	# 0.8 m from a peacock bass startles it; 1.2 m is the inclusive edge.
	var state := _fresh()
	var p: Dictionary = state.of("peacock_bass")
	var first: Vector3 = p.pos
	var info: Dictionary = state.landing(first + Vector3(0.8, 0, 0))
	_check(info.alarmed.size() == 1 and info.alarmed[0].species == "peacock_bass", "a landing .8 m away puts the peacock bass up")
	_check(p.state == SightFish.ALARM and p.timer == 20.0, "it is alarmed for twenty seconds")
	_check(state.cast_penalty(first + Vector3(0.8, 0, 0)) == .3, "a cast that startled a fish gives the x.3 bite")
	_check(state.ahead_alive(p.uid) == false, "an alarmed fish is not ahead")
	var before_dart: Vector3 = p.pos
	state.tick(.5)
	_check(p.pos.distance_to(Vector3(8, 0, 0)) < first.distance_to(Vector3(8, 0, 0)), "it darts toward deeper water")
	_check(p.pos.distance_to(before_dart) > .5, "at three times its .5 m/s pace: %.2f m in .5 s" % p.pos.distance_to(before_dart))
	var timer_at_10: float = 0.0
	state.tick(9.0)
	timer_at_10 = float(p.timer)
	state.landing(p.pos)
	_check(p.state == SightFish.ALARM and is_equal_approx(float(p.timer), timer_at_10), "another landing while alarmed does not reset the timer")
	state.tick(9.5)
	_check(p.state == SightFish.ALARM, "still gone at 19 seconds")
	_check(state.cast_penalty(first) == .3, "the x.3 zone lasts the recovery")
	state.tick(1.1)
	_check(p.state == SightFish.RETURN or p.state == SightFish.CALM, "back on the way at 20.1 seconds")
	_check(state.cast_penalty(first) == 1.0, "the x.3 zone ends with the recovery")
	var edge := _fresh()
	var q: Dictionary = edge.of("peacock_bass")
	var hit: Dictionary = edge.landing(q.pos + Vector3(1.2, 0, 0))
	_check(hit.alarmed.size() == 1 and q.state == SightFish.ALARM, "exactly 1.2 m startles the peacock bass")
	var miss := _fresh()
	var r: Dictionary = miss.of("peacock_bass")
	var none: Dictionary = miss.landing(r.pos + Vector3(1.21, 0, 0))
	_check(none.alarmed.is_empty() and r.state == SightFish.CALM, "1.21 m does not")
	# Tread and shadow alarm without the cast penalty.
	var loud := _fresh()
	var s: Dictionary = loud.of("peacock_bass")
	loud.tread(s.pos + Vector3(3, 0, 0), 3.1, .016)
	_check(s.state == SightFish.ALARM and loud.cast_penalty(s.pos) == 1.0, "footsteps alarm without the cast's x.3")


func _solo(species: String) -> RefCounted:
	var state := SightFish.new()
	for track: Dictionary in _tracks():
		if str(track.species_id) == species:
			var one := track.duplicate()
			one["count"] = 1
			state.setup([one], null, Vector3.ZERO)
			break
	return state


func _ahead_of(species: String, forward: float, aside: float = 0.0) -> String:
	var state := _solo(species)
	var f: Dictionary = state.of(species)
	var side := _perp(f.heading)
	return str(state.landing(f.pos + f.heading * forward + side * aside).ahead)


func _ahead_window() -> void:
	for row in [["red_piranha", 1.0, 3.5], ["peacock_bass", 1.2, 4.0], ["tambaqui", 1.8, 4.5], ["aimara", .5, 2.5]]:
		var species: String = row[0]
		var lo: float = row[1]
		var hi: float = row[2]
		var mid := (lo + hi) * .5
		_check(_ahead_of(species, mid) == species, "%s ahead at %.2f m" % [species, mid])
		# At the near edge the alarm radius wins: it startles instead.
		_check(_ahead_of(species, lo) == "", "%s at its near edge %.1f m is startled, not ahead" % [species, lo])
		_check(_ahead_of(species, hi) == species, "%s ahead at the far edge %.1f m" % [species, hi])
		_check(_ahead_of(species, -mid) == "", "%s behind is not ahead" % species)
		_check(_ahead_of(species, hi + 1.5) == "", "%s far ahead is not ahead" % species)
		_check(_ahead_of(species, mid, 1.51) == "", "%s off to the side beyond 1.5 m is not ahead" % species)
		_check(_ahead_of(species, mid, 1.5) == species, "%s 1.5 m aside is still ahead" % species)
	# The peacock bass's own test: 2 m ahead, 2 m behind, 6 m ahead.
	_check(_ahead_of("peacock_bass", 2.0) == "peacock_bass", "a cast 2 m ahead of the peacock bass is ahead")
	_check(_ahead_of("peacock_bass", -2.0) == "", "2 m behind it is not")
	_check(_ahead_of("peacock_bass", 6.0) == "", "6 m ahead it is not")
	# A rise of invisible payara is ahead on its upstream side only.
	for case in [
		[Vector3(50, 0, 48), "payara", "2 m upstream of a rise is ahead of the payara"],
		[Vector3(50, 0, 52), "", "downstream of the rise is not"],
		[Vector3(50, 0, 44), "", "6 m upstream is not"],
		[Vector3(51.6, 0, 48), "", "1.6 m aside is not"],
	]:
		var rise := _fresh()
		rise.note_rise(Vector3(50, 0, 50))
		_check(rise.landing(case[0]).ahead == case[1], case[2])
	# Shore relation for the shoal: its centre and heading come from the state.
	var shoal := _fresh()
	_check(shoal.shoal_center() == shoal.of("red_piranha").pos and shoal.shoal_heading().length() > .99, "the shoal exposes its centre and heading")


func _shoal_and_payara() -> void:
	var state := _fresh()
	var shoal: Dictionary = state.of("red_piranha")
	var info: Dictionary = state.landing(shoal.pos + Vector3(0.5, 0, 0))
	_check(info.alarmed.size() == 1 and info.alarmed[0].species == "red_piranha", "a landing .5 m from the shoal centre scatters it")
	_check(shoal.state == SightFish.ALARM and is_equal_approx(float(shoal.timer), 10.0), "the shoal is alarmed for ten seconds")
	state.tick(5.0)
	_check(shoal.state == SightFish.ALARM, "still scattered at five seconds")
	state.tick(5.1)
	_check(shoal.state == SightFish.RETURN or shoal.state == SightFish.CALM, "re-forming after ten seconds")
	state.tick(5.0)
	_check(shoal.state == SightFish.CALM, "together again on its way")
	_check(state.took("red_piranha", shoal.pos) == false and shoal.state == SightFish.CALM, "taking one piranha leaves the shoal as it was")
	# An alarmed payara rise leaves ahead and ends after its ten seconds.
	var paid := _fresh()
	paid.note_rise(Vector3(50, 0, 50))
	var hit: Dictionary = paid.landing(Vector3(50.8, 0, 50))
	_check(hit.alarmed.size() == 1 and hit.alarmed[0].species == "payara", "a landing .8 m from a rise puts the payara up")
	_check(paid.landing(Vector3(50, 0, 48)).ahead == "", "an alarmed payara is not ahead")
	_check(paid.cast_penalty(Vector3(50.8, 0, 50)) == .3, "a cast-alarmed payara gives the x.3 bite")
	paid.tick(9.5)
	_check(paid.cast_penalty(Vector3(50.8, 0, 50)) == .3, "still recovering at 9.5 seconds")
	paid.tick(.6)
	_check(paid.rises.is_empty() and paid.cast_penalty(Vector3(50.8, 0, 50)) == 1.0, "gone after ten seconds")
	# A rise no cast came near fades after eight seconds.
	var quiet := _fresh()
	quiet.note_rise(Vector3(60, 0, 60))
	quiet.tick(SightFish.RISE_LIFE + .1)
	_check(quiet.rises.is_empty(), "an untouched rise is forgotten after eight seconds")


func _caught_single() -> void:
	for species in ["peacock_bass", "tambaqui", "aimara"]:
		var state := _fresh()
		var f: Dictionary = state.of(species)
		_check(state.took(species, f.pos), "a caught %s leaves its place" % species)
		_check(f.state == SightFish.ALARM and str(f.cause) == "caught", "%s is gone for its recovery" % species)
		var recover: float = SightFish.SPECIES[species].recover
		state.tick(recover - .5)
		_check(f.state == SightFish.ALARM, "%s is still gone just before %.0f s" % [species, recover])
		state.tick(.6)
		_check(f.state == SightFish.RETURN or f.state == SightFish.CALM, "%s comes back after %.0f s" % [species, recover])
		_check(state.cast_penalty(f.pos) == 1.0, "a caught %s does not leave a cast-alarm zone" % species)
	# Taking the other one of a pair leaves the first in place.
	var pair := _fresh()
	var one: Dictionary = pair.of("peacock_bass", 0)
	var two: Dictionary = pair.of("peacock_bass", 1)
	_check(pair.took("peacock_bass", two.pos) and one.state == SightFish.CALM and two.state == SightFish.ALARM, "only the nearest caught peacock bass leaves")


func _footsteps() -> void:
	# Walking 3 m from a peacock bass alarms it; low walking does not; the
	# line-out pace uses the low-walking distance too.
	var walk := _fresh()
	var p: Dictionary = walk.of("peacock_bass")
	walk.tread(p.pos + Vector3(3.0, 0, 0), 3.1, .016, false, false)
	_check(p.state == SightFish.ALARM, "walking at 3 m puts the peacock bass up")
	for case in [
		["peacock_bass", 3.0, 3.1, true, false, false, "peacock bass low walking at 3 m"],
		["peacock_bass", 3.0, 1.55, false, true, false, "peacock bass line-out walking at 3 m"],
		["peacock_bass", 9.0, 5.8, false, false, true, "peacock bass running at 9 m"],
		["tambaqui", 4.5, 3.1, false, false, true, "tambaqui walking at 4.5 m"],
		["tambaqui", 2.5, 3.1, true, false, true, "tambaqui low walking at 2.5 m"],
		["tambaqui", 2.6, 1.55, false, true, false, "tambaqui line-out walking at 2.6 m"],
		["red_piranha", 2.9, 3.1, false, false, true, "shoal walking at 2.9 m"],
		["red_piranha", 1.5, 3.1, true, false, true, "shoal low walking at 1.5 m"],
		["red_piranha", 6.0, 5.8, false, false, true, "shoal running at 6 m"],
		["aimara", 1.9, 3.1, false, false, true, "aimara walking at 1.9 m"],
		["aimara", 1.0, 3.1, true, false, true, "aimara low walking at 1 m"],
		["aimara", 4.0, 5.8, false, false, true, "aimara running at 4 m"],
	]:
		var state := _fresh()
		var f: Dictionary = state.of(case[0])
		state.tread(f.pos + Vector3(case[1], 0, 0), case[2], .016, case[3], case[4])
		_check((f.state == SightFish.ALARM) == case[5], "%s: %s" % [case[6], "alarms" if case[5] else "does not alarm"])
	# A standing angler makes no footstep noise.
	var stand := _fresh()
	var a: Dictionary = stand.of("aimara")
	stand.tread(a.pos + Vector3(0.5, 0, 0), 0.0, .016, false, false)
	_check(a.state == SightFish.CALM, "standing still puts nothing up")
	# Footsteps do not touch the invisible payara.
	var risen := _fresh()
	risen.note_rise(Vector3(30.5, 0, 0))
	risen.tread(Vector3(30, 0, 0), 5.8, .016)
	_check(risen.rises[0].state == SightFish.CALM, "footsteps leave the invisible payara alone")


func _shadow() -> void:
	var state := _fresh(-1, Vector3(1, 0, 0))
	var p: Dictionary = state.of("peacock_bass")
	# The shadow runs from the feet 1.8 m toward +x. Put the fish 1 m along it.
	var feet: Vector3 = p.pos - Vector3(1.0, 0, 0)
	state.tread(feet, 0.0, .016, false, false)
	_check(p.state == SightFish.ALARM and str(p.cause) == "shadow", "the standing shadow puts a fish up while standing still")
	_check(state.cast_penalty(p.pos) == 1.0, "a shadow alarm adds no cast penalty")
	# 2 m from the feet: standing reaches it, crouched (1.3 m) does not.
	var tall := _fresh(-1, Vector3(1, 0, 0))
	var one: Dictionary = tall.of("aimara")
	var low := _fresh(-1, Vector3(1, 0, 0))
	var two: Dictionary = low.of("aimara")
	tall.tread(one.pos - Vector3(2.0, 0, 0), 0.0, .016, false, false)
	low.tread(two.pos - Vector3(2.0, 0, 0), 0.0, .016, true, false)
	_check(one.state == SightFish.ALARM and two.state == SightFish.CALM, "a crouched shadow is shorter: standing 2 m alarms, crouched does not")
	# Beyond the segment and its .5 m margin, or off to the side.
	var far := _fresh(-1, Vector3(1, 0, 0))
	var f: Dictionary = far.of("tambaqui")
	far.tread(f.pos - Vector3(2.5, 0, 0), 0.0, .016, false, false)
	_check(f.state == SightFish.CALM, "the shadow does not reach 2.5 m from the feet")
	var side := _fresh(-1, Vector3(1, 0, 0))
	var s: Dictionary = side.of("tambaqui")
	side.tread(s.pos - Vector3(1.0, 0, 0) + Vector3(0, 0, .6), 0.0, .016, false, false)
	_check(s.state == SightFish.CALM, "a fish .6 m beside the shadow is not in it")


func _external_time_and_random() -> void:
	var a := _fresh(77)
	var b := _fresh(77)
	var same := true
	for i in 30:
		a.tick(.1)
		b.tick(.1)
		for k in a.fish.size():
			same = same and (a.fish[k].pos as Vector3).distance_to(b.fish[k].pos) < 1e-6 and a.fish[k].state == b.fish[k].state
	_check(same, "the same seed and time give the same fish story")
	# The state reads no engine clock or global random number.
	seed(4242)
	var expected := randf()
	seed(4242)
	var quiet := _fresh()
	quiet.tick(.3)
	quiet.landing(Vector3(10.8, 0, 0))
	quiet.tread(Vector3(13, 0, 0), 3.1, .016)
	var actual := randf()
	_check(expected == actual, "the state leaves the global random stream untouched")
