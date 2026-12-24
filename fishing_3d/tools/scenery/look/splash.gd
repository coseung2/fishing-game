extends SceneTree
## Films the water being struck, from the angler's own eye: a float landing, a
## fish falling back, and something drawn along the surface.
## Forward+ through tools/hidden.ps1 with --fixed-fps 30. ++ <place> <out dir> [period]
## Stills every other frame: <part>_<nn>.jpg, and the frame times of each part.

const FPS := 30.0


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1920, 1080)
	var w: Node3D = load("res://maps/MapCatalog.gd").create(args[0])
	root.add_child(w)
	if args.size() > 2 and w.has_method("set_period"): w.set_period(args[2])
	var eye := Camera3D.new()
	root.add_child(eye)
	var start: Dictionary = w.spawn()
	eye.position = start.position + Vector3.UP * 1.62
	eye.fov = 50
	eye.far = 2000.0
	eye.current = true
	# The nearest open water ahead with nothing standing before it.
	var ahead := Vector3.FORWARD
	var at := Vector3.ZERO
	for i in 4: await physics_frame
	for turn: float in [0.0, .3, -.3, .6, -.6, .9, -.9]:
		ahead = -Basis(Vector3.UP, float(start.get("yaw", 0.0)) + turn).z
		for far: float in range(3, 30):
			at = start.position + ahead * far
			if w.height(at.x, at.z) < -.35: break
		at += ahead * 2.5
		at.y = w.swell_at(at.x, at.z)
		if _open(w, eye.position, at, ahead.cross(Vector3.UP)): break
	eye.look_at(at)
	for i in 60: await _frame(w, eye)
	print("SPLASH %s at %s, %.1f m off, bed %.2f" % [args[0], at, eye.position.distance_to(at), w.height(at.x, at.z)])
	var side := ahead.cross(Vector3.UP)
	for part: String in ["float", "fish", "drawn"]:
		var took: Array[float] = []
		var ring := Vector3(at.x, at.z, 0.0)
		match part:
			"float": w.splash_burst(at, .28, .3)
			"fish": w.splash_burst(at, 1.1, 1.0)
		var n := 96 if part != "fish" else 120
		for i in n:
			var now := at
			if part == "drawn":
				now = at + side * (2.4 - i / FPS * 1.25)
				now.y = w.swell_at(now.x, now.z)
				if i % 15 == 0:
					w.splash_burst(now, .10, .15)
					ring = Vector3(now.x, now.z, 0.0)
				# As Lake.gd tells of the float or lure each step.
				if w.has_method("pass_water"): w.pass_water(&"rig", now, 0.0, .05, 1.0 / FPS)
			ring.z += 1.0 / FPS
			w.water.material_override.set_shader_parameter("ring", ring)
			var from := Time.get_ticks_usec()
			await _frame(w, eye)
			took.append((Time.get_ticks_usec() - from) / 1000.0)
			if i % 2: continue
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out.path_join("%s_%02d.jpg" % [part, i / 2]), .92)
		took.sort()
		print("SPLASH %s: median %.1f ms" % [part, took[took.size() / 2]])
		for i in 90: await _frame(w, eye)
	quit(0)


func _open(w: Node3D, from: Vector3, at: Vector3, side: Vector3) -> bool:
	for off: float in [-1.6, -.8, 0.0, .8, 1.6]:
		for up: float in [.1, .6]:
			var ray := PhysicsRayQueryParameters3D.create(from, at + side * off + Vector3.UP * up)
			if not w.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return false
	return true


func _frame(w: Node3D, eye: Camera3D) -> void:
	w.reflect_lake(eye)
	await process_frame
