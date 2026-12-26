extends SceneTree
## Positive readback only on an actual Forward+ device. No acceptance via Dummy.
const Birds:=preload("res://assets/photoreal/amazon_blackwater/life/NegroBirds.gd")
const Feather:=preload("res://assets/photoreal/amazon_blackwater/life/RiverFeather.gdshader")
func _initialize()->void: call_deferred("run")
func frames(n:int)->void:
	for i in n: await RenderingServer.frame_post_draw
func run()->void:
	if RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":
		printerr("AMAZON_BIRDS: use a Forward+ rendering device, not --headless/Dummy.");quit(2);return
	var scene:=Node3D.new();root.add_child(scene)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("182736")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color.WHITE;env.environment.ambient_light_energy=.68
	scene.add_child(env)
	var sun:=DirectionalLight3D.new();scene.add_child(sun);sun.rotation_degrees=Vector3(-50,-30,0)
	var cam:=Camera3D.new();scene.add_child(cam);cam.fov=35;cam.current=true
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.instance_count=1
	mm.set_instance_transform(0,Transform3D.IDENTITY);mm.set_instance_custom_data(0,Color(.60,0,0,0))
	var n:=MultiMeshInstance3D.new();var mat:=ShaderMaterial.new();mat.shader=Feather;n.material_override=mat;n.multimesh=mm;scene.add_child(n)
	for kind:String in ["tern","macaw"]:
		var span:=.252 if kind=="tern" else .478
		mm.mesh=Birds.make_tern() if kind=="tern" else Birds.make_macaw()
		mat.set_shader_parameter("half_span",span);mat.set_shader_parameter("beat",6.40 if kind=="tern" else 4.65)
		for side:float in [-.78,.67]:
			cam.position=Vector3(3.15*span*cos(side),1.08*span,3.15*span*sin(side));cam.look_at(Vector3.ZERO)
			n.visible=false;await frames(3);var plain:=root.get_texture().get_image()
			n.visible=true;await frames(6);var pic:=root.get_texture().get_image()
			if plain==null or pic==null or plain.get_size()!=pic.get_size():
				printerr("AMAZON_BIRDS missing frame");quit(1);return
			var fg:=0;var pale:=0;var russet:=0
			for y in range(0,pic.get_height(),2):
				for x in range(0,pic.get_width(),2):
					var c:=pic.get_pixel(x,y);var b:=plain.get_pixel(x,y)
					if absf(c.r-b.r)+absf(c.g-b.g)+absf(c.b-b.b)<.13:continue
					fg+=1
					if minf(c.r,c.g)>.38 and maxf(c.r,maxf(c.b,c.g))-minf(c.r,minf(c.b,c.g))<.14:pale+=1
					if c.r>c.g+.08 and c.r>c.b+.07:russet+=1
			if fg<170 or (kind=="tern" and pale<28) or (kind=="macaw" and russet<24):
				printerr("AMAZON_BIRDS missing silhouette or plumage: ",kind," ",fg," ",pale," ",russet);scene.free();quit(1);return
			print("AMAZON_BIRD_FRAME ",kind," view=",side," changed_samples=",fg," pale=",pale," warm=",russet," device=",RenderingServer.get_video_adapter_name())
	scene.free();quit(0)
