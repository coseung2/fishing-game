extends SceneTree
## Films something that is no fish coming up, in the real game: at the bait,
## wound in, out of the water and before the eyes. Forward+ through
## tools/hidden.ps1 with --fixed-fps 30. ++ <place> <kind> <out dir>
const LAKE := preload("res://Lake.tscn")
const Bycatch := preload("res://scripts/fishing/Bycatch.gd")
var lake
var shot := 0
var out := ""


func _initialize() -> void: run.call_deferred()


func frames(n: int, every := 6) -> void:
	for i in n:
		await physics_frame
		await process_frame
		if i % every: continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(out.path_join("%03d.jpg" % shot), .9)
		shot += 1


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[2]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1920, 1080)
	lake = LAKE.instantiate()
	lake.save_path = "user://bycatch-film/save.json"
	DirAccess.make_dir_recursive_absolute("user://bycatch-film")
	root.add_child(lake)
	for i in 10: await process_frame
	lake.travel(args[0])
	for i in 60: await process_frame
	lake.menu("play")
	var f = lake.f
	f.log_landed(5, 20.0)
	lake._landed_once = true
	f.set_rig("bottom")
	for i in 60: await physics_frame
	f.bail_open = true
	f.click(true, lake.p, lake.w)
	for i in 34: await physics_frame
	f.click(false, lake.p, lake.w)
	for i in 400:
		await physics_frame
		if f.phase == "wait": break
	print("BYCATCH_FILM %s phase %s" % [args[1], f.phase])
	f.bail_open = false
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	f.visitor = Bycatch.of(args[1], dice)
	f.visitor.goes = 2.0
	f._visit_in = 0.0
	if float(f.visitor.row().stays) > 0.0: await frames(120, 12)
	f.reel_up()
	var from := Time.get_ticks_usec()
	lake.haul.follow(.016)
	print("BYCATCH_FILM asked in %.1f ms, %.1f s in" % [(Time.get_ticks_usec() - from) / 1000.0, f.in_s])
	for i in 700:
		await frames(1, 1 if i % 12 == 0 else 2) if i % 12 == 0 else await physics_frame
		if lake.screen == "haul": break
	await frames(80, 8)
	print("BYCATCH_FILM done %s, %d stills" % [lake.screen, shot])
	lake.free()
	await process_frame
	quit()
