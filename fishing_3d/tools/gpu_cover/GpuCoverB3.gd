extends "res://tools/gpu_cover/GpuCoverB2.gd"
## B3 final tools-only experiment on #415. Group the already constructed
## main-eye ScanTrees; leave shade, mirror, far, cover, gameplay untouched.
## External mode is separate from inherited B2 render backend selector.
const B3_SOURCE := preload("res://tools/gpu_cover/GpuCoverB3Source.gd")
const B3_MODES := ["merged_no_cull","merged_gpu","merged_packed"]
var _b3_mode := "merged_gpu"
var _members: Array[Dictionary]=[]
var _watched: Array[Resource]=[]
var _source_dirty:=false

func status() -> Dictionary:
	var out := super.status()
	out.mode=_b3_mode
	out.groups=_rows.size()
	out.replaced_nodes=_members.size()
	return out

func frame_active(expected_mode: String) -> bool:
	return _active and _reason=="active" and _b3_mode==expected_mode and _source_instances>0

func _quality_add(n: Node) -> void:
	super._quality_add(n)
	if n is VoxelGI or n is LightmapGI:
		if not _quality_nodes.has(n): _quality_nodes.append(n)

func _quality_reason() -> String:
	var reason := super._quality_reason()
	if not reason.is_empty(): return reason
	for vp in [_eye.get_viewport(),_mirror.get_viewport()]:
		if vp.scaling_3d_mode!=Viewport.SCALING_3D_MODE_BILINEAR or vp.scaling_3d_scale!=1.0: return "motion_vectors"
	for n in _quality_nodes:
		if not is_instance_valid(n): continue
		if (n is VoxelGI or n is LightmapGI) and n.get_world_3d()==_world.get_world_3d() and n.is_visible_in_tree(): return "gi_unsupported"
	for cam in [_eye,_mirror]:
		var env: Environment = cam.environment
		if env==null: env=cam.get_world_3d().environment
		if env==null: env=cam.get_world_3d().fallback_environment
		if env!=null and env.sdfgi_enabled: return "gi_unsupported"
	return ""

func attach(world: Node3D, camera: Camera3D, mirror: Camera3D = null, options: Dictionary = {}) -> Dictionary:
	detach()
	_b3_mode=str(options.get("mode","merged_gpu"))
	_mode="packed" if _b3_mode=="merged_packed" else "b1_fast"
	_gpu_capture=bool(options.get("gpu_capture",false))
	_world=world
	_eye=camera
	_mirror=mirror if mirror!=null else world.get("mirror") as Camera3D if is_instance_valid(world) else null
	_scope=str(world.get("place_id")) if is_instance_valid(world) else ""
	_frames=0
	_source_dirty=false
	_source_instances=0
	_coverage={}
	_skipped_shadow=0
	_skipped_other=0
	_perf_reset(_generation)
	_quality_collect()
	_reason=_quality_reason()
	if not _reason.is_empty(): return status()
	if _b3_mode not in B3_MODES:
		_reason="bad_mode"
		return status()
	if _scope!="sanbit_reservoir":
		_reason="wrong_place"
		return status()
	_eye_mask=_eye.cull_mask
	_mirror_mask=_mirror.cull_mask
	if (_eye_mask&4)==0 or (_mirror_mask&4)!=0:
		_reason="invalid_tree_view"
		return status()
	var gathered:=B3_SOURCE.collect_b3(world,maxi(1,int(options.get("max_families",2147483647))))
	_rows.assign(gathered.rows)
	_coverage=gathered.coverage
	if _rows.is_empty():
		_reason="no_eligible_nodes"
		return status()
	_skipped_shadow=int(_coverage.original_shadow)
	_skipped_other=int(_coverage.unproved_families)*3+int(_coverage.legacy_families)*3
	for row in _rows:
		row.view_mask=0 if _b3_mode=="merged_no_cull" else 1
		_source_instances+=int(row.count)
		_members.append_array(row.members)
	_coverage["source_lod_bytes"]=_source_instances*48
	var command_bytes:=0
	for row in _rows: command_bytes+=int(row.surfaces)*20
	_coverage["packed_bytes_per_frame"]=_source_instances*48+command_bytes
	_coverage["packed_copies_per_frame"]=_rows.size()*2
	_coverage["direct_dispatches_per_frame"]=_rows.size()*3
	var shader_file:=load(B2_SHADER) as RDShaderFile
	if shader_file==null:
		_reason="shader_unavailable"
		return status()
	var spirv:=shader_file.get_spirv()
	if spirv==null or not spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE).is_empty():
		_reason="shader_compile_error"
		return status()
	_reason="not_ready"
	var unique:= {}
	for member in _members:
		for resource in [member.source_mm,member.mesh]:
			if not unique.has(resource):
				unique[resource]=true
				_watched.append(resource)
				resource.changed.connect(_mark_source_changed)
	RenderingServer.call_on_render_thread(_setup_b2_rt.bind(_generation,_rows.duplicate(),spirv,_mode,_gpu_capture))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	world.tree_exiting.connect(detach,CONNECT_ONE_SHOT)
	world.get_tree().node_added.connect(_quality_add)
	world.get_tree().node_removed.connect(_quality_remove)
	return status()

func _mark_source_changed() -> void:
	_source_dirty=true

func _source_ok(row: Dictionary) -> bool:
	var node: Variant=row.node
	if not is_instance_valid(node) or not node.is_inside_tree() or node.global_transform!=row.transform or node.multimesh!=row.source_mm:
		return false
	var mm: MultiMesh=node.multimesh
	if node.visible == _active: return false
	return mm.mesh==row.mesh and mm.transform_format==MultiMesh.TRANSFORM_3D and not mm.use_colors and not mm.use_custom_data and mm.instance_count==row.count and mm.visible_instance_count in [-1,row.count] and node.layers==row.layers and node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and node.visibility_range_begin==row.begin and node.visibility_range_end==row.end and node.material_override==null and node.material_overlay==null and node.transparency==0 and node.visibility_parent==NodePath("") and node.visibility_range_begin_margin==row.begin_margin and node.visibility_range_end_margin==row.end_margin and node.visibility_range_fade_mode==row.fade and node.sorting_offset==row.sorting_offset and node.sorting_use_aabb_center==row.sorting_use_aabb_center and node.gi_mode==row.gi_mode and node.lod_bias==row.lod_bias and node.ignore_occlusion_culling==row.ignore_occlusion and node.extra_cull_margin==row.extra_margin

func _pre_draw() -> void:
	var t0:=Time.get_ticks_usec()
	var state:=_quality_reason()
	if not state.is_empty():
		_fallback(state)
		return
	if not _ready: return
	if _eye.cull_mask!=_eye_mask or _mirror.cull_mask!=_mirror_mask:
		_fallback("view_mask_changed")
		return
	if _source_dirty or _world.global_transform!=Transform3D.IDENTITY:
		_fallback("source_changed")
		return
	var main: Array[Plane]=_eye.get_frustum()
	var reflected: Array[Plane]=_mirror.get_frustum()
	if main.size()!=6 or reflected.size()!=6 or not _eye.global_position.is_finite() or _eye.global_position.length_squared()>1e12:
		_fallback("invalid_view")
		return
	for p in main+reflected:
		if not p.normal.is_finite() or not is_finite(p.d) or p.normal.length_squared()<.00001:
			_fallback("invalid_view")
			return
	# Static tree cells; compare structural properties, but never fetch
	# source GPU transforms or arrays. Cost included in packet_us.
	var guard_start:=Time.get_ticks_usec()
	for row in _members:
		if not _source_ok(row):
			_ready=false
			_fallback("source_changed")
			return
	var guard_us:=Time.get_ticks_usec()-guard_start
	if not _active:
		for row in _members:
			var n:MultiMeshInstance3D=row.node
			n.hide()
	var packet:=_world_views(main,reflected,_eye.global_position)
	var gen:=_generation
	var queued:=Time.get_ticks_usec()
	var inline:=RenderingServer.is_on_render_thread()
	RenderingServer.call_on_render_thread(_timed_b2_rt.bind(gen,packet,queued))
	var end:=Time.get_ticks_usec()
	_perf_add(gen,{"packet_us":queued-t0,"enqueue_us":end-queued,
		"packet_bytes":VIEW_BYTES,"source_guard_us":guard_us,"timing_frames":1,"inline_enqueues":1 if inline else 0})
	if inline and _rt_failed: return
	_active=true
	_reason="active"
	_frames+=1

func _restore_originals() -> void:
	for row in _members:
		var n:Variant=row.node
		if is_instance_valid(n): n.visible=bool(row.visible)
	_active=false

func _dispatch_failed_rt(gen: int, reason: String) -> void:
	# The merged row has MANY original instances. Restore ALL in the
	# same rendering queue before any draw; generation latch blocks stale jobs.
	if gen==_rt_generation:
		_rt_failed=true
		for row in _rt_rows:
			if row.has("instance"): RenderingServer.instance_set_visible(row.instance,false)
			for member in row.members:
				if member.original_instance.is_valid():
					RenderingServer.instance_set_visible(member.original_instance,bool(member.visible))
	_dispatch_failed_main.call_deferred(gen,reason)

func detach() -> void:
	for resource in _watched:
		if resource.changed.is_connected(_mark_source_changed): resource.changed.disconnect(_mark_source_changed)
	_watched.clear()
	super.detach()
	_members.clear()

func _debug_rt(gen: int) -> void:
	# Explicit out-of-band readback only. Verify every original GPU local
	# row, then reconstruct world rows independently in original cell order.
	if gen!=_rt_generation or _rt_failed or _rt_world_packet.size()!=VIEW_BYTES:
		_debug_done.call_deferred(gen,{"ready":true,"batches":[],"count":0,"source_instances":0,"errors":["no_completed_dispatch"]})
		return
	var batches: Array=[]
	var errors: Array[String]=[]
	var total:=0
	var capacities:=0
	var vals:=_rt_world_packet.to_float32_array()
	var eye:=Vector3(vals[48],vals[49],vals[50])
	for row in _rt_rows:
		var command_bytes:=_rd.buffer_get_data(row.commands)
		var counter_bytes:PackedByteArray=_rd.buffer_get_data(row.counter) if _rt_mode=="b1_fast" else _rd.buffer_get_data(_rt_arena.counter,int(row.group_index)*4,4)
		var visible:=int(counter_bytes.decode_u32(0)) if counter_bytes.size()>=4 else -1
		var counts:Array[int]=[]
		if command_bytes.size()==int(row.surfaces)*20:
			for s in row.surfaces: counts.append(command_bytes.decode_u32(s*20+4))
		else: errors.append(str(row.name)+":command_size")
		if visible<0 or visible>int(row.count): errors.append(str(row.name)+":counter")
		var selected:=mini(maxi(visible,0),int(row.count))
		var dst:=_rd.buffer_get_data(row.dest_buffer)
		var src:PackedByteArray=_rd.buffer_get_data(row.source_buffer) if _rt_mode=="b1_fast" else _rd.buffer_get_data(_rt_arena.src,int(row.source_word)*4,int(row.count)*48)
		var original_world:=PackedByteArray()
		var original_match:=true
		for member in row.members:
			var rid:=RenderingServer.multimesh_get_buffer_rd_rid(member.source_rid)
			var raw:=_rd.buffer_get_data(rid) if rid.is_valid() else PackedByteArray()
			var expected:PackedByteArray=member.source_bytes
			if raw.size()==expected.size()*2:
				raw=raw.slice(0,expected.size()) if raw.slice(0,expected.size())==expected else raw.slice(expected.size())
			if raw!=expected:
				original_match=false
				errors.append(str(member.name)+":original_local_mismatch")
			else:
				var xf:Transform3D=member.transform
				original_world.append_array(B3_SOURCE.world_bytes(raw,xf.origin))
		original_match=original_match and original_world==src
		if not original_match: errors.append(str(row.name)+":original_world_mismatch")
		batches.append({"name":row.name,"family":row.family,"species":row.species,
			"members":row.member_names,"capacity":row.count,"visible_count":selected,
			"level":row.lod,"lod":row.lod,"routing":"tree_lod","lod_thresholds":Vector2(27,60),
			"view_mask":row.view_mask,"stride_floats":12,"surface_counts":counts,
			"command_bytes":command_bytes,"compact":dst.slice(0,selected*48),"source":src,
			"original_raw":original_world,"original_match":original_match,
			"params":_local_from_world(_rt_world_packet,row),"transform":Transform3D.IDENTITY,"eye_pos":eye})
		total+=selected
		capacities+=int(row.count)
	_debug_done.call_deferred(gen,{"ready":true,"batches":batches,"count":total,"source_instances":capacities,"errors":errors})
