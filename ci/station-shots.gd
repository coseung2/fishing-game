extends SceneTree
## Private deterministic photographic poses, not a walking replay. See #62 for route proof.
const VIEWS := {
	"A-front": [Vector3(6.70, 2.24, 41.72), Vector3(6.70, 1.98, 39.16)],
	"B-lateral": [Vector3(6.46, 2.24, 41.72), Vector3(6.70, 1.98, 39.16)],
	"C-oblique": [Vector3(5.25, 2.24, 41.55), Vector3(6.70, 1.98, 39.16)],
	"D-far": [Vector3(-12.40, 2.17, 42.00), Vector3(6.70, 1.98, 39.16)],
	"E-nearer": [Vector3(-9.30, 2.17, 42.00), Vector3(6.70, 1.98, 39.16)],
}

func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error("STATION_SHOTS_FAIL " + reason)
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
	var profile := output.path_join("private-empty-profile")
	if DirAccess.make_dir_absolute(profile) != OK:
		_fail("Unable to create empty isolated profile.")
		return
	game.save_path = profile.path_join("journal.json")
	game.aquarium_save_path = profile.path_join("decor.json")
	game._shop_profile_dir = profile
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process_input(false)
	game.menu("play")
	if (game.w.get_node_or_null("StationEquipment") != null) != (args[1] == "after"):
		_fail("Wrong live scenery variant.")
		return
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
		print("STATION_SHOT ", name)
	game.free()
	var store := DirAccess.open(profile)
	if store == null:
		_fail("Lost isolated profile.")
		return
	store.include_hidden = true
	if not store.get_files().is_empty() or not store.get_directories().is_empty():
		_fail("Unexpected save write.")
		return
	store = null
	if DirAccess.remove_absolute(profile) != OK:
		_fail("Could not remove empty isolated profile.")
		return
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
