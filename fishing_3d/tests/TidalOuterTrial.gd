extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIDAL_OUTER_TRIAL: [1-9]\d* checks, 0 failures$
## Production MapCatalog -> TidalFlat.build -> existing pine/grass/succulent batches.
## For spatial readback use software Vulkan or a real GPU; dummy rendering
## does not preserve MultiMesh buffers.
const Outer := preload("res://maps/photoreal/TidalOuter.gd")
const Works := preload("res://maps/photoreal/TidalWorks.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Catalog := preload("res://maps/MapCatalog.gd")
var fails := 0
var checks := 0
var planned := {}
func test(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		printerr("TIDAL_OUTER_FAIL: ", why)
func _initialize() -> void:
	run.call_deferred()
func snap(map) -> Dictionary:
	var points := {}
	for n in map.get_children():
		if not n.has_meta(&"tidal_outer_kind") or n.visibility_range_begin > 0: continue
		var k: String = n.get_meta(&"tidal_outer_kind")
		if not points.has(k): points[k] = []
		for i in n.multimesh.instance_count:
			points[k].append(n.global_transform * n.multimesh.get_instance_transform(i))
	return points
func run() -> void:
	var map = Catalog.create("tidal_flat")
	map.scanned = true
	# Capture the actual per-map CPU poses before build releases its temporary
	# layout. This gives a real per-instance check even with the dummy server.
	var capture := func(node: Node) -> void:
		if planned.is_empty() and node.get_parent() == map and map.has_meta(&"tidal_outer_layout"):
			planned = map.get_meta(&"tidal_outer_layout").duplicate(true)
	node_added.connect(capture)
	root.add_child(map)
	node_added.disconnect(capture)
	var full_cpu_begin := Time.get_ticks_usec()
	map.preview_tide_minute(20000.0 * 1440 + 1010)
	var low := snap(map)
	map.preview_tide_minute(20000.0 * 1440 + 680)
	var high := snap(map)
	var observed_rise: float = map.tide_rise_now()
	test(is_equal_approx(map.tide_rise_now(), .45), "high tide at fixed preview time")
	var rich := DisplayServer.get_name() != "headless"
	var count_by_kind := {}
	var anchor := PackedVector2Array()
	var stored := 0
	var fields := 0
	var legacy_first_by_dist := {}
	for n in map.get_children():
		if n.has_meta(&"tidal_outer_kind"):
			fields += 1
			stored += n.multimesh.instance_count
		elif n is MultiMeshInstance3D and n.visibility_range_begin == 0 and n.material_override is ShaderMaterial and n.material_override.shader != null and n.material_override.shader.resource_path.ends_with("TidalPlant.gdshader"):
			var d := int(n.visibility_range_end)
			legacy_first_by_dist[d] = int(legacy_first_by_dist.get(d, 0)) + n.multimesh.instance_count
	# The dummy renderer reports identity instance transforms. Use the CPU
	# input that actually fed Outer.prepare, in its original order.
	for group: Array in Works.windbreak_poses():
		for t: Transform3D in group: anchor.append(Vector2(t.origin.x, t.origin.z))
	for k: String in Outer.CAP:
		count_by_kind[k] = low.get(k, []).size()
		test(count_by_kind[k] > 0 and count_by_kind[k] <= int(Outer.CAP[k]), k + " budget")
		test(count_by_kind[k] == high.get(k, []).size(), k + " no tide pop")
		test(planned.get(k, []).size() == count_by_kind[k], k + " emitted every CPU pose")
		for t: Transform3D in planned.get(k, []):
			var v := Vector2(t.origin.x, t.origin.z)
			test(v.length_squared() > 3600 and v.length_squared() < 10000 and Shape.cut(v.x,v.y) <= .018, k + " outside old ground and drains")
			var sink: float = (.15 if k == "pine" else .018) * t.basis.get_scale().y
			test(absf(Shape.height(v.x,v.y) - sink - t.origin.y) < .00001, k + " planted on low-water datum")
		for i in count_by_kind[k]:
			var a: Transform3D = low[k][i]
			var b: Transform3D = high[k][i]
			test(a.basis.is_equal_approx(b.basis) and (b.origin - a.origin).is_equal_approx(Vector3(0,-.45,0)), "tide moves whole pose once")
			if rich:
				var p := Vector2(a.origin.x, a.origin.z)
				test(p.length() > 60 and p.length() < 100 and Shape.cut(p.x,p.y) <= .018, "no inner-ring, waterway or outside placements")
	map.preview_tide_minute(20000.0 * 1440 + 1010)
	test(low == snap(map), "low-high-low exact")
	var salt: int = count_by_kind.suaeda + count_by_kind.glasswort
	test(salt >= 2000 and salt <= 4000, "salt plants 2000..4000, got %d" % salt)
	var beds: Array = Outer.clumps()
	test(beds.size() >= 15 and beds.size() <= 25, "15..25 clumps, got %d" % beds.size())
	for c: Dictionary in beds: test(c.r >= 2.25 and c.r <= 5.5, "clump 4..12 m across with its ragged rim")
	for t: Transform3D in planned.get("suaeda", []):
		var v := Vector2(t.origin.x, t.origin.z)
		var held := false
		for c: Dictionary in beds: held = held or v.distance_to(c.at) <= c.r * 1.1 + .01
		test(held, "suaeda inside a clump")
	var spaced := {}
	var crowded := 0
	for k: String in ["suaeda", "glasswort"]:
		for t: Transform3D in planned.get(k, []):
			var v := Vector2(t.origin.x, t.origin.z)
			if not Outer._clear(spaced, v, Outer.MIN_GAP - .001): crowded += 1
			Outer._note(spaced, v)
	test(crowded == 0, "salt plants at least 0.22 m apart, %d closer" % crowded)
	var stand_ins := 0
	for n in map.get_children():
		if not n.has_meta(&"tidal_outer_kind") or not n.get_meta(&"tidal_outer_kind") in ["suaeda", "glasswort"]: continue
		if n.visibility_range_begin < Outer.SALT_NEAR[1]: continue
		stand_ins += 1
		test(n.multimesh.mesh.get_faces().size() == 18, "far salt plant is six triangles")
	test(stand_ins > 0, "far stand-ins built")
	var timings := []
	var generated: Dictionary
	for i in 3:
		var start := Time.get_ticks_usec()
		generated = Outer.layout(anchor)
		timings.append(snappedf((Time.get_ticks_usec() - start) / 1000.0, .01))
	for k: String in Outer.CAP:
		# A Windows bake and a Linux calculation can differ in float roundoff.
		var same: bool = generated[k].size() == planned[k].size()
		if same:
			for i in generated[k].size():
				if not (generated[k][i] as Transform3D).is_equal_approx(planned[k][i]):
					same = false
					break
		test(same, k + " baked placement matches CPU calculation")
	# Compare complete transforms on the same inputs after moving the actual map.
	map.preview_tide_minute(20000.0 * 1440 + 680)
	test(Outer.layout(anchor) == generated, "tide must not enter RNG, kind, count, basis or low-water xyz")
	map.preview_tide_minute(20000.0 * 1440 + 1010)
	var inner := 0
	var outer := 0
	for z in range(-100,100):
		for x in range(-100,100):
			var p := Vector3(x+.5,0,z+.5)
			if p.length_squared() > 10000: continue
			if map.height(p.x,p.z) > -.12 or map.cast_blocked(p): continue
			outer += 1
			if p.length_squared() < 3600: inner += 1
	test(inner > 0 and outer > inner, "grid survey")
	print("TIDAL_OUTER_SURVEY count=", count_by_kind, " fields=",fields," LOD_instances=",stored," legacy_L0_by_end_m=",legacy_first_by_dist," anchor_count=",anchor.size()," layout_ms=",timings," radius=",map.walk_radius," water_cells_1m_low_60=",inner," 100=",outer," ratio=",float(outer)/maxi(1,inner)," tide_delta_m=",-observed_rise," spatial_readback=",rich, " survey_ms=",(Time.get_ticks_usec()-full_cpu_begin)/1000.0)
	map.free()
	print("TIDAL_OUTER_TRIAL: %d checks, %d failures" % [checks, fails])
	quit(int(fails > 0))
