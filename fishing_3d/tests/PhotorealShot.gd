extends SceneTree
## Screen check for the photoreal pilot, needs real graphics output:
## godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tests/PhotorealShot.gd ++ <out dir> [map id ...]
## A map id may name some of its views, as sanbit_reservoir:spawn,shore.
## Run it again with --rendering-method gl_compatibility for the web look.
## Builds each map on its own (jeju_rocks and mist_valley by default) and
## saves 1920x1080 PNGs named <map>_<view>_<renderer>.png. Maps without set
## views below are framed from the angler's eye: ahead, 60 degrees either
## side, and from above behind the spawn.

const VIEWS := {
	'sanbit_reservoir': [
		['spawn', Vector3(0.31, 2.22, 27), Vector3(-6.3, 24.6, 0)],
		['shore', Vector3(-3.6, 2.15, 39.2), Vector3(-4, 48, 0)],
		['lodge', Vector3(0.8, 2.25, 38.2), Vector3(-2, -107, 0)],
		['above', Vector3(3.23, 8.22, 33.36), Vector3(-24, 24.6, 0)],
	],
	'jeju_rocks': [
		['spawn', Vector3(0, 3.25, -3.4), Vector3(-9, 0, 0)],
		['coast', Vector3(-12, 4.5, 2), Vector3(-12, -38, 0)],
		['inland', Vector3(4, 5.5, -6), Vector3(-6, 160, 0)],
	],
	'mist_valley': [
		['spawn', Vector3(14.2, 2.3, -6.2), Vector3(-7, 47, 0)],
		['falls', Vector3(6, 2.6, -14), Vector3(-2, 10, 0)],
		['bridge', Vector3(10, 3.2, 40), Vector3(-8, -10, 0)],
	],
}

func auto_views(map) -> Array:
	var s: Dictionary = map.spawn()
	var eye: Vector3 = s.position + Vector3(0, 1.6, 0)
	var yaw := rad_to_deg(float(s.get('yaw', 0.0)))
	var pitch := rad_to_deg(float(s.get('pitch', -0.1)))
	var back := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw))) * 7.0
	return [
		['spawn', eye, Vector3(pitch, yaw, 0)],
		['left', eye, Vector3(pitch, yaw + 60, 0)],
		['right', eye, Vector3(pitch, yaw - 60, 0)],
		['above', eye + back + Vector3(0, 6, 0), Vector3(-24, yaw, 0)],
	]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else OS.get_user_data_dir()
	var ids: Array = Array(args.slice(1)) if args.size() > 1 else VIEWS.keys()
	DirAccess.make_dir_recursive_absolute(out)
	var tier := RenderingServer.get_current_rendering_method()
	root.size = Vector2i(1920, 1080)
	for wanted in ids:
		var id: String = wanted.get_slice(':', 0)
		var only: PackedStringArray = wanted.get_slice(':', 1).split(',', false) if ':' in wanted else PackedStringArray()
		var started := Time.get_ticks_msec()
		var map = preload('res://maps/MapCatalog.gd').create(id)
		root.add_child(map)
		var cam := Camera3D.new()
		cam.fov = 70
		# The player's eye: 420 unless the place asks to see farther
		# (Lake._arrive applies the same rule), so these shots show what
		# the game shows.
		var view_far = map.get('view_far')
		cam.far = 420.0 if view_far == null else maxf(420.0, float(view_far))
		root.add_child(cam)
		cam.current = true
		print('PHOTOREAL_BUILT %s %d ms' % [id, Time.get_ticks_msec() - started])
		var views: Array = VIEWS.get(id, auto_views(map))
		var names := PackedStringArray()
		for v in views: names.append(v[0])
		for asked in only:
			if not asked in names:
				print('PHOTOREAL_SHOT %s has no view %s (it has %s)' % [id, asked, ', '.join(names)])
		for v in views:
			if not only.is_empty() and not (v[0] in only): continue
			started = Time.get_ticks_msec()
			cam.position = v[1]
			cam.rotation_degrees = v[2]
			# Let fog, SSIL and the mirror settle. The water's mirror camera
			# follows this one as Lake.gd moves it after the angler's eye
			# each frame; left alone it would stay where the place put it and
			# the water would reflect the wrong part of the scene.
			for i in 40:
				map.reflect_lake(cam)
				await process_frame
			await RenderingServer.frame_post_draw
			var path: String = out.path_join('%s_%s_%s.png' % [id, v[0], tier])
			root.get_texture().get_image().save_png(path)
			print('PHOTOREAL_SHOT %s %d ms' % [path, Time.get_ticks_msec() - started])
		cam.queue_free()
		map.queue_free()
		await process_frame
	quit(0)
