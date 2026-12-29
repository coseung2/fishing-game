extends SceneTree
## Separate one-trip diagnostic. Never run on the real user's save profile.
const Trace := preload('res://tools/HarborArrivalTrace.gd')
const Baked := preload('res://maps/Baked.gd')
const Target := 'estuary_breakwater'
const ExpectedKey := '05ae8209a43a3b198dea626cd36d17e07364e61482f2869b6ea1f89e63aa0f8c'
const ExpectedBin := '4e98f5487e9b89402ee7b8ceb1a27d151afaba9c0619f7f822bfc207ccf85011'
const SourceHead := '41f0bf97bb1e02e85e6e038a8ad065d88e220017'
const PairFile := 'user://harbor-profile-pair-v2.json'
const TraceVersion := 2
var args := OS.get_cmdline_user_args()
var game
var draw_rows: Array = []
var pre_us := -1
var return_us := -1
var gpu := false
var real_draw := false
var root_rid := RID()
var mirror_rid := RID()
var pair_mode := "single"
var pair_id := ""
var pair_signature := ""
var detail := false
var pipeline := false
var child_counts := {}
var child_count := 0
var child_sample_counts := {}
var child_observed := 0
var initial_cache := {}

func _initialize() -> void: run.call_deferred()

func refuse(why: String) -> void:
	printerr('HARBOR_PROFILE_REFUSED: ', why)
	quit(1)

func path_norm(p: String) -> String:
	return p.replace('\\', '/').simplify_path().trim_suffix('/').to_lower()

## Same isolated engine-level user://, but a fresh game journal subfolder on
## each launch. No cold/warm label without a successfully completed first run.
func pair_write(state: String) -> bool:
	var file := FileAccess.open(PairFile, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify({"id": pair_id, "signature": pair_signature, "state": state}))
	return file.get_error() == OK

func pair_prepare() -> bool:
	var cold := "--pair-cold" in args
	var warm := "--pair-warm" in args
	if cold and warm: return false
	var user_args := PackedStringArray()
	var engine_args := PackedStringArray()
	for arg in args:
		if arg not in ["--pair-cold", "--pair-warm"]: user_args.append(arg)
	for arg in OS.get_cmdline_args():
		if arg not in ["--pair-cold", "--pair-warm"]: engine_args.append(arg)
	pair_signature = JSON.stringify([TraceVersion, SourceHead, path_norm(ProjectSettings.globalize_path('user://')).sha256_text(), str(Engine.get_version_info().hash), real_draw, gpu, pipeline, detail, RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(), str(root.size), int(root.msaa_3d), engine_args, user_args])
	if not cold and not warm: return not FileAccess.file_exists(PairFile)
	if cold:
		if FileAccess.file_exists(PairFile): return false
		pair_mode = "cold"
		pair_id = Crypto.new().generate_random_bytes(12).hex_encode()
		return pair_write("cold_started")
	var prior: Variant = JSON.parse_string(FileAccess.get_file_as_string(PairFile)) if FileAccess.file_exists(PairFile) else null
	if not prior is Dictionary or prior.get("state") != "cold_complete" or prior.get("signature") != pair_signature: return false
	pair_id = str(prior.get("id", ""))
	if pair_id.length() != 24: return false
	pair_mode = "warm"
	return pair_write("warm_started")

## These are bounded presence/entry observations, not proof of driver cache hits.
## Project-local shader cache or driver caches may be warm even for a fresh user dir.
func cache_observation() -> Dictionary:
	var out := {}
	var candidates := {
		"user_shader": "user://shader_cache",
		"user_pipeline": "user://pipeline_cache",
		"project_shader": "res://.godot/shader_cache",
		"os_cache_shader": OS.get_cache_dir().path_join("godot/shader_cache"),
		"os_data_shader": OS.get_data_dir().path_join("Godot/shader_cache"),
		"os_config_shader": OS.get_config_dir().path_join("godot/shader_cache")
	}
	for label in candidates:
		var location: String = candidates[label]
		if not location.begins_with("user://") and not location.begins_with("res://") and not (path_norm(location) + "/").begins_with(path_norm(OS.get_environment("HARBOR_PROFILE_ROOT")) + "/"):
			out[label] = {"outside_isolated_root": true}
			continue
		var present := DirAccess.dir_exists_absolute(location)
		out[label] = {"exists": present, "direct_files": DirAccess.get_files_at(location).size() if present else 0, "direct_dirs": DirAccess.get_directories_at(location).size() if present else 0}
	return out

func arm_child_observers(old: Node) -> void:
	var nodes := old.get_children()
	child_count = nodes.size()
	for node in nodes:
		var kind := node.get_class()
		child_counts[kind] = int(child_counts.get(kind, 0)) + 1
	if not detail: return
	# Deterministic stratified sample, at most 65 per type (both ends included).
	# Sanbit can have over 16K direct children; hooking all distorts teardown.
	var seen := {}
	for index in nodes.size():
		var node := nodes[index]
		var kind := node.get_class()
		var ordinal := int(seen.get(kind, 0))
		seen[kind] = ordinal + 1
		var total := int(child_counts[kind])
		var stride := maxi(1, ceili(float(total) / 64.0))
		if ordinal % stride != 0 and ordinal != total - 1: continue
		var label := "%d|%s|%s" % [index, kind, node.name]
		node.tree_exiting.connect(Trace.child_mark.bind(label, "exiting"), CONNECT_ONE_SHOT)
		node.tree_exited.connect(Trace.child_mark.bind(label, "exited"), CONNECT_ONE_SHOT)
		child_sample_counts[kind] = int(child_sample_counts.get(kind, 0)) + 1
		child_observed += 1

func on_pre_draw() -> void:
	if Trace.active: pre_us = Time.get_ticks_usec() - Trace.zero

func on_post_draw() -> void:
	if not Trace.active or return_us < 0 or pre_us < return_us or draw_rows.size() >= 12: return
	if game.map_id != Target or game.screen != 'play': return
	var now := Time.get_ticks_usec() - Trace.zero
	var row := {'no': draw_rows.size() + 1, 'pre_us': pre_us, 'post_us': now}
	if gpu:
		# These are the engine's latest estimates, possibly from earlier frames.
		# Main and reflection times may overlap. Do NOT add them or infer upload time.
		row['frame_setup_cpu_ms_latest'] = RenderingServer.get_frame_setup_time_cpu()
		row['root_cpu_ms_latest'] = RenderingServer.viewport_get_measured_render_time_cpu(root_rid)
		row['root_gpu_ms_latest'] = RenderingServer.viewport_get_measured_render_time_gpu(root_rid)
		if mirror_rid.is_valid() and mirror_rid != root_rid:
			row['mirror_cpu_ms_latest'] = RenderingServer.viewport_get_measured_render_time_cpu(mirror_rid)
			row['mirror_gpu_ms_latest'] = RenderingServer.viewport_get_measured_render_time_gpu(mirror_rid)
	draw_rows.append(row)

func run() -> void:
	if '--harbor-profile' not in args:
		refuse('explicit --harbor-profile required')
		return
	var profile := OS.get_environment('HARBOR_PROFILE_ROOT')
	var actual := ProjectSettings.globalize_path('user://')
	if profile.is_empty() or path_norm(profile).length() < 8 or not (path_norm(actual) + '/').begins_with(path_norm(profile) + '/'):
		refuse('user:// is outside isolated HARBOR_PROFILE_ROOT')
		return
	real_draw = DisplayServer.get_name() != 'headless' and RenderingServer.get_rendering_device() != null and RenderingServer.get_current_rendering_method() == 'forward_plus'
	if not real_draw and '--headless-validation' not in args:
		refuse('Forward+ RenderingDevice and real draw required; headless is validation only')
		return
	gpu = real_draw and '--gpu-counters' in args
	detail = '--teardown-detail' in args
	pipeline = real_draw and '--pipeline-counters' in args
	Trace.pipeline_enabled = pipeline
	var script := 'res://maps/EstuaryBreakwater.gd'
	if Baked.key_of(Target, script) != ExpectedKey or Baked.keys().get(Target, '') != ExpectedKey or FileAccess.get_sha256(Baked.path_of(Target)) != ExpectedBin:
		refuse('unexpected Estuary key or actual rebaked bin; do not profile a stale cache')
		return
	if not pair_prepare():
		refuse('pair mode conflict, incomplete cold run, changed options or reused pair; use a fresh isolated root')
		return
	initial_cache = cache_observation()
	var folder := 'user://harbor-profile-' + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		refuse('new isolated subfolder failed')
		return
	game = load('res://Lake.tscn').instantiate()
	game.save_path = folder.path_join('journal.json')
	root.add_child(game)
	# Stable initial map, complete the normal title frame warm-up before timing.
	for i in 60: await process_frame
	if game.map_id != 'sanbit_reservoir' or game.screen != 'intro':
		refuse('expected reservoir title from blank profile')
		return
	game.set_audio(false)
	game.chrome.toggle_travel()
	for i in 3: game.choose_place(1)
	if '--day' in args:
		for i in 4:
			if game.clock.period() == 'day': break
			game.choose_outing(1)
	for i in 10: await process_frame
	if game._travel_to != Target or game.map_id == Target or not game.picker.visible:
		refuse('picker not at intended destination')
		return
	arm_child_observers(game.w)
	root_rid = root.get_viewport_rid()
	if real_draw:
		RenderingServer.frame_pre_draw.connect(on_pre_draw)
		RenderingServer.frame_post_draw.connect(on_post_draw)
		if gpu: RenderingServer.viewport_set_measure_render_time(root_rid, true)
	# Same input handler as actual play, no artificial resource/render sync.
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	Trace.begin()
	root.push_input(enter)
	Trace.mark('input.return')
	return_us = Time.get_ticks_usec() - Trace.zero
	if game.map_id != Target or game.screen != 'play' or game.picker.visible:
		refuse('Enter did not travel to Estuary/play')
		return
	if game.w.scanned:
		if game.w.bake == null or game.w.bake.parts.size() != 6:
			refuse('scanned construction did not load expected bake')
			return
		if real_draw and gpu and game.w.mirror.is_inside_tree():
			mirror_rid = game.w.mirror.get_viewport().get_viewport_rid()
			if mirror_rid != root_rid: RenderingServer.viewport_set_measure_render_time(mirror_rid, true)
	# NOTE: do not read the bake, texture, screenshots, or renderer stats before
	# the first frame. Readback would perturb exactly the interval being measured.
	if real_draw:
		var deadline := Time.get_ticks_msec() + 30000
		while draw_rows.size() < 12 and Time.get_ticks_msec() < deadline:
			await process_frame
		if draw_rows.size() < 12:
			refuse('renderer did not emit 12 post_draw signals')
			return
	else:
		for i in 12:
			await process_frame
			draw_rows.append({'no': i+1, 'process_us': Time.get_ticks_usec() - Trace.zero})
	Trace.pipeline_snapshot('post_draw_12' if real_draw else 'process_frame_12')
	var rows := Trace.finish()
	if real_draw:
		RenderingServer.frame_pre_draw.disconnect(on_pre_draw)
		RenderingServer.frame_post_draw.disconnect(on_post_draw)
		if gpu:
			RenderingServer.viewport_set_measure_render_time(root_rid, false)
			if mirror_rid.is_valid() and mirror_rid != root_rid: RenderingServer.viewport_set_measure_render_time(mirror_rid, false)
	if '--baseline' not in args:
		var labels: Array = rows.map(func(r): return r[1])
		for needed in ['title.begin','travel.begin','travel.create.done','travel.add_child.begin','build.begin','build.end','travel.add_child.done','arrive.begin','arrive.end','travel.warmup.done','title.play_menu.done','input.return']:
			if needed not in labels:
				refuse('missing event ' + needed)
				return
		if game.w.scanned:
			var expected_parts := Baked.read(Target).keys()
			for part in expected_parts:
				if 'bake.hit.' + str(part) not in labels:
					refuse('expected cache hit missing: ' + str(part))
					return
	var output := {
		'trace_version': TraceVersion, 'base_sha': SourceHead, 'bake_key': ExpectedKey, 'bake_bin_sha256': ExpectedBin,
		'pair_mode': pair_mode, 'pair_id': pair_id, 'pair_signature': pair_signature.sha256_text(),
		'pid': OS.get_process_id(), 'main_thread': Trace.main_thread, 'enter_utc_unix': Trace.utc_zero,
		'pipeline_counters': pipeline, 'pipeline_labels': ['canvas','mesh','surface','draw','specialization'],
		'pipeline_rows': Trace.pipeline_rows, 'render_callback_rows': Trace.render_rows,
		'teardown_detail': detail, 'old_direct_child_count': child_count, 'old_direct_child_types': child_counts, 'old_child_observed_count': child_observed, 'old_child_sample_types': child_sample_counts, 'old_child_signal_rows': Trace.child_rows,
		'cache_before': initial_cache, 'cache_after': cache_observation(),
		'engine': Engine.get_version_info(), 'display': DisplayServer.get_name(),
		'real_forward_plus': real_draw, 'scanned': game.w.scanned, 'gpu_counters': gpu,
		'gpu': RenderingServer.get_video_adapter_name(), 'gpu_api': RenderingServer.get_video_adapter_api_version(),
		'render_method': RenderingServer.get_current_rendering_method(), 'render_driver': RenderingServer.get_current_rendering_driver_name(),
		'shader_cache_enabled': ProjectSettings.get_setting('rendering/shader_compiler/shader_cache/enabled', null),
		'pipeline_cache_enabled': ProjectSettings.get_setting('rendering/rendering_device/pipeline_cache/enable', null), 'viewport_size': str(root.size),
		'root_msaa': int(root.msaa_3d), 'max_fps': Engine.max_fps, 'vsync': int(DisplayServer.window_get_vsync_mode()) if real_draw else -1, 'clock_minute': float(game.clock.minute),
		'period': game.clock.period(), 'weather': game.weather.current, 'preset': game.graphics.preset,
		'position': str(game.p.position), 'camera_yaw': game.p.rotation.y,
		'camera_pitch': game.p.eye.rotation.x, 'events_us_from_enter': rows, 'frames': draw_rows
	}
	print('HARBOR_PROFILE_JSON ', JSON.stringify(output))
	game.queue_free()
	await process_frame
	if pair_mode != 'single' and not pair_write(pair_mode + '_complete'):
		refuse('could not write pair completion receipt')
		return
	print('HARBOR_PROFILE_OK ', 'real_draw' if real_draw else 'headless_only', ' ', rows.size(), ' events, ', draw_rows.size(), ' frames')
	quit(0)
