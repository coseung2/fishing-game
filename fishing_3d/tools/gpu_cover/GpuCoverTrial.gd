extends SceneTree
## B1 harness only: stock actual Mist map. No product scene/bake changes.
## --cpu-only : standalone arithmetic/record fixtures (no assets, no RD)
## --guard-only : headless candidate fail-closed API test
## --live [--out=DIR] : actual MapCatalog Mist, GPU readback diagnostics only
## --bench=off|on [--out=DIR] : same fixed frames, no readback or CPU oracle
## --play : normal Boot scene, F8 toggles GPU B1 in current map, F9 restores.

const INTEG := "res://tools/gpu_cover/GpuCoverB1.gd"
const VIEWS := "res://tools/scenery/look/views/mist_valley.json"
const MAX_GUST := 1.0 # Mist stock: .5 * .72 / .40 = .90 (rain)
const EPS := 0.0001
const PLANE_PAD := 0.15 # published B1 camera-plane conservatism
var checks := 0
var failures := 0
var args: PackedStringArray
var candidate: Object
var play_world: Node3D
var play_cam: Camera3D
var key8 := false
var key9 := false
var key10 := false
var selected := false
var play_watch_frames := 0
var diagnostic_sources: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GPU_COVER_FAIL ", label)

func finish() -> void:
	print("GPU_COVER_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures != 0 else 0)

static func _row(source: PackedByteArray, at: int, stride: int) -> PackedFloat32Array:
	return source.slice(at * stride * 4, (at + 1) * stride * 4).to_float32_array()

# Independently reproduce the published shader sphere support in local planes.
# Plane n·x - d = 0, n points outward. Buffer is three affine rows (12 floats).
# A source transform's sphere becomes an ellipsoid; support is r * |B^T n|.
static func _accepted(row: PackedFloat32Array, params: PackedFloat32Array, mask: int) -> bool:
	if mask == 0:
		return true # fail-open contract
	var center := Vector3(params[48], params[49], params[50])
	var radius: float = params[51]
	var r0 := Vector3(row[0], row[1], row[2])
	var r1 := Vector3(row[4], row[5], row[6])
	var r2 := Vector3(row[8], row[9], row[10])
	center = Vector3(r0.dot(center) + row[3], r1.dot(center) + row[7], r2.dot(center) + row[11])
	for view in 2:
		if (mask & (1 << view)) == 0:
			continue
		var inside := true
		for i in 6:
			var k := (view * 6 + i) * 4
			var n := Vector3(params[k], params[k+1], params[k+2])
			var d: float = params[k+3]
			var support: float = radius * (n.x * r0 + n.y * r1 + n.z * r2).length()
			var roundoff: float = maxf(EPS, .00001 * (absf(d) + n.abs().dot(center.abs()) + support))
			if n.dot(center) - d > support + roundoff:
				inside = false
				break
		if inside:
			return true
	return false

static func _row_bytes(bytes: PackedByteArray, at: int, stride: int) -> String:
	return bytes.slice(at * stride * 4, (at + 1) * stride * 4).hex_encode()

func _check_batch(row: Dictionary) -> void:
	var source: PackedByteArray = row.get("source", PackedByteArray())
	var compact: PackedByteArray = row.get("compact", PackedByteArray())
	var p_raw: PackedByteArray = row.get("params", PackedByteArray())
	var params: PackedFloat32Array = p_raw.to_float32_array()
	var capacity: int = row.get("capacity", -1)
	var count: int = row.get("visible_count", -1)
	var stride: int = row.get("stride_floats", -1)
	var mask: int = row.get("view_mask", -1)
	var label := String(row.get("name", "?"))
	var good := capacity >= 0 and count >= 0 and count <= capacity and stride >= 12 and mask >= 0 and mask <= 3
	good = good and source.size() >= capacity * stride * 4 and compact.size() >= count * stride * 4 and params.size() >= 52
	check(good, label + " debug buffers/shape")
	if not good:
		return
	var expected := {}
	var actual := {}
	var total := 0
	for i in capacity:
		if _accepted(_row(source, i, stride), params, mask):
			var hash := _row_bytes(source, i, stride)
			expected[hash] = int(expected.get(hash, 0)) + 1
			total += 1
	for i in count:
		var hash := _row_bytes(compact, i, stride)
		actual[hash] = int(actual.get(hash, 0)) + 1
	check(count == total, label + " exact CPU-oracle visible count")
	# Atomic unordered compaction may differ in order. Multiset (not set!)
	# protects repeated exact transforms and full stride/custom payload bytes.
	check(expected == actual, label + " retained transform/payload multiset")
	var surface_counts: Array = row.get("surface_counts", [])
	check(not surface_counts.is_empty(), label + " per-surface indirect commands")
	for n in surface_counts:
		check(int(n) == count, label + " surface count equals compact count")

static func _fixture_planes() -> PackedFloat32Array:
	# Two simple axis-aligned volumes around x=0 and x=8.
	var p := PackedFloat32Array()
	for shift in [0., 8.]:
		p.append_array(PackedFloat32Array([1., 0., 0., shift + 2., -1., 0., 0., -shift + 2.,
			0., 1., 0., 2., 0., -1., 0., 2., 0., 0., 1., 2., 0., 0., -1., 2.]))
	p.append_array(PackedFloat32Array([0., 0., 0., .5]))
	return p

static func _fixture_row(x: float, sx: float = 1.0) -> PackedFloat32Array:
	return PackedFloat32Array([sx, 0., 0., x, 0., 1., 0., 0., 0., 0., 1., 0.])

func _cpu_fixtures() -> void:
	var p := _fixture_planes()
	check(_accepted(_fixture_row(0.), p, 1), "main-only interior")
	check(not _accepted(_fixture_row(8.), p, 1), "main excludes mirror-only")
	check(_accepted(_fixture_row(8.), p, 3), "union keeps mirror-only")
	check(_accepted(_fixture_row(0.), p, 3), "union keeps main-only")
	check(not _accepted(_fixture_row(4.), p, 3), "union gap rejects")
	check(_accepted(_fixture_row(4.), p, 0), "mask zero fail-open")
	check(_accepted(_fixture_row(2.5), p, 1), "touching sphere retained")
	check(not _accepted(_fixture_row(2.501), p, 1), "separated sphere culled")
	check(_accepted(_fixture_row(3., 2.), p, 1), "nonuniform basis support")
	check(not _accepted(_fixture_row(3., .1), p, 1), "small basis support")
	var source := PackedFloat32Array()
	for at in [0., 8., 4., 0.]:
		source.append_array(_fixture_row(at))
	var compact := PackedFloat32Array()
	for at in [8., 0., 0.]:
		compact.append_array(_fixture_row(at))
	_check_batch({"name":"fixture", "source":source.to_byte_array(), "compact":compact.to_byte_array(),
		"params":p.to_byte_array(), "capacity":4, "visible_count":3, "stride_floats":12, "view_mask":3, "surface_counts":[3, 3]})

func _load_candidate() -> bool:
	if not ResourceLoader.exists(INTEG):
		check(false, "integration candidate script unavailable")
		return false
	var script: Script = load(INTEG)
	if script == null or not script.can_instantiate():
		check(false, "integration script parse/instantiate")
		return false
	candidate = script.new()
	return true

func _metadata_fixture() -> void:
	# CPU-only synthetic mesh, never shown in the product. Exercise the
	# actual integration's source packing, not just the reference oracle.
	var owner := Node3D.new()
	root.add_child(owner)
	var material := ShaderMaterial.new()
	material.shader = load("res://maps/photoreal/TreeScan.gdshader")
	material.set_shader_parameter("piece_height", 1.2)
	material.set_shader_parameter("stiffness", 2.2)
	material.set_shader_parameter("bend", .4)
	material.set_shader_parameter("parting", 0.0)
	var mesh := BoxMesh.new()
	mesh.material = material
	var pose := Transform3D(Basis(Vector3.UP, .4).scaled(Vector3(.8, 1.1, .9)), Vector3(3, 2, 1))
	var poses: Array[Transform3D] = [pose]
	var ns: Array[MultiMeshInstance3D] = []
	for i in 2:
		var n := MultiMeshInstance3D.new()
		n.name = "ScanCover_fern_0_0_0_" + str(i)
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = mesh
		n.multimesh.instance_count = 1
		n.multimesh.set_instance_transform(0, pose)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 0: n.set_meta("laid", poses)
		owner.add_child(n)
		ns.append(n)
	var near: Dictionary = candidate._capture_node(ns[0])
	var mid: Dictionary = candidate._capture_node(ns[1])
	check(not near.is_empty(), "row-scaled near metadata accepted")
	check(not mid.is_empty(), "paired mid metadata accepted")
	if not near.is_empty() and not mid.is_empty():
		var b := pose.basis
		var expected := PackedFloat32Array([b.x.x,b.y.x,b.z.x,pose.origin.x,b.x.y,b.y.y,b.z.y,pose.origin.y,b.x.z,b.y.z,b.z.z,pose.origin.z])
		check(near.source_bytes == expected.to_byte_array(), "source transform bits exact")
		check(near.source_bytes == mid.source_bytes, "near and mid pose bytes identical")
		check(float(near.radius) > mesh.get_aabb().size.length() * .5, "WPO conservative sphere applied")
	var bad_basis := Basis.IDENTITY
	bad_basis.x.y = .2
	ns[0].set_meta("laid", [Transform3D(bad_basis, Vector3.ZERO)])
	check(candidate._capture_node(ns[0]).is_empty(), "non-source shear safely rejected")
	var params := PackedFloat32Array()
	params.resize(52)
	candidate._pack_plane(params, 0, Plane(Vector3(0,0,1), 4.0), Transform3D(Basis.IDENTITY, Vector3(0,0,2)))
	check(is_equal_approx(params[2], 1.0) and is_equal_approx(params[3], 2.15), "local plane serialization incorporates pad")
	owner.queue_free()
	await process_frame

func _guard_test() -> void:
	await _metadata_fixture()
	var world := Node3D.new()
	world.name = "Place_mist_valley"
	root.add_child(world)
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.current = true
	var result: Dictionary = candidate.attach(world, eye, null, {"max_gust":MAX_GUST})
	check(not bool(result.get("active", false)), "headless attach never active")
	check(String(result.get("reason", "")) == "not_forward_plus", "headless explicit fallback")
	candidate.detach()
	await process_frame
	check(not bool(candidate.status().get("active", false)), "headless detach safe")
	world.queue_free()
	eye.queue_free()

func _run() -> void:
	args = OS.get_cmdline_user_args()
	_cpu_fixtures()
	if "--cpu-only" in args:
		finish()
		return
	if not _load_candidate():
		finish()
		return
	if "--guard-only" in args:
		await _guard_test()
		finish()
		return
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_rendering_device() == null:
		check(false, "live requires actual Forward+ RenderingDevice; no headless visual pass")
		finish()
		return
	var profile_tag := ""
	for arg in args:
		if arg.begins_with("--profile-tag="):
			profile_tag = arg.trim_prefix("--profile-tag=")
	var user_dir := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	print("GPU_COVER_PROFILE ", user_dir)
	# Refuse the real save location. The isolated override.cfg is untracked.
	if not profile_tag.begins_with("B1QA-") or user_dir.get_file() != profile_tag:
		check(false, "actual user:// leaf must match unique --profile-tag=B1QA-*")
		finish()
		return
	if "--play" in args:
		var error := change_scene_to_file("res://Boot.tscn")
		check(error == OK, "actual Boot scene")
		print("GPU_COVER_PLAY: select 물안개 계곡, F8 toggle, F9 detach, F10 status; default original.")
		return
	var bench := ""
	var out := ""
	for arg in args:
		if arg.begins_with("--bench="):
			bench = arg.trim_prefix("--bench=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if bench != "" and bench not in ["off", "on"]:
		check(false, "bench must be off/on")
		finish()
		return
	await _actual_map(bench, out)
	finish()

func _snapshot(world: Node3D, diagnostic: bool) -> Dictionary:
	# No renderer reads here except explicit diagnostic source MultiMesh buffer.
	# Save all original fern arrays/metadata and other geometry invariants.
	var result := {"fern": [], "other": [], "solids": [], "rng": null, "mirror_mask": -1}
	for item in world.find_children("*", "GeometryInstance3D", true, false):
		var node := item as GeometryInstance3D
		var base := {"node":node, "name":node.name, "transform":node.transform, "parent":node.get_parent(),
			"layers":node.layers, "visible":node.visible, "cast":node.cast_shadow, "begin":node.visibility_range_begin,
			"end":node.visibility_range_end, "begin_margin":node.visibility_range_begin_margin,
			"end_margin":node.visibility_range_end_margin, "fade":node.visibility_range_fade_mode,
			"material":node.material_override}
		if node is MultiMeshInstance3D and node.multimesh != null:
			var mm: MultiMesh = node.multimesh
			base["mm"] = mm
			base["mesh"] = mm.mesh
			base["instance_count"] = mm.instance_count
			base["visible_count"] = mm.visible_instance_count
			var mats := []
			for i in mm.mesh.get_surface_count():
				mats.append(mm.mesh.surface_get_material(i))
			base["mesh_materials"] = mats
			if String(node.name).begins_with("ScanCover_fern_"):
				var laid: Variant = node.get_meta("laid") if node.has_meta("laid") else null
				base["meta"] = laid.duplicate(true) if laid is Array or laid is Dictionary else laid
				if diagnostic:
					base["source_buffer"] = mm.buffer
				result.fern.append(base)
				continue
		elif node is MeshInstance3D:
			base["mesh"] = node.mesh
		result.other.append(base)
	for item in world.find_children("*", "StaticBody3D", true, false):
		var node := item as StaticBody3D
		var shapes := []
		for ch in node.get_children():
			if ch is CollisionShape3D:
				shapes.append([ch, ch.shape, ch.transform, ch.disabled])
		result.solids.append([node, node.collision_layer, node.collision_mask, shapes])
	var rng = world.get("_construction_rng")
	result.rng = rng.state if rng != null else null
	var mirror = world.get("mirror")
	if mirror != null:
		result.mirror_mask = mirror.cull_mask
	return result

func _check_snapshot(world: Node3D, before: Dictionary, restored: bool) -> void:
	# Actual original objects, never compare newly allocated GPU destination
	# against source. Active may hide original; everything else stays exact.
	for group in ["fern", "other"]:
		for old in before[group]:
			var node: GeometryInstance3D = old.node
			var val: bool = is_instance_valid(node) and node.get_parent() == old.parent
			check(val, String(old.name) + " original object retained")
			if not val:
				continue
			check(node.name == old.name and node.transform == old.transform and node.layers == old.layers
				and node.cast_shadow == old.cast and node.visibility_range_begin == old.begin
				and node.visibility_range_end == old.end and node.visibility_range_begin_margin == old.begin_margin
				and node.visibility_range_end_margin == old.end_margin and node.visibility_range_fade_mode == old.fade
				and node.material_override == old.material, String(old.name) + " transforms/ranges/layers/shadow/material")
			if restored or group == "other":
				check(node.visible == old.visible, String(old.name) + " original visibility")
			if node is MultiMeshInstance3D:
				var mm: MultiMesh = node.multimesh
				var same: bool = mm == old.get("mm") and mm.mesh == old.get("mesh") and mm.instance_count == old.get("instance_count") and mm.visible_instance_count == old.get("visible_count")
				if same:
					for i in mm.mesh.get_surface_count():
						same = same and mm.mesh.surface_get_material(i) == old.mesh_materials[i]
				check(same, String(old.name) + " original source MultiMesh/mesh/materials/count")
				if group == "fern":
					check((node.get_meta("laid") if node.has_meta("laid") else null) == old.meta, String(old.name) + " original pose metadata")
					if old.has("source_buffer"):
						check(mm.buffer == old.source_buffer, String(old.name) + " original GPU source rows unchanged")
	var rng = world.get("_construction_rng")
	check(before.rng == (rng.state if rng != null else null), "construction RNG cursor unchanged")
	var mirror = world.get("mirror")
	check(mirror != null and mirror.cull_mask == before.mirror_mask, "mirror mask unchanged")
	var now := world.find_children("*", "StaticBody3D", true, false)
	check(now.size() == before.solids.size(), "static collision node count")
	for row in before.solids:
		var body: StaticBody3D = row[0]
		var ok: bool = is_instance_valid(body) and body in now and body.collision_layer == row[1] and body.collision_mask == row[2]
		if ok:
			for shape in row[3]:
				var ch: CollisionShape3D = shape[0]
				ok = ok and is_instance_valid(ch) and ch.shape == shape[1] and ch.transform == shape[2] and ch.disabled == shape[3]
		check(ok, "same static collision shapes/layers")

func _await_active(world, eye: Camera3D) -> bool:
	for i in 90:
		world.reflect_lake(eye)
		await process_frame
		var state: Dictionary = candidate.status()
		if state.get("active", false):
			print("GPU_COVER_STATUS ", state)
			return true
		if String(state.get("reason", "")) != "not_ready":
			break
	print("GPU_COVER_STATUS ", candidate.status())
	return false

# Verify the actual supplied local plane equations, not just a self-consistent
# compact count. Compare independently against live Camera3D world frustums.
func _check_live_planes(batch: Dictionary, camera: Camera3D, index: int) -> void:
	if camera == null or not (int(batch.get("view_mask", 0)) & (1 << index)):
		return
	var data: PackedByteArray = batch.get("params", PackedByteArray())
	var p: PackedFloat32Array = data.to_float32_array()
	var tf: Transform3D = batch.get("transform", Transform3D.IDENTITY)
	if p.size() < 48:
		return
	var actual := camera.get_frustum()
	var all_match := true
	for plane_i in 6:
		var k := (index * 6 + plane_i) * 4
		var n := Vector3(p[k], p[k+1], p[k+2])
		var d := float(p[k+3])
		var match_one := false
		for wp in actual:
			var local_n: Vector3 = tf.basis.transposed() * wp.normal
			var local_d: float = wp.d - wp.normal.dot(tf.origin) + PLANE_PAD
			var norm := local_n.length()
			if norm <= 0.0:
				continue
			local_n /= norm
			local_d /= norm
			# The precision tolerance is in world metres after normalization.
			var len_n := n.length()
			if len_n > 0.0 and (n / len_n).distance_to(local_n) < .0004 and absf(d / len_n - local_d) < .01:
				match_one = true
				break
		all_match = all_match and match_one
	check(all_match, String(batch.get("name", "?")) + " current view local frustum planes " + str(index))

func _check_live_source(batch: Dictionary) -> void:
	var name := String(batch.get("name", "?"))
	check(diagnostic_sources.has(name), name + " explicit original source provenance")
	if not diagnostic_sources.has(name):
		return
	var original: Dictionary = diagnostic_sources[name]
	var raw: PackedByteArray = batch.get("source", PackedByteArray())
	var expect: PackedFloat32Array = original.source_buffer
	check(raw.size() == expect.size() * 4 and raw == expect.to_byte_array(), name + " source rows match pre-attach")
	var original_raw: PackedByteArray = batch.get("original_raw", PackedByteArray())
	var expected_bytes := expect.to_byte_array()
	var original_match := false
	# Renderer may own one or two physical halves even though B1 itself is
	# disabled under temporal scaling. Check each exact full allocation half.
	if expected_bytes.size() > 0 and original_raw.size() % expected_bytes.size() == 0:
		for j in original_raw.size() / expected_bytes.size():
			original_match = original_match or original_raw.slice(j * expected_bytes.size(), (j + 1) * expected_bytes.size()) == expected_bytes
	check(original_match and bool(batch.get("original_match", original_match)), name + " original renderer rows remain identical")
	var mesh: Mesh = original.mesh
	var params_raw: PackedByteArray = batch.get("params", PackedByteArray())
	var data: PackedFloat32Array = params_raw.to_float32_array()
	if data.size() >= 52:
		var center := Vector3(data[48], data[49], data[50])
		var bound := mesh.get_aabb()
		var valid := true
		for j in 8:
			valid = valid and center.distance_to(bound.get_endpoint(j)) <= data[51] + .001
		check(valid, name + " GPU sphere contains original mesh AABB corners (wind check separate)")

func _read_diagnostic(world, eye: Camera3D, label: String) -> void:
	candidate.request_debug_readback()
	var read := {}
	for i in 60:
		world.reflect_lake(eye)
		await process_frame
		read = candidate.debug_readback()
		if read.get("ready", false):
			break
	check(read.get("ready", false), label + " diagnostic ready")
	if not read.get("ready", false):
		return
	check(read.get("errors", []).is_empty(), label + " GPU read errors empty")
	var batches: Array = read.get("batches", [])
	check(not batches.is_empty(), label + " nonempty real batches")
	var total := 0
	var capacity := 0
	for b in batches:
		_check_batch(b)
		_check_live_source(b)
		_check_live_planes(b, eye, 0)
		_check_live_planes(b, world.get("mirror"), 1)
		total += int(b.get("visible_count", 0))
		capacity += int(b.get("capacity", 0))
	check(total == int(read.get("count", -1)) and capacity == int(read.get("source_instances", -1)), label + " aggregate diagnostic")
	print("GPU_COVER_VISIBLE %s retained=%d source=%d batches=%d" % [label,total,capacity,batches.size()])

func _set_eye(world, eye: Camera3D, v: Array) -> void:
	eye.position = Vector3(v[0][0], v[0][1], v[0][2])
	eye.rotation_degrees = Vector3(v[1][0], v[1][1], v[1][2])
	if v.size() > 2:
		eye.position.y = float(world.drawn_height(eye.position.x, eye.position.z)) + 1.62
	world.reflect_lake(eye)

func _frames(world, eye: Camera3D, n: int) -> void:
	for i in n:
		world.reflect_lake(eye)
		await process_frame

func _actual_map(bench: String, out: String) -> void:
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var catalog: Script = ResourceLoader.load("res://maps/MapCatalog.gd")
	if catalog == null:
		check(false, "MapCatalog unavailable")
		return
	var world: Node3D = catalog.create("mist_valley")
	root.add_child(world)
	var eye := Camera3D.new()
	eye.fov = 70.0
	eye.far = maxf(420.0, float(world.get("view_far")) if world.get("view_far") != null else 0.0)
	root.add_child(eye)
	eye.current = true
	world.hear("day", "clear")
	var mirror: Camera3D = world.get("mirror")
	check(mirror != null, "actual Mist mirror")
	if mirror == null:
		return
	# Match the actual Lake._arrive() render-layer routing.
	var route: Script = ResourceLoader.load("res://maps/MirrorOnly.gd")
	if route != null:
		route.part(world, mirror, eye)
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	check(not views.is_empty() and views.has("spawn"), "actual canonical views")
	if views.is_empty():
		return
	_set_eye(world, eye, views.spawn)
	await _frames(world, eye, 30)
	if bench == "off" or bench == "on":
		# Timing path: no snapshot/readback, no debug diagnostics.
		if bench == "on":
			candidate.attach(world, eye, mirror, {"max_gust":MAX_GUST})
			if not await _await_active(world, eye):
				check(false, "requested benchmark candidate failed (not silently A)")
				return
		for id in views:
			_set_eye(world, eye, views[id])
			await _frames(world, eye, 120)
			var times: Array[float] = []
			var last := Time.get_ticks_usec()
			for i in 300:
				world.reflect_lake(eye)
				await process_frame
				var now := Time.get_ticks_usec()
				times.append((now-last)/1000.0)
				last = now
			times.sort()
			print("GPU_COVER_BENCH %s %s internal_ms p50=%.3f p95=%.3f p99=%.3f" % [bench,id,times[150],times[284],times[296]]) # not PresentMon
			if out != "":
				DirAccess.make_dir_recursive_absolute(out)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [bench,id]))
		candidate.detach()
		return
	var before := _snapshot(world, true)
	check(not before.fern.is_empty(), "real ScanCover fern batches found")
	if before.fern.is_empty():
		return
	for item in before.fern:
		diagnostic_sources[String(item.name)] = item
	check(root.use_taa == false and root.scaling_3d_mode != Viewport.SCALING_3D_MODE_FSR2, "default candidate supported AA state")
	candidate.attach(world, eye, mirror, {"max_gust":MAX_GUST})
	if not await _await_active(world, eye):
		check(false, "candidate activates on actual map")
		return
	_check_snapshot(world, before, false)
	for id in views:
		_set_eye(world, eye, views[id])
		await _frames(world, eye, 2)
		await _read_diagnostic(world, eye, id)
	# Change every frame: no delayed/cached eye frustum may persist. A GPU
	# diagnostic is expressly a debug test, never use in measured frame loop.
	var first_frame: int = candidate.status().get("frames", 0)
	for turn in [0.0, 180.0, -90.0, 90.0, 0.0, 180.0, 0.0, 180.0]:
		eye.rotation_degrees.y = turn
		world.reflect_lake(eye)
		await process_frame
	check(candidate.status().get("frames", 0) > first_frame, "fast consecutive turns updated render callback")
	for turn in [0.0, 180.0, -90.0, 90.0, 0.0]:
		eye.rotation_degrees.y = turn
		world.reflect_lake(eye)
		await process_frame
		await _read_diagnostic(world, eye, "fast_turn_%.0f" % turn)
	candidate.detach()
	await _frames(world, eye, 5)
	_check_snapshot(world, before, true)
	check(not candidate.status().get("active", false), "detached inactive")
	# Both feature guards must fail closed and leave all originals intact.
	root.use_taa = true
	candidate.attach(world, eye, mirror, {"max_gust":MAX_GUST})
	await _frames(world, eye, 4)
	check(candidate.status().get("reason", "") == "motion_vectors" and not candidate.status().get("active", false), "TAA fallback")
	candidate.detach()
	root.use_taa = false
	var mode := root.scaling_3d_mode
	var scale := root.scaling_3d_scale
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	root.scaling_3d_scale = 0.8
	candidate.attach(world, eye, mirror, {"max_gust":MAX_GUST})
	await _frames(world, eye, 4)
	check(candidate.status().get("reason", "") == "motion_vectors" and not candidate.status().get("active", false), "FSR2 fallback")
	candidate.detach()
	root.scaling_3d_mode = mode
	root.scaling_3d_scale = scale
	await _frames(world, eye, 5)
	_check_snapshot(world, before, true)
	# Lifecycle attach-detach and world destruction while feature active.
	candidate.attach(world, eye, mirror, {"max_gust":MAX_GUST})
	check(await _await_active(world, eye), "repeat attach")
	world.queue_free()
	await process_frame
	await process_frame
	candidate.detach()
	check(not candidate.status().get("active", false), "detach after map free")
	eye.queue_free()

# Actual gameplay mode: manually select Mist; do not attach other maps.
# F8 experimental ON/OFF; F9 unconditional restore; F10 prints status only.
func _process(_delta: float) -> bool:
	if not "--play" in args or candidate == null:
		return false
	var found := root.find_child("Place_mist_valley", true, false) as Node3D
	var eye := root.get_camera_3d()
	if not is_instance_valid(play_world) or found != play_world or eye != play_cam:
		if selected:
			candidate.detach()
		play_world = found
		play_cam = eye
		selected = false
		play_watch_frames = 0
	else:
		play_watch_frames += 1
	var f8 := Input.is_physical_key_pressed(KEY_F8)
	var f9 := Input.is_physical_key_pressed(KEY_F9)
	var f10 := Input.is_physical_key_pressed(KEY_F10)
	if f8 and not key8:
		if selected:
			candidate.detach()
			selected = false
		elif is_instance_valid(play_world) and is_instance_valid(play_cam) and play_world.is_node_ready() and play_watch_frames > 60:
			var mirror: Camera3D = play_world.get("mirror")
			if mirror != null:
				print("GPU_COVER_PLAY ", candidate.attach(play_world, play_cam, mirror, {"max_gust":MAX_GUST}))
				selected = true
		else:
			print("GPU_COVER_PLAY select Mist and wait until ready")
	if f9 and not key9:
		candidate.detach()
		selected = false
	if f10 and not key10:
		print("GPU_COVER_PLAY ", candidate.status())
	key8 = f8
	key9 = f9
	key10 = f10
	return false
