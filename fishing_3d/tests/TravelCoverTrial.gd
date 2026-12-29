extends "res://tools/CheckedTree.gd"
## CI: (?m)^TRAVEL_COVER PASS$
## The picture shown on the way to another place always comes off again, and a
## place that was not left after all goes on as it was.
const SAVE_DIR := "travel-cover-XXXXXX"
var bad := []


func _initialize() -> void: _run.call_deferred()


func check(held: bool, words: String) -> void:
	if not held: bad.append(words)


func _run() -> void:
	var folder := DirAccess.create_temp(SAVE_DIR)
	var g: Node = load("res://Lake.tscn").instantiate()
	g.save_path = folder.get_current_dir().path_join("s.json")
	g.aquarium_save_path = folder.get_current_dir().path_join("d.json")
	g._shop_profile_dir = folder.get_current_dir()
	root.add_child(g)
	await process_frame
	g.menu("pause")
	Engine.max_fps = 77
	var place: Node = g.w
	var mode: int = place.process_mode
	var views: Array = place.find_children("*", "SubViewport", true, false)
	var drawn: Array = views.map(func(view: SubViewport) -> int: return view.render_target_update_mode)
	for way: String in ["called off", "refused"]:
		g._travel_to = "fuji_lake"
		g._start_when_ready = false
		var cover: CanvasLayer = g._travel_cover()
		cover.open("fuji_lake", "후지산 호숫가", g.f.catalog)
		g._still_place()
		check(cover.covers() and root.disable_3d and place.process_mode == Node.PROCESS_MODE_DISABLED, way + ": not on the way")
		cover.open("fuji_lake", "후지산 호숫가", g.f.catalog) # Pressed twice.
		if way == "called off":
			g._travel_to = ""
			g._tend_travel()
		else:
			g._travel_to = "no_such_place"
			g._start_when_ready = true
			g._travel_at = 0
			g._tend_travel()
			check(g.screen == "pause", "refused: left the menu")
			g._travel_to = ""
		for i in 40:
			await process_frame
			if not cover.covers(): break
		check(not cover.covers(), way + ": the picture stays")
		check(not root.disable_3d and Engine.max_fps == 77, way + ": the drawing is not given back")
		check(g.w == place and place.process_mode == mode, way + ": the place stands still")
		check(views.map(func(view: SubViewport) -> int: return view.render_target_update_mode) == drawn, way + ": its mirrors stand still")
	print("TRAVEL_COVER ", "PASS" if bad.is_empty() else "FAIL %s" % [bad])
	g.queue_free()
	await process_frame
	quit(0 if bad.is_empty() else 1)
