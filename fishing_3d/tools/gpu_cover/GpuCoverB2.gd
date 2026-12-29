extends "res://tools/gpu_cover/GpuCoverB1.gd"
## B2 experimental continuation. B1 stays unchanged.
## b1 = old per-batch submission; b1_fast = shared world planes and direct
## destinations using the grouped kernel; packed = 3 global dispatches + 2N
## copies; tree_lod = packed + exclusive per-tree main-only distance bands.
const SOURCE_PATH := "res://tools/gpu_cover/GpuCoverB2Source.gd"
const B2_SHADER := "res://tools/gpu_cover/gpu_cover_b2.glsl"
const MODES := ["b1", "b1_fast", "packed", "tree_lod"]
const VIEW_BYTES := 208
const GROUP_BYTES := 112
var _mode := "b1"
var _scope := ""
var _coverage: Dictionary = {}
var _gpu_capture := false
var _eye_mask := 0
var _mirror_mask := 0
var _perf_mutex := Mutex.new()
var _perf_gen := -1
var _perf: Dictionary = {}
var _rt_mode := "b1"
var _rt_capture := false
var _rt_views := RID()
var _rt_extra: Array[RID] = []
var _rt_arena: Dictionary = {}
var _rt_world_packet := PackedByteArray()
var _rt_gpu_frame := -1
var _rt_command_total := 0

func status() -> Dictionary:
	var out := super.status()
	out.mode = _mode
	out.scope = _scope
	out.coverage = _coverage.duplicate(true)
	out.timings = perf_snapshot()
	return out

func frame_active(expected_mode: String) -> bool:
	return _active and _reason == "active" and _mode == expected_mode and _source_instances > 0

func perf_snapshot() -> Dictionary:
	_perf_mutex.lock()
	var out := _perf.duplicate(true)
	_perf_mutex.unlock()
	var copy := out.duplicate()
	out.timings = copy
	return out

func _perf_reset(gen: int) -> void:
	_perf_mutex.lock()
	_perf_gen = gen
	_perf = {"packet_us":0, "enqueue_us":0, "queue_wait_us":0,
		"render_cpu_us":0, "packet_bytes":0, "dispatches":0, "copies":0,
		"copy_bytes":0, "draw_commands":0, "inline_enqueues":0,
		"render_frames":0, "timing_frames":0, "gpu_samples":0,
		"gpu_compute_ns":0, "gpu_copy_ns":0, "gpu_total_ns":0, "gpu_frame_ids":[]}
	_perf_mutex.unlock()

func _perf_add(gen: int, values: Dictionary) -> void:
	_perf_mutex.lock()
	if gen == _perf_gen:
		for k in values: _perf[k] = int(_perf.get(k,0)) + int(values[k])
	_perf_mutex.unlock()

func _quality_reason() -> String:
	var base := super._quality_reason()
	if not base.is_empty(): return base
	if _world.get("mirror") != _mirror or _eye.get_world_3d() != _world.get_world_3d() or _mirror.get_world_3d() != _world.get_world_3d():
		return "wrong_camera"
	if _eye.get_viewport().get_camera_3d() != _eye or _mirror.get_viewport().get_camera_3d() != _mirror:
		return "wrong_camera"
	var gust: Variant = _world.get("gust")
	if gust == null or not is_finite(float(gust)):
		return "wind_out_of_envelope"
	return ""

func attach(world: Node3D, camera: Camera3D, mirror: Camera3D = null, options: Dictionary = {}) -> Dictionary:
	detach()
	_mode = str(options.get("mode", "b1"))
	_gpu_capture = bool(options.get("gpu_capture", false))
	_world = world
	_eye = camera
	_mirror = mirror if mirror != null else world.get("mirror") as Camera3D if is_instance_valid(world) else null
	_scope = str(world.get("place_id")) if is_instance_valid(world) else ""
	_frames = 0
	_source_instances = 0
	_coverage = {}
	_skipped_shadow = 0
	_skipped_other = 0
	_perf_reset(_generation)
	_quality_collect()
	_reason = _quality_reason()
	if not _reason.is_empty(): return status()
	if _mode not in MODES:
		_reason = "bad_mode"
		return status()
	if _scope not in ["mist_valley", "sanbit_reservoir"] or (_mode == "tree_lod" and _scope != "sanbit_reservoir"):
		_reason = "wrong_place"
		return status()
	_eye_mask = _eye.cull_mask
	_mirror_mask = _mirror.cull_mask
	var cap := maxi(1, int(options.get("max_batches", 2147483647)))
	if _scope == "mist_valley":
		# Exactly B1 selection for A/B of the submission structure, including
		# its unchanged conservative bounds and eligibility rules.
		var config := ConfigFile.new()
		if config.load("res://assets/photoreal/understory/fern.glb.import") != OK or bool(config.get_value("params", "meshes/generate_lods", true)):
			_reason = "surface_lod_unknown"
			return status()
		for candidate in world.find_children(PREFIX + "*", "MultiMeshInstance3D", true, false):
			var n := candidate as MultiMeshInstance3D
			if n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_skipped_shadow += 1
				continue
			var row := _capture_node(n)
			if row.is_empty() or _rows.size() >= cap:
				_skipped_other += 1
				continue
			row.family = str(n.get_path())
			row.lod = 0 if n.visibility_range_begin <= 0.0 else 1
			row.routing = "cover"
			_rows.append(row)
			_source_instances += int(row.count)
		_coverage = {"selected_cover_nodes":_rows.size(),"selected_cover_instances":_source_instances,"skipped_shadow":_skipped_shadow,"skipped_other":_skipped_other,"scope":"legacy_B1_fern"}
	else:
		var adapter: Script = load(SOURCE_PATH)
		if adapter == null:
			_reason = "source_adapter_unavailable"
			return status()
		var gathered: Dictionary = adapter.collect(world, cap)
		_rows.assign(gathered.get("rows", []))
		_skipped_shadow = int(gathered.get("skipped_shadow", 0))
		_skipped_other = int(gathered.get("skipped_other", 0))
		_source_instances = int(gathered.get("source_instances", 0))
		_coverage = gathered.get("coverage", {})
	if _rows.is_empty():
		_reason = "no_eligible_nodes"
		return status()
	for row in _rows:
		var mask := 0
		if (_eye_mask & int(row.layers)) != 0: mask |= 1
		if (_mirror_mask & int(row.layers)) != 0: mask |= 2
		row.view_mask = mask
		row.route_lod = _mode == "tree_lod" and row.routing == "tree"
		if row.route_lod and (mask != 1 or row.lod not in [0,1,2]):
			_rows.clear()
			_source_instances = 0
			_reason = "invalid_tree_view"
			return status()
		row.draw_begin = 0.0 if row.route_lod else row.begin
		row.draw_end = 0.0 if row.route_lod else row.end
		row.lod_limits = Vector2(0.0, 27.0) if row.lod == 0 else Vector2(27.0, 92.0) if row.lod == 1 else Vector2(92.0, 0.0)
	var shader_file := load(SHADER_PATH if _mode == "b1" else B2_SHADER) as RDShaderFile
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
	RenderingServer.call_on_render_thread(_setup_b2_rt.bind(_generation, _rows.duplicate(), spirv, _mode, _gpu_capture))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	world.tree_exiting.connect(detach, CONNECT_ONE_SHOT)
	world.get_tree().node_added.connect(_quality_add)
	world.get_tree().node_removed.connect(_quality_remove)
	return status()

func _add_storage(data: PackedByteArray) -> RID:
	if data.is_empty(): return RID()
	var rid := _rd.storage_buffer_create(data.size(), data)
	if rid.is_valid(): _rt_extra.append(rid)
	return rid

func _zeros(bytes: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(bytes)
	return data

func _encode_group(row: Dictionary, src_word: int, dst_word: int, command_word: int) -> PackedByteArray:
	# std430 group ABI, exact 112B; integers encoded as integers, floats as
	# floats. Tile transform rows [basis.row, origin].
	var bytes := PackedByteArray()
	bytes.append_array(PackedInt32Array([src_word,dst_word,row.count,row.stride,
		command_word,row.surfaces,row.view_mask,row.count]).to_byte_array())
	var xf: Transform3D = row.transform
	var tr := xf.basis.transposed()
	bytes.append_array(PackedFloat32Array([tr.x.x,tr.x.y,tr.x.z,xf.origin.x,
		tr.y.x,tr.y.y,tr.y.z,xf.origin.y,tr.z.x,tr.z.y,tr.z.z,xf.origin.z]).to_byte_array())
	var c: Vector3 = row.center
	var lim: Vector2 = row.lod_limits
	bytes.append_array(PackedFloat32Array([c.x,c.y,c.z,row.radius,
		lim.x,lim.y,1.0 if row.route_lod else 0.0,0.0]).to_byte_array())
	return bytes

func _create_destination(row: Dictionary) -> bool:
	row.dest_mm = RenderingServer.multimesh_create()
	_rt_rows.append(row)
	RenderingServer.multimesh_allocate_data(row.dest_mm, row.count, RenderingServer.MULTIMESH_TRANSFORM_3D, row.colors, row.custom, true)
	RenderingServer.multimesh_set_mesh(row.dest_mm, row.mesh_rid)
	RenderingServer.multimesh_set_custom_aabb(row.dest_mm, row.bound)
	RenderingServer.multimesh_set_visible_instances(row.dest_mm, row.count)
	row.dest_buffer = RenderingServer.multimesh_get_buffer_rd_rid(row.dest_mm)
	row.commands = RenderingServer.multimesh_get_command_buffer_rd_rid(row.dest_mm)
	if not row.dest_buffer.is_valid() or not row.commands.is_valid(): return false
	row.instance = RenderingServer.instance_create2(row.dest_mm, row.scenario)
	RenderingServer.instance_set_visible(row.instance, false)
	RenderingServer.instance_set_transform(row.instance, row.transform)
	RenderingServer.instance_set_layer_mask(row.instance, row.layers)
	RenderingServer.instance_geometry_set_cast_shadows_setting(row.instance, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_geometry_set_visibility_range(row.instance, row.draw_begin, row.draw_end, row.begin_margin, row.end_margin, row.fade)
	RenderingServer.instance_geometry_set_lod_bias(row.instance, row.lod_bias)
	RenderingServer.instance_set_extra_visibility_margin(row.instance, row.extra_margin)
	RenderingServer.instance_set_pivot_data(row.instance, row.sorting_offset, row.sorting_use_aabb_center)
	RenderingServer.instance_geometry_set_flag(row.instance, RenderingServer.INSTANCE_FLAG_USE_BAKED_LIGHT, row.gi_mode == GeometryInstance3D.GI_MODE_STATIC)
	RenderingServer.instance_geometry_set_flag(row.instance, RenderingServer.INSTANCE_FLAG_USE_DYNAMIC_GI, row.gi_mode == GeometryInstance3D.GI_MODE_DYNAMIC)
	RenderingServer.instance_geometry_set_flag(row.instance, RenderingServer.INSTANCE_FLAG_IGNORE_OCCLUSION_CULLING, row.ignore_occlusion)
	if row.material.is_valid(): RenderingServer.instance_geometry_set_material_override(row.instance, row.material)
	return true

func _b2_set(source: RID, dest: RID, counter: RID, commands: RID, groups: RID, work: RID) -> RID:
	if not source.is_valid() or not dest.is_valid() or not counter.is_valid() or not commands.is_valid() or not groups.is_valid() or not work.is_valid() or not _rt_views.is_valid(): return RID()
	var bindings: Array[RDUniform] = [_uniform(0,source), _uniform(1,dest), _uniform(2,counter),
		_uniform(3,commands),_uniform(4,groups),_uniform(5,work),_uniform(6,_rt_views)]
	return _rd.uniform_set_create(bindings,_shader,0)

func _setup_b2_rt(gen: int, records: Array, spirv: RDShaderSPIRV, mode: String, capture: bool) -> void:
	_rt_mode = mode
	_rt_capture = capture
	_rt_gpu_frame = -1
	_rt_command_total = 0
	for record in records: _rt_command_total += int(record.surfaces)
	if mode == "b1":
		super._setup_rt(gen,records,spirv)
		return
	_dispose_rt()
	_rt_generation = gen
	_rt_failed = false
	_rt_mode = mode
	_rt_capture = capture
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_setup_done.call_deferred(gen,false,"no_rendering_device")
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		_setup_b2_failure(gen,"shader_create_failed")
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		_setup_b2_failure(gen,"pipeline_create_failed")
		return
	_rt_views = _add_storage(_zeros(VIEW_BYTES))
	if not _rt_views.is_valid():
		_setup_b2_failure(gen,"views_create_failed")
		return
	var src := PackedByteArray()
	var group_data := PackedByteArray()
	var work_data := PackedInt32Array()
	var commands := PackedInt32Array()
	var group_index := 0
	for record: Dictionary in records:
		var row := record.duplicate()
		if not _create_destination(row):
			_setup_b2_failure(gen,"destination_failed")
			return
		if mode == "b1_fast":
			# One group per original MM, direct output RIDs. Common world
			# camera planes bound across all groups, uploaded once/frame.
			row.source_buffer = _rd.storage_buffer_create(row.source_bytes.size(),row.source_bytes)
			row.counter = _rd.storage_buffer_create(4,_zeros(4))
			var gp := _add_storage(_encode_group(row,0,0,0))
			var work := PackedInt32Array()
			for first in range(0,int(row.count),64):
				work.append(0)
				work.append(first)
			row.work_count = work.size()/2
			var wb := _add_storage(work.to_byte_array())
			row.uniform_set = _b2_set(row.source_buffer,row.dest_buffer,row.counter,row.commands,gp,wb)
			if not row.uniform_set.is_valid():
				_setup_b2_failure(gen,"direct_uniform_failed")
				return
		else:
			# Global arena. Keep capacities, offsets and order immutable.
			# Commands copied from CPU template preserve original draw counts,
			# exactly as MeshStorage::_multimesh_create_indirect_command_buffer.
			row.source_word = src.size()/4
			row.dest_word = src.size()/4
			row.command_word = commands.size()
			row.group_index = group_index
			src.append_array(row.source_bytes)
			group_data.append_array(_encode_group(row,row.source_word,row.dest_word,row.command_word))
			for first in range(0,int(row.count),64):
				work_data.append(group_index)
				work_data.append(first)
			var mesh: ArrayMesh = row.mesh as ArrayMesh
			if mesh == null:
				_setup_b2_failure(gen,"mesh_not_array")
				return
			for s in row.surfaces:
				var indices := mesh.surface_get_array_index_len(s)
				var draw_count := indices if indices > 0 else mesh.surface_get_array_len(s)
				if draw_count <= 0:
					_setup_b2_failure(gen,"mesh_draw_count")
					return
				commands.append_array(PackedInt32Array([draw_count,0,0,0,0]))
		group_index += 1
	if mode != "b1_fast":
		_rt_arena.src = _add_storage(src)
		_rt_arena.dst = _add_storage(_zeros(src.size()))
		_rt_arena.counter = _add_storage(_zeros(records.size()*4))
		_rt_arena.commands = _add_storage(commands.to_byte_array())
		_rt_arena.groups = _add_storage(group_data)
		_rt_arena.work = _add_storage(work_data.to_byte_array())
		_rt_arena.group_count = records.size()
		_rt_arena.work_count = work_data.size()/2
		_rt_arena.uniform_set = _b2_set(_rt_arena.src,_rt_arena.dst,_rt_arena.counter,_rt_arena.commands,_rt_arena.groups,_rt_arena.work)
		if not _rt_arena.uniform_set.is_valid():
			_setup_b2_failure(gen,"arena_uniform_failed")
			return
	_setup_done.call_deferred(gen,true,"not_ready")

func _setup_b2_failure(gen: int, reason: String) -> void:
	_dispose_rt()
	_setup_done.call_deferred(gen,false,reason)

func _world_views(main: Array[Plane], reflected: Array[Plane], eye: Vector3) -> PackedByteArray:
	var vals := PackedFloat32Array()
	vals.resize(52)
	for i in 12:
		var p: Plane = main[i] if i < 6 else reflected[i-6]
		vals[i*4] = p.normal.x
		vals[i*4+1] = p.normal.y
		vals[i*4+2] = p.normal.z
		vals[i*4+3] = p.d + PLANE_PAD
	vals[48] = eye.x
	vals[49] = eye.y
	vals[50] = eye.z
	return vals.to_byte_array()

func _local_from_world(packet: PackedByteArray, row: Dictionary) -> PackedByteArray:
	var world := packet.to_float32_array()
	var vals := PackedFloat32Array()
	vals.resize(52)
	var xf: Transform3D = row.transform
	for i in 12:
		var n := Vector3(world[4*i],world[4*i+1],world[4*i+2])
		var local := xf.basis.transposed()*n
		vals[4*i] = local.x
		vals[4*i+1] = local.y
		vals[4*i+2] = local.z
		vals[4*i+3] = world[4*i+3] - n.dot(xf.origin)
	var c: Vector3 = row.center
	vals[48] = c.x
	vals[49] = c.y
	vals[50] = c.z
	vals[51] = row.radius
	return vals.to_byte_array()

func _fallback(reason: String) -> void:
	_reason = reason
	_restore_originals()
	RenderingServer.call_on_render_thread(_visibility_rt.bind(_generation,false))

func _pre_draw() -> void:
	var t0 := Time.get_ticks_usec()
	var state := _quality_reason()
	if not state.is_empty():
		_fallback(state)
		return
	if not _ready: return
	if _eye.cull_mask != _eye_mask or _mirror.cull_mask != _mirror_mask:
		_fallback("view_mask_changed")
		return
	var main: Array[Plane] = _eye.get_frustum()
	var reflected: Array[Plane] = _mirror.get_frustum()
	if main.size()!=6 or reflected.size()!=6 or not _eye.global_position.is_finite() or _eye.global_position.length_squared()>1e12:
		_fallback("invalid_view")
		return
	for p in main+reflected:
		if not p.normal.is_finite() or not is_finite(p.d) or p.normal.length_squared()<0.00001:
			_fallback("invalid_view")
			return
	var packet := _world_views(main,reflected,_eye.global_position)
	var packets: Array[PackedByteArray] = []
	var masks: Array[int] = []
	for row in _rows:
		var node: MultiMeshInstance3D = row.node
		if not is_instance_valid(node) or not node.is_inside_tree() or node.global_transform != row.transform or node.multimesh != row.source_mm or node.multimesh.mesh != row.mesh or node.multimesh.instance_count != row.count or node.multimesh.visible_instance_count not in [-1,row.count] or node.layers != row.layers or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or node.visibility_range_begin != row.begin or node.visibility_range_end != row.end:
			_fallback("source_changed")
			return
		if _mode == "b1":
			# Use B1 arithmetic exactly, including per-row transforms and
			# floats rounded in the same order as the original baseline.
			var values := PackedFloat32Array()
			values.resize(52)
			for i in 6:
				_pack_plane(values,i,main[i],row.transform)
				_pack_plane(values,i+6,reflected[i],row.transform)
			var c: Vector3 = row.center
			values[48]=c.x
			values[49]=c.y
			values[50]=c.z
			values[51]=row.radius
			packets.append(values.to_byte_array())
			masks.append(row.view_mask)
	if not _active:
		for row in _rows:
			var node: MultiMeshInstance3D = row.node
			node.hide()
	var gen := _generation
	var queued := Time.get_ticks_usec()
	var inline := RenderingServer.is_on_render_thread()
	# Render thread records its own queue wait and submission duration.
	if _mode == "b1":
		RenderingServer.call_on_render_thread(_timed_b1_rt.bind(gen,packets,masks,queued,packet))
	else:
		RenderingServer.call_on_render_thread(_timed_b2_rt.bind(gen,packet,queued))
	var end := Time.get_ticks_usec()
	_perf_add(gen,{"packet_us":queued-t0,"enqueue_us":end-queued,
		"packet_bytes":packets.size()*208 if _mode=="b1" else VIEW_BYTES,
		"timing_frames":1,"inline_enqueues":1 if inline else 0})
	if inline and _rt_failed:
		return
	_active = true
	_reason = "active"
	_frames += 1

func _gpu_label(gen: int, suffix: String) -> String:
	return "B2_%d_%s"%[gen,suffix]

func _gpu_previous(gen: int) -> void:
	if not _rt_capture: return
	var frame := _rd.get_captured_timestamps_frame()
	if frame == _rt_gpu_frame: return
	_rt_gpu_frame = frame
	var markers: Dictionary = {}
	for i in _rd.get_captured_timestamps_count():
		var name := _rd.get_captured_timestamp_name(i)
		if name.begins_with("B2_%d_"%gen): markers[name] = _rd.get_captured_timestamp_gpu_time(i)
	var start := int(markers.get(_gpu_label(gen,"begin"),-1))
	var compute := int(markers.get(_gpu_label(gen,"compute_end"),-1))
	var end := int(markers.get(_gpu_label(gen,"end"),-1))
	if start>=0 and compute>=start and end>=compute:
		_perf_add(gen,{"gpu_samples":1,"gpu_compute_ns":compute-start,"gpu_copy_ns":end-compute,"gpu_total_ns":end-start})
		_perf_mutex.lock()
		if gen == _perf_gen: _perf.gpu_frame_ids.append(frame)
		_perf_mutex.unlock()

func _mark(gen: int,suffix: String) -> void:
	if _rt_capture: _rd.capture_timestamp(_gpu_label(gen,suffix))

func _timed_b1_rt(gen: int, packets: Array[PackedByteArray], masks: Array[int], queued: int, world_packet: PackedByteArray) -> void:
	if gen!=_rt_generation or _rt_failed: return
	var t := Time.get_ticks_usec()
	_gpu_previous(gen)
	_mark(gen,"begin")
	_rt_world_packet = world_packet
	super._dispatch_rt(gen,packets,masks)
	_mark(gen,"compute_end")
	_mark(gen,"end")
	if not _rt_failed:
		_perf_add(gen,{"queue_wait_us":t-queued,"render_cpu_us":Time.get_ticks_usec()-t,
			"dispatches":_rt_rows.size()*3,"render_frames":1,"draw_commands":_command_records()})

func _command_records() -> int:
	return _rt_command_total

func _submit_kernel(set_rid: RID, groups: int, work: int) -> bool:
	if not _rd.uniform_set_is_valid(set_rid) or work<=0 or groups<=0: return false
	var limit := _rd.limit_get(RenderingDevice.LIMIT_MAX_COMPUTE_WORKGROUP_COUNT_X)
	if work>limit or ceili(float(groups)/64.0)>limit: return false
	var list := _rd.compute_list_begin()
	if list==RenderingDevice.INVALID_ID: return false
	_rd.compute_list_bind_compute_pipeline(list,_pipeline)
	_rd.compute_list_bind_uniform_set(list,set_rid,0)
	for stage in 3:
		var args := PackedInt32Array([stage,groups,work,3]).to_byte_array()
		_rd.compute_list_set_push_constant(list,args,args.size())
		_rd.compute_list_dispatch(list,work if stage==1 else ceili(float(groups)/64.0),1,1)
		if stage<2: _rd.compute_list_add_barrier(list)
	_rd.compute_list_end()
	return true

func _timed_b2_rt(gen: int, packet: PackedByteArray, queued: int) -> void:
	if gen!=_rt_generation or _rt_failed: return
	var t := Time.get_ticks_usec()
	_gpu_previous(gen)
	if not _rd.compute_pipeline_is_valid(_pipeline) or packet.size()!=VIEW_BYTES or _rd.buffer_update(_rt_views,0,VIEW_BYTES,packet)!=OK:
		_dispatch_failed_rt(gen,"views_upload_failed")
		return
	_rt_world_packet=packet
	_mark(gen,"begin")
	var copies:=0
	var copy_bytes:=0
	var dispatches:=0
	if _rt_mode=="b1_fast":
		for row in _rt_rows:
			if not _submit_kernel(row.uniform_set,1,row.work_count):
				_dispatch_failed_rt(gen,"direct_dispatch_failed")
				return
		dispatches=_rt_rows.size()*3
		_mark(gen,"compute_end")
	else:
		if not _submit_kernel(_rt_arena.uniform_set,_rt_arena.group_count,_rt_arena.work_count):
			_dispatch_failed_rt(gen,"arena_dispatch_failed")
			return
		dispatches=3
		_mark(gen,"compute_end")
		# Whole capacities copied GPU→GPU; no visible-count readback.
		# RD records storage→copy→indirect/storage dependencies. Keep
		# every other command word exact as generated at setup.
		for row in _rt_rows:
			var pose_bytes := int(row.count)*int(row.stride)*4
			var command_bytes := int(row.surfaces)*20
			if _rd.buffer_copy(_rt_arena.dst,row.dest_buffer,int(row.dest_word)*4,0,pose_bytes)!=OK or _rd.buffer_copy(_rt_arena.commands,row.commands,int(row.command_word)*4,0,command_bytes)!=OK:
				_dispatch_failed_rt(gen,"arena_copy_failed")
				return
			copies+=2
			copy_bytes+=pose_bytes+command_bytes
	_mark(gen,"end")
	for row in _rt_rows: RenderingServer.instance_set_visible(row.instance,true)
	_perf_add(gen,{"queue_wait_us":t-queued,"render_cpu_us":Time.get_ticks_usec()-t,
		"dispatches":dispatches,"copies":copies,"copy_bytes":copy_bytes,
		"render_frames":1,"draw_commands":_command_records()})

func _debug_rt(gen: int) -> void:
	# Explicit out-of-band diagnostics only.
	if gen!=_rt_generation or _rt_failed or _rt_world_packet.size()!=VIEW_BYTES:
		_debug_done.call_deferred(gen,{"ready":true,"batches":[],"count":0,"source_instances":0,"errors":["no_completed_dispatch"]})
		return
	var batches: Array=[]
	var errors: Array[String]=[]
	var total:=0
	var capacities:=0
	var values:=_rt_world_packet.to_float32_array()
	var eye:=Vector3(values[48],values[49],values[50])
	for i in _rt_rows.size():
		var row: Dictionary=_rt_rows[i]
		var command_bytes:=_rd.buffer_get_data(row.commands)
		var counter_bytes: PackedByteArray=_rd.buffer_get_data(row.counter) if _rt_mode in ["b1","b1_fast"] else _rd.buffer_get_data(_rt_arena.counter,int(row.group_index)*4,4)
		var visible:=int(counter_bytes.decode_u32(0)) if counter_bytes.size()>=4 else -1
		var counts:Array[int]=[]
		if command_bytes.size()==int(row.surfaces)*20:
			for s in row.surfaces:
				counts.append(command_bytes.decode_u32(s*20+4))
		else: errors.append(str(row.name)+":command_size")
		if visible<0 or visible>int(row.count): errors.append(str(row.name)+":counter")
		var selected:=mini(maxi(0,visible),int(row.count))
		var dst:=_rd.buffer_get_data(row.dest_buffer)
		var src: PackedByteArray=_rd.buffer_get_data(row.source_buffer) if _rt_mode in ["b1","b1_fast"] else _rd.buffer_get_data(_rt_arena.src,int(row.source_word)*4,int(row.count)*int(row.stride)*4)
		var original_rid:=RenderingServer.multimesh_get_buffer_rd_rid(row.source_rid)
		var original_raw:=_rd.buffer_get_data(original_rid) if original_rid.is_valid() else PackedByteArray()
		var original_match:=original_raw.size()==src.size() and original_raw==src
		if original_raw.size()==src.size()*2:
			original_match=original_raw.slice(0,src.size())==src or original_raw.slice(src.size())==src
		if not original_match: errors.append(str(row.name)+":original_pose_bytes_mismatch")
		var params: PackedByteArray=_rt_last_params[i] if _rt_mode=="b1" else _local_from_world(_rt_world_packet,row)
		batches.append({"name":row.name,"capacity":row.count,"visible_count":selected,
			"view_mask":row.view_mask,"stride_floats":row.stride,"surface_counts":counts,
			"command_bytes":command_bytes,"compact":dst.slice(0,selected*int(row.stride)*4),
			"source":src,"original_raw":original_raw,"original_match":original_match,
			"params":params,"transform":row.transform,"family":row.family,"lod":row.lod,
			"routing":"tree_lod" if row.route_lod else "cell","lod_thresholds":Vector2(27.0,92.0),
			"eye_pos":eye})
		total+=selected
		capacities+=int(row.count)
	_debug_done.call_deferred(gen,{"ready":true,"batches":batches,"count":total,"source_instances":capacities,"errors":errors})

func _dispose_rt() -> void:
	if _rd!=null and _rt_arena.has("uniform_set") and _rt_arena.uniform_set.is_valid():
		_rd.free_rid(_rt_arena.uniform_set)
	_rt_arena.clear()
	super._dispose_rt()
	if _rd!=null:
		for rid in _rt_extra:
			if rid.is_valid(): _rd.free_rid(rid)
	_rt_extra.clear()
	_rt_views=RID()
	_rt_world_packet.clear()
