extends "res://tools/CheckedTree.gd"
## CI: (?m)^LAKE_LIFE_TRIAL [1-9]\d* checks, 0 failures$
## The reservoir's animals (maps/LakeLife.gd): who sings at which hour and in
## which weather, that sound waits for the game's own switch, and that the
## schools stay in the water, bolt from a splash and come to a quiet angler.

const Life := preload("res://maps/LakeLife.gd")
var checks := 0
var failures := 0


class Place extends Node3D:
	var env := Environment.new()
	var skies = null


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("LAKE_LIFE_FAIL ", what)


func _run() -> void:
	_who_sings()
	_one_weather()
	_settings_by_night()
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = "user://lake-life-%s.json" % Time.get_ticks_usec()
	root.add_child(lake)
	lake.set_physics_process(false)
	await process_frame
	var life = lake.w.life
	_check(life != null and lake.w.has_node("LakeLife"), "the reservoir has its animals")
	life.set_process(false)
	_check(life._shoals.is_empty(), "the plain tier draws none of them")
	_sound(lake.w, life)
	_schools(lake.w, life)
	print("LAKE_LIFE_TRIAL %d checks, %d failures" % [checks, failures])
	lake.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _who_sings() -> void:
	var night := Life.heard("night", "clear")
	var day := Life.heard("day", "clear")
	_check("귀뚜라미" in night and "참개구리" in night and "수리부엉이" in night, "crickets, frogs and the owl by night")
	_check(not ("귀뚜라미" in day) and "딱따구리" in day and "참개구리" in day, "the woodpecker and a few frogs by day")
	_check(not ("딱따구리" in night) and not ("수리부엉이" in day), "neither keeps the other's hours")
	_check("청개구리" in Life.heard("day", "rain") and not ("청개구리" in day), "rain brings the tree frogs out")
	_check(Life.bed_db("reservoir_night", "night", "rain") < Life.bed_db("reservoir_night", "night", "clear"), "rain hushes the insects")
	for call in Life.CALLS:
		for k in int(call.takes): _check(ResourceLoader.exists(Life.AUDIO + Life.take(call.id, k) + ".ogg"), "recorded: " + Life.take(call.id, k))
		for period in ["dawn", "day", "dusk", "night"]: _check(call.gap.has(period), "%s knows %s" % [call.id, period])


## The settings page writes the place's own colour; the night keeps its share.
func _settings_by_night() -> void:
	var g = load("res://scripts/save/Graphics.gd").new()
	var place := Place.new()
	place.skies = load("res://maps/photoreal/WeatherLook.gd").new()
	place.skies.env = place.env
	var holder := WorldEnvironment.new()
	holder.environment = place.env
	place.add_child(holder)
	place.skies._base = {"colour": 1.2}
	place.skies.now = place.skies.state("night", "clear")
	place.env.adjustment_saturation = 1.2 * place.skies.now.colour
	g.apply(null, place)
	_check(is_equal_approx(place.env.adjustment_saturation, 1.2 * place.skies.now.colour), "a setting changed by night leaves the night its colour: %.2f" % place.env.adjustment_saturation)
	place.skies.now = place.skies.state("day", "clear")
	g.apply(null, place)
	_check(is_equal_approx(place.env.adjustment_saturation, 1.2), "and the day after its own: %.2f" % place.env.adjustment_saturation)
	place.skies.free()
	place.free()


## The photoreal tier's single weather: clear day changes nothing, and each
## other sky moves light, air, wind and wet ground the way it should.
func _one_weather() -> void:
	var look = load("res://maps/photoreal/WeatherLook.gd")
	var clear: Dictionary = look.state("day", "clear")
	for k in ["sun", "sky", "fog", "exposure"]: _check(is_equal_approx(clear[k], 1.0), "clear day keeps the place's own " + k)
	for k in ["deck", "wet", "rain", "stars", "yaw", "haze_sky"]: _check(is_zero_approx(clear[k]), "clear day adds no " + k)
	_check(clear.warm == Color.WHITE and clear.tint == Color.WHITE and clear.glow == Color(0, 0, 0), "nor colour")
	for period in look.HOURS:
		for weather in ["clear", "overcast", "rain", "fog"]:
			var s: Dictionary = look.state(period, weather)
			_check(s.size() == clear.size() and s.sun > 0.0 and s.sky > 0.0, "%s %s is a whole state" % [period, weather])
	var rain: Dictionary = look.state("day", "rain")
	_check(rain.wet == 1.0 and rain.rain == 1.0 and rain.wind > clear.wind and rain.sun < .2, "rain wets, blows and darkens")
	_check(look.state("day", "fog").fog > 20.0 and look.state("day", "fog").wind < clear.wind, "fog lies thick on still air")
	_check(look.state("night", "clear").stars == 1.0 and look.state("night", "rain").stars == 0.0, "stars only through a clear night")
	_check(look.state("night", "overcast").stars == 0.0 and look.state("night", "fog").stars == 0.0, "none through cloud or fog")
	# A place built in its evening light: its evening is untouched, and its
	# night as much darker than noon as anywhere's.
	var evening: Dictionary = look.state("dusk", "clear", "dusk")
	_check(is_equal_approx(evening.sun, 1.0) and is_equal_approx(evening.sky, 1.0) and is_zero_approx(evening.yaw), "an evening place keeps its evening")
	var late: Dictionary = look.state("night", "clear", "dusk")
	var dusk: Dictionary = look.HOURS.dusk
	for k in ["sun", "sky"]: _check(is_equal_approx(late[k] * dusk[k], look.HOURS.night[k]), "and its night is night: " + k)
	_check(late.sky < .3 and late.moon == 1.0 and evening.moon == 0.0, "dark, with a moon")


func _sound(world, life) -> void:
	life.hear("night", "clear")
	world.set_audible(false)
	for i in 60: life._sing(.1)
	_check(not life._beds.values().any(func(b): return b.playing) and not life._voices.any(func(v): return v.playing), "silent while the game is muted")
	world.set_audible(true)
	for i in 200: life._sing(.1)
	_check(life._beds.reservoir_night.playing and life._beds.reservoir_night.volume_db > -20.0, "night insects fade in")
	_check(not life._beds.reservoir_day.playing, "the day's insects rest at night")
	life.hear("day", "clear")
	for i in 300: life._sing(.1)
	_check(life._beds.reservoir_day.playing and not life._beds.reservoir_night.playing, "and change over by day")
	world.set_audible(false)
	life._sing(.1)
	_check(not life._beds.reservoir_day.playing, "muting stops them at once")


func _schools(world, life) -> void:
	# Explicitly opt in to exercise the optional decorative renderer.
	life.decorative_shoals = true
	life._set_shoals()
	_check(life._shoals.size() >= 12, "schools round the bank and under the pier")
	var s: Dictionary = life._shoals[0]
	life._seen = s.at + Vector3(12, 2, 0)
	var dry := 0
	for i in 900:
		life._clock += .05
		life._swim(.05)
		for one in life._shoals:
			if one.at.y > -.04 or world.height(one.at.x, one.at.z) > one.at.y - .02: dry += 1
	_check(dry == 0, "every school keeps under the surface and off the bed (%d slips)" % dry)
	var splash: Vector3 = s.at + Vector3(.8, 0, 0)
	var before := splash.distance_to(s.at)
	life.startle(splash, 1.0)
	_check(s.fear > .5, "a splash frightens the fry beside it")
	_check(life._shoals.any(func(o): return o.fear == 0.0), "but not the ones across the lake")
	for i in 12: life._swim(.05)
	_check(splash.distance_to(s.at) > before + .3, "and they bolt away from it")
	for i in 160: life._swim(.05)
	_check(s.fear == 0.0, "then settle")
	# A quiet angler on the bank: they gather in front and linger.
	var near: Vector3 = s.path[8]
	life._seen = near + Vector3(near.x, 0, near.z).normalized() * 1.5
	life._still = 20.0
	life._speed = 0.0
	for i in 1200:
		life._clock += .05
		life._swim(.05)
	_check(Vector2(s.at.x - life._seen.x, s.at.z - life._seen.z).length() < 3.2, "fry drift up to somebody standing still")
