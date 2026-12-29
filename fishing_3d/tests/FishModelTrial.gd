extends SceneTree
## CI: (?m)^Fish models: [1-9]\d* species, \d+ checks, 0 failures$
## Every jointed species must be one closed body, unit length, head at +X, and
## must really bend. Headless: --script tests/FishModelTrial.gd
const Specimen := preload("res://Specimen.gd")
const Size := preload("res://scripts/data/SizeClass.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FISH_MODEL_FAIL: " + what)


func _run() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var models := 0
	for id in catalog.size():
		for size in [0, 1, 2, 3]:
			_check_fish(id, catalog[id], size)
			models += 1
	_check(models == catalog.size() * 4, "every species and size was checked")
	# Without its import step a model is a balloon seen from the front.
	for file in DirAccess.get_files_at("res://catch/models"):
		if file.ends_with(".glb.import"):
			_check("slim_import.gd" in FileAccess.get_file_as_string("res://catch/models/" + file), file + " is not shaped as it is imported")
	_check(_shoulder("crucian_carp") < .64, "a crucian carp's back does not draw in: %.2f" % _shoulder("crucian_carp"))
	_check(_shoulder("catfish") < 1.0, "a catfish has a back")
	print("Fish models: %d species, %d checks, %d failures" % [catalog.size(), checks, failures])
	quit(0 if failures == 0 else 1)


func _check_fish(id: int, species: Dictionary, size: int) -> void:
	var label: String = "%s %s" % [species.name, Size.NAMES[size]]
	var cm: float = species.nominal_cm * [.6, 1., 1.2, 1.5][size]
	_check(Size.of(id, cm) == size, label + " size class")
	var fish := Specimen.new()
	root.add_child(fish)
	fish.setup(id, cm)
	if fish._skeleton == null:
		_check(false, label + " has no model")
		fish.free()
		return
	var body: MeshInstance3D = fish._skeleton.find_child("Body", true, false)
	_check(_open_edges(body.mesh) == 0, label + " body is not closed along the back, belly or snout")
	var box := body.mesh.get_aabb()
	_check(absf(box.end.x - .5) < .01 and box.size.z > .05, label + " size or heading")
	_check(box.size.z < box.size.y * 1.1, label + " is much wider than it is deep")
	for part: MeshInstance3D in fish._skeleton.find_children("*", "MeshInstance3D", true, false):
		_check(part.skin != null and part.layers == 2, label + " part is unskinned or on the mirror layer")
	for move in [[5., .085], [4., .038]]:
		fish.motion(move[0], move[1])
		var low := INF
		var high := -INF
		var tail: int = fish._skeleton.find_bone("spine6")
		for step in 24:
			fish._player.advance(.07)
			var z: float = fish._skeleton.get_bone_global_pose(tail).origin.z
			low = minf(low, z)
			high = maxf(high, z)
			var lip: Vector3 = fish._model.transform * (fish._skeleton.transform * fish._skeleton.get_bone_global_pose(fish._lip).origin)
			_check(lip.distance_to(Specimen.HOOK) < .001, label + " line leaves the mouth")
		_check(high - low > (.05 if move[1] > .05 else .01), label + " tail does not sweep")
	fish.free()


## How wide the body is near its back, against its flank.
func _shoulder(model: String) -> float:
	var scene: Node = load("res://catch/models/" + model + ".glb").instantiate()
	var points: PackedVector3Array = scene.find_child("Body", true, false).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	scene.free()
	var ring := Array(points).filter(func(v: Vector3) -> bool: return absf(v.x - .1) < .03)
	var top := -1.0
	var bottom := 1.0
	var flank := 0.0
	for v: Vector3 in ring:
		top = maxf(top, v.y)
		bottom = minf(bottom, v.y)
		flank = maxf(flank, absf(v.z))
	var high := 0.0
	for v: Vector3 in ring:
		if v.y > lerpf(bottom, top, .82): high = maxf(high, absf(v.z))
	return high / flank


func _open_edges(mesh: Mesh) -> int:
	## Edges with a face on one side only, ignoring UV and normal splits.
	var uses := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var corner := [at[index[t]].snappedf(.00001), at[index[t + 1]].snappedf(.00001), at[index[t + 2]].snappedf(.00001)]
			if corner[0] == corner[1] or corner[1] == corner[2] or corner[0] == corner[2]:
				continue
			for k in 3:
				var pair := [corner[k], corner[(k + 1) % 3]]
				pair.sort()
				uses[pair] = uses.get(pair, 0) + 1
	return uses.values().count(1)
