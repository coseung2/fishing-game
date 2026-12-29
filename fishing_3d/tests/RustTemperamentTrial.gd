extends "res://tools/CheckedTree.gd"
## CI: (?m)^RUST_TEMPERAMENT checks=[1-9]\d* failures=0 catalog_profiles=[1-9]\d*$
## Formula/catalog checks do not require a native extension. Optional output
## is raw evidence to a caller-specified scratch path, never a game save.
const Adapter := preload("res://scripts/fishing/RustTemperament.gd")
const Model := preload("res://scripts/fishing/Temperament.gd")
const KEYS := ["run", "side", "dive", "rest"]
var neutral := PackedFloat64Array([1, 1, 1, 1, 1])
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUST_TEMPERAMENT_FAIL ", label)

## Independent calculation of the approved formula using the fixed pre-
## normalized steady values, not the adapter's private mapping functions.
func expected(row: Dictionary, mass: float) -> PackedFloat64Array:
	if str(row.species_id) in Adapter.LEGACY_SPECIES:
		return neutral
	var actual := Model.of(row, mass)
	var catalog := Model.of(row, 0.0)
	var occupancy := []
	for key in KEYS:
		var span: Vector2 = actual.durations[key]
		occupancy.append(float(actual.weights[key]) * (float(span.x) + float(span.y)) / 2.0)
	var g := exp(0.4 * (float(catalog.endurance) - 0.5))
	var z := 0.15 + 0.5 * float(catalog.turn_rate)
	var q := [occupancy[0] * g, occupancy[1] * (1.0 - z), occupancy[2] * g, occupancy[3] / g, occupancy[1] * z]
	var total := 0.0
	for x: float in q:
		total += x
	# .28*2, .30*1.75*(1-.375), .26*2, .16*1.65, .30*1.75*.375
	var reference := [0.56, 0.328125, 0.52, 0.264, 0.196875]
	var reference_total := 1.869
	var logs := []
	var mean := 0.0
	for i in 5:
		var x := log(maxf(float(q[i]) / total, 0.000001) / (float(reference[i]) / reference_total))
		logs.append(x)
		mean += x
	var result := PackedFloat64Array()
	for x: float in logs:
		result.append(clampf(1.0 + 0.30625 * (x - mean / 5.0), 0.35, 1.65))
	return result

func near(a: PackedFloat64Array, b: PackedFloat64Array) -> bool:
	if a.size() != 5 or b.size() != 5:
		return false
	for i in 5:
		if not is_finite(a[i]) or a[i] < 0.35 or a[i] > 1.65 or absf(a[i] - b[i]) > 1e-12:
			return false
	return true

func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	if not parsed is Array:
		quit(2)
		return
	check(parsed.size() == 160, "complete catalog")
	var raw := []
	var representatives := {}
	var stout_count := 0
	for row: Dictionary in parsed:
		var id := str(row.species_id)
		if row.has("stout"):
			stout_count += 1
		var catalog := Model.of(row, 0.0)
		for factor in [0.65, 1.0, 1.7]:
			var cm := float(row.nominal_cm) * float(factor)
			var mass := float(row.grams_per_cm3) * cm * cm * cm * 0.001
			var profile := Adapter.preferences(id, row, mass)
			check(near(profile, expected(row, mass)) and profile == Adapter.preferences(id, row, mass), "finite deterministic formula " + id + " x" + str(factor))
			if id in Adapter.LEGACY_SPECIES:
				check(profile == neutral, "legacy neutral " + id + " x" + str(factor))
			if factor == 1.0:
				representatives[id] = profile
			var actual := Model.of(row, mass)
			var spans := {}
			for key in KEYS:
				var span: Vector2 = actual.durations[key]
				spans[key] = [float(span.x), float(span.y)]
			raw.append({"id":id,"factor":factor,"mass":mass,"speed":row.speed,"personality":catalog.personality,"stout":row.get("stout",1.0),"stout_explicit":row.has("stout"),"e0":catalog.endurance,"t0":catalog.turn_rate,"e_actual":actual.endurance,"t_actual":actual.turn_rate,"pref":Array(profile),"weights":actual.weights,"durations":spans})
	check(raw.size() == 480 and stout_count == 12, "three sizes and explicit stout inventory")
	check(representatives.maljwichi[4] > 1.25 and representatives.maljwichi[0] < 1.0, "quick favors shake")
	check(representatives.bluegill[2] > 1.4 and representatives.bluegill[0] < 1.0, "stout bottom favors dive")
	check(representatives.samchi[0] > 1.3 and representatives.samchi[4] < 0.8, "dash favors run")
	check(Array(representatives.sseombaengi).all(func(value): return absf(float(value) - 1.0) < 0.05), "steady near neutral")
	check(Adapter._map(PackedFloat64Array([0.28,0.30,0.26,0.16]), PackedFloat64Array([2,1.75,2,1.65]), 0.5,0.45) == neutral, "fixed theoretical steady is neutral")
	var row: Dictionary = parsed[0]
	var bad := row.duplicate(); bad.speed = INF
	var bad_stout := row.duplicate(); bad_stout.stout = NAN
	var bad_pattern := row.duplicate(); bad_pattern.pattern = 0
	var missing := row.duplicate(); missing.erase("difficulty")
	for profile in [Adapter.preferences("",{},1.0), Adapter.preferences("unknown",{},1.0), Adapter.preferences("different",row,1.0), Adapter.preferences(row.species_id,row,NAN), Adapter.preferences(row.species_id,row,0.0), Adapter.preferences(row.species_id,bad,1.0), Adapter.preferences(row.species_id,bad_stout,1.0), Adapter.preferences(row.species_id,bad_pattern,1.0), Adapter.preferences(row.species_id,missing,1.0), Adapter.preferences(row.species_id,{},1.0), Adapter._map(PackedFloat64Array([NAN,1,1,1]),PackedFloat64Array([1,1,1,1]),0.5,0.45)]:
		check(profile == neutral, "malformed/missing/mismatched fallback")
	var args := OS.get_cmdline_user_args()
	var flag := args.find("--temperament-json")
	if flag >= 0:
		if flag + 1 >= args.size():
			quit(2)
			return
		var output := FileAccess.open(args[flag + 1], FileAccess.WRITE)
		if output == null:
			quit(2)
			return
		output.store_string(JSON.stringify(raw, "\t"))
		output.close()
	print("RUST_TEMPERAMENT checks=", checks, " failures=", failures, " catalog_profiles=", raw.size())
	quit(0 if failures == 0 else 1)
