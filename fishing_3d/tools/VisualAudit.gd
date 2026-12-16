extends Node
## Disposable visual/performance runner for the actual Lake.tscn.
## See docs/FISH_VISUAL_REVIEW.md. Do not include in the shipping export.

# --expect=rigged requires PR #3's Specimen adapter and its three GLBs.
# SPECIES node names and HOOK must match SpecimenTrial and Landing.follow.
# Keep these as independent expectations; --expect=legacy checks the baseline.
const SPECIES := {
	1: ["carp", 59.0, "common-carp_skinned"],
	2: ["catfish", 64.0, "amur-catfish_skinned"],
	4: ["trout", 42.0, "rainbow-trout_skinned"],
}
const SCHOOL := [1, 2, 4, 1, 2, 4, 1, 2, 4, 1]
const VIEWS := {"side": 0.0, "oblique": -PI / 4.0, "front": -PI / 2.0}
const ROUTES := ["dock", "catch", "tank"]
const WARMUP_SECONDS := 10.0
const SAMPLE_SECONDS := 60.0
const SAMPLE_COUNT := 3
const HOOK := Vector3(0.47, 0, 0)

var game
var window: Window
var save_dir := ""
var mode := ""
var expected := ""
var artifacts := PackedStringArray()
var report := {}
var cycle_index := -1
var cycle_state := ""
var previous_t := 0.0
var tank_ready := false
var focus_losses := 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focus_losses += 1


func _ready() -> void:
	_run.call_deferred()


func _argument(key: String, fallback: String) -> String:
	var prefix := "--" + key + "="
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	if OS.has_feature("web"):
		var expression := "new URLSearchParams(location.search).get(" + JSON.stringify(key) + ")"
		var value: Variant = JavaScriptBridge.eval(expression)
		if value is String and not value.is_empty():
			return value
	return fallback


func _fail(message: String) -> void:
	push_error("VISUAL_AUDIT_FAIL: " + message)
	get_tree().quit(1)


func _run() -> void:
	mode = _argument("audit", "photos")
	expected = _argument("expect", "rigged")
	var revision := _argument("revision", "")
	var version := Engine.get_version_info()
	if mode not in ["photos", "bench", "logic"] or expected not in ["rigged", "legacy"]:
		_fail("Specify --audit=photos|bench|logic and --expect=rigged|legacy.")
		return
	if revision.length() != 40 or not revision.is_valid_hex_number():
		_fail("Specify an exact Git SHA with --revision=<sha>.")
		return
	if [version.major, version.minor, version.patch] != [4, 6, 1]:
		_fail("Use the pinned Godot 4.6.1 standard build.")
		return
	if mode != "logic" and (DisplayServer.get_name() == "headless"
			or RenderingServer.get_current_rendering_method() != "gl_compatibility"):
		_fail("Photos and timing need a real Compatibility renderer, not headless.")
		return

	window = get_tree().root
	save_dir = "user://visual-audit-%s-%d-%d" % [mode, int(Time.get_unix_time_from_system()),
			Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(save_dir) != OK:
		_fail("Cannot create the isolated QA output directory.")
		return
	var scene := load("res://Lake.tscn") as PackedScene
	if scene == null:
		_fail("Cannot load Lake.tscn. Restore LFS assets and run the editor import first.")
		return
	print("VISUAL_AUDIT_LOADING Lake.tscn")
	var start := Time.get_ticks_usec()
	game = scene.instantiate()
	game.save_path = save_dir.path_join("journal.json")
	add_child(game)
	print("VISUAL_AUDIT_READY ", mode)
	if not _muted():
		_fail("Game did not start muted.")
		return

	# Fixture inputs replace player/physics input, not the actual scene or art.
	# Keep Lake._process, the true cameras and the reflection viewport active.
	game.set_physics_process(false)
	game.set_process_input(false)
	game.landing.set_process(false)
	report = {
		"mode": mode, "expected_models": expected, "revision": revision,
		"engine": version.string, "platform": OS.get_name(),
		"device_label": _argument("device", "unlabelled"),
		"adapter": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"fps_cap": Engine.max_fps,
		"scene_instantiate_and_ready_ms": (Time.get_ticks_usec() - start) / 1000.0,
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"windows": [], "captures": [], "first_fight_setup_ms": {},
	}
	# Preserve the original key for existing report consumers. This is CPU-side
	# fight setup (including the first pose), not network or GPU latency.
	report["cold_staging_ms"] = report.first_fight_setup_ms
	if OS.has_feature("web"):
		report["browser_ua"] = JavaScriptBridge.eval("navigator.userAgent")
	if mode != "logic":
		await RenderingServer.frame_post_draw
		var viewport_size := window.get_texture().get_size()
		report["viewport"] = [viewport_size.x, viewport_size.y]
		if viewport_size != Vector2(1280, 720):
			_fail("Expected a 1280x720 rendered viewport, got %s." % viewport_size)
			return

	var ok := false
	match mode:
		"photos": ok = await _photos()
		"bench": ok = await _bench()
		"logic": ok = _logic()
	if not ok:
		return
	if FileAccess.file_exists(game.save_path):
		_fail("Visual fixture unexpectedly wrote a journal.")
		return
	_finish()


func _muted() -> bool:
	return not game.audible and not (game.audio.playing or game.wind.playing
			or game.shore_audio.playing or game.splash.playing)


func _scene_ok(screen: String) -> bool:
	var expected_camera: Camera3D = game.tank_cam if screen == "tank" else game.p.eye
	if (game.screen != screen or window.get_camera_3d() != expected_camera or not _muted()
			or get_tree().paused or (screen == "result" and not game.card.visible)):
		_fail("Expected active, muted %s scene; found %s." % [screen, game.screen])
		return false
	return true


func _dock(t: float) -> void:
	# Analytic closed route centred on the existing pier. Same pose at t=0 on both builds.
	var drift := TAU * t / 12.0
	game.p.position = Vector3(0.42 * sin(drift), 0.62, 30.5 + 5.4 * cos(drift))
	game.p.rotation.y = 0.37 * sin(drift)
	game.p.eye.rotation.x = -0.15
	game.p.eye.fov = 68.0


func _stage_fight(slot: int) -> bool:
	var start := Time.get_ticks_usec()
	game.landing.clear_fish()
	game.menu("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.p.position = Vector3(0.32, 0.62, 24.2)
	game.p.rotation.y = 0.11
	game.p.eye.rotation.x = -0.19
	game.p.eye.fov = 68.0
	var f = game.f
	var cm: float = SPECIES[slot][1]
	f.index = slot
	f.phase = "bite"
	f.timer = 0.55
	f.power = 0.74
	f.start = game.p.eye.global_position
	f.target = Vector3(-1.15, 0, 11.0)
	f.click(true, game.p, game.w)
	f.hooked_cm = cm
	f.state.distance = f.initial * 0.52
	_fight_pose(0.75)
	if not report.first_fight_setup_ms.has(slot):
		report.first_fight_setup_ms[slot] = (Time.get_ticks_usec() - start) / 1000.0
	var fish: Node3D = game.landing.specimen
	if not _check_fish(fish, "Swim", slot) or not _scene_ok("play"):
		return false
	var line_end: Vector3 = game.gear.line.global_position * 2.0 - game.gear.tip.global_position
	if line_end.distance_to(fish.to_global(HOOK)) > 0.0001:
		_fail("Fight line disagrees with the specimen hook.")
		return false
	return true


func _fight_pose(t: float) -> void:
	var f = game.f
	f.timer = t
	f.bob = Vector3(-0.45 + 0.30 * sin(t * 1.8), 0, 18.2 + 0.32 * cos(t))
	game.gear.update_gear(f)
	game.landing.follow()


func _check_fish(fish: Node3D, clip: String, slot: int) -> bool:
	if not is_instance_valid(fish) or not fish.is_visible_in_tree():
		_fail("Expected visible specimen.")
		return false
	var player := fish.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if expected == "rigged":
		var parts := fish.find_children("*", "MeshInstance3D", true, false)
		if player == null or player.current_animation != clip or parts.size() != 1:
			_fail("Expected PR #3 rig and %s; legacy fallback is not a candidate pass." % clip)
			return false
		var part := parts[0] as MeshInstance3D
		if part.skin == null or part.layers != 2 or part.name != SPECIES[slot][2]:
			_fail("Expected skinned, layer-2 %s." % SPECIES[slot][2])
			return false
	elif player != null or not (fish is MeshInstance3D) or fish.mesh == null:
		_fail("Legacy comparison must use the baseline profile, not a rig.")
		return false
	return true


func _stage_lift(slot: int) -> void:
	game.f.cancel()
	game.landed(slot, SPECIES[slot][1])


func _stage_tank() -> bool:
	game.f.cancel()
	game.landing.clear_fish()
	if not tank_ready:
		for slot in SCHOOL:
			game.stock({"id": slot, "cm": SPECIES[slot][1]})
		tank_ready = true
	game.menu("tank")
	if game.tank.get_child_count() != 13:
		_fail("Tank must render exactly ten residents.")
		return false
	for i in range(3, 13):
		if not _check_fish(game.tank.get_child(i), "Swim", SCHOOL[i - 3]):
			return false
	return _scene_ok("tank")


func _logic() -> bool:
	# Headless wiring sanity check. No pixels or timings count as evidence.
	for slot in SPECIES:
		if not _stage_fight(slot):
			return false
		_stage_lift(slot)
		game.landing._process(2.2)
		if not _scene_ok("result") or not _check_fish(game.landing.specimen, "Hover", slot):
			return false
		game.card.hide()
	return _stage_tank()


func _photos() -> bool:
	game.menu("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_dock(0.0)
	if not await _shot("dock", "play"):
		return false
	for slot in SPECIES:
		var name: String = SPECIES[slot][0]
		if not _stage_fight(slot) or not await _shot("%s-fight" % name, "play"):
			return false
		_stage_lift(slot)
		game.landing._process(0.92)
		if not await _shot("%s-lift" % name, "lift"):
			return false
		game.landing._process(1.3)
		game.landing.elapsed = 0.0
		if not _check_fish(game.landing.specimen, "Hover", slot):
			return false
		var player := game.landing.specimen.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player != null:
			player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			player.advance(0.2)
			player.seek(player.current_animation_length * 0.25, true)
		for pose in VIEWS:
			game.landing.angle = Vector2(VIEWS[pose], 0)
			game.landing.zoom = {"side": 1.0, "oblique": 1.10, "front": 0.75}[pose]
			game.landing.inspect()
			if not await _shot("%s-result-%s" % [name, pose], "result"):
				return false
		game.card.hide()
	return _stage_tank() and await _shot("tank-ten", "tank")


# 8 x 4 tiles in the checked 1280 x 720 readback, 20 local contrasts per
# tile. A tooltip, a few stray pixels or a narrow HUD strip cannot stand
# in for detail across the scene. This is a blank-frame guard, not art QA.
static func _has_scene_detail(image: Image) -> bool:
	var rows := {}
	var columns := {}
	var varied := 0
	for row in 4:
		for column in 8:
			var edges := 0
			for dy in range(22, 180, 45):
				for dx in range(8, 160, 32):
					var x: int = column * 160 + dx
					var y: int = row * 180 + dy
					var a := image.get_pixel(x, y)
					var b := image.get_pixel(x + 16, y)
					if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) >= 0.05:
						edges += 1
			if edges >= 2:
				varied += 1
				rows[row] = true
				columns[column] = true
	return varied >= 8 and rows.size() >= 3 and columns.size() >= 4


func _shot(label: String, screen: String) -> bool:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not _scene_ok(screen):
		return false
	var image := window.get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != Vector2i(1280, 720):
		_fail("Empty or unexpected viewport readback for " + label)
		return false
	if not _has_scene_detail(image):
		_fail("Insufficient distributed scene detail in " + label)
		return false
	var name := label + ".png"
	if image.save_png(save_dir.path_join(name)) != OK:
		_fail("Cannot write " + name)
		return false
	artifacts.append(name)
	print("VISUAL_AUDIT_CAPTURE ", name)
	report.captures.append({"file": name, "screen": screen})
	return true


func _bench() -> bool:
	for route in ROUTES:
		for run in range(1, SAMPLE_COUNT + 1):
			print("VISUAL_AUDIT_SAMPLING ", route, " ", run, "/", SAMPLE_COUNT)
			var result := await _sample(route)
			if result.is_empty():
				return false
			result["run"] = run
			report.windows.append(result)
			print("VISUAL_AUDIT_WINDOW ", JSON.stringify(result))
	return true


# Only probe the browser at the boundaries, not inside each frame interval.
# Visibility does not tell us whether another window obscures the canvas.
func _display_state() -> Dictionary:
	if OS.has_feature("web"):
		return {"focused": JavaScriptBridge.eval("document.hasFocus()") == true,
				"visible": JavaScriptBridge.eval("document.visibilityState === 'visible'") == true}
	return {"focused": window.has_focus(), "visible": window.visible and window.mode != Window.MODE_MINIMIZED}


func _sample(route: String) -> Dictionary:
	cycle_index = -1
	if route == "tank":
		if not _stage_tank():
			return {}
	elif route == "dock":
		game.f.cancel()
		game.landing.clear_fish()
		game.menu("play")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var started := Time.get_ticks_usec()
	var previous := started
	var first_sample := 0
	var display_start := {}
	var losses_at_start := 0
	var intervals := PackedFloat64Array()
	var draws := PackedFloat64Array()
	var seen := {}
	var elapsed := 0.0
	while first_sample == 0 or previous - first_sample < SAMPLE_SECONDS * 1000000.0:
		var screen := "play"
		if route == "dock":
			_dock(elapsed)
		elif route == "catch":
			screen = _catch_route(elapsed)
			if screen.is_empty():
				return {}
		else:
			screen = "tank"
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if not _scene_ok(screen):
			return {}
		elapsed = (now - started) / 1000000.0
		if elapsed >= WARMUP_SECONDS:
			if first_sample == 0:
				display_start = _display_state()
				losses_at_start = focus_losses
				now = Time.get_ticks_usec()
				first_sample = now
			else:
				intervals.append((now - previous) / 1000.0)
				draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				var phase := cycle_state if route == "catch" else route
				seen[phase] = int(seen.get(phase, 0)) + 1
		previous = now
	var display_end := _display_state()
	var focus_ok: bool = (display_start.focused and display_start.visible
			and display_end.focused and display_end.visible and focus_losses == losses_at_start)
	if intervals.is_empty():
		_fail("No rendered frame timing samples.")
		return {}
	intervals.sort()
	draws.sort()
	if draws[-1] <= 0.0:
		_fail("No renderer draw calls during the timing window.")
		return {}
	var seconds := (previous - first_sample) / 1000000.0
	var coverage := (route != "catch" or (seen.has("play") and seen.has("lift")
			and seen.has("result") and seen.has("release")))
	return {"route": route, "warmup_s": WARMUP_SECONDS, "sample_s": seconds,
			"coverage_complete": coverage, "frames_by_stage": seen,
			"display_start": display_start, "display_end": display_end,
			"focus_losses": focus_losses - losses_at_start, "focus_ok": focus_ok,
			"frames": intervals.size(), "fps": intervals.size() / seconds,
			"p50_ms": _percentile(intervals, 0.50), "p95_ms": _percentile(intervals, 0.95),
			"p99_ms": _percentile(intervals, 0.99), "worst_ms": intervals[-1],
			"p50_draw_calls": _percentile(draws, 0.50), "max_draw_calls": draws[-1]}


func _percentile(samples: PackedFloat64Array, p: float) -> float:
	return samples[clampi(ceili(p * samples.size()) - 1, 0, samples.size() - 1)]


func _catch_route(t: float) -> String:
	var number := int(t / 8.0)
	var slot: int = [1, 2, 4][number % 3]
	var at := fmod(t, 8.0)
	if cycle_index != number:
		cycle_index = number
		cycle_state = "play"
		previous_t = at
		game.card.hide()
		if not _stage_fight(slot):
			return ""
	if at < 1.3:
		_fight_pose(at + 0.75)
	elif cycle_state == "play":
		_stage_lift(slot)
		cycle_state = "lift"
	elif cycle_state == "lift":
		game.landing._process(at - previous_t)
		if game.screen == "result":
			cycle_state = "result"
	elif at > 6.5 and cycle_state == "result":
		game.card.hide()
		game.menu("release")
		game.landing.release_fish()
		cycle_state = "release"
	elif cycle_state == "release":
		game.landing._process(at - previous_t)
		if game.screen == "play":
			cycle_state = "done"
	else:
		game.landing._process(at - previous_t)
	previous_t = at
	return "play" if cycle_state == "done" else cycle_state


func _finish() -> void:
	var report_file := FileAccess.open(save_dir.path_join("audit.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Cannot write audit.json.")
		return
	report_file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	report_file.close()
	artifacts.append("audit.json")
	if not OS.has_feature("web"):
		print("VISUAL_AUDIT_OK ", ProjectSettings.globalize_path(save_dir))
		get_tree().quit(0)
		return

	var zip_path := save_dir.path_join("visual-audit.zip")
	var archive := ZIPPacker.new()
	if archive.open(zip_path) != OK:
		_fail("Cannot create report ZIP.")
		return
	for name in artifacts:
		if (archive.start_file(name) != OK
				or archive.write_file(FileAccess.get_file_as_bytes(save_dir.path_join(name))) != OK
				or archive.close_file() != OK):
			archive.close()
			_fail("Cannot package " + name)
			return
	if archive.close() != OK:
		_fail("Cannot finalize report ZIP.")
		return
	var button := Button.new()
	var overlay := CanvasLayer.new()
	overlay.layer = 100
	add_child(overlay)
	overlay.add_child(button)
	button.position = Vector2(16, 16)
	button.text = "Download visual audit"
	button.pressed.connect(func() -> void:
		JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(zip_path),
				"visual-audit-" + mode + ".zip", "application/zip"))
	print("VISUAL_AUDIT_OK Download visual audit")
