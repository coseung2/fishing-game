extends SceneTree
## The four screens of the UI, drawn by the game itself in a 960x720 window
## (a 1280x960 canvas): title, place cards, play at rest and a bite.
## godot --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy --path . --script tools/ui/ui_preview.gd ++ <out_dir> [method]
## Needs a window (CI runs it under xvfb). Saves ui_<screen>_<method>.png and
## prints UI_PREVIEW 8 screens OK. Uses a throwaway save folder, never the real save.
## Then the input check: a bite during the first lesson and one after it, each struck
## by a real left click sent through Input, with what the HUD drew before and after
## (UI_INPUT lines). After the lesson only the ring and the gauge may be drawn.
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
	var proved := 0
	for stage in ["lesson", "after"]:
		lake._landed_once = stage == "after"
		lake.menu("play")
		lake.pointer.mode = "drag"
		_bite(lake)
		await _frames(6)
		var bite: Dictionary = lake.hud.drawn.duplicate()
		if _shoot(out, "bite_%s" % stage, method): saved += 1
		var before: String = lake.f.phase
		var centre := Vector2(WINDOW) * 0.5
		Input.parse_input_event(_click(true, centre))
		await _frames(3)
		Input.parse_input_event(_click(false, centre))
		await _frames(8)
		var after: String = lake.f.phase
		var fight: Dictionary = lake.hud.drawn.duplicate()
		if _shoot(out, "fight_%s" % stage, method): saved += 1
		var teach: bool = stage == "lesson"
		var ok: bool = before == "bite" and after == "fight" \
			and bite.get("lesson", false) == teach and fight.get("lesson", false) == teach \
			and bite.get("cards", false) == teach and bite.get("ring_mouse", false) == teach \
			and bite.get("words", false) == teach \
			and fight.get("cards", false) == teach and fight.get("ring_mouse", false) == teach
		print("UI_INPUT %s bite: lesson=%d cards=%d ring_mouse=%d words=%d | left click at %s: %s->%s | fight: lesson=%d cards=%d ring_mouse=%d | %s" % [
			stage, int(bite.get("lesson", false)), int(bite.get("cards", false)), int(bite.get("ring_mouse", false)), int(bite.get("words", false)),
			centre, before, after,
			int(fight.get("lesson", false)), int(fight.get("cards", false)), int(fight.get("ring_mouse", false)),
			"OK" if ok else "FAILED"])
		if ok: proved += 1
		lake.f.cancel()
	lake.queue_free()
	await _frames(2)
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	var wanted := SCREENS.size() + 4
	var good := saved == wanted and proved == 2
	print("UI_PREVIEW %d screens %s" % [saved, "OK" if good else "FAILED"])
	quit(0 if good else 1)


func _bite(lake) -> void:
	lake.f.index = 4
	lake.f.phase = "bite"
	lake.f.timer = 0.4
	lake.f.start = lake.p.eye.global_position
	lake.f.target = lake.f.start - lake.p.basis.z * 14.0
	lake.f.bob = lake.f.target


func _click(down: bool, at: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	return event


func _shoot(out: String, screen: String, method: String) -> bool:
	var shot: Image = root.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	var path := out.path_join("ui_%s_%s.png" % [screen, method])
	if shot.save_png(path) != OK:
		return false
	print("UI_PREVIEW_SHOT %s %dx%d" % [screen, shot.get_width(), shot.get_height()])
	return true
