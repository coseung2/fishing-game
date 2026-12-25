extends SceneTree
## Local Windows 4.6.2 Forward+ check for the handed-off harbour hill window kit.
## Usage: godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy
##        --script res://tools/scenery/harbour_village/HillWindowsForwardCheck.gd
##        ++ <out dir>

var _out := "user://hill_windows_forward"

func _initialize() -> void:
	_run.call_deferred()

func _sort_pct(vals: Array, pct: float) -> float:
	if vals.is_empty():
		return 0.0
	var sorted := vals.duplicate()
	sorted.sort()
	var idx := clampi(int(round(pct * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return float(sorted[idx])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1920, 1080)
	var map = preload("res://maps/MapCatalog.gd").create("estuary_breakwater")
	if map == null:
		push_error("HILL_WINDOWS_CHECK could not create estuary_breakwater")
		quit(1)
		return
	root.add_child(map)
	await process_frame
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 420.0
	root.add_child(cam)
	cam.current = true
	var views := [
		["quay_hill", Vector3(4.0, 5.0, 36.0), Vector3(16.0, 4.5, 60.0)],
		["lane_windows", Vector3(2.0, 6.0, 48.0), Vector3(12.0, 4.5, 60.0)],
		["hill_east", Vector3(36.0, 10.0, 76.0), Vector3(18.0, 4.5, 62.0)],
	]
	var tier := RenderingServer.get_current_rendering_method()
	print("HILL_WINDOWS_CHECK start map=estuary_breakwater tier=", tier, " out=", _out)
	for period: String in ["day", "dusk", "night"]:
		map.hear(period, "clear")
		for i in 180:
			await process_frame
		if map.get("skies") != null:
			var guard := 0
			while not map.skies.settled() and guard < 240:
				await process_frame
				guard += 1
		for v in views:
			cam.position = v[1]
			cam.look_at(v[2], Vector3.UP)
			for i in 24:
				await process_frame
			await RenderingServer.frame_post_draw
			var path: String = _out.path_join("%s_%s_%s.png" % [v[0], period, tier])
			var img := root.get_texture().get_image()
			var err := img.save_png(path)
			print("HILL_WINDOWS_SHOT ", period, " ", path, " err=", err)
		# Frame-time sample at fixed camera (quay_hill) after settling.
		cam.position = views[0][1]
		cam.look_at(views[0][2], Vector3.UP)
		var times: Array = []
		var draws := 0
		for i in 240:
			var t0 := Time.get_ticks_usec()
			await process_frame
			await RenderingServer.frame_post_draw
			times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var med := _sort_pct(times, 0.5)
		var p95 := _sort_pct(times, 0.95)
		print("HILL_WINDOWS_PERF ", period, " frames=", times.size(), " median_ms=", "%.2f" % med,
			" p95_ms=", "%.2f" % p95, " draw_calls=", draws)
	print("HILL_WINDOWS_CHECK done")
	quit(0)
