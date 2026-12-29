extends "res://tools/CheckedTree.gd"
## CI: (?m)^Individuals: [1-9]\d* checks, 0 failures$
## Fish of one species differ, and one fish stays itself from hook to restart.
const Specimen := preload("res://Specimen.gd")
const Individual := preload("res://scripts/data/Individual.gd")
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
	var seen := []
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

	var growth := preload("res://scripts/data/SizeClass.gd")
	var usual_cm := float(preload("res://scripts/data/SanbitCatchProfile.gd").nominal_cm_for(4))
	var young := growth.growth(4, usual_cm * .65)
	var middle := growth.growth(4, usual_cm * .82)
	var adult := growth.growth(4, usual_cm)
	_check(young.bar_opacity > middle.bar_opacity and middle.bar_opacity > adult.bar_opacity, "bars fade")
	_check(young.spot_opacity < middle.spot_opacity and middle.spot_opacity < adult.spot_opacity, "spots emerge")
	_check(Individual.of(4, 20., {}, 101) == Individual.of(4, 30., {}, 101), "identity survives growth")
	_check(Individual.of(4, 20., {}, 101) != Individual.of(4, 20., {}, 102), "same length, different fish")
	var weights := {}
	for identity in range(101, 106):
		var grams := Individual.weight_grams(4, 40., identity)
		weights[grams] = true
		_check(grams == Individual.weight_grams(4, 40.04, identity), "weight uses recorded length")
		_check(grams > Individual.weight_grams(4, 32., identity), "growth increases mass")
	_check(weights.size() > 1, "different builds vary in weight at identical length")
	var path := "user://individual-%d.json" % Time.get_ticks_usec()
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = path
	root.add_child(lake)
	await process_frame
	lake.menu("play")
	# Synthetic notice on the test catalog only; no live species is relabelled.
	lake.f.catalog[4].conservation = {"notice": "보호 안내 시험"}
	lake.menu("book")
	_check(not lake.fish_book.page_text().contains("보호 안내 시험"), "undiscovered species stay hidden")
	lake.menu("play")
	lake.f.index = 4
	lake.f.appearance_seed = Individual.new_seed()
	lake.f.hooked_cm = 41.2374
	lake.landed(4, 41.2374)
	for i in 300:
		lake.landing._process(.05)
		if lake.screen == "result":
			break
	var caught := _look(lake.landing.specimen)
	var caught_grams := Individual.weight_grams(4, 41.2, lake.f.appearance_seed)
	_check(lake.pending.grams == caught_grams, "card weight follows build")
	lake.decide("tank")
	lake.menu("book")
	_check(lake.fish_book.page_text().contains("현실: 보호 안내 시험"), "discovered species show real-world status")
	_check(_look(lake.tank.get_child(3)) == caught, "the aquarium shows the fish that was caught")
	lake.free()
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = path
	root.add_child(lake)
	await process_frame
	_check(_look(lake.tank.get_child(3)) == caught, "the same fish returns after a restart")
	_check(lake.records[0].grams == caught_grams, "recorded weight survives restart")
	lake.free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("Individuals: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
