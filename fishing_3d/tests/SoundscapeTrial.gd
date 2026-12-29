extends "res://tools/CheckedTree.gd"
## CI: (?m)^SOUNDSCAPE_TRIAL: [1-9]\d* checks, 0 failures$
## How the hour and the weather shift the birds, wind and shore beds
## (Soundscape): nothing at the default day in clear weather, birds near
## silent at night, rain louder in the wind and on the water. The lake hands
## its own clock and weather to the beds. Every save lives in a fresh user://
## folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const Soundscape := preload("res://scripts/audio/Soundscape.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SOUNDSCAPE_FAIL: ", description)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func offset_checks() -> void:
	var complete := true
	var sane := true
	for period in GameClock.PERIODS:
		check(Soundscape.TIME.has(period), "the part of the day %s has its own levels" % period)
		for weather in Weathers.IDS:
			var out := Soundscape.offsets(period, weather)
			for layer in Soundscape.LAYERS:
				if not out.has(layer) or not (out[layer] is float):
					complete = false
				elif is_nan(out[layer]) or out[layer] < -40.0 or out[layer] > 6.0:
					sane = false
	for weather in Weathers.IDS:
		check(Soundscape.WEATHER.has(weather), "the weather %s has its own levels" % weather)
	check(complete, "every hour and weather gives all three beds a number")
	check(sane, "no bed moves by more than 40 dB down (birds at night in rain) or 6 dB up")

	var plain := Soundscape.offsets(GameClock.DAY, Weathers.CLEAR)
	check(plain.birds == 0.0 and plain.wind == 0.0 and plain.shore == 0.0, "the day in clear weather sounds as before: %s" % str(plain))
	var dawn := Soundscape.offsets(GameClock.DAWN, Weathers.CLEAR)
	var dusk := Soundscape.offsets(GameClock.DUSK, Weathers.CLEAR)
	var night := Soundscape.offsets(GameClock.NIGHT, Weathers.CLEAR)
	check(dawn.birds > plain.birds and dusk.birds < plain.birds, "birds are louder at dawn and quieter at dusk")
	check(night.birds <= -18.0, "birds are nearly silent at night: %s" % str(night.birds))
	var rain := Soundscape.offsets(GameClock.DAY, Weathers.RAIN)
	check(rain.wind > 0.0 and rain.shore > 0.0 and rain.birds < 0.0, "rain raises the wind and the water and hushes the birds")
	var fog := Soundscape.offsets(GameClock.DAY, Weathers.FOG)
	check(fog.birds < 0.0 and fog.wind < 0.0 and fog.shore < 0.0, "fog muffles every bed")
	var both := Soundscape.offsets(GameClock.NIGHT, Weathers.RAIN)
	check(is_equal_approx(both.birds, night.birds + rain.birds) and is_equal_approx(both.wind, night.wind + rain.wind), "the hour and the weather add up")
	var unknown := Soundscape.offsets("noon", "snow")
	check(unknown.birds == 0.0 and unknown.wind == 0.0 and unknown.shore == 0.0, "an unknown hour or weather adds nothing")


func lake_checks(folder: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	# A new angler sets out at dawn (FirstOutingTrial); this one at nine.
	lake.clock.start_outing("day")
	lake._sync_bite_conditions()
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	var start: Dictionary = lake.sound_bias()
	check(start.birds == 0.0 and start.wind == 0.0 and start.shore == 0.0, "an outing at the default hour adds nothing to the beds: %s" % str(start))
	lake.clock.start_outing(GameClock.NIGHT)
	lake.weather.current = Weathers.RAIN
	var late: Dictionary = lake.sound_bias()
	check(late == Soundscape.offsets(GameClock.NIGHT, Weathers.RAIN), "the lake's beds follow its own clock and weather: %s" % str(late))
	check(is_same(lake.sound_bias(), late), "the beds' offsets are kept while the hour and the weather hold")
	check(late.is_read_only(), "the kept offsets can't be changed by a caller")
	lake.weather.current = Weathers.FOG
	var foggy: Dictionary = lake.sound_bias()
	check(not is_same(foggy, late) and foggy == Soundscape.offsets(GameClock.NIGHT, Weathers.FOG), "a change of weather works the offsets out again: %s" % str(foggy))
	lake.screen = "pause"
	lake.free()
	lake = null


func run() -> void:
	offset_checks()
	var folder := "user://soundscape-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		await lake_checks(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake):
		lake.free()
	print("SOUNDSCAPE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
