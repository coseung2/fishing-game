extends SceneTree
## CI: (?m)^Size classes: [1-9]\d* checks, 0 failures$
## Size classes, their odds, their looks and what the card and notebook say.
const Size := preload("res://scripts/data/SizeClass.gd")
const Specimen := preload("res://Specimen.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SIZE_CLASS_FAIL: " + what)


func _run() -> void:
	var lake = load("res://Lake.tscn").instantiate()
	var path := "user://size-class-%d.json" % Time.get_ticks_usec()
	lake.save_path = path
	root.add_child(lake)
	await process_frame
	var catalog: Array = lake.f.catalog
	for id in catalog.size():
		var usual: float = catalog[id].nominal_cm
		var seen := [0, 0, 0, 0]
		var last := 0.0
		for step in 2001:
			var cm := Size.length_for(id, step / 2000.0)
			_monotone = _monotone and cm >= last
			last = cm
			seen[Size.of(id, cm)] += 1
		_check(_monotone, catalog[id].name + " longer roll gives a longer fish")
		_check(seen[0] > 180 and seen[0] < 270 and seen[2] > 330 and seen[2] < 420 and seen[3] > 80 and seen[3] < 130, "%s odds %s" % [catalog[id].name, seen])
		for size in 4:
			# A rounded, saved length must keep its class.
			_check(Size.of(id, snappedf(maxf(.1, Size.FROM[size] * usual), .1)) == size, "%s boundary %d" % [catalog[id].name, size])
		var looks := []
		for share in [.6, 1., 1.2, 1.5]:
			var fish := Specimen.new()
			root.add_child(fish)
			fish.setup(id, usual * share)
			looks.append([fish.coating.get_shader_parameter("skin_tex").resource_path, fish.coating.get_shader_parameter("light"),
				fish.coating.get_shader_parameter("saturation"), fish._model.scale.y, fish._skeleton.get_bone_pose_scale(fish._skeleton.find_bone("eye_L")).x])
			fish.free()
		for a in 4:
			for b in a:
				_check(looks[a] != looks[b], "%s looks the same at sizes %d and %d" % [catalog[id].name, a, b])
		_check(looks[0][3] <= looks[1][3] and looks[1][3] < looks[2][3] and looks[2][3] < looks[3][3], catalog[id].name + " grows deeper")
	_check(Size.of(1, 52 * 1.3) == Size.BIG, "an older save gains no trophy it did not earn")
	_check(Size.of(9999, 10.) == Size.ADULT and Size.of(0, 0.) == Size.ADULT, "unknown fish fall back to adult")

	lake.menu("play")
	lake.f.index = 5
	lake.f.hooked_cm = 36.0
	lake.landed(5, 36.0)
	for i in 300:
		lake.landing._process(.05)
		if lake.screen == "result":
			break
	_check(lake.screen == "result" and lake.landing.specimen.size_class == Size.TROPHY, "trophy reaches the catch card")
	lake.decide("tank")
	_check(lake.records.size() == 1 and lake.tank.get_child(3).size_class == Size.TROPHY, "trophy keeps its look in the aquarium")
	_check(lake.records[0].keys().size() == 4, "journal format unchanged")
	lake.menu("book")
	_check(lake.status.text.contains("트로피 1마리") and lake.status.text.contains("수온 약 14°C   맑음") and "36.0 cm 트로피" in lake.hint.text, "notebook counts the trophy")
	lake.free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("Size classes: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


var _monotone := true
