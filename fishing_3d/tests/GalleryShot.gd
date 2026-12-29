extends "res://tools/CheckedTree.gd"
## Renders the asset gallery from four angles, muted, and saves the pictures for review.
func _initialize(): run.call_deferred()
func save(tag):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png('user://gallery_'+tag+'.png')
func run():
	var gallery=load('res://Gallery.gd').new()
	root.add_child(gallery)
	var env=WorldEnvironment.new()
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color('9fb4b6')
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color('cfd9dc')
	e.ambient_light_energy=.62
	env.environment=e
	root.add_child(env)
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-48,-38,0)
	sun.light_energy=1.25
	root.add_child(sun)
	var cam=Camera3D.new()
	cam.fov=52
	cam.far=200
	root.add_child(cam)
	cam.current=true
	var index=0
	for point in gallery.shot_points():
		cam.look_at_from_position(point+Vector3(0,15.5,14.5),point+Vector3(0,.4,-.6),Vector3.UP)
		for i in 5: await process_frame
		await save(str(index))
		index+=1
	print('GALLERY SHOTS ',index)
	quit(0)
