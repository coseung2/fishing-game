extends SceneTree
## Separate one-trip diagnostic. Never run on the real user's save profile.
const Trace := preload('res://tools/HarborArrivalTrace.gd')
const Baked := preload('res://maps/Baked.gd')
const Target := 'estuary_breakwater'
const ExpectedKey := '05ae8209a43a3b198dea626cd36d17e07364e61482f2869b6ea1f89e63aa0f8c'
const ExpectedBin := '4e98f5487e9b89402ee7b8ceb1a27d151afaba9c0619f7f822bfc207ccf85011'
const SourceHead := '41f0bf97bb1e02e85e6e038a8ad065d88e220017'
var args := OS.get_cmdline_user_args()
var game
var draw_rows: Array = []
var pre_us := -1
var return_us := -1
var gpu := false
var real_draw := false
var root_rid := RID()
var mirror_rid := RID()

func _initialize() -> void: run.call_deferred()

func refuse(why: String) -> void:
	printerr('HARBOR_PROFILE_REFUSED: ', why)
	quit(1)

func path_norm(p: String) -> String:
	return p.replace('\\', '/').simplify_path().trim_suffix('/').to_lower()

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
	var script := 'res://maps/EstuaryBreakwater.gd'
	if Baked.key_of(Target, script) != ExpectedKey or Baked.keys().get(Target, '') != ExpectedKey or FileAccess.get_sha256(Baked.path_of(Target)) != ExpectedBin:
		refuse('unexpected Estuary key or actual rebaked bin; do not profile a stale cache')
		return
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
		'base_sha': SourceHead, 'bake_key': ExpectedKey, 'bake_bin_sha256': ExpectedBin,
		'engine': Engine.get_version_info(), 'display': DisplayServer.get_name(),
		'real_forward_plus': real_draw, 'scanned': game.w.scanned, 'gpu_counters': gpu,
		'gpu': RenderingServer.get_video_adapter_name(), 'viewport_size': str(root.size),
		'root_msaa': int(root.msaa_3d), 'clock_minute': float(game.clock.minute),
		'period': game.clock.period(), 'weather': game.weather.current, 'preset': game.graphics.preset,
		'position': str(game.p.position), 'camera_yaw': game.p.rotation.y,
		'camera_pitch': game.p.eye.rotation.x, 'events_us_from_enter': rows, 'frames': draw_rows
	}
	print('HARBOR_PROFILE_JSON ', JSON.stringify(output))
	print('HARBOR_PROFILE_OK ', 'real_draw' if real_draw else 'headless_only', ' ', rows.size(), ' events, ', draw_rows.size(), ' frames')
	game.queue_free()
	await process_frame
	quit(0)
