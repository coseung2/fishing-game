extends SceneTree
## Photographs a place from fixed eye positions and times each view.
## Run it through look.ps1. ++ <out dir> <tag> <place id> [view,view...] [weather as period:sky]
## Views are kept in views/<place id>.json: name -> [[x, y, z], [pitch, yaw, roll], "stand"?].
## "stand" puts the eye 1.62 m over the drawn ground there.


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var a := OS.get_cmdline_user_args()
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/%s.json' % a[2]))
	DirAccess.make_dir_recursive_absolute(a[0])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1920, 1080)
	var began := Time.get_ticks_msec()
	var map = load('res://maps/MapCatalog.gd').create(a[2])
	root.add_child(map)
	var eye := Camera3D.new()
	eye.fov = 70
	root.add_child(eye)
	eye.current = true
	var far = map.get('view_far')
	eye.far = maxf(420.0, float(far) if far != null else 0.0)
	print('LOOK built %d ms' % (Time.get_ticks_msec() - began))
	if a.size() > 4: map.hear(a[4].get_slice(':', 0), a[4].get_slice(':', 1))
	for id: String in (Array(a[3].split(',')) if a.size() > 3 and a[3] != 'all' else views.keys()):
		var v: Array = views[id]
		eye.position = Vector3(v[0][0], v[0][1], v[0][2])
		eye.rotation_degrees = Vector3(v[1][0], v[1][1], v[1][2])
		if v.size() > 2: eye.position.y = map.drawn_height(eye.position.x, eye.position.z) + 1.62
		for i in 24:
			map.reflect_lake(eye)
			await process_frame
		var times := []
		var last := Time.get_ticks_usec()
		for i in 60:
			map.reflect_lake(eye)
			await process_frame
			times.append((Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		times.sort()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0].path_join('%s_%s.png' % [a[1], id]))
		print('LOOK %s %s med %.2f p95 %.2f ms, draws %d, prims %.1fM' % [a[1], id, times[30], times[57],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	quit(0)
