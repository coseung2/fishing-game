extends SceneTree
## Isolated actual mesh Forward+ material smoke, not full map or RTX.
## Run with real display; output four fixed-camera PNGs to user arg folder.
const Turtle=preload("res://maps/photoreal/CasimbuTurtleBody.gd")
const Finish=preload("res://maps/photoreal/CasimbuTurtleFinish.gdshader")
func _initialize()->void:
	run.call_deferred()
func capture(path:String)->void:
	for i in 6:
		await process_frame
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless":
		printerr("TURTLE_RENDER requires real display and output path")
		quit(2);return
	var out:=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0.43,0.62,0.76)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(0.80,0.82,0.84)
	env.ambient_light_energy=0.4
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	var world:=WorldEnvironment.new();world.environment=env;root.add_child(world)
	var sun:=DirectionalLight3D.new();sun.light_energy=2.0;sun.rotation_degrees=Vector3(-53,-38,0)
	root.add_child(sun)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=0.92
	root.add_child(camera);camera.position=Vector3(0.,.64,-.95);camera.look_at(Vector3(0,.055,0.));camera.current=true
	var geometry:=Turtle.geometry()
	var skin:=StandardMaterial3D.new();skin.vertex_color_use_as_albedo=true;skin.vertex_color_is_srgb=true;skin.roughness=.83;skin.metallic_specular=.08
	var shell:=skin.duplicate();shell.roughness=.63
	var finishes:Array[ShaderMaterial]=[]
	for role in 4:
		var mat:=ShaderMaterial.new();mat.shader=Finish;mat.set_shader_parameter("surface_role",role);finishes.append(mat)
	for variant in 2:
		var parent:=Node3D.new();parent.position=Vector3(-.25 if variant==1 else .25,0.,0.)
		root.add_child(parent)
		for name in geometry:
			var n:=MeshInstance3D.new();n.name=name;n.mesh=geometry[name]
			var role:int=0 if name=="carapace" else (1 if name=="plastron" else (3 if name.begins_with("head_mark_") else 2))
			n.material_override=finishes[role] if variant==1 else (shell if name=="carapace" else skin)
			parent.add_child(n)
	await capture(out+"/day_blue.png")
	env.background_color=Color(0.75,0.29,0.20)
	await capture(out+"/day_red.png")
	sun.light_energy=.15
	env.ambient_light_energy=.15
	await capture(out+"/dim_red.png")
	env.background_color=Color(0.43,0.62,0.76)
	await capture(out+"/dim_blue.png")
	print("TURTLE_FINISH_RENDER method=",RenderingServer.get_current_rendering_method()," display=",DisplayServer.get_name()," device=",RenderingServer.get_video_adapter_name()," shader_roles=4 captures=4")
	quit(0)
