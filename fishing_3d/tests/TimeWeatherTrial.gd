extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIME_WEATHER_TRIAL: [1-9]\d* checks, 0 failures$
## The outing's clock and weather (GameClock, Weathers) and the species'
## feeding tables (Feeding) shape bites without changing the start of an
## outing: at the default hour in clear weather every pool is the old one.
## The lake runs both only on the play screen, hands them to the rod only at
## rest, and shows a new hour or weather in the corner line without a notice.
## Every save
## lives in a fresh user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TIME_WEATHER_FAIL: ", description)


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


func share(weights: Array, row: int) -> float:
	var total := 0.0
	for w in weights:
		total += float(w)
	return float(weights[row]) / total if total > 0.0 else 0.0


func row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i] is Dictionary and str(catalog[i].get("species_id", "")) == species_id:
			return i
	return -1


func clock_checks() -> void:
	var clock := GameClock.new()
	check(is_equal_approx(clock.minute, 540.0) and clock.period() == "day" and clock.text() == "오전 9:00", "an outing starts at 9 in the day")
	var bounds := {299.9: "night", 300.0: "dawn", 419.9: "dawn", 420.0: "day", 1049.9: "day", 1050.0: "dusk", 1169.9: "dusk", 1170.0: "night", 1439.9: "night", 0.0: "night"}
	for at in bounds:
		check(GameClock.period_at(at) == bounds[at], "minute %s is %s" % [str(at), bounds[at]])
	check(GameClock.clock_text(0.0) == "오전 12:00" and GameClock.clock_text(750.0) == "오후 12:30" and GameClock.clock_text(1110.0) == "오후 6:30", "the hour reads as players say it")
	check(is_equal_approx(clock.advance(60.0), 12.0) and is_equal_approx(clock.minute, 552.0), "one real minute is twelve game minutes")
	check(clock.advance(-1.0) == 0.0 and clock.advance(NAN) == 0.0 and is_equal_approx(clock.minute, 552.0), "no time or bad time moves nothing")
	clock.set_minute(1435.0)
	clock.advance(60.0)
	check(is_equal_approx(clock.minute, 7.0) and clock.period() == "night", "the clock runs past midnight")
	check(GameClock.WORDS.size() == 4 and GameClock.WORDS.dawn == "새벽" and GameClock.WORDS.night == "밤", "each part of the day has a word")
	for period_id in GameClock.PERIODS:
		var start: float = GameClock.OUTING_STARTS[period_id]
		check(GameClock.period_at(start) == period_id and GameClock.period_at(start + 15.0) == period_id, "an outing at %s starts inside it" % period_id)
	check(is_equal_approx(GameClock.OUTING_STARTS.day, GameClock.START), "a day outing keeps the usual start")
	check(GameClock.period_after("day", 1) == "dusk" and GameClock.period_after("night", 1) == "dawn" and GameClock.period_after("dawn", -1) == "night" and GameClock.period_after("day", 2) == "night", "the outing steps walk the day in order and wrap")
	check(GameClock.period_after("noon", 1) == "dusk", "an unknown period steps from the day")
	clock.start_outing("dusk")
	check(clock.period() == "dusk" and clock.text() == "오후 5:50", "a dusk outing starts at 5:50 in the evening")
	clock.start_outing("noon")
	check(is_equal_approx(clock.minute, GameClock.START), "an unknown outing starts at the usual hour")


func weather_checks() -> void:
	for place in MapCatalog.PLACES:
		var id := str(place.id)
		check(Weathers.PLACES.has(id), "%s has weather odds" % id)
		var odds := Weathers.table(id)
		var total := 0.0
		for key in odds:
			check(key in Weathers.IDS and float(odds[key]) >= 0.0, "%s names a known weather %s" % [id, key])
			total += float(odds[key])
		check(total > 0.0 and Weathers.possible(id, Weathers.CLEAR), "%s can be clear" % id)
	check(not Weathers.possible("casimbu_riffle", Weathers.FOG) and Weathers.possible("mist_valley", Weathers.FOG), "a place can rule a weather out")
	check(Weathers.table("nowhere") == Weathers.FALLBACK, "an unknown place uses the fallback odds")
	check(Weathers.word("rain") == "비" and Weathers.word("hail") == "hail", "weather words")
	var climates := {}
	for place in MapCatalog.PLACES:
		var id := str(place.id)
		var odds := Weathers.table(id)
		climates[str(odds)] = true
		var temp := Weathers.water_temp(id)
		check(temp > 0.0 and temp < 40.0, "%s has a plausible water temperature: %.1f" % [id, temp])
		var mix := Weathers.odds_text(id)
		var sum := 0
		for part in mix.split("  "):
			var bits := part.split(" ")
			check(bits.size() == 2 and bits[1].ends_with("%") and not part.contains("·"), "%s names a share: %s" % [id, part])
			if bits.size() == 2 and bits[1].ends_with("%"):
				sum += int(bits[1].trim_suffix("%"))
		check(sum == 100, "%s climate shares add up to 100: %s" % [id, mix])
		var line := Weathers.climate_text(id)
		check(line.begins_with("수온 약 ") and line.contains("%") and not line.contains("·"), "%s climate line: %s" % [id, line])
	check(climates.size() == MapCatalog.PLACES.size(), "each place has its own climate: %d of %d" % [climates.size(), MapCatalog.PLACES.size()])
	check(Weathers.odds_text("nowhere").contains("맑음") and is_equal_approx(Weathers.water_temp("nowhere"), 15.0), "an unknown place has fallback climate text")

	var stream := RandomNumberGenerator.new()
	stream.seed = 11
	var counts := {}
	for n in 4000:
		var drawn := Weathers.draw("mist_valley", stream)
		counts[drawn] = int(counts.get(drawn, 0)) + 1
	check(counts.size() == 4 and int(counts.fog) > int(counts.clear) and int(counts.clear) > 0, "the valley's draws follow its odds: %s" % str(counts))
	var never_fog := true
	for n in 500:
		never_fog = never_fog and Weathers.draw("casimbu_riffle", stream) != Weathers.FOG
	check(never_fog, "a ruled-out weather is never drawn")

	var a := Weathers.new(5)
	var b := Weathers.new(5)
	a.arrive("sanbit_reservoir")
	b.arrive("sanbit_reservoir")
	var same := true
	var changes := 0
	for n in 60:
		var changed_a := a.advance(Weathers.SPELL_MINUTES)
		b.advance(Weathers.SPELL_MINUTES)
		same = same and a.current == b.current
		changes += int(changed_a)
	check(same and changes > 0 and changes < 60, "one seed gives one weather story with some changes: %d" % changes)
	var calm := Weathers.new(3)
	calm.arrive("sanbit_reservoir")
	check(not calm.advance(Weathers.SPELL_MINUTES - 1.0) and calm.current == Weathers.CLEAR, "the weather holds within a spell")
	check(not calm.arrive("solgae_bend") and calm.current == Weathers.CLEAR and calm.place == "solgae_bend", "arriving keeps a weather the place can have")
	calm.current = Weathers.FOG
	check(calm.arrive("casimbu_riffle") and calm.current != Weathers.FOG, "arriving where the weather can't be draws the place's own")

	seed(7)
	var first := randi()
	seed(7)
	var own := Weathers.new(9)
	own.arrive("casimbu_riffle")
	for n in 20:
		own.advance(Weathers.SPELL_MINUTES)
	check(randi() == first, "weather never moves the global stream the bite draw uses")


func feeding_checks(catalog: Array) -> void:
	var traits := Feeding.bite_traits()
	var known := true
	var usual := true
	var alive := true
	for species_id in traits:
		known = known and row_of(catalog, species_id) >= 0
		var tables: Dictionary = traits[species_id]
		usual = usual and float(tables.time.day) == 1.0 and float(tables.weather.clear) == 1.0
		for key in ["time", "weather"]:
			for value in tables[key]:
				alive = alive and float(tables[key][value]) > 0.0
		alive = alive and tables.time.size() == 4 and tables.weather.size() == 4
	check(traits.size() > 50 and known, "every feeding species is in the catalog")
	check(usual, "day and clear keep the usual odds for every species")
	check(alive, "no time or weather shuts a species out")
	check(Feeding.group_of("largemouth_bass") == "twilight" and Feeding.group_of("galchi") == "night" and Feeding.group_of("salchi") == "", "groups by species")

	var place: Dictionary = MapCatalog.find("sanbit_reservoir")
	for bait in ["worm", "shrimp", "minnow", "lure"]:
		var plain := BiteModel.pool(BiteModel.odds(catalog, place.species, bait))
		var start := BiteModel.pool(BiteModel.odds(catalog, place.species, bait, {"time": "day", "weather": "clear"}, traits))
		check(plain == start, "the default hour in clear weather draws as before with %s" % bait)
	var day := BiteModel.odds(catalog, place.species, "worm", {"time": "day", "weather": "clear"}, traits)
	var dusk := BiteModel.odds(catalog, place.species, "worm", {"time": "dusk", "weather": "clear"}, traits)
	var night := BiteModel.odds(catalog, place.species, "worm", {"time": "night", "weather": "clear"}, traits)
	var rain := BiteModel.odds(catalog, place.species, "worm", {"time": "day", "weather": "rain"}, traits)
	var bass := row_of(catalog, "largemouth_bass")
	var cat := row_of(catalog, "mid_latitude_catfish")
	var chub := row_of(catalog, "pale_chub")
	var carp := row_of(catalog, "crucian_carp")
	check(share(dusk, bass) > share(day, bass), "dusk wakes the bass")
	check(share(night, cat) > share(day, cat), "night belongs to the catfish")
	check(share(night, chub) < share(day, chub), "the chub slows at night")
	check(share(rain, carp) > share(day, carp) and share(rain, chub) < share(day, chub), "rain helps the carp and slows the chub")
	var rows_day := {}
	var rows_night := {}
	for i in BiteModel.pool(day):
		rows_day[i] = true
	for i in BiteModel.pool(night):
		rows_night[i] = true
	check(rows_day.keys() == rows_night.keys(), "night changes odds, not which fish the place gives")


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
	check(f.bite_conditions == {"time": "day", "weather": "clear"}, "the rod starts with the day and clear weather: %s" % str(f.bite_conditions))
	check(lake.conditions_text() == "오전 9:00  낮  맑음", "the HUD line: %s" % lake.conditions_text())
	# Without the reservoir's schools and its tastes for bait (BaitsTrial).
	var laid: Array = f.schools.stations
	f.schools.stations = []
	check(f._species_pool("worm") == BiteModel.pool(BiteModel.odds(f.catalog, f.species_weights, "worm")), "the first cast draws exactly as before")
	f.schools.stations = laid

	lake.clock.set_minute(1049.0)
	lake._later_notices.clear()
	lake._tick_conditions(10.0)
	check(f.bite_conditions.time == "dusk" and lake.conditions_text().begins_with("오후 5:31  저녁"), "evening reaches the rod: %s" % lake.conditions_text())
	check(lake._later_notices.is_empty(), "no notice of the evening: %s" % str(lake._later_notices))

	lake.clock.set_minute(1169.0)
	f.phase = "wait"
	lake._tick_conditions(10.0)
	check(f.bite_conditions.time == "dusk" and lake.clock.period() == "night", "a cast keeps the time it was thrown in")
	f.phase = "idle"
	lake._tick_conditions(0.01)
	check(f.bite_conditions.time == "night", "the rod at rest takes the night")
	var carp := row_of(f.catalog, "crucian_carp")
	var entry: Dictionary = f._catch_entry(carp, 24.0)
	check(entry.get("time") == "night" and entry.get("weather") == lake.weather.current, "the catch entry carries the hour and weather: %s" % str(entry))

	lake._later_notices.clear()
	var turned := false
	for n in 40:
		var before: String = lake.weather.current
		lake._tick_conditions(Weathers.SPELL_MINUTES / GameClock.RATE)
		if lake.weather.current != before:
			turned = true
			break
	check(turned and lake._later_notices.is_empty() and lake.conditions_text().ends_with(Weathers.word(lake.weather.current)), "a change of weather shows in the corner line only: %s %s" % [lake.conditions_text(), lake._later_notices])
	check(f.bite_conditions.weather == lake.weather.current, "the rod takes the new weather")

	lake.weather.current = Weathers.FOG
	check(lake.travel("casimbu_riffle"), "the lake travels to the riffle")
	check(lake.weather.place == "casimbu_riffle" and lake.weather.current != Weathers.FOG and f.bite_conditions.weather == lake.weather.current, "arriving where fog can't be draws the riffle's weather")

	lake.screen = "play"
	lake.hud.visible = true
	lake.hud._process(0.016)
	check(lake.hud.conditions_label.visible and lake.hud.conditions_label.text == lake.conditions_text(), "the HUD shows the hour and weather in play")
	lake.screen = "pause"
	lake.hud._process(0.016)
	check(not lake.hud.conditions_label.visible, "the HUD hides them off the play screen")

	# The place picker also picks the part of the day the outing is at.
	f.phase = "idle"
	lake.clock.start_outing(GameClock.DAY)
	lake._sync_bite_conditions()
	lake._later_notices.clear()
	lake._later_notices.append("다른 소식")
	check(lake.choose_outing(1), "a step at rest is taken")
	check(lake.clock.period() == "dusk" and lake.clock.text() == "오후 5:50" and f.bite_conditions.time == "dusk", "a step later starts the outing in the evening: %s" % lake.conditions_text())
	check(lake._later_notices.size() == 1 and lake._later_notices[0] == "다른 소식", "a step keeps other news waiting and adds none: %s" % str(lake._later_notices))
	var hour_text: String = lake.picker.hour.text
	check(hour_text.begins_with("시간대 저녁") and hour_text.contains(lake.clock.text()) and hour_text.contains("[ ↑ ↓ ]") and not lake.picker.earlier.disabled, "the picker shows the period and hour now: %s" % lake.picker.hour.text)
	check(lake.picker.earlier.custom_minimum_size.x >= 44.0 and lake.picker.earlier.custom_minimum_size.y >= 44.0, "the hour arrows are big enough to tap")
	check(lake.picker.grow_vertical == Control.GROW_DIRECTION_BEGIN, "a long picker grows upward")
	lake.choose_outing(1)
	lake.choose_outing(1)
	check(lake.clock.period() == "dawn" and lake.clock.text() == "오전 5:20" and f.bite_conditions.time == "dawn", "steps wrap past the night into the dawn: %s" % lake.conditions_text())
	lake.choose_outing(-1)
	check(lake.clock.period() == "night" and lake.clock.text() == "오후 9:00", "a step earlier goes back to the night")
	var down := InputEventKey.new()
	down.keycode = KEY_DOWN
	down.physical_keycode = KEY_DOWN
	down.pressed = true
	lake._input(down)
	check(lake.screen == "pause" and lake.clock.period() == "dawn", "the down key steps the outing later on the pause screen")
	var up := InputEventKey.new()
	up.pressed = true
	up.keycode = KEY_UP
	up.physical_keycode = KEY_UP
	lake._input(up)
	check(lake.clock.period() == "night", "the up key steps it earlier")
	lake.picker.earlier.pressed.emit()
	check(lake.clock.period() == "dusk", "the picker's earlier button steps it too")
	lake.picker.later.pressed.emit()
	lake.picker.later.pressed.emit()
	check(lake.clock.period() == "dawn", "the picker's later button steps it too")

	# While a cast is out, the HUD speaks of the hour and weather it was thrown in.
	lake.clock.start_outing(GameClock.DUSK)
	lake._sync_bite_conditions()
	var cast_weather: String = lake.weather.current
	var cast_text: String = lake.clock.text()
	f.phase = "wait"
	check(not lake.choose_outing(1), "a step is refused while a cast is out")
	check(f.bite_conditions.time == "dusk" and lake.clock.period() == "dusk" and lake.clock.text() == cast_text, "a refused step leaves the clock and the cast's hour")
	check(lake.picker.hour.text.ends_with("채비 거둔 뒤 변경") and lake.picker.earlier.disabled and lake.picker.later.disabled, "the picker says to reel in first: %s" % lake.picker.hour.text)
	lake._input(down)
	check(lake.clock.period() == "dusk", "the down key is refused too while a cast is out")
	# The clock runs on into the night while the line is still out.
	lake.clock.start_outing(GameClock.NIGHT)
	var other_weather := Weathers.RAIN if cast_weather != Weathers.RAIN else Weathers.OVERCAST
	lake.weather.current = other_weather
	check(lake.conditions_text() == "%s  저녁  %s" % [lake.clock.text(), Weathers.word(cast_weather)], "the HUD line follows the cast: %s" % lake.conditions_text())
	lake.screen = "play"
	lake.hud._process(0.016)
	check(lake.hud.conditions_label.text == lake.conditions_text() and lake.hud.conditions_label.text.contains("저녁"), "the HUD shows the cast's hour: %s" % lake.hud.conditions_label.text)
	f.phase = "idle"
	lake._sync_bite_conditions()
	lake.hud._process(0.016)
	check(lake.hud.conditions_label.text == "%s  밤  %s" % [lake.clock.text(), Weathers.word(other_weather)], "at rest the HUD and the rod take the hour again: %s" % lake.hud.conditions_label.text)
	check(f.bite_conditions.time == "night" and f.bite_conditions.weather == other_weather, "the rod at rest takes the night and the new weather")
	check(lake.hud.weather_icon.texture == load("res://ui/art/icon_%s.png" % lake.chrome.weather_now()), "the icon switches back to live weather after the cast")
	lake.hud.weather_icon.texture = null
	lake.hud._process(0.016)
	check(lake.hud.weather_icon.texture != null, "restore a missing icon even when the weather has not changed")
	lake.screen = "pause"
	lake.free()
	lake = null


func run() -> void:
	var catalog := load_catalog()
	check(catalog.size() == 160, "the catalog loads")
	clock_checks()
	weather_checks()
	feeding_checks(catalog)
	var folder := "user://time-weather-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		await lake_checks(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake):
		lake.free()
	print("TIME_WEATHER_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
