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
			var proud := _proud(file.trim_suffix(".glb.import"))
			_check(proud < .15, "%s: an eye stands %.2f of its radius past the skin" % [file.trim_suffix(".glb.import"), proud])
			var bars := _across(file.trim_suffix(".glb.import"))
			_check(bars == 0, "%s: %d eye triangles cross the midline, a bar over the head" % [file.trim_suffix(".glb.import"), bars])
			var reach := _reach(file.trim_suffix(".glb.import"))
			_check(reach < 1.4, "%s: an eye trails %.2f of its radius sideways from its middle" % [file.trim_suffix(".glb.import"), reach])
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


## How far the eyes stand past the skin, against their radius: at their rim all
## round, and anywhere near the crown, where it shows as a band over the head.
## The eyeball's own swell lower down is not counted.
func _proud(model: String) -> float:
	var scene: Node = load("res://catch/models/" + model + ".glb").instantiate()
	var skin: Mesh = scene.find_child("Body", true, false).mesh
	var eyes: PackedVector3Array = scene.find_child("Eyes", true, false).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var arrays := skin.surface_get_arrays(0)
	scene.free()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var from := Vector2(9, 9); var to := Vector2(-9, -9)
	for v: Vector3 in eyes:
		if v.z > 0: from = from.min(Vector2(v.x, v.y)); to = to.max(Vector2(v.x, v.y))
	var centre := (from + to) * .5
	var radius := .001
	for v: Vector3 in eyes:
		if v.z > 0: radius = maxf(radius, Vector2(v.x, v.y).distance_to(centre))
	# Back and belly lines near the eyes.
	var x0 := 9.0; var x1 := -9.0
	for v: Vector3 in points: x0 = minf(x0, v.x); x1 = maxf(x1, v.x)
	var top := {}; var bottom := {}
	var bin := func(x: float) -> int: return roundi((x - x0) / (x1 - x0) * 95.0)
	for v: Vector3 in points:
		var i: int = bin.call(v.x)
		top[i] = maxf(top.get(i, -9.0), v.y)
		bottom[i] = minf(bottom.get(i, 9.0), v.y)
	var line := func(x: float) -> Vector2:
		var i: int = bin.call(x)
		for step in 96:
			for k: int in [i - step, i + step]:
				if top.has(k): return Vector2(top[k], bottom[k])
		return Vector2.ZERO
	var over := PackedVector3Array()
	for t in range(0, index.size(), 3):
		var p := points[index[t]]; var q := points[index[t + 1]]; var r := points[index[t + 2]]
		if maxf(p.x, maxf(q.x, r.x)) < from.x or minf(p.x, minf(q.x, r.x)) > to.x: continue
		if maxf(p.y, maxf(q.y, r.y)) < from.y or minf(p.y, minf(q.y, r.y)) > to.y: continue
		over.push_back(p); over.push_back(q); over.push_back(r)
	var worst := 0.0
	for v: Vector3 in eyes:
		var across: Vector2 = line.call(v.x)
		if v.z > 0 and (v.y - across.x) / radius > .8: return 0.0 # A stalked eye (mudskippers).
		var height := 2.0 * (v.y - (across.x + across.y) * .5) / maxf(.002, across.x - across.y)
		if Vector2(v.x, v.y).distance_to(centre) < radius * .97 and height < .9: continue
		var side := signf(v.z)
		var reach := 0.0
		for t in range(0, over.size(), 3):
			var p := over[t]; var q := over[t + 1]; var r := over[t + 2]
			var den := (q.y - r.y) * (p.x - r.x) + (r.x - q.x) * (p.y - r.y)
			if absf(den) < 1e-12: continue
			var a := ((q.y - r.y) * (v.x - r.x) + (r.x - q.x) * (v.y - r.y)) / den
			var b := ((r.y - p.y) * (v.x - r.x) + (p.x - r.x) * (v.y - r.y)) / den
			if a < -1e-4 or b < -1e-4 or a + b > 1.0001: continue
			reach = maxf(reach, side * (a * p.z + b * q.z + (1.0 - a - b) * r.z))
		worst = maxf(worst, (absf(v.z) - reach) / radius)
	return worst


## Triangles of the eyes that reach from one side of the fish to the other.
func _across(model: String) -> int:
	var scene: Node = load("res://catch/models/" + model + ".glb").instantiate()
	var arrays: Array = scene.find_child("Eyes", true, false).mesh.surface_get_arrays(0)
	scene.free()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var found := 0
	for t in range(0, index.size(), 3):
		var low := minf(v[index[t]].z, minf(v[index[t + 1]].z, v[index[t + 2]].z))
		var high := maxf(v[index[t]].z, maxf(v[index[t + 1]].z, v[index[t + 2]].z))
		if low <= .00001 and high >= -.00001: found += 1
	return found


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


## How far what is seen of the +z eye runs sideways, in or out, from its middle,
## against its radius: seen head on it has to end round, as it does from the side.
func _reach(model: String) -> float:
	var scene: Node = load("res://catch/models/" + model + ".glb").instantiate()
	var arrays: Array = scene.find_child("Eyes", true, false).mesh.surface_get_arrays(0)
	scene.free()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var from := Vector2(9, 9); var to := Vector2(-9, -9)
	for p: Vector3 in v:
		if p.z > 0: from = from.min(Vector2(p.x, p.y)); to = to.max(Vector2(p.x, p.y))
	var centre := (from + to) * .5
	var radius := .001
	for p: Vector3 in v:
		if p.z > 0: radius = maxf(radius, Vector2(p.x, p.y).distance_to(centre))
	var middle := 0.0; var count := 0
	for p: Vector3 in v:
		if p.z > 0 and Vector2(p.x, p.y).distance_to(centre) < radius * .05:
			middle += p.z; count += 1
	if count == 0: return INF
	middle /= count
	var far := 0.0
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		far = maxf(far, absf(absf(v[i].z) - middle) / radius)
	return far
