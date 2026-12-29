extends "res://tools/CheckedTree.gd"
## CI: (?m)^CASIMBU_SIGHT_MAP_TRIAL: [1-9]\d* checks, 0 failures$
## The map end of sight casting: the real Casimbu riffle exposes the pure
## fish state through its feature, the visible counts and places follow the
## spec (one piranha shoal, two peacock bass, three tambaqui, one aimara; all
## 5-20 m from the shelf; peacock bass 2-5 m off the bank; aimara beside a
## shelf boulder), the headless plain view draws its shoal and singles, and
## the state drives scattered/returning shoal and hiding/returning singles.
## No scanned model is loaded headless and nothing is saved.
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const SightFish := preload("res://scripts/fishing/SightFish.gd")
const SightView := preload("res://maps/CasimbuSightView.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CASIMBU_SIGHT_MAP_FAIL: " + name)


func _run() -> void:
	var map = MapCatalog.create("casimbu_riffle")
	root.add_child(map)
	await process_frame
	var state = map.sight_state()
	_check(state != null and Spots.sight_state(map) == state, "the map exposes its fish state to the rule")
	_check(str(map.fishing_features().get("kind", "")) == "sight_cast" and is_same(map.fishing_features(), map.fishing_features()), "the feature is sight casting and its descriptor is cached")
	_check(state.fish.size() == 7, "seven visible fish entities: %d" % state.fish.size())
	_check(state.of("red_piranha").size() > 0 and state.of("peacock_bass", 1).size() > 0 and state.of("peacock_bass", 2).is_empty() and state.of("tambaqui", 2).size() > 0 and state.of("tambaqui", 3).is_empty() and not state.of("aimara").is_empty() and state.of("aimara", 1).is_empty(), "one shoal, two peacock bass, three tambaqui, one aimara")
	var spawn: Vector3 = map.spawn().position
	var all_in_reach := true
	var all_wet := true
	for f: Dictionary in state.fish:
		var p: Vector3 = f.pos
		var d := Vector2(p.x - spawn.x, p.z - spawn.z).length()
		if d < 4.9 or d > 20.0:
			all_in_reach = false
		if p.y > -.05 or p.y < float(map.height(p.x, p.z)) + .03:
			all_wet = false
	_check(all_in_reach, "every visible fish stands 5-20 m from the shelf")
	_check(all_wet, "and every one sits in the water above the bed")
	var shoal_d := Vector2(state.shoal_center().x - spawn.x, state.shoal_center().z - spawn.z).length()
	_check(shoal_d >= 5.0 and shoal_d <= 20.0, "the shoal centre is 5-20 m out: %.2f m" % shoal_d)
	_check(map.shoal_center() == state.shoal_center() and map.shoal_heading().length() > .99, "the map answers the shoal centre and heading from the state")
	var peacock_shore := true
	for i in 2:
		var pp: Vector3 = state.of("peacock_bass", i).pos
		var off := -float(map.shore(pp.x, pp.z))
		if off < 2.0 or off > 5.0:
			peacock_shore = false
	_check(peacock_shore, "the peacock bass turn 2-5 m off the bank")
	var aim: Vector3 = state.of("aimara").pos
	_check(Vector2(aim.x - 14.6, aim.z + 2.65).length() < 2.2 and absf(aim.y - (float(map.height(aim.x, aim.z)) + .16)) < .05, "the aimara rests on the bottom beside the shelf boulder")
	var view = map._sight_view
	_check(view != null and view._shoal_node != null and view._shoal_node.multimesh.instance_count == 36, "the plain view draws the thirty-six shoal mesh")
	_check(view._singles.size() == 6 and view._models.is_empty(), "six single fish are drawn with the plain mesh, no scan loaded")
	# The scanned model is not drawn headless, but its assembled mesh is still
	# checked: two surfaces, the half-size LOD 1 index list, and every shader
	# parameter that the water view sets on it.
	var mesh: ArrayMesh = view._model_mesh("peacock_bass")
	_check(mesh != null and mesh.get_surface_count() == 2, "the peacock bass scan mesh has body and fins surfaces")
	var lod_ok := mesh != null and mesh.get_surface_count() == 2
	var shader_ok := mesh != null and mesh.get_surface_count() == 2
	var scene: Node = load("res://catch/models/peacock_bass.glb").instantiate()
	var parts := ["Body", "Fins"]
	for i in parts.size():
		var from: MeshInstance3D = scene.find_child(parts[i], true, false)
		if from == null or mesh == null or i >= mesh.get_surface_count():
			lod_ok = false
			shader_ok = false
			continue
		var source: Array = from.mesh.surface_get_arrays(0)
		var full: PackedInt32Array = source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var out: Array = mesh.surface_get_arrays(i)
		var got: PackedInt32Array = out[Mesh.ARRAY_INDEX] if out[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var imp := ImporterMesh.new()
		imp.add_surface(Mesh.PRIMITIVE_TRIANGLES, source)
		imp.generate_lods(60.0, 60.0, [])
		var steps := imp.get_surface_lod_count(0)
		var want := PackedInt32Array()
		if steps > 0:
			want = imp.get_surface_lod_indices(0, clampi(view.MODEL_LOD, 0, steps - 1))
		if got != want or got.size() >= full.size():
			lod_ok = false
		var mat: ShaderMaterial = mesh.surface_get_material(i)
		var skin: Variant = mat.get_shader_parameter(&"skin") if mat != null else null
		if mat == null or mat.shader == null or mat.shader.resource_path != SightView.SHADER:
			shader_ok = false
			continue
		if skin == null or skin.resource_path != "res://catch/models/peacock_bass_%s.webp" % ("fins" if i == 1 else "body"):
			shader_ok = false
		if absf(float(mat.get_shader_parameter(&"fins")) - (1.0 if i == 1 else 0.0)) > .001:
			shader_ok = false
		var tint: Vector3 = mat.get_shader_parameter(&"tint")
		var water: Vector3 = mat.get_shader_parameter(&"water")
		if tint.distance_to(Vector3(1.0, 1.0, .93)) > .001 or water.distance_to(Vector3(.015, .07, .075)) > .001:
			shader_ok = false
		if (absf(float(mat.get_shader_parameter(&"haze")) - .55) > .001 or absf(float(mat.get_shader_parameter(&"sheen")) - .8) > .001
				or absf(float(mat.get_shader_parameter(&"wag")) - .07) > .001 or absf(float(mat.get_shader_parameter(&"cruise")) - .5) > .001):
			shader_ok = false
	scene.free()
	_check(lod_ok, "both surfaces take the LOD 1 index list, smaller than the full source")
	_check(shader_ok, "both surfaces carry the shoal shader's skin, fins and water parameters")

	# The shoal scatters when the cast lands .5 m from its centre and closes
	# again after its recovery.
	var shoal: Dictionary = state.of("red_piranha")
	var landing: Dictionary = state.landing(shoal.pos + Vector3(.5, 0, 0))
	_check(shoal.state == SightFish.ALARM and not landing.alarmed.is_empty(), "a landing .5 m from the shoal startles it")
	state.tick(.5)
	_check(view._shoal_spread(shoal) > 1.5, "the shoal picture is spread while alarmed: %.2f" % view._shoal_spread(shoal))
	view.sync(state, map._clock)
	var closed := false
	for i in 80:
		state.tick(.25)
		if int(shoal.state) == SightFish.CALM:
			closed = true
			break
	_check(closed and is_equal_approx(view._shoal_spread(shoal), 1.0), "after its recovery the shoal is one again")

	# A single caught peacock bass vanishes for its recovery and comes back.
	var peacock: Dictionary = state.of("peacock_bass")
	state.took("peacock_bass", peacock.pos)
	view.sync(state, map._clock)
	var entry: Dictionary = view._singles[0]
	for e: Dictionary in view._singles:
		if is_same(e.fish, peacock):
			entry = e
	_check(peacock.state == SightFish.ALARM and not entry.node.visible, "a caught peacock bass is not drawn while gone")
	state.tick(19.5)
	view.sync(state, map._clock)
	_check(not entry.node.visible, "still gone just before twenty seconds")
	state.tick(.7)
	view.sync(state, map._clock)
	_check(peacock.state == SightFish.RETURN and entry.node.visible, "it is drawn returning after twenty seconds")

	# Footsteps on the map reach the state; aimara hears a walk at 2 m.
	var aimara: Dictionary = state.of("aimara")
	map.tread(aimara.pos + Vector3(2.0, 0, 0), 3.1, .016, false, false)
	_check(aimara.state == SightFish.ALARM and map._sight.cast_penalty(Vector3(aimara.pos.x + 2.0, 0, aimara.pos.z)) == 1.0, "the map's tread startles the aimara without the cast x.3")

	# WeatherLook turns the sun through the day; the next tread and its shadow
	# follow the sun that is actually drawn now, not the one at map setup.
	var old_shadow: Vector3 = state.shadow_dir
	map.sun.rotate_y(PI)
	var new_shadow: Vector3 = map._shadow_dir()
	_check(new_shadow.length() > .99 and new_shadow.distance_to(old_shadow) > .5, "turning the sun changes the drawn shadow direction")
	var walker: Dictionary = {}
	for seen: Dictionary in state.fish:
		if str(seen.species) == "tambaqui" and int(seen.state) == SightFish.CALM:
			walker = seen
			break
	_check(not walker.is_empty(), "a calm tambaqui is there for the turned-sun shadow test")
	if not walker.is_empty():
		map.tread(walker.pos - new_shadow * 1.2, 0.0, .016, false, false)
		_check(state.shadow_dir.distance_to(new_shadow) < .001, "tread reads the turned sun's shadow direction anew")
		_check(int(walker.state) == SightFish.ALARM and str(walker.cause) == "shadow", "the turned sun's shadow starts the fish")

	# Only a deep pool rise at dawn or dusk becomes an invisible payara.
	var stamp := Time.get_ticks_msec() + 100000
	map._last_sight_rise_msec = stamp - 1
	map._period = "day"
	map.rises.append({"at": Vector3(10, 0, 2), "msec": stamp})
	map._note_payara_rise()
	_check(state.rises.is_empty(), "a daytime rise is not a payara")
	map._period = "dusk"
	map._last_sight_rise_msec = stamp
	map.rises.append({"at": Vector3(10, 0, 2), "msec": stamp + 1})
	map._note_payara_rise()
	_check(state.rises.size() == 1, "a deep dawn/dusk rise is fed to the state as an invisible payara")

	map.queue_free()
	await process_frame
	print("CASIMBU_SIGHT_MAP_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
