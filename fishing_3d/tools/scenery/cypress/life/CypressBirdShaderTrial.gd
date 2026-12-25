extends SceneTree
## Graphics smoke only; must use a real rendering device, not --headless/Dummy.
const MeshSource:=preload("res://assets/photoreal/cypress/life/EgretMesh.gd")
const Feather:=preload("res://assets/photoreal/cypress/life/EgretFlight.gdshader")
func _initialize()->void: call_deferred("run")
func run()->void:
	if RenderingServer.get_rendering_device()==null:
		printerr("No rendering device. Run hidden with Forward+ (not --headless)."); quit(2); return
	var stage:=Node3D.new();root.add_child(stage)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("152534")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color.WHITE;env.environment.ambient_light_energy=.63
	stage.add_child(env)
	var sun:=DirectionalLight3D.new();stage.add_child(sun);sun.rotation_degrees=Vector3(-49,-33,0)
	var mesh:=MeshSource.make()
	var mm:=MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.mesh=mesh;mm.instance_count=1
	mm.set_instance_transform(0,Transform3D.IDENTITY);mm.set_instance_custom_data(0,Color(.55,0,0,0))
	var actor:=MultiMeshInstance3D.new();actor.multimesh=mm;actor.material_override=ShaderMaterial.new();actor.material_override.shader=Feather;stage.add_child(actor)
	var cam:=Camera3D.new();stage.add_child(cam);cam.current=true;cam.fov=37
	for angle:float in [-.71,.79]:
		cam.position=Vector3(1.4*cos(angle),.46,1.4*sin(angle));cam.look_at(Vector3(0,.035,0))
		for g in 6: await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		var background:=frame.get_pixel(0,0)
		var count:=0
		for y in range(0,frame.get_height(),2):
			for x in range(0,frame.get_width(),2):
				var c:=frame.get_pixel(x,y)
				if c.r>background.r+.13 and c.g>background.g+.1:count+=1
		if count<175:
			printerr("Empty or culled egret frame: ",count);stage.free();quit(1);return
		print("CYPRESS_EGRET_FRAME: ",count," non-background samples of ",frame.get_size()," using ",RenderingServer.get_video_adapter_name())
	stage.free();quit(0)
