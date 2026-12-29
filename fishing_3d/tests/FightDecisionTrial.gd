extends "res://tools/CheckedTree.gd"
## CI: (?m)^FIGHT_DECISION_TRIAL: [1-9]\d* checks, 0 failures$
## Fight decisions on the real Angling + Technique path: wrong replies while
## holding the reel hardly tire a fish, small fish come in quickly while fish
## from half a kilo up keep their old pace, temperaments differ in actions and
## durations (and never repeat one action three times), and the first fish
## stays forgiving when the left button is only held.
const LAKE := preload("res://Lake.tscn")
const Technique := preload("res://Technique.gd")
const Temperament := preload("res://scripts/fishing/Temperament.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const DT := 1.0 / 60.0
const SEED := 20261229
const SMALL_LIMIT := 18.0
const BANDS := ["5cm", "15cm", "0.5kg", "2kg"]
const KINDS := ["quick", "dash", "bottom", "unpredictable", "steady"]
const REPS := [
	["quick", "mid_latitude_minnow"],
	["dash", "mid_latitude_bass"],
	["bottom", "mid_latitude_catfish"],
	["unpredictable", "mid_latitude_trout_or_salmon"],
	["steady", "mid_latitude_carp"],
]

var lake
var f
var folder := ""
var checks := 0
var failures := 0
var normal_hold_05 := -1.0
var matrix: Array = []


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIGHT_DECISION_FAIL: ", what)


func _row(id: String) -> int:
	return f.catalog.find_custom(func(r: Dictionary) -> bool: return str(r.get("species_id", "")) == id)


func _kg(row: Dictionary, cm: float) -> float:
	return float(row.get("grams_per_cm3", 0.0)) * pow(cm, 3.0) * .001


func _cm_for_kg(row: Dictionary, kg: float) -> float:
	return pow(kg / (float(row.get("grams_per_cm3", 0.0)) * .001), 1.0 / 3.0)


func _open_lake(with_catch: bool) -> void:
	folder = "user://fight-decision-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(folder)
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await process_frame
	lake.menu("play")
	lake.pointer.mode = "drag"
	lake.set_process(false)
	lake.set_physics_process(false)
	f = lake.f
	for link: Dictionary in f.landed.get_connections():
		f.landed.disconnect(link.callable)
	if with_catch:
		var first: Dictionary = f.catalog[0]
		var added: Dictionary = f.catch_log.add({"species": str(first.species_id), "name": str(first.name), "cm": 5.0, "place": "release"})
		check(added.error == OK, "the test profile has one catch log entry")


func _close_lake() -> void:
	if lake != null:
		lake.free()
		lake = null
	if folder != "":
		for entry in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(entry))
		for entry in DirAccess.get_directories_at(folder):
			DirAccess.remove_absolute(folder.path_join(entry))
		DirAccess.remove_absolute(folder)
		folder = ""


## First global randf seeds that roll the wanted length for this species.
func _seeds_for_cm(id: String, cm: float, count: int) -> Array[int]:
	var idx := _row(id)
	var tolerance := maxf(0.04, cm * 0.0015)
	var out: Array[int] = []
	for s in range(1, 200000):
		seed(s)
		if absf(SizeClass.length_for(idx, randf()) - cm) <= tolerance:
			out.append(s)
			if out.size() >= count:
				break
	return out


func _seed_for_cm(id: String, cm: float) -> int:
	var found := _seeds_for_cm(id, cm, 1)
	return found[0] if not found.is_empty() else 1


## A real left-button strike from the bite and a real Angling.tick per frame.
## The length comes from the ordinary size roll of the given fixed seed.
func _start(id: String, cm: float, hook := 5, assisted := true, key := -1) -> Dictionary:
	f.wear_slot = -1
	f.cancel()
	f.wear_slot = -1
	for row: PackedFloat64Array in f.equipment.rows:
		row.fill(0.0)
	lake._stand({"position": Vector3(0, .585, 23.35), "yaw": 0.0})
	var idx := _row(id)
	f.index = idx
	var roll_seed: int = key if key >= 0 else _seed_for_cm(id, cm)
	seed(roll_seed)
	f.beginner = assisted
	f.hook_size = hook
	f._spot_place = "sanbit_reservoir"
	f._cast_rig = "float"
	f._cast_bait = "worm"
	f.bail_open = false
	f.spot_conditions = {}
	f.bite_conditions = {}
	f.power = .8
	f.phase = "bite"
	f.timer = 1.0
	f.start = lake.p.eye.global_position
	f.target = Vector3(f.start.x, 0.0, f.start.z - 6.0)
	f.click(true, lake.p, lake.w)
	return {"row": idx, "fish": f.catalog[idx], "seed": roll_seed, "cm": f.hooked_cm, "kg": _kg(f.catalog[idx], f.hooked_cm)}


func _yaw_for_steer(wanted: float) -> float:
	var right: Vector3 = (f.target - f.start).cross(Vector3.UP).normalized()
	var offset: float = (lake.p.position - f.start).dot(right)
	var want: float = clampf((offset - wanted) / 3.0, -1.0, 1.0)
	# The cast runs along -Z, where basis.z dot right is sin(yaw).
	return asin(want)


## "hold" is the left button held with no other reply. "reply" answers each
## move: steer against side, let the line go on run, lift on dive, and wind on
## the recovering rest (pumping while the fish still has plenty of stamina).
func _drive(policy: String) -> void:
	if policy == "hold":
		f.held = true
		f.pulling = false
		lake.p.rotation.y = _yaw_for_steer(0.0)
		return
	var move: String = f.tech.move
	var pump: bool = _kg(f.catalog[f.index], f.hooked_cm) >= 0.2 and f.tech.endurance <= 0.0 and f.tech.stored < 4.5
	if move == "run":
		f.held = false
		f.pulling = false
	elif move == "dive":
		if pump:
			f.held = false
			f.pulling = true
		else:
			f.held = true
			f.pulling = true
	elif move == "side":
		f.held = true
		f.pulling = false
	else:
		if pump and float(f.state.get("tension", 0.0)) > 16.0:
			f.held = false
			f.pulling = true
		else:
			f.held = true
			f.pulling = false
	lake.p.rotation.y = _yaw_for_steer(-float(f.tech.heading) if move == "side" else 0.0)


func _fight(policy: String, limit := 120.0) -> Dictionary:
	var t := 0.0
	while f.phase == "fight" and t < limit:
		_drive(policy)
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		t += DT
	var outcome := "timeout"
	if f.phase == "land":
		outcome = "land"
	elif str(f.state.get("result", "")) in ["line_break", "slack_lost", "leader_break"]:
		outcome = str(f.state.get("result", ""))
	elif f.phase != "fight":
		outcome = str(f.state.get("result", "left"))
	return {"time": t, "outcome": outcome, "responses": f.tech.responses,
		"reserve": f.tech.reserve, "remaining": float(f.state.get("distance", 0.0))}


func _is_break(result: Dictionary) -> bool:
	return str(result.outcome) in ["line_break", "leader_break"]


func _cell(id: String, band: String, kg := 0.0) -> float:
	var fish: Dictionary = f.catalog[_row(id)]
	var cm := float(band.trim_suffix("cm"))
	if kg > 0.0:
		cm = _cm_for_kg(fish, kg)
	return cm


func _matrix() -> void:
	var cells := [
		["quick", "mid_latitude_minnow", "5cm", 0.0],
		["quick", "shiri", "15cm", 0.0],
		["dash", "geumgangmochi", "5cm", 0.0],
		["dash", "pale_chub", "15cm", 0.0],
		["dash", "mid_latitude_bass", "0.5kg", 0.48],
		["dash", "mid_latitude_bass", "2kg", 2.0],
		["bottom", "kkochi_dongjagae", "5cm", 0.0],
		["bottom", "crucian_carp", "15cm", 0.0],
		["bottom", "crucian_carp", "0.5kg", 0.48],
		["bottom", "mid_latitude_catfish", "2kg", 2.0],
		["unpredictable", "kkuguri", "5cm", 0.0],
		["unpredictable", "kkuguri", "15cm", 0.0],
		["unpredictable", "mid_latitude_trout_or_salmon", "0.5kg", 0.48],
		["unpredictable", "mid_latitude_trout_or_salmon", "2kg", 2.0],
		["steady", "julmolgae", "5cm", 0.0],
		["steady", "mid_latitude_carp", "0.5kg", 0.48],
		["steady", "mid_latitude_carp", "2kg", 2.0],
	]
	print("FIGHT_MATRIX_START")
	for cell: Array in cells:
		var kind: String = cell[0]
		var id: String = cell[1]
		var band: String = cell[2]
		var cm := _cell(id, band, float(cell[3]))
		var hold := {}
		var reply := {}
		var info := {}
		for policy in ["hold", "reply"]:
			info = _start(id, cm)
			check(str(Temperament.personality_of(info.fish)) == kind, "%s has %s temperament: %s" % [id, kind, Temperament.personality_of(info.fish)])
			var result: Dictionary = _fight(policy)
			if policy == "hold":
				hold = result
			else:
				reply = result
		if kind == "steady" and band == "0.5kg":
			normal_hold_05 = float(hold.time)
		print("FIGHT_CELL %-13s %-29s %-8s cm=%-6.2f kg=%-6.3f hold=%5.2f/%-10s reply=%5.2f/%-10s replies=%d" % [
			kind, id, band, info.cm, info.kg, hold.time, hold.outcome, reply.time, reply.outcome, reply.responses])
		matrix.append({"kind": kind, "id": id, "band": band, "cm": info.cm, "kg": info.kg, "hold": hold, "reply": reply})
		var small := band in ["5cm", "15cm"]
		if small:
			check(str(reply.outcome) == "land" and float(reply.time) <= SMALL_LIMIT,
				"small %s %s replies inside %.0f s: %.2f/%s" % [id, band, SMALL_LIMIT, reply.time, reply.outcome])
			check(str(hold.outcome) == "land", "small %s %s is caught holding only: %s" % [id, band, hold.outcome])
		elif band == "0.5kg":
			check(str(reply.outcome) == "land", "half-kilo %s replies to the fish: %s" % [id, reply.outcome])
			if str(hold.outcome) == "land":
				check(float(reply.time) <= float(hold.time) * 0.75,
					"half-kilo %s reply 25%% faster than holding: %.2f vs %.2f" % [id, reply.time, hold.time])
			else:
				check(_is_break(hold) and not _is_break(reply), "half-kilo %s holding breaks, replying lands" % id)
	print("FIGHT_MATRIX_END")


## Four fixed seeds compare breakage on the 2 kg fish.
func _big_breaks() -> void:
	for pair: Array in [["dash", "mid_latitude_bass"], ["bottom", "mid_latitude_catfish"], ["unpredictable", "mid_latitude_trout_or_salmon"], ["steady", "mid_latitude_carp"]]:
		var kind: String = pair[0]
		var id: String = pair[1]
		var fish: Dictionary = f.catalog[_row(id)]
		var cm := _cm_for_kg(fish, 2.0)
		var seeds := _seeds_for_cm(id, cm, 4)
		var hold_breaks := 0
		var reply_breaks := 0
		var hold_landed := 0
		var reply_landed := 0
		var hold_time := 0.0
		var reply_time := 0.0
		for key: int in seeds:
			for policy in ["hold", "reply"]:
				_start(id, cm, 5, true, key)
				var result: Dictionary = _fight(policy)
				var broke := _is_break(result)
				var landed := str(result.outcome) == "land"
				if policy == "hold":
					hold_breaks += int(broke)
					hold_landed += int(landed)
					hold_time += float(result.time)
				else:
					reply_breaks += int(broke)
					reply_landed += int(landed)
					reply_time += float(result.time)
		print("FIGHT_BIG %-13s %-29s seeds=%d hold_break=%d hold_land=%d reply_break=%d reply_land=%d hold_avg=%.1f reply_avg=%.1f" % [
			kind, id, seeds.size(), hold_breaks, hold_landed, reply_breaks, reply_landed,
			hold_time / maxf(1, seeds.size()), reply_time / maxf(1, seeds.size())])
		check(seeds.size() == 4, "four fixed seeds for %s 2kg" % id)
		check(hold_breaks == seeds.size(), "%s 2 kg: winding alone always parts the tackle (%d of %d)" % [id, hold_breaks, seeds.size()])
		check(reply_landed == seeds.size(), "%s 2 kg: answering its moves always lands it (%d of %d)" % [id, reply_landed, seeds.size()])


## 160 rows of the catalog produce valid, finite Temperament values.
func _temperament_table() -> void:
	var counts := {}
	for kind: String in KINDS:
		counts[kind] = 0
	var seen_reps := {}
	for row: Dictionary in f.catalog:
		var id := str(row.get("species_id", ""))
		var cm := float(row.get("nominal_cm", 0.0))
		var kg := _kg(row, cm)
		var one: Dictionary = Temperament.of(row, kg)
		var again: Dictionary = Temperament.of(row, kg)
		var kind := str(one.get("personality", ""))
		if counts.has(kind):
			counts[kind] = int(counts[kind]) + 1
		if not seen_reps.has(kind):
			seen_reps[kind] = [id, one]
		var weights: Dictionary = one.get("weights", {})
		var total := 0.0
		var weights_ok := weights.size() == 4
		for action in ["run", "side", "dive", "rest"]:
			var value: Variant = weights.get(action)
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) <= 0.0:
				weights_ok = false
			else:
				total += float(value)
		var durations: Dictionary = one.get("durations", {})
		var durations_ok := durations.size() == 4
		for action in ["run", "side", "dive", "rest"]:
			var span: Variant = durations.get(action)
			if not (span is Vector2) or not is_finite(span.x) or not is_finite(span.y):
				durations_ok = false
				continue
			if span.x < Temperament.MIN_SECONDS - 1e-5 or span.y > Temperament.MAX_SECONDS + 1e-5 or span.x > span.y + 1e-5:
				durations_ok = false
		var endurance: Variant = one.get("endurance")
		var turn: Variant = one.get("turn_rate")
		var values_ok: bool = weights_ok and absf(total - 1.0) <= 1e-5 and durations_ok \
			and (endurance is float or endurance is int) and is_finite(float(endurance)) and float(endurance) >= 0.0 and float(endurance) <= 1.0 \
			and (turn is float or turn is int) and is_finite(float(turn)) and float(turn) >= 0.0 and float(turn) <= 1.0 \
			and counts.has(kind) and JSON.stringify(one) == JSON.stringify(again)
		if not values_ok:
			check(false, "temperament values for %s: %s" % [id, one])
			continue
		checks += 1
	var total_species := 0
	for kind: String in KINDS:
		total_species += int(counts[kind])
	print("FIGHT_TEMPERAMENT_COUNTS quick=%d dash=%d bottom=%d unpredictable=%d steady=%d total=%d" % [
		counts.quick, counts.dash, counts.bottom, counts.unpredictable, counts.steady, total_species])
	check(total_species == f.catalog.size() and f.catalog.size() == 160, "all 160 species classified")
	for kind: String in KINDS:
		check(int(counts[kind]) > 0, "temperament %s has species" % kind)
	for pair: Array in REPS:
		if seen_reps.has(pair[0]):
			var entry: Array = seen_reps[pair[0]]
			var d: Dictionary = entry[1]
			var w: Dictionary = d.weights
			var durations: Dictionary = d.durations
			print("FIGHT_TEMPERAMENT %-13s %-29s w=%.2f/%.2f/%.2f/%.2f dur=%.2f-%.2f/%.2f-%.2f/%.2f-%.2f/%.2f-%.2f end=%.2f turn=%.2f" % [
				pair[0], entry[0], w.run, w.side, w.dive, w.rest,
				durations.run.x, durations.run.y, durations.side.x, durations.side.y,
				durations.dive.x, durations.dive.y, durations.rest.x, durations.rest.y,
				d.endurance, d.turn_rate])


## Actual Technique moves and durations for one fixed seed.
func _sample(fish: Dictionary, seed_value: int, count: int) -> Array:
	var tech := Technique.new()
	seed(seed_value)
	tech.begin(fish, false, 0.5, false)
	var state := {"distance": 50.0, "tension": 40.0}
	var seq := []
	var last := ""
	seq.append([str(tech.move), float(tech.window)])
	last = str(tech.move)
	var guard := 0
	while seq.size() < count and guard < 400000:
		guard += 1
		tech.resolve_pull(DT, state, false, true, 0.0, false, false)
		if str(tech.move) in ["side", "run", "dive"] and str(tech.move) != last:
			seq.append([str(tech.move), float(tech.window)])
		last = str(tech.move)
	return seq


func _personality_checks() -> void:
	print("FIGHT_PERSONALITY_START")
	var profiles := {}
	for pair: Array in REPS:
		var kind: String = pair[0]
		var fish: Dictionary = f.catalog[_row(pair[1])]
		var temperament: Dictionary = Temperament.of(fish, 0.5)
		check(str(temperament.get("personality", "")) == kind, "%s is %s" % [pair[1], kind])
		var seq := _sample(fish, 777, 60)
		var again := _sample(fish, 777, 60)
		var same := seq.size() == again.size()
		if same:
			for i in seq.size():
				if seq[i] != again[i]:
					same = false
					break
		check(same, "same seed repeats the %s action and duration order" % kind)
		var counts := {"side": 0, "run": 0, "dive": 0}
		var per_action := {"side": [], "run": [], "dive": []}
		var three := false
		var bounds_ok := true
		var pull_ok := true
		for i in seq.size():
			var action: String = seq[i][0]
			var duration: float = seq[i][1]
			counts[action] += 1
			per_action[action].append(duration)
			if duration < Temperament.MIN_SECONDS - 1e-4 or duration > Temperament.MAX_SECONDS + 1e-4:
				bounds_ok = false
			var span: Vector2 = temperament.durations[action]
			if duration < span.x - 1e-4 or duration > span.y + 1e-4:
				pull_ok = false
			if i >= 2 and seq[i][0] == seq[i - 1][0] and seq[i][0] == seq[i - 2][0]:
				three = true
		check(not three, "%s never repeats one action three times" % kind)
		check(bounds_ok, "%s durations stay inside 0.9..4.0 s" % kind)
		check(pull_ok, "%s durations come from its Temperament ranges" % kind)
		var total := float(seq.size())
		var shares := {"side": counts.side / total, "run": counts.run / total, "dive": counts.dive / total}
		var low := INF
		var high := -INF
		for i in seq.size():
			low = minf(low, float(seq[i][1]))
			high = maxf(high, float(seq[i][1]))
		profiles[kind] = {"shares": shares, "low": low, "high": high, "per_action": per_action}
		print("FIGHT_PERSONALITY %-13s side=%.2f run=%.2f dive=%.2f dur=%.2f..%.2f run_dur=%.2f..%.2f dive_dur=%.2f..%.2f" % [
			kind, shares.side, shares.run, shares.dive, low, high,
			per_action.run.min(), per_action.run.max(), per_action.dive.min(), per_action.dive.max()])
	var quick: Dictionary = profiles["quick"]
	var dash: Dictionary = profiles["dash"]
	var bottom: Dictionary = profiles["bottom"]
	var odd: Dictionary = profiles["unpredictable"]
	check(quick.shares.side >= 0.45 and quick.high <= 1.75, "quick fish turn often and briefly")
	check(dash.shares.run >= 0.40 and per_min(profiles.dash.per_action.run) >= 2.0, "dash fish run long")
	check(bottom.shares.dive >= 0.40 and per_max(profiles.bottom.per_action.dive) >= 3.0, "bottom fish hold down long")
	check(odd.high - odd.low >= 1.0 and odd.shares.side >= 0.15 and odd.shares.run >= 0.15 and odd.shares.dive >= 0.15, "unpredictable fish change action and length")
	var kinds := ["quick", "dash", "bottom", "unpredictable"]
	for i in kinds.size():
		for j in range(i + 1, kinds.size()):
			var a: Dictionary = profiles[kinds[i]]
			var b: Dictionary = profiles[kinds[j]]
			var spread := absf(a.shares.side - b.shares.side) + absf(a.shares.run - b.shares.run) + absf(a.shares.dive - b.shares.dive)
			var span_diff := absf(a.low - b.low) + absf(a.high - b.high)
			check(spread >= 0.20 or span_diff >= 0.5, "%s and %s differ in shares or durations" % [kinds[i], kinds[j]])
	print("FIGHT_PERSONALITY_END")


func per_min(list: Array) -> float:
	var out := INF
	for value in list:
		out = minf(out, float(value))
	return out


func per_max(list: Array) -> float:
	var out := -INF
	for value in list:
		out = maxf(out, float(value))
	return out


## Rates of reserve loss through actual Technique.resolve_pull states.
func _rate_checks() -> void:
	var fish: Dictionary = f.catalog[_row("crucian_carp")]
	var state := {"distance": 50.0, "tension": 50.0}
	var tech := Technique.new()
	seed(991)
	tech.begin(fish, false, 0.25, false)
	tech.move = "side"
	tech.side = 0.0
	tech.heading = 1
	tech.window = 3.0
	tech.recovery = false
	tech.matched = 0.0
	var before: float = float(tech.reserve)
	for i in 30:
		tech.resolve_pull(DT, state, true, true, 0.0, false, false)
	var wrong_rate: float = (before - float(tech.reserve)) / (30.0 * DT)
	check(wrong_rate > 1.0 and wrong_rate < 2.2, "holding through a wrong reply drains about 1.5/s (assisted): %.2f" % wrong_rate)
	tech = Technique.new()
	seed(991)
	tech.begin(fish, false, 0.25, true)
	var forgiving_before: float = float(tech.reserve)
	tech.move = "side"
	tech.side = 0.0
	tech.window = 3.0
	tech.recovery = false
	for i in 30:
		tech.resolve_pull(DT, state, true, true, 0.0, false, false)
	var forgiving_rate: float = (forgiving_before - float(tech.reserve)) / (30.0 * DT)
	check(forgiving_rate > 6.0 and forgiving_rate < 7.5, "the forgiving first fish keeps the 7/s reel rate: %.2f" % forgiving_rate)
	tech = Technique.new()
	seed(991)
	tech.begin(fish, false, 0.25, false)
	tech.move = "rest"
	tech.recovery = true
	tech.window = 3.0
	var rest_before: float = float(tech.reserve)
	for i in 30:
		tech.resolve_pull(DT, state, true, true, 0.0, false, false)
	var rest_rate: float = (rest_before - float(tech.reserve)) / (30.0 * DT)
	check(rest_rate > 6.0 and rest_rate < 7.5, "winding during recovery keeps 7/s: %.2f" % rest_rate)
	tech = Technique.new()
	seed(991)
	tech.begin(fish, false, 0.25, false)
	tech.move = "side"
	tech.side = -1.0
	tech.heading = 1
	tech.window = 3.0
	tech.recovery = false
	tech.matched = 0.0
	var correct_before: float = float(tech.reserve)
	for i in 12:
		tech.resolve_pull(DT, state, true, true, -1.0, false, false)
	var correct_rate: float = (correct_before - float(tech.reserve)) / (12.0 * DT)
	check(correct_rate > 30.0 and correct_rate < 45.0, "matched reply while winding drains 32+7/s: %.2f" % correct_rate)
	var drops := {}
	for mode in ["correct", "recovery", "wrong"]:
		tech = Technique.new()
		seed(991)
		tech.begin(fish, false, 0.25, false)
		tech.endurance = 100.0
		tech.remaining = 100.0
		tech.reserve = 100.0
		tech.starting_distance = 0.0
		tech.move = "side"
		tech.side = -1.0 if mode == "correct" else 0.0
		tech.heading = 1
		tech.window = 3.0
		tech.recovery = mode == "recovery"
		if mode == "recovery":
			tech.move = "rest"
		var endurance_before: float = float(tech.reserve)
		var steer := -1.0 if mode == "correct" else 0.0
		for i in 60:
			tech.resolve_pull(DT, state, true, true, steer, false, false)
		drops[mode] = endurance_before - float(tech.reserve)
	check(drops.correct > drops.recovery and drops.recovery > drops.wrong and drops.wrong > 0.3 and drops.wrong < 0.6,
		"endurance keeps its own work table without a second penalty: %s" % str(drops))
	print("FIGHT_RATES wrong=%.2f forgiving=%.2f recovery=%.2f correct=%.2f endurance=%s" % [
		wrong_rate, forgiving_rate, rest_rate, correct_rate, str(drops)])


func _weight_checks() -> void:
	# The real strike sets scaled reserve for light fish and the old value from 0.5 kg.
	var minnow: Dictionary = f.catalog[_row("mid_latitude_minnow")]
	_start("mid_latitude_minnow", 5.0)
	var minnow_kg := _kg(minnow, f.hooked_cm)
	var minnow_factor := clampf(sqrt(minnow_kg / 0.5), 0.2, 1.0)
	check(absf(float(f.tech.reserve) - 62.0 * minnow_factor) < 0.05,
		"5 cm minnow starts with the scaled light-fish reserve: %.2f" % f.tech.reserve)
	var carp: Dictionary = f.catalog[_row("mid_latitude_carp")]
	var cm_kg05 := _cm_for_kg(carp, 0.55)
	_start("mid_latitude_carp", cm_kg05, 12)
	var carp_kg := _kg(carp, f.hooked_cm)
	check(carp_kg >= 0.5 and absf(float(f.tech.reserve) - 100.0) < 0.05,
		"half-kilo carp keeps its old reserve: %.2f kg -> %.2f" % [carp_kg, f.tech.reserve])
	# Growing fish from half a kilo up never take less time to the bank.
	var weights := [0.55, 1.0, 2.0, 4.0]
	var times := []
	for kg in weights:
		var cm := _cm_for_kg(carp, kg)
		_start("mid_latitude_carp", cm, 12)
		# The same fight randomness at each weight, so only the weight changes.
		f.tech.rng.seed = 424242
		seed(424242)
		var result: Dictionary = _fight("reply")
		times.append(float(result.time))
		print("FIGHT_WEIGHT kg=%.2f cm=%.2f time=%.2f %s" % [_kg(carp, f.hooked_cm), f.hooked_cm, result.time, result.outcome])
		check(str(result.outcome) == "land", "%.1f kg carp comes in: %s" % [kg, result.outcome])
	for i in range(1, times.size()):
		check(float(times[i]) >= float(times[i - 1]) - 0.05, "time does not fall from %.1f to %.1f kg: %.2f -> %.2f" % [
			weights[i - 1], weights[i], times[i - 1], times[i]])


func _first_fish_checks() -> void:
	await _open_lake(false)
	check(f.learning() and lake.needs_lesson(), "fresh profile is in the first-fish lesson")
	for pair: Array in [["crucian_carp", 24.0, 5], ["shiri", 15.0, 5], ["mid_latitude_catfish", _cm_for_kg(f.catalog[_row("mid_latitude_catfish")], 2.0), 5]]:
		_start(pair[0], pair[1], pair[2])
		var result: Dictionary = _fight("hold")
		print("FIGHT_FIRST_FISH %s cm=%.2f hold=%.2f/%s" % [pair[0], f.hooked_cm, result.time, result.outcome])
		check(str(result.outcome) == "land", "first fish %s is caught holding only: %s" % [pair[0], result.outcome])
	_start("mid_latitude_carp", _cm_for_kg(f.catalog[_row("mid_latitude_carp")], 0.48))
	check(f.learning(), "the lesson fight still marks the first fish")
	var first_hold: Dictionary = _fight("hold")
	check(str(first_hold.outcome) == "land", "first half-kilo carp lands holding only")
	# Compare with the ordinary fight saved from the matrix.
	print("FIGHT_FIRST_COMPARE first_carp=%.2f normal_hold=%.2f" % [first_hold.time, normal_hold_05])
	check(normal_hold_05 > 0.0 and float(first_hold.time) < normal_hold_05 - 0.5,
		"first fish stays forgiving: %.2f s vs ordinary hold %.2f s" % [first_hold.time, normal_hold_05])
	_close_lake()


func run() -> void:
	await _open_lake(true)
	check(not f.learning(), "normal profile has left the first-fish lesson")
	_temperament_table()
	_rate_checks()
	_personality_checks()
	_matrix()
	_big_breaks()
	_weight_checks()
	_close_lake()
	await _first_fish_checks()
	print("FIGHT_DECISION_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 and checks > 0 else 1)
