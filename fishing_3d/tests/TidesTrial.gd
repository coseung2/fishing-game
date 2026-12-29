extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIDES_TRIAL: [1-9]\d* checks, 0 failures$
## The tide at the four sea places (Tides): low water, the flood, high water
## and the ebb, read from the game clock with each place's own offset. It moves
## the bite odds of the fish that feed with it but never which fish a place
## can give, the lake hands it to the rod only at rest, and the HUD line names
## it without a notice. Freshwater places have no tide at all. Every
## save lives in a fresh user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const Tides := preload("res://scripts/fishing/Tides.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TIDES_FAIL: ", description)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func load_catalog() -> Array:
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string("res://catalog.json")) != OK:
		return []
	return parser.data if parser.data is Array else []


func row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i] is Dictionary and str(catalog[i].get("species_id", "")) == species_id:
			return i
	return -1


func stage_checks() -> void:
	var flat := {290.0: "low", 349.9: "low", 350.0: "flood", 649.9: "flood", 650.0: "high", 709.9: "high", 710.0: "ebb", 1009.9: "ebb", 1010.0: "low", 1070.0: "flood", 289.0: "ebb"}
	for at in flat:
		check(Tides.stage_at("tidal_flat", at) == flat[at], "the creek at minute %s is %s: %s" % [str(at), flat[at], Tides.stage_at("tidal_flat", at)])
	check(Tides.stage_at("estuary_breakwater", 119.9) == "ebb" and Tides.stage_at("estuary_breakwater", 120.0) == "low" and Tides.stage_at("estuary_breakwater", 180.0) == "flood", "the breakwater turns by its own clock")
	check(Tides.stage_at("tidal_flat", float(GameClock.OUTING_STARTS.dusk)) == "flood" and Tides.stage_at("tidal_flat", float(GameClock.OUTING_STARTS.dusk) - 1.0) == "low", "the water comes into the creek as the evening outing starts")
	var runs := {1069.0: "", 1070.0: "first_flood", 1189.0: "first_flood", 1190.0: "", 650.0: "", 859.0: "", 860.0: "last_ebb", 1009.0: "last_ebb"}
	for at in runs: check(Tides.run_at("tidal_flat", at) == runs[at], "at %s the run is '%s': %s" % [str(at), runs[at], Tides.run_at("tidal_flat", at)])
	check(Tides.run_at("sanbit_reservoir", 1070.0) == "" and Tides.run_at("tidal_flat", NAN) == "", "no run without a tide")
	check(Tides.stage_at("open_sea", 540.0) == "ebb" and Tides.stage_at("jeju_rocks", 540.0) == "flood" and Tides.stage_at("estuary_breakwater", 540.0) == "ebb", "at nine the rocks are on the flood, the boat and the breakwater on the ebb")
	var boat := {}
	for period_id in ["dawn", "day", "dusk"]:
		boat[Tides.stage_at("open_sea", float(GameClock.OUTING_STARTS[period_id]))] = period_id
	check(boat.size() == 3 and boat.has("high"), "the boat's dawn, day and dusk outings meet three stages, one of them high water: %s" % str(boat))
	for place_id in Tides.PLACES:
		check(Tides.stage_at(place_id, float(GameClock.OUTING_STARTS.day)) == Tides.stage_at(place_id, float(GameClock.OUTING_STARTS.night)), "%s meets the same tide at nine in the morning and at night" % place_id)
	var differ := false
	for at in range(0, 720, 30):
		var seen := {}
		for place_id in Tides.PLACES:
			seen[Tides.stage_at(place_id, float(at))] = true
		differ = differ or seen.size() > 1
	check(differ, "the four places do not all turn together")
	for place_id in ["sanbit_reservoir", "mist_valley", "solgae_bend", "casimbu_riffle", "amazon_blackwater", "cypress_bayou", "", "no_such_place"]:
		check(not Tides.has_tide(place_id) and Tides.stage_at(place_id, 540.0) == "", "%s has no tide" % place_id)
	check(Tides.stage_at("tidal_flat", NAN) == "" and Tides.stage_at("tidal_flat", INF) == "", "a minute that is not a number has no tide")
	for stage in Tides.STAGES:
		check(not Tides.word(stage).is_empty(), "%s has a word" % stage)
	check(Tides.word("") == "" and Tides.word("storm") == "", "no tide has no word")
	for place_id in Tides.PLACES:
		check(not MapCatalog.find(place_id).is_empty(), "%s is a real place" % place_id)
	var minutes := 0
	for minute in range(0, 1440):
		if not Tides.stage_at("tidal_flat", float(minute)).is_empty():
			minutes += 1
	check(minutes == 1440, "the tide is there all day at a sea place")


func trait_checks(catalog: Array) -> void:
	var traits := Tides.bite_traits()
	var counted := 0
	var all_real := true
	var all_live := true
	var seen := {}
	var twice := false
	for group in Tides.GROUPS:
		var info: Dictionary = Tides.GROUPS[group]
		for stage in Tides.STAGES:
			all_live = all_live and float(info.tide.get(stage, 0.0)) > 0.0
		for species_id in info.species:
			counted += 1
			all_real = all_real and row_of(catalog, species_id) >= 0
			twice = twice or seen.has(species_id)
			seen[species_id] = true
			check(traits.has(species_id) and traits[species_id].tide == info.tide, "%s feeds with the %s group" % [species_id, group])
	check(counted > 0 and traits.size() == counted and not twice, "each tide fish is in one group only")
	check(all_real, "every tide fish is in the catalog")
	check(all_live, "no stage ever stops a fish biting")
	check(not traits.has("crucian_carp"), "a freshwater fish keeps its odds")

	# A goby of the flat bites more on the flood than at low water.
	var goby_id: String = Tides.GROUPS.flat.species[0]
	var goby := row_of(catalog, goby_id)
	var low := BiteModel.condition_factor(catalog[goby], {"tide": "low"}, traits)
	var flood := BiteModel.condition_factor(catalog[goby], {"tide": "flood"}, traits)
	check(flood > low and low > 0.0, "%s bites more on the flood than at low water: %s against %s" % [goby_id, str(flood), str(low)])
	var first := BiteModel.condition_factor(catalog[goby], {"tide": "flood", "run": "first_flood"}, traits)
	var gone := BiteModel.condition_factor(catalog[goby], {"tide": "ebb", "run": "last_ebb"}, traits)
	check(first > flood and first > gone * 2.0, "the first of the flood is best and the last of the ebb slow: %s, %s, %s" % [first, flood, gone])
	var skipper := row_of(catalog, "jjangttungeo")
	check(BiteModel.condition_factor(catalog[skipper], {"tide": "low"}, traits) > BiteModel.condition_factor(catalog[skipper], {"tide": "flood"}, traits), "a skipper feeds on the bare mud")
	check(is_equal_approx(BiteModel.condition_factor(catalog[goby], {"time": "day"}, traits), BiteModel.condition_factor(catalog[goby], {"time": "day", "storm": "x"}, traits)), "a missing tide leaves the odds alone")
	var carp := row_of(catalog, "crucian_carp")
	check(is_equal_approx(BiteModel.condition_factor(catalog[carp], {"tide": "low"}, traits), 1.0), "the tide does nothing to a fish with no table")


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
	var f = lake.f
	check(not f.bite_conditions.has("tide") and lake.tide_here() == "", "the reservoir has no tide: %s" % str(f.bite_conditions))
	check(lake.conditions_text().split("  ").size() == 3, "the reservoir's HUD line names no tide: %s" % lake.conditions_text())
	var goby_id: String = Tides.GROUPS.flat.species[0]
	check(f._bite_traits.has(goby_id) and f._bite_traits[goby_id].has("tide"), "the rod knows how the tide moves %s" % goby_id)

	check(lake.travel("tidal_flat"), "the lake travels to the creek")
	check(f.bite_conditions.get("tide") == "flood" and lake.tide_here() == "flood", "at nine the creek is on the flood: %s" % str(f.bite_conditions))
	check(lake.conditions_text().ends_with("  들물") and lake.conditions_text().split("  ").size() == 4, "the HUD line names the tide: %s" % lake.conditions_text())
	var goby_row := -1
	for row in f.catalog.size():
		if str(f.catalog[row].get("species_id", "")) == goby_id:
			goby_row = row
	check(goby_row >= 0 and f._catch_entry(goby_row, 12.0).get("tide", "") == "flood", "a catch at the creek is logged with its tide")

	lake.clock.set_minute(1009.0)
	lake._later_notices.clear()
	lake._tick_conditions(10.0)
	check(f.bite_conditions.tide == "low" and lake.conditions_text().ends_with("  간조"), "low water reaches the rod: %s" % lake.conditions_text())
	check(lake._later_notices.is_empty(), "no notice of low water: %s" % str(lake._later_notices))

	lake.clock.set_minute(1069.0)
	f.phase = "wait"
	lake._tick_conditions(10.0)
	check(f.bite_conditions.tide == "low" and lake.tide_here() == "flood", "a cast keeps the tide it was thrown in")
	check(lake.conditions_text().ends_with("  간조"), "the HUD line follows the cast's tide: %s" % lake.conditions_text())
	f.phase = "idle"
	lake._tick_conditions(0.01)
	check(f.bite_conditions.tide == "flood" and lake.conditions_text().ends_with("  들물"), "the rod at rest takes the flood: %s" % lake.conditions_text())

	lake._later_notices.clear()
	lake._later_notices.append("다른 소식")
	check(lake.choose_outing(1), "a step at rest is taken")
	check(lake._later_notices.size() == 1 and lake._later_notices[0] == "다른 소식", "a step keeps other news waiting and adds none: %s" % str(lake._later_notices))
	check(f.bite_conditions.get("tide") == lake.tide_here() and not lake.tide_here().is_empty(), "the new hour's tide reaches the rod")

	lake.screen = "play"
	lake.hud.visible = true
	lake.hud._process(0.016)
	check(lake.hud.conditions_label.text == lake.conditions_text(), "the HUD shows the tide: %s" % lake.hud.conditions_label.text)
	check(lake.hud.conditions_label.offset_right - lake.hud.conditions_label.offset_left >= 290.0, "the HUD box has room for the tide")
	check(lake.hud.conditions_label.accessibility_name == "시각과 날씨와 물때", "the HUD line's name says it holds the tide")
	lake.screen = "pause"
	lake.picker.refresh()
	check(lake.picker.hour.text.contains("  %s  " % Tides.word(lake.tide_here())) and lake.picker.hour.text.contains("[ ↑ ↓ ]"), "the outing picker names the tide at a sea place: %s" % lake.picker.hour.text)

	lake.notify("다른 소식")
	lake._later_notices.clear()
	lake._later_notices.append("또 다른 소식")
	check(lake.travel("open_sea"), "the lake travels to the boat")
	check(lake._later_notices.size() == 1 and lake.expire > 0.0 and lake.message.text == "다른 소식", "news on screen and waiting outlives the trip: %s" % str(lake._later_notices))
	check(f.bite_conditions.get("tide") == Tides.stage_at("open_sea", lake.clock.minute), "the boat's own tide reaches the rod")

	check(lake.travel("sanbit_reservoir"), "the lake travels home")
	check(not f.bite_conditions.has("tide") and lake.conditions_text().split("  ").size() == 3, "home again the tide is gone: %s" % str(f.bite_conditions))
	lake.picker.refresh()
	var home_line: String = lake.picker.hour.text
	check(Tides.WORDS.values().all(func(said): return not home_line.contains(said)) and home_line.ends_with("  [ ↑ ↓ ]"), "the picker names no tide at the reservoir: %s" % home_line)
	# The widest line the picker can show: every minute of the day with its
	# own part of the day, then the widest tide and the longer way of saying
	# how to change the hour (while a line is out).
	var font: Font = lake.picker.hour.get_theme_font("font")
	var width := func(said: String) -> float:
		return font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var worst := ""
	for minute in 1440:
		var now := "시간대 %s  %s" % [GameClock.WORDS[GameClock.period_at(minute)], GameClock.clock_text(minute)]
		if width.call(now) > width.call(worst):
			worst = now
	var tide_word := ""
	for stage_word in Tides.WORDS.values():
		if width.call(stage_word) > width.call(tide_word):
			tide_word = stage_word
	var how := "[ ↑ ↓ ]" if width.call("[ ↑ ↓ ]") > width.call("채비 거둔 뒤 변경") else "채비 거둔 뒤 변경"
	worst += "  %s  %s" % [tide_word, how]
	var worst_width: float = width.call(worst)
	check(worst_width <= 376.0, "the longest picker line with a tide fits between the arrows: %s, %s px" % [worst, str(worst_width)])
	lake.free()
	lake = null


func run() -> void:
	var catalog := load_catalog()
	check(catalog.size() == 160, "the catalog loads")
	stage_checks()
	trait_checks(catalog)
	var folder := "user://tides-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		await lake_checks(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake):
		lake.free()
	print("TIDES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
