extends SceneTree
## CI: (?m)^Individuals: [1-9]\d* checks, 0 failures$
## CI: (?m)^Specimen identity: 108 boundary samples, 10 residents reopened, primary bytes unchanged$
## Existing variants and class/material/bone identity from a seeded catch to disk reread.
const Specimen := preload("res://Specimen.gd")
const Individual := preload("res://scripts/data/Individual.gd")
const Size := preload("res://scripts/data/SizeClass.gd")
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
# First tenth displayed in each higher class (adult, big, trophy), by stable ID.
const FIRST_TENTH := [
	[72,101,121], [416,582,702], [464,650,783], [272,381,459], [320,448,540],
	[192,269,324], [88,123,148], [480,672,810], [136,190,229],
]
# ID, legal raw length (cm), displayed tenths, expected grade, expected model.
# Last row preserves the existing mid-bin rainbow trout case.
const CATCHES := [
	[0,10.04,100,Size.ADULT,"minnow"],
	[1,58.17,582,Size.BIG,"common_carp"],
	[2,64.94,649,Size.ADULT,"catfish"],
	[3,38.04,380,Size.ADULT,"seabass"],
	[4,44.77,448,Size.BIG,"rainbow_trout"],
	[5,26.84,268,Size.ADULT,"crucian_carp"],
	[6,14.78,148,Size.TROPHY,"shiri"],
	[7,35.18,352,Size.YOUNG,"snakehead_young"],
	[8,22.88,229,Size.TROPHY,"bluegill"],
	[4,41.2374,412,Size.ADULT,"rainbow_trout"],
]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("INDIVIDUAL_FAIL: " + what)


func _look(fish: Node3D) -> Array:
	if not is_instance_valid(fish) or fish.coating == null or fish._skeleton == null:
		return []
	var skin := fish.coating.get_shader_parameter("skin_tex") as Texture2D
	if skin == null:
		return []
	var seen := [fish.size_class, skin.resource_path, fish._model.scale.y]
	for setting in ["pattern", "shift", "blotch", "freckle", "depth_of_mark", "light", "saturation", "contrast", "tint"]:
		seen.append(fish.coating.get_shader_parameter(setting))
	for bone in fish._skeleton.get_bone_count():
		seen.append(fish._skeleton.get_bone_pose_scale(bone))
	return seen


func _run() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	for id in catalog.size():
		var usual: float = catalog[id].nominal_cm
		var builds := []
		var looks := []
		for n in 12:
			var fish := Specimen.new()
			root.add_child(fish)
			fish.setup(id, usual + n * .1)
			fish._player.advance(.3) # The swim cycle must not undo the build.
			looks.append(_look(fish))
			builds.append(fish._skeleton.get_bone_pose_scale(fish._skeleton.find_bone("spine1")))
			fish.free()
		for a in 12:
			for b in a:
				_check(looks[a] != looks[b], "%s twins %d and %d" % [catalog[id].name, a, b])
		_check(builds.any(func(b): return not b.is_equal_approx(builds[0])), catalog[id].name + " all share one build")
	seed(77)
	var before := randi()
	seed(77)
	Individual.of(1, 50.)
	_check(randi() == before, "looks never consume gameplay randomness")
	for cm in [50.04, 50.0499, 49.96, 31.2500001]:
		_check(Individual.of(1, cm) == Individual.of(1, snappedf(cm, .1)), "rounding the saved length keeps the fish")

	var boundary_samples := _boundary_samples()
	var reopen_count: int = await _save_and_reread()
	if failures == 0:
		print("Specimen identity: %d boundary samples, %d residents reopened, primary bytes unchanged"
			% [boundary_samples, reopen_count])
	print("Individuals: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _boundary_samples() -> int:
	var count := 0
	for id in FIRST_TENTH.size():
		for grade in 3:
			var first: int = FIRST_TENTH[id][grade]
			for offset in [-.021, .021]:
				_check(Size.of(id, (first - 1) / 10.0 + offset) == grade,
					"id %d below recorded threshold %d" % [id, first])
				_check(Size.of(id, first / 10.0 + offset) == grade + 1,
					"id %d at recorded threshold %d" % [id, first])
				count += 2
	_check(Size.of(8, float(JSON.parse_string("22.9"))) == Size.TROPHY,
		"JSON-decoded exact trophy decile classifies identically")
	return count


func _scene(profile: String):
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = profile.path_join("catch.json")
	lake.aquarium_save_path = profile.path_join("decor.json")
	lake._shop_profile_dir = profile
	root.add_child(lake)
	return lake


func _land_and_stock(lake, sample: Array) -> Dictionary:
	var id: int = sample[0]
	var cm: float = sample[1]
	var label := "id %d at %.4f cm" % [id, cm]
	lake.f.index = id
	lake.f.hooked_cm = cm
	seed(5835 + id)
	var rng_next := randi()
	seed(5835 + id)
	lake.landing.create_fish() # Actual fight-model entry, seeded boundary fixture.
	_check(randi() == rng_next, label + " model consumes no global RNG")
	var look := _look(lake.landing.specimen)
	_check(not look.is_empty() and look[0] == sample[3]
		and look[1] == "res://catch/models/%s_body.webp" % sample[4], label + " hook-grade and body")
	seed(4000 + id)
	var original_grams := maxi(1, roundi(pow(cm, 3) * Catalog.grams_per_cm3_for(id) * randf_range(.93, 1.07)))
	seed(4000 + id)
	lake.landed(id, cm)
	_check(lake.screen == "lift" and lake.f.hooked_cm == cm and lake.landing.real_size == cm * .01,
		label + " unrounded length still drives lift")
	for i in 60:
		lake.landing._process(.05)
		if lake.screen == "result":
			break
	var card_ready: bool = lake.screen == "result" and lake.card.visible and not lake.pending.is_empty()
	_check(card_ready, label + " real result transition")
	if not card_ready:
		return {}
	_check(not look.is_empty() and _look(lake.landing.specimen) == look
		and Size.of(id, lake.pending.cm) == sample[3], label + " card grade and model match the hook")
	_check(roundi(float(lake.pending.cm) * 10) == sample[2] and lake.pending.grams == original_grams,
		label + " preserved display rounding and raw-weight calculation")
	var expected := {"id": id, "cm": snappedf(cm, .1), "grams": original_grams, "place": "tank"}
	var count: int = lake.records.size()
	lake.decide("tank")
	var stored: bool = lake.screen == "play" and lake.records.size() == count + 1
	_check(stored and lake.records.back() == expected, label + " exact ordinary save row")
	if not stored:
		return {}
	_check(lake.tank.get_child_count() == 4 + count, label + " one resident added")
	_check(not look.is_empty() and _look(lake.tank.get_child(lake.tank.get_child_count() - 1)) == look,
		label + " tank model/texture/bone identity")
	return {"look": look, "row": expected}


func _save_and_reread() -> int:
	# CI supplies disposable XDG_DATA_HOME. Own a brand-new directory; never
	# open the ordinary catch, layout or shop path even if run independently.
	var profile := "user://individual-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var made := DirAccess.make_dir_absolute(profile) == OK
	_check(made, "created an exclusive fixture directory")
	if not made:
		return 0
	var lake = _scene(profile)
	await process_frame
	lake.menu("play")
	var effects := []
	var expected_rows := []
	for sample in CATCHES:
		var outcome := _land_and_stock(lake, sample)
		if outcome.is_empty():
			break
		effects.append(outcome.look)
		expected_rows.append(outcome.row)
	var path := profile.path_join("catch.json")
	var primary := FileAccess.get_file_as_bytes(path)
	_check(expected_rows.size() == CATCHES.size()
		and primary == JSON.stringify(expected_rows, "", true, true).to_utf8_buffer(),
		"exact original-format committed primary")
	lake.free()
	lake = _scene(profile)
	await process_frame
	var count := 0
	var reread: Variant = JSON.parse_string(primary.get_string_from_utf8())
	var restored: bool = reread is Array and reread.size() == CATCHES.size() and lake.records == reread \
		and effects.size() == CATCHES.size() and lake.tank.get_child_count() == 3 + CATCHES.size()
	_check(restored, "exact primary rows re-read into a fresh Lake scene")
	if restored:
		for i in effects.size():
			var same: bool = not effects[i].is_empty() and _look(lake.tank.get_child(3 + i)) == effects[i]
			_check(same, "disk-reopened resident %d has the same class, material and build" % i)
			if same:
				count += 1
	_check(FileAccess.get_file_as_bytes(path) == primary, "readback never changes the primary bytes")
	lake.free()
	_cleanup(profile)
	return count


func _cleanup(profile: String) -> void:
	var contents := DirAccess.open(profile)
	_check(contents != null, "opens only the owned fixture to clean")
	if contents == null:
		return
	contents.include_hidden = true
	var permitted := ["catch.json", "catch.json.bak", "catch.json.tmp", "catch.json.bak.tmp"]
	for child in contents.get_files():
		if contents.is_link(child) or child not in permitted:
			_check(false, "unknown fixture file was left alone")
			return
	if not contents.get_directories().is_empty():
		_check(false, "unknown fixture subdirectory was left alone")
		return
	for child in contents.get_files():
		if contents.remove(child) != OK:
			_check(false, "fixture cleanup failed")
			return
	_check(DirAccess.remove_absolute(profile) == OK, "removed only the owned fixture directory")
