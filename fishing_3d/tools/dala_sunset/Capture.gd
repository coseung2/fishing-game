extends SceneTree
## Hidden X11/Vulkan or off-screen private test desktop only; actual game Walker
## camera, no editor camera or substitute terrain. Output folder must exist.
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RenderingServer.get_current_rendering_method()!="forward_plus":
		printerr("Forward+ and an existing absolute capture directory are required")
		quit(2);return
	var out:=args[0]
	if not out.is_absolute_path() or not DirAccess.dir_exists_absolute(out):
		quit(2);return
	root.size=Vector2i(1920,1080)
	var g=load("res://maps/dala_sunset/DalaLake.tscn").instantiate()
	root.add_child(g)
	# The normal game applies its saved display preset on startup.
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1920,1080)
	root.scaling_3d_scale=1.0
	g.menu("play",false)
	g.set_process(false)
	g.set_physics_process(false)
	g.set_process_input(false)
	g.landing.set_process(false)
	g._stand(g.w.spawn())
	g.p.eye.fov=68.0
	g.p.eye.current=true
	g.ui.visible=false # No HUD over the matched photograph framing.
	g.w.reflect_lake(g.p.eye)
	for label in ["A-no-angular-horizon","B-surveyed-horizon","C-surveyed-horizon-with-GI"]:
		g.w.static_sky.set_shader_parameter("angular_terrain",not label.begins_with("A"))
		g.w.environment.sdfgi_enabled=label.begins_with("C")
		for i in 16: await RenderingServer.frame_post_draw
		var times:=[]
		var prev:=Time.get_ticks_usec()
		for i in 8:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append((now-prev)/1000.0)
			prev=now
		times.sort()
		var img:=root.get_texture().get_image()
		if img.get_size()!=Vector2i(1920,1080) or img.save_png(out.path_join(label+".png"))!=OK:
			quit(1);return
		print("DALA_CAPTURE ",label," 1920x1080 render=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," CPU wall frame-ms / 8 post-draw p50=",times[4]," max=",times[7]," eye=",g.p.eye.global_position)
	g.free()
	await process_frame
	quit()
