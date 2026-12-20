extends SceneTree
## The four screens of the UI, drawn by the game itself in a 960x720 window
## (a 1280x960 canvas): title, place cards, play at rest and a bite.
## godot --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy --path . --script tools/ui/ui_preview.gd ++ <out_dir> [method]
## Needs a window (CI runs it under xvfb). Saves ui_<screen>_<method>.png and
## prints UI_PREVIEW 4 screens OK. Uses a throwaway save folder, never the real save.
const WINDOW := Vector2i(960, 720)
const SCREENS := ["intro", "travel", "play", "bite"]


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass an output folder.")
		quit(2)
		return
	var out := args[0]
	var method := args[1] if args.size() > 1 else str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = WINDOW
	var folder := "user://ui-preview-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await _frames(12)
	var saved := 0
	for screen in SCREENS:
		match screen:
			"intro":
				lake.menu("intro")
			"travel":
				lake.menu("pause")
			"play":
				lake.menu("play")
				lake.pointer.mode = "drag"
			"bite":
				lake.f.index = 4
				lake.f.phase = "bite"
				lake.f.timer = 0.4
				lake.f.start = lake.p.eye.global_position
				lake.f.target = lake.f.start - lake.p.basis.z * 14.0
				lake.f.bob = lake.f.target
		await _frames(8)
		var shot: Image = root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var path := out.path_join("ui_%s_%s.png" % [screen, method])
		if shot.save_png(path) == OK:
			saved += 1
			print("UI_PREVIEW_SHOT %s %dx%d" % [screen, shot.get_width(), shot.get_height()])
	lake.queue_free()
	await _frames(2)
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("UI_PREVIEW %d screens %s" % [saved, "OK" if saved == SCREENS.size() else "FAILED"])
	quit(0 if saved == SCREENS.size() else 1)
