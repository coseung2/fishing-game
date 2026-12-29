extends "res://tools/CheckedTree.gd"
## CI: (?m)^CASIMBU_RULES_TRIAL: [1-9]\d* checks, 0 failures$
## Casimbu riffle's place rules (B): the visible fish from the Xingu weigh in
## as the place table says and a drawn sample follows those shares; the three
## fishing rules name the right column, water, hour and factor; and the
## weather table is dry-season clear with rain rare and no fog.
const MapCatalog := preload("res://maps/MapCatalog.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")

const EXPECTED_WEIGHTS := {34: 2, 37: 2, 39: 4, 41: 1, 43: 2, 44: 1}

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CASIMBU_RULES_FAIL: " + name)


func _row_of(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if str(catalog[i].get("species_id", "")) == species_id:
			return i
	return -1


func _style_keys(traits: Dictionary, species_id: String) -> Dictionary:
	return traits.get(species_id, {}).get("style", {})


func _run() -> void:
	var actor: Node = load("res://Angling.gd").new()
	var catalog: Array = actor.catalog
	var place := MapCatalog.find("casimbu_riffle")
	var weights: Array = place.species

	# Rule 1: row 2 (the catfish stand-in) is gone, and the place owns rows 34-44.
	_check(weights.size() == 45, "the riffle names 45 rows (0-44): %d" % weights.size())
	_check(int(weights[2]) == 0, "the old catfish row 2 no longer bites there")
	_check(weights.size() > 44 and int(weights[44]) == 1, "row 44 is inside the table")
	var total := 0
	for i in weights.size():
		total += int(weights[i])
		if EXPECTED_WEIGHTS.has(i):
			_check(int(weights[i]) == int(EXPECTED_WEIGHTS[i]), "row %d has weight %d" % [i, EXPECTED_WEIGHTS[i]])
		else:
			_check(int(weights[i]) == 0, "row %d stays empty" % i)
	_check(total == 12, "the riffle's weights sum to 12: %d" % total)
	for row in EXPECTED_WEIGHTS:
		_check(str(catalog[row].species_id) != "mid_latitude_catfish", "row %d is not the old catfish" % row)
	_check(_row_of(catalog, "payara") == 43 and _row_of(catalog, "peacock_bass") == 39 and _row_of(catalog, "tambaqui") == 37, "the Xingu fish are at rows 37, 39 and 43")
	_check(_row_of(catalog, "red_piranha") == 34 and _row_of(catalog, "redtail_catfish") == 41 and _row_of(catalog, "aimara") == 44, "and piranha, redtail and aimara at 34, 41 and 44")

	# A drawn sample of the plain place draw follows the expected shares.
	var odds: Array = BiteModel.odds(catalog, weights, "")
	var pool: Array = BiteModel.pool(odds)
	var stream := RandomNumberGenerator.new()
	stream.seed = 20261226
	var counts := {}
	var sampled := 12000
	for n in sampled:
		var row: int = pool[stream.randi() % pool.size()]
		counts[row] = int(counts.get(row, 0)) + 1
	var wanted := {39: 4.0 / 12.0, 37: 2.0 / 12.0, 43: 2.0 / 12.0, 34: 2.0 / 12.0, 44: 1.0 / 12.0, 41: 1.0 / 12.0}
	var line := PackedStringArray()
	for row in wanted:
		var share := float(counts.get(row, 0)) / float(sampled)
		line.append("%s %.1f%%" % [str(catalog[row].name), share * 100.0])
		_check(absf(share - float(wanted[row])) < 0.02, "row %d's sample share is %.1f%%" % [row, share * 100.0])
	_check(not counts.has(2) and not counts.has(45), "the sample never draws the catfish or a row past 44")
	print("CASIMBU_SAMPLE %s" % ", ".join(line))

	# Rule 5: three fishing rules, exactly.
	var style: Dictionary = Styles.STYLES.casimbu_riffle
	_check(style.rules.size() == 3, "the riffle has three fishing rules")
	_check(String(style.title) != "" and String(style.tip) != "" and not String(style.tip).contains("메기"), "title and tip follow the new rules")
	_check(Styles.has_style("casimbu_riffle"), "the riffle keeps a way of fishing")
	var expected := [
		{"species": "payara", "factor": 2.4, "columns": ["mid"], "spots": ["dropoff", "deep"], "times": ["dawn", "dusk"]},
		{"species": "peacock_bass", "factor": 1.8, "columns": ["mid"], "spots": ["edge"], "times": ["dawn", "day", "dusk"]},
		{"species": "tambaqui", "factor": 1.6, "columns": ["surface"], "spots": ["edge"], "times": ["day"]},
	]
	var traits := Styles.bite_traits()
	for want: Dictionary in expected:
		var found := {}
		for rule in style.rules:
			if rule.species.has(want.species):
				found = rule
		_check(not found.is_empty(), "%s has a rule" % want.species)
		if found.is_empty():
			continue
		_check(found.species.size() == 1 and is_equal_approx(float(found.species[want.species]), float(want.factor)), "%s's rule raises only it to %.1f" % [want.species, want.factor])
		_check(found.columns == want.columns and found.spots == want.spots, "%s is fished by %s in %s" % [want.species, str(want.columns), str(want.spots)])
		var times: Array = found.get("times", Styles.PERIODS)
		_check(times == want.times, "%s's hours are %s" % [want.species, str(want.times)])
		_check(not found.has("tides"), "%s's rule has no tide" % want.species)
		var keys := _style_keys(traits, want.species)
		var expected_keys := {}
		for column in want.columns:
			for spot in want.spots:
				for time in want.times:
					expected_keys["casimbu_riffle|%s|%s|%s" % [column, spot, time]] = true
					_check(is_equal_approx(float(keys.get("casimbu_riffle|%s|%s|%s" % [column, spot, time], 0.0)), float(want.factor)), "%s rises on %s/%s/%s" % [want.species, column, spot, time])
		for key in keys:
			if String(key).begins_with("casimbu_riffle|"):
				_check(expected_keys.has(key), "%s does not rise outside its hours or water: %s" % [want.species, key])
	for i in weights.size():
		if int(weights[i]) <= 0:
			continue
		var species_id := str(catalog[i].species_id)
		if species_id in ["payara", "peacock_bass", "tambaqui"]:
			continue
		for key in _style_keys(traits, species_id):
			_check(not String(key).begins_with("casimbu_riffle|"), "%s has no riffle rule of its own: %s" % [species_id, key])
	var old_rule := _style_keys(traits, "mid_latitude_catfish")
	for key in old_rule:
		_check(not String(key).begins_with("casimbu_riffle|"), "the old catfish rule is gone")

	# Rule 6: dry-season weather, rain one part in twelve, no fog.
	var weather: Dictionary = Weathers.table("casimbu_riffle")
	_check(int(weather.get(Weathers.CLEAR, 0)) == 9 and int(weather.get(Weathers.OVERCAST, 0)) == 2 and int(weather.get(Weathers.RAIN, 0)) == 1 and int(weather.get(Weathers.FOG, 0)) == 0, "the riffle's weather odds are clear 9, overcast 2, rain 1, fog 0")
	_check(not Weathers.possible("casimbu_riffle", Weathers.FOG) and Weathers.possible("casimbu_riffle", Weathers.RAIN), "rain can come and fog cannot")
	_check(Weathers.odds_text("casimbu_riffle") == "맑음 75%  흐림 17%  비 8%", "the riffle's climate line: %s" % Weathers.odds_text("casimbu_riffle"))
	var wstream := RandomNumberGenerator.new()
	wstream.seed = 4141
	var weather_counts := {}
	var pulls := 8000
	for n in pulls:
		var drawn := Weathers.draw("casimbu_riffle", wstream)
		weather_counts[drawn] = int(weather_counts.get(drawn, 0)) + 1
	var clear_share := float(weather_counts.get(Weathers.CLEAR, 0)) / float(pulls)
	var rain_share := float(weather_counts.get(Weathers.RAIN, 0)) / float(pulls)
	_check(absf(clear_share - 0.75) < 0.02, "the riffle samples clear about 75%%: %.1f%%" % (clear_share * 100.0))
	_check(absf(rain_share - 0.0833) < 0.02, "the riffle samples rain about 8%%: %.1f%%" % (rain_share * 100.0))
	_check(not weather_counts.has(Weathers.FOG), "the riffle never samples fog")

	actor.free()
	print("CASIMBU_RULES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
