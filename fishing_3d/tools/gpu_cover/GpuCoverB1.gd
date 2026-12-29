extends RefCounted
## B1 experiment only: GPU frustum compaction of the constructed Mist fern
## MultiMeshes. Original cells, distances, materials, poses and metadata stay
## in place. Original shadows are never hidden. No CPU readback during rendering.
const SHADER_PATH := "res://tools/gpu_cover/gpu_cover_b1.glsl"
const TREE_SHADER := "res://maps/photoreal/TreeScan.gdshader"
const PREFIX := "ScanCover_fern_"
const MAX_GUST := 1.0
const PLANE_PAD := 0.15
const PARAM_BYTES := 208
var _world: Node3D
var _eye: Camera3D
var _mirror: Camera3D
var _rows: Array[Dictionary] = []
var _generation := 0
var _ready := false
var _active := false
var _reason := "detached"
var _frames := 0
var _skipped_shadow := 0
var _skipped_other := 0
var _source_instances := 0
var _quality_nodes: Array[Node] = []
var _debug: Dictionary = {"ready": false}
# Render-thread only. Keep source resources alive on main until queued cleanup.
var _rt_rows: Array[Dictionary] = []
var _rd: RenderingDevice
var _shader := RID()
var _pipeline := RID()
var _rt_generation := -1
var _rt_failed := false
var _rt_last_params: Array[PackedByteArray] = []
var _rt_last_masks: Array[int] = []

func status() -> Dictionary:
	return {"active": _active, "reason": _reason, "replaced_nodes": _rows.size(),
		"source_instances": _source_instances, "skipped_shadow": _skipped_shadow,
		"skipped_other": _skipped_other, "frames": _frames}

func _quality_reason() -> String:
	if RenderingServer.get_current_rendering_method() != "forward_plus" or DisplayServer.get_name() == "headless":
		return "not_forward_plus"
	if not is_instance_valid(_world) or not is_instance_valid(_eye) or not is_instance_valid(_mirror):
		return "missing_camera"
	if not _world.is_inside_tree() or not _eye.is_inside_tree() or not _mirror.is_inside_tree():
		return "missing_camera"
	# The caller may not override existing graphics settings for an experiment.
	for n in _quality_nodes:
		if not is_instance_valid(n): continue
		if n is Viewport:
			var vp := n as Viewport
			# Only bilinear and spatial FSR are allowed. Temporal scaling, TAA
			# and debug motion vectors need the original stable instance slots.
			if vp.use_taa or vp.debug_draw == Viewport.DEBUG_DRAW_MOTION_VECTORS or vp.scaling_3d_mode not in [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR]:
				return "motion_vectors"
			var cam := vp.get_camera_3d()
			if is_instance_valid(cam) and cam not in [_eye, _mirror] and cam.get_world_3d() == _world.get_world_3d():
				return "extra_view"
		elif n is Camera3D or n is WorldEnvironment:
			var compositor: Variant = n.get("compositor")
			if compositor is Compositor:
				for effect in compositor.compositor_effects:
					if effect != null and effect.enabled and effect.needs_motion_vectors:
						return "motion_vectors"
		elif n is ReflectionProbe:
			var probe := n as ReflectionProbe
			if probe.get_world_3d() == _world.get_world_3d() and probe.visible:
				return "extra_view"
	# Mist base gust .5; WeatherLook max multiplier .72/.40 => .9.
	# Beyond this explicitly bounded WPO envelope, restore the original.
	if absf(float(_world.get("gust"))) > MAX_GUST:
		return "wind_out_of_envelope"
	return ""

func _material_margin(mat: Material, ratio1: float = 1.84/.405, ratio2: float = 1.84*1.84/.405, inverse_min: float = 1.0/.405) -> float:
	# Exact source TreeScan/Wind bound at base 9758d4eb. The Mist fern
	# recipe has scale_y <=1.84, min singular scale >=.405 (Seat only
	# adjusts Y position). Shader's world displacement: lean<=3.265,
	# cross<=1.061, gain<=1.45, |gust|<=1; use sum bound instead of norm.
	if not mat is ShaderMaterial:
		return -1.0
	var sm := mat as ShaderMaterial
	if sm.shader == null or sm.shader.resource_path != TREE_SHADER:
		return -1.0
	var h := float(sm.get_shader_parameter("piece_height"))
	var stiffness := float(sm.get_shader_parameter("stiffness"))
	var bend := absf(float(sm.get_shader_parameter("bend")))
	if not is_finite(h) or not is_finite(stiffness) or not is_finite(bend) or h <= 0.0 or stiffness < 2.2 - 0.00001 or bend > .40001 or float(sm.get_shader_parameter("parting")) != 0.0:
		return -1.0
	var tip_per_y_scale := Vector2(3.265, 1.061).length() * 1.45 * MAX_GUST / stiffness * h * bend
	# Bound the ratio for each original pose, not unrelated global extremes.
	# bough <=.055*1.4*gust; shiver <=.013*1.45*gust
	return tip_per_y_scale * ratio1 + .4 * tip_per_y_scale * tip_per_y_scale * ratio2 + (.077 + .038) * inverse_min + .02

func _orthogonal(b: Basis) -> bool:
	var x := b.x.normalized()
	var y := b.y.normalized()
	var z := b.z.normalized()
	return absf(x.dot(y)) <= .0001 and absf(x.dot(z)) <= .0001 and absf(y.dot(z)) <= .0001

func _capture_node(n: MultiMeshInstance3D) -> Dictionary:
	var mm := n.multimesh
	if n.has_meta("trunk") or mm == null or mm.mesh == null or mm.instance_count <= 0 or mm.visible_instance_count not in [-1, mm.instance_count]:
		return {}
	if mm.transform_format != MultiMesh.TRANSFORM_3D or not n.is_visible_in_tree():
		return {}
	# Original source cell transforms are static. If a future map changes this
	# contract, fail open instead of doing stale GPU culling.
	if not n.global_basis.is_equal_approx(Basis.IDENTITY) or n.visibility_parent != NodePath(""):
		return {}
	var mesh := mm.mesh
	if mesh.get_surface_count() <= 0:
		return {}
	var mats: Array[Material] = []
	for i in mesh.get_surface_count():
		# This source GLB's exact import config disables internal LODs.
		# TreeScan uses vertex animation and alpha scissor; engine's
		# shared shadow material path cannot replace its depth surface.
		var material: Material = n.material_override if n.material_override != null else mesh.surface_get_material(i)
		if _material_margin(material) < 0.0 or material.next_pass != null:
			return {}
		if not mats.has(material): mats.append(material)
	if n.material_overlay != null or n.transparency != 0.0:
		return {}
	var mesh_aabb := mesh.get_aabb()
	# L0 carries the exact CPU transforms via WaterBlocks.laid. L1 was
	# built from the identical cell transforms in ScanCover.spread().
	# This avoids ever downloading the renderer's source buffer at attach.
	if mm.use_colors or mm.use_custom_data:
		return {}
	var pose_node: Node = n
	if not n.has_meta("laid"):
		var name_text := str(n.name)
		if not name_text.ends_with("_1"):
			return {}
		pose_node = n.get_parent().get_node_or_null(NodePath(name_text.substr(0, name_text.length() - 1) + "0"))
	if pose_node == null or not pose_node.has_meta("laid"):
		return {}
	var poses: Array = pose_node.get_meta("laid")
	if poses.size() != mm.instance_count:
		return {}
	var packed := PackedFloat32Array()
	packed.resize(poses.size() * 12)
	var source_aabb := AABB()
	var ratio1 := 0.0
	var ratio2 := 0.0
	var inverse_min := 0.0
	var max_scale := 0.0
	for i in poses.size():
		var t: Transform3D = poses[i]
		# Basis.scaled() in Mist's recipe scales ROWS (world scale), so
		# nonuniform rows are orthogonal even when columns aren't. Accept
		# either orthogonal rows or columns; their lengths are the actual
		# singular values. Arbitrary shear is outside this B1 source scope.
		var tr := t.basis.transposed()
		var axes := t.basis
		if not _orthogonal(axes):
			axes = tr
			if not _orthogonal(axes): return {}
		var scales := Vector3(axes.x.length(), axes.y.length(), axes.z.length())
		var lo := minf(scales.x, minf(scales.y, scales.z))
		var hi := maxf(scales.x, maxf(scales.y, scales.z))
		var y_scale := t.basis.y.length()
		if lo < .405 - .00001 or hi > 2.21 or y_scale > 1.84 + .00001:
			return {}
		ratio1 = maxf(ratio1, y_scale / lo)
		ratio2 = maxf(ratio2, y_scale * y_scale / lo)
		inverse_min = maxf(inverse_min, 1.0 / lo)
		max_scale = maxf(max_scale, hi)
		var at := i * 12
		var vals := [tr.x.x,tr.x.y,tr.x.z,t.origin.x,tr.y.x,tr.y.y,tr.y.z,t.origin.y,tr.z.x,tr.z.y,tr.z.z,t.origin.z]
		for j in 12: packed[at+j] = vals[j]
		var box: AABB = t * mesh_aabb
		source_aabb = box if i == 0 else source_aabb.merge(box)
	var margins := 0.0
	for mat in mats: margins = maxf(margins, _material_margin(mat, ratio1, ratio2, inverse_min))
	var radius := mesh_aabb.size.length() * .5 + margins
	if mm.custom_aabb != AABB(): source_aabb = mm.custom_aabb
	if n.custom_aabb != AABB(): source_aabb = n.custom_aabb
	if source_aabb == AABB() or not is_finite(radius) or radius <= 0.0:
		return {}
	# Keep the exact source AABB centre for Godot's existing cell LOD windows.
	# Only expand symmetrically, for the conservative WPO envelope.
	var bound := source_aabb.grow(margins * max_scale)
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	return {"node": n, "name": str(n.name), "visible": n.visible,
		"source_mm": mm, "mesh": mesh, "original_instance": n.get_instance(), "source_rid": mm.get_rid(), "source_bytes": packed.to_byte_array(), "mesh_rid": mesh.get_rid(),
		"count": mm.instance_count, "stride": stride, "colors": mm.use_colors,
		"custom": mm.use_custom_data, "surfaces": mesh.get_surface_count(),
		"center": mesh_aabb.get_center(), "radius": radius, "bound": bound,
		"transform": n.global_transform, "scenario": n.get_world_3d().scenario,
		"layers": n.layers, "begin": n.visibility_range_begin,
		"end": n.visibility_range_end, "begin_margin": n.visibility_range_begin_margin,
		"end_margin": n.visibility_range_end_margin, "fade": n.visibility_range_fade_mode,
		"lod_bias": n.lod_bias, "extra_margin": n.extra_cull_margin,
		"gi_mode": n.gi_mode, "ignore_occlusion": n.ignore_occlusion_culling,
		"sorting_offset": n.sorting_offset, "sorting_use_aabb_center": n.sorting_use_aabb_center,
		"material": n.material_override.get_rid() if n.material_override != null else RID()}

func _quality_add(n: Node) -> void:
	if n is Viewport or n is Camera3D or n is WorldEnvironment or n is ReflectionProbe:
		if not _quality_nodes.has(n): _quality_nodes.append(n)

func _quality_remove(n: Node) -> void:
	_quality_nodes.erase(n)

func _quality_collect() -> void:
	_quality_nodes.clear()
	if not is_instance_valid(_world) or not _world.is_inside_tree(): return
	var pending: Array[Node] = [_world.get_tree().root]
	while not pending.is_empty():
		var n: Node = pending.pop_back()
		_quality_add(n)
		pending.append_array(n.get_children())

func attach(world: Node3D, camera: Camera3D, mirror: Camera3D = null, options: Dictionary = {}) -> Dictionary:
	detach()
	_world = world
	_eye = camera
	_mirror = mirror if mirror != null else world.get("mirror") as Camera3D if is_instance_valid(world) else null
	_frames = 0
	_source_instances = 0
	_skipped_shadow = 0
	_skipped_other = 0
	_quality_collect()
	_reason = _quality_reason()
	if not _reason.is_empty():
		return status()
	if str(world.get("place_id")) != "mist_valley":
		_reason = "wrong_place"
		return status()
	# Guard exact imported fixed-LOD fern source, not arbitrary MultiMeshes.
	var config := ConfigFile.new()
	if config.load("res://assets/photoreal/understory/fern.glb.import") != OK or bool(config.get_value("params", "meshes/generate_lods", true)):
		_reason = "surface_lod_unknown"
		return status()
	var max_batches: int = maxi(1, int(options.get("max_batches", 2147483647)))
	for candidate in world.find_children(PREFIX + "*", "MultiMeshInstance3D", true, false):
		var n := candidate as MultiMeshInstance3D
		if n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_skipped_shadow += 1
			continue
		var row := _capture_node(n)
		if row.is_empty() or _rows.size() >= max_batches:
			_skipped_other += 1
			continue
		_rows.append(row)
		_source_instances += int(row.count)
	if _rows.is_empty():
		_reason = "no_eligible_nodes"
		return status()
	var shader_file := load(SHADER_PATH) as RDShaderFile
	if shader_file == null:
		_rows.clear()
		_source_instances = 0
		_reason = "shader_unavailable"
		return status()
	var spirv: RDShaderSPIRV = shader_file.get_spirv()
	if spirv == null or not spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE).is_empty():
		_rows.clear()
		_source_instances = 0
		_reason = "shader_compile_error"
		return status()
	_reason = "not_ready"
	var gen := _generation
	# Queue setup after source construction. Original remains visible until
	# setup succeeds and pre-draw compaction is scheduled.
	RenderingServer.call_on_render_thread(_setup_rt.bind(gen, _rows.duplicate(), spirv))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	world.tree_exiting.connect(detach, CONNECT_ONE_SHOT)
	world.get_tree().node_added.connect(_quality_add)
	world.get_tree().node_removed.connect(_quality_remove)
	return status()

func _uniform(binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(rid)
	return u

func _setup_rt(gen: int, records: Array, spirv: RDShaderSPIRV) -> void:
	_dispose_rt()
	_rt_generation = gen
	_rt_failed = false
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_setup_done.call_deferred(gen, false, "no_rendering_device")
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		_setup_done.call_deferred(gen, false, "shader_create_failed")
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		_dispose_rt()
		_setup_done.call_deferred(gen, false, "pipeline_create_failed")
		return
	for record: Dictionary in records:
		var row := record.duplicate()
		var src := _rd.storage_buffer_create(row.source_bytes.size(), row.source_bytes)
		if not src.is_valid():
			_dispose_rt()
			_setup_done.call_deferred(gen, false, "source_buffer_create_failed")
			return
		row.source_buffer = src
		row.dest_mm = RenderingServer.multimesh_create()
		RenderingServer.multimesh_allocate_data(row.dest_mm, row.count, RenderingServer.MULTIMESH_TRANSFORM_3D, row.colors, row.custom, true)
		RenderingServer.multimesh_set_mesh(row.dest_mm, row.mesh_rid)
		RenderingServer.multimesh_set_custom_aabb(row.dest_mm, row.bound)
		# CPU gate remains capacity >0. GPU updates command counts only.
		RenderingServer.multimesh_set_visible_instances(row.dest_mm, row.count)
		row.dest_buffer = RenderingServer.multimesh_get_buffer_rd_rid(row.dest_mm)
		row.commands = RenderingServer.multimesh_get_command_buffer_rd_rid(row.dest_mm)
		_rt_rows.append(row)
		if not row.dest_buffer.is_valid() or not row.commands.is_valid():
			_dispose_rt()
			_setup_done.call_deferred(gen, false, "destination_size")
			return
		var zeros := PackedByteArray()
		zeros.resize(PARAM_BYTES)
		row.params = _rd.storage_buffer_create(PARAM_BYTES, zeros)
		row.counter = _rd.storage_buffer_create(4, PackedInt32Array([0]).to_byte_array())
		var uniforms: Array[RDUniform] = [_uniform(0, src), _uniform(1, row.dest_buffer), _uniform(2, row.counter), _uniform(3, row.commands), _uniform(4, row.params)]
		row.uniform_set = _rd.uniform_set_create(uniforms, _shader, 0)
		if not row.uniform_set.is_valid():
			_dispose_rt()
			_setup_done.call_deferred(gen, false, "uniform_create_failed")
			return
		row.instance = RenderingServer.instance_create2(row.dest_mm, row.scenario)
		RenderingServer.instance_set_visible(row.instance, false)
		RenderingServer.instance_set_transform(row.instance, row.transform)
		RenderingServer.instance_set_layer_mask(row.instance, row.layers)
		RenderingServer.instance_geometry_set_cast_shadows_setting(row.instance, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		RenderingServer.instance_geometry_set_visibility_range(row.instance, row.begin, row.end, row.begin_margin, row.end_margin, row.fade)
		RenderingServer.instance_geometry_set_lod_bias(row.instance, row.lod_bias)
		RenderingServer.instance_set_extra_visibility_margin(row.instance, row.extra_margin)
		RenderingServer.instance_set_pivot_data(row.instance, row.sorting_offset, row.sorting_use_aabb_center)
		RenderingServer.instance_geometry_set_flag(row.instance, RenderingServer.INSTANCE_FLAG_USE_BAKED_LIGHT, row.gi_mode == GeometryInstance3D.GI_MODE_STATIC)
		RenderingServer.instance_geometry_set_flag(row.instance, RenderingServer.INSTANCE_FLAG_USE_DYNAMIC_GI, row.gi_mode == GeometryInstance3D.GI_MODE_DYNAMIC)
		RenderingServer.instance_geometry_set_flag(row.instance, RenderingServer.INSTANCE_FLAG_IGNORE_OCCLUSION_CULLING, row.ignore_occlusion)
		if row.material.is_valid():
			RenderingServer.instance_geometry_set_material_override(row.instance, row.material)
	_setup_done.call_deferred(gen, true, "not_ready")

func _setup_done(gen: int, ok: bool, reason: String) -> void:
	if gen != _generation:
		return
	_ready = ok
	_reason = reason
	if not ok:
		_restore_originals()

func _pack_plane(planes: PackedFloat32Array, index: int, plane: Plane, xf: Transform3D) -> void:
	var n := xf.basis.transposed() * plane.normal
	planes[index * 4] = n.x
	planes[index * 4 + 1] = n.y
	planes[index * 4 + 2] = n.z
	planes[index * 4 + 3] = plane.d - plane.normal.dot(xf.origin) + PLANE_PAD

func _pre_draw() -> void:
	var state := _quality_reason()
	if not state.is_empty():
		_reason = state
		_restore_originals()
		RenderingServer.call_on_render_thread(_visibility_rt.bind(_generation, false))
		return
	if not _ready:
		return
	var main: Array[Plane] = _eye.get_frustum()
	var reflected: Array[Plane] = _mirror.get_frustum()
	var packets: Array[PackedByteArray] = []
	var masks: Array[int] = []
	for row in _rows:
		var node: MultiMeshInstance3D = row.node
		if not is_instance_valid(node) or not node.is_inside_tree() or node.global_transform != row.transform or node.multimesh != row.source_mm:
			_reason = "source_changed"
			_restore_originals()
			RenderingServer.call_on_render_thread(_visibility_rt.bind(_generation, false))
			return
		var values := PackedFloat32Array()
		values.resize(52)
		var mask := 0
		if main.size() == 6 and reflected.size() == 6:
			for i in 6:
				_pack_plane(values, i, main[i], row.transform)
				_pack_plane(values, i + 6, reflected[i], row.transform)
			if (_eye.cull_mask & int(row.layers)) != 0: mask |= 1
			if (_mirror.cull_mask & int(row.layers)) != 0: mask |= 2
		# Invalid projections or no matching view: fail open in shader.
		var center: Vector3 = row.center
		values[48] = center.x
		values[49] = center.y
		values[50] = center.z
		values[51] = row.radius
		packets.append(values.to_byte_array())
		masks.append(mask)
	# Same queued operation stream as draw(). No deferred frame lag.
	if not _active:
		for row in _rows:
			var node: MultiMeshInstance3D = row.node
			node.hide()
	RenderingServer.call_on_render_thread(_dispatch_rt.bind(_generation, packets, masks))
	_active = true
	_reason = "active"
	_frames += 1

func _dispatch_failed_rt(gen: int, reason: String) -> void:
	# A failure after the main thread hid sources must not blank the map
	# for this frame. Restore original RS instances before any draw.
	if gen == _rt_generation:
		_rt_failed = true
		for row in _rt_rows:
			if row.has("instance"): RenderingServer.instance_set_visible(row.instance, false)
			if row.original_instance.is_valid(): RenderingServer.instance_set_visible(row.original_instance, bool(row.visible))
	_dispatch_failed_main.call_deferred(gen, reason)

func _dispatch_failed_main(gen: int, reason: String) -> void:
	if gen != _generation: return
	_ready = false
	_restore_originals()
	_reason = reason

func _dispatch_rt(gen: int, packets: Array[PackedByteArray], masks: Array[int]) -> void:
	if gen == _rt_generation and _rt_failed:
		return
	if gen != _rt_generation or not _pipeline.is_valid() or packets.size() != _rt_rows.size() or masks.size() != _rt_rows.size():
		_dispatch_failed_rt(gen, "dispatch_not_ready")
		return
	if not _rd.compute_pipeline_is_valid(_pipeline):
		_dispatch_failed_rt(gen, "dispatch_pipeline_invalid")
		return
	# Validate/upload every batch first, so no replacement is exposed with
	# stale/partial data if one upload or descriptor fails.
	for i in _rt_rows.size():
		var row: Dictionary = _rt_rows[i]
		if not _rd.uniform_set_is_valid(row.uniform_set) or packets[i].size() != PARAM_BYTES or _rd.buffer_update(row.params, 0, PARAM_BYTES, packets[i]) != OK:
			_dispatch_failed_rt(gen, "dispatch_upload_failed")
			return
	_rt_last_params = packets
	_rt_last_masks = masks
	for i in _rt_rows.size():
		var row: Dictionary = _rt_rows[i]
		# Same main RD; RD graph tracks storage writes and indirect/vertex
		# reads. Buffer updates outside compute lists. No submit/sync.
		var list := _rd.compute_list_begin()
		if list == RenderingDevice.INVALID_ID:
			_dispatch_failed_rt(gen, "dispatch_list_failed")
			return
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, row.uniform_set, 0)
		for stage in 3:
			var args := PackedInt32Array([stage, row.count, row.count, row.surfaces, masks[i], row.stride, 0, 0]).to_byte_array()
			_rd.compute_list_set_push_constant(list, args, args.size())
			var group := 1 if stage == 0 else ceili(float(row.count) / 64.0) if stage == 1 else ceili(float(row.surfaces) / 64.0)
			_rd.compute_list_dispatch(list, group, 1, 1)
			if stage < 2:
				_rd.compute_list_add_barrier(list)
		_rd.compute_list_end()
	for row in _rt_rows:
		RenderingServer.instance_set_visible(row.instance, true)

func _visibility_rt(gen: int, enabled: bool) -> void:
	if gen != _rt_generation:
		return
	for row in _rt_rows:
		if row.has("instance"):
			RenderingServer.instance_set_visible(row.instance, enabled)

func _restore_originals() -> void:
	for row in _rows:
		var n: MultiMeshInstance3D = row.node
		if is_instance_valid(n):
			n.visible = bool(row.visible)
	_active = false

func detach() -> void:
	var keep_alive := _rows.duplicate()
	_restore_originals()
	if RenderingServer.frame_pre_draw.is_connected(_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	if is_instance_valid(_world) and _world.tree_exiting.is_connected(detach):
		_world.tree_exiting.disconnect(detach)
	if is_instance_valid(_world) and _world.is_inside_tree():
		var tree := _world.get_tree()
		if tree.node_added.is_connected(_quality_add): tree.node_added.disconnect(_quality_add)
		if tree.node_removed.is_connected(_quality_remove): tree.node_removed.disconnect(_quality_remove)
	_quality_nodes.clear()
	_generation += 1
	_ready = false
	_rows.clear()
	_reason = "detached"
	_source_instances = 0
	_debug = {"ready": false}
	# Bind retained references until the render-thread consumer is destroyed.
	RenderingServer.call_on_render_thread(_dispose_after.bind(keep_alive))
	_world = null
	_eye = null
	_mirror = null

func _dispose_after(_keep_alive: Array) -> void:
	_dispose_rt()

func _dispose_rt() -> void:
	for row in _rt_rows:
		if row.has("instance"):
			RenderingServer.free_rid(row.instance)
		if _rd != null:
			for k in ["uniform_set", "counter", "params", "source_buffer"]:
				if row.has(k) and row[k].is_valid():
					_rd.free_rid(row[k])
		if row.has("dest_mm") and row.dest_mm.is_valid():
			# Renderer owns destination/source RD buffer handles. Never free
			# borrowed buffers or source resources.
			RenderingServer.free_rid(row.dest_mm)
	_rt_rows.clear()
	_rt_last_params.clear()
	_rt_last_masks.clear()
	if _rd != null:
		if _pipeline.is_valid(): _rd.free_rid(_pipeline)
		if _shader.is_valid(): _rd.free_rid(_shader)
	_pipeline = RID()
	_shader = RID()
	_rt_generation = -1
	_rt_failed = false

## Diagnostic only, never invoked by frame callbacks. The caller requests once
## after a rendered frame and polls debug_readback(). buffer_get_data stalls.
func request_debug_readback() -> void:
	_debug = {"ready": false}
	if not _active:
		_debug = {"ready": true, "batches": [], "count": 0, "source_instances": _source_instances, "errors": ["inactive"]}
		return
	RenderingServer.call_on_render_thread(_debug_rt.bind(_generation))

func _debug_rt(gen: int) -> void:
	if gen != _rt_generation or _rt_last_params.size() != _rt_rows.size():
		_debug_done.call_deferred(gen, {"ready": true, "batches": [], "count": 0, "source_instances": 0, "errors": ["no_completed_dispatch"]})
		return
	var batches: Array = []
	var total := 0
	var capacities := 0
	var errors: Array[String] = []
	for i in _rt_rows.size():
		var row: Dictionary = _rt_rows[i]
		var command_bytes := _rd.buffer_get_data(row.commands)
		var counter_bytes := _rd.buffer_get_data(row.counter)
		var visible := int(counter_bytes.decode_u32(0)) if counter_bytes.size() >= 4 else -1
		var counts: Array[int] = []
		if command_bytes.size() == int(row.surfaces) * 20:
			for s in row.surfaces:
				counts.append(command_bytes.decode_u32(s * 20 + 4))
		else:
			errors.append(str(row.name) + ":command_size")
		if visible < 0 or visible > int(row.count):
			errors.append(str(row.name) + ":counter")
		var selected := mini(maxi(0, visible), int(row.count))
		var dst := _rd.buffer_get_data(row.dest_buffer)
		var src := _rd.buffer_get_data(row.source_buffer)
		var original_rid := RenderingServer.multimesh_get_buffer_rd_rid(row.source_rid)
		var original_raw := _rd.buffer_get_data(original_rid) if original_rid.is_valid() else PackedByteArray()
		var original_match := original_raw.size() == src.size() and original_raw == src
		if original_raw.size() == src.size() * 2:
			original_match = original_raw.slice(0, src.size()) == src or original_raw.slice(src.size()) == src
		if not original_match:
			errors.append(str(row.name) + ":original_pose_bytes_mismatch")
		batches.append({"name": row.name, "capacity": row.count, "visible_count": selected,
			"view_mask": _rt_last_masks[i], "stride_floats": row.stride, "surface_counts": counts,
			"command_bytes": command_bytes, "compact": dst.slice(0, selected * int(row.stride) * 4),
			"source": src, "original_raw": original_raw, "original_match": original_match, "params": _rt_last_params[i], "transform": row.transform})
		total += selected
		capacities += int(row.count)
	_debug_done.call_deferred(gen, {"ready": true, "batches": batches, "count": total, "source_instances": capacities, "errors": errors})

func _debug_done(gen: int, value: Dictionary) -> void:
	if gen == _generation:
		_debug = value

func debug_readback() -> Dictionary:
	return _debug
