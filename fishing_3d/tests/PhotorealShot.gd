extends SceneTree
## Screen check for the photoreal pilot, needs real graphics output:
## godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tests/PhotorealShot.gd ++ <out dir>
## Run it again with --rendering-method gl_compatibility for the web look.
## Builds jeju_rocks and mist_valley on their own, frames each from the
## angler's spot and two more viewpoints, and saves 1920x1080 PNGs named
## <map>_<view>_<renderer>.png.

const VIEWS := {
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

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	var tier := RenderingServer.get_current_rendering_method()
	root.size = Vector2i(1920, 1080)
	for id in VIEWS:
		var map = preload('res://maps/MapCatalog.gd').create(id)
		root.add_child(map)
		var cam := Camera3D.new()
		cam.fov = 70
		cam.far = 4000
		root.add_child(cam)
		cam.current = true
		for v in VIEWS[id]:
			cam.position = v[1]
			cam.rotation_degrees = v[2]
			# Let fog, SSIL and the mirror settle.
			for i in 40: await process_frame
			await RenderingServer.frame_post_draw
			var path: String = out.path_join('%s_%s_%s.png' % [id, v[0], tier])
			root.get_texture().get_image().save_png(path)
			print('PHOTOREAL_SHOT ', path)
		cam.queue_free()
		map.queue_free()
		await process_frame
	quit(0)
