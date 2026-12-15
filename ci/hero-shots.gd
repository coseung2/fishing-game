extends SceneTree
## Private, disposable full-LFS art proof. Not part of the game export.
## godot --path fishing_3d --resolution 1280x720 --audio-driver Dummy \
##   --script /absolute/hero-shots.gd -- /absolute/output before|after SHA40

const VIEWS := {
	"A-inside": [Vector3(7.25, 2.24, 42.25), Vector3(1.10, 1.37, 40.08)],
	"B-threshold": [Vector3(4.07, 2.16, 41.84), Vector3(0.13, 0.76, 39.08)],
	"C-landfall-back": [Vector3(0.03, 2.165, 38.72), Vector3(4.55, 1.63, 42.05)],
	"D-dock-forward-control": [Vector3(0.03, 2.165, 38.72), Vector3(0.02, 1.74, 25.00)],
}


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error("HERO_SHOTS_FAIL " + reason)
	quit(1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var version := Engine.get_version_info()
	if (args.size() != 3 or not args[0].is_absolute_path() or args[1] not in ["before", "after"]
			or args[2].length() != 40 or not args[2].is_valid_hex_number()):
		_fail("Expected an absolute output path, before|after and a 40-char SHA.")
		return
	if ([version.major, version.minor, version.patch] != [4, 6, 1]
			or DisplayServer.get_name() == "headless"
			or RenderingServer.get_current_rendering_method() != "gl_compatibility"):
		_fail("Requires visible Godot 4.6.1 Compatibility.")
		return
	var output := args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		_fail("Output directory unavailable.")
		return
	var game = load("res://Lake.tscn").instantiate()
	game.save_path = "user://hero-photo-%s.json" % Time.get_ticks_usec()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process_input(false)
	game.menu("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.p.eye.fov = 68.0
	var camera: Camera3D = game.p.eye
	var poses := {}
	for tag in VIEWS:
		var eye: Vector3 = VIEWS[tag][0]
		var focus: Vector3 = VIEWS[tag][1]
		game.p.position = eye - Vector3.UP * camera.position.y
		camera.look_at(focus, Vector3.UP)
		for i in 4:
			await process_frame
			await RenderingServer.frame_post_draw
		var axis := (-camera.global_basis.z).normalized()
		if (root.get_camera_3d() != camera or not camera.global_position.is_equal_approx(eye)
				or axis.dot((focus - eye).normalized()) < 0.999
				or game.screen != "play" or game.audible):
			_fail("Unexpected view or audio state in " + tag)
			return
		var image := root.get_texture().get_image()
		var name := "%s-%s.png" % [args[1], tag]
		if (image == null or image.get_size() != Vector2i(1280, 720) or not _has_content(image)
				or image.save_png(output.path_join(name)) != OK):
			_fail("Empty or mis-sized frame " + tag)
			return
		poses[name] = {"eye": [eye.x, eye.y, eye.z], "target": [focus.x, focus.y, focus.z],
				"fov": camera.fov}
		print("HERO_SHOT ", name)
	var meta := FileAccess.open(output.path_join(args[1] + "-audit.json"), FileAccess.WRITE)
	if meta == null:
		_fail("Could not write metadata.")
		return
	meta.store_string(JSON.stringify({"main": args[2], "variant": args[1],
			"engine": version.string, "viewport": [1280, 720],
			"adapter": RenderingServer.get_video_adapter_name(), "poses": poses}, "\t") + "\n")
	meta.close()
	quit(0)


func _has_content(image: Image) -> bool:
	var origin := image.get_pixel(64, 64)
	for pixel in [Vector2i(640, 99), Vector2i(290, 410), Vector2i(640, 360),
			Vector2i(990, 540), Vector2i(613, 670)]:
		if not image.get_pixelv(pixel).is_equal_approx(origin):
			return true
	return false
