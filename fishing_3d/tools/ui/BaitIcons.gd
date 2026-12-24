extends SceneTree
## Draws the hotbar and book icons of the baits that have a model but no
## picture of their own (ui/art/icon_*.png) from those models (HookBait).
## godot --path . --rendering-method forward_plus --script tools/ui/BaitIcons.gd [++ bait...]   (then --import)
const Items := preload("res://assets/TackleItems.gd")
const SIZE := 192


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE) * 4
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	Items.studio(view)
	var eye := Camera3D.new()
	view.add_child(eye)
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.current = true
	for i in 12: await process_frame
	for bait: String in (OS.get_cmdline_user_args() if not OS.get_cmdline_user_args().is_empty() else PackedStringArray(["paste", "maggot", "corn", "chum"])):
		var item := Items.build(&"bait", {"rig": "float", "hook": 7, "alarm": "bell", "worn": 0.0, "bait": bait, "strong": false}, Callable())
		view.add_child(item)
		Items.frame(eye, item, &"bait", 1.0, Vector2(.99, .99))
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		shot.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		shot.save_png("res://ui/art/icon_%s.png" % bait)
		item.queue_free()
	quit()
