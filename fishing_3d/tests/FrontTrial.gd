extends SceneTree
func _initialize(): run.call_deferred()
func capture(label):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	image.save_png(OS.get_cmdline_user_args()[0]+'/'+label+'.png')
func run():
	if OS.get_cmdline_user_args().is_empty():
		print('Pass an existing screenshot directory after --')
		quit(1)
		return
	var game=load('res://Lake.tscn').instantiate()
	game.save_path='user://front_trial_%d.json'%Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.menu('play')
	game.set_physics_process(false)
	game.gear.rod.hide()
	game.p.eye.rotation.x=-.12
	for x in [-12,-8,-5,-3,0,3,6,12]:
		var z=38 if x!=0 else 32
		game.p.position=Vector3(x,maxf(.58,game.w.height(x,z)),z)
		game.p.rotation.y=.0
		await capture('deck%d'%x)
		game.w.reflection.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]+'/mirror%d.png'%x)
	game.p.position=Vector3(0,.65,36)
	game.p.rotation.y=0
	game.gear.rod.hide()
	game.hud.hide()
	game.dot.hide()
	for i in [1,0,2,3,4]:
		var fish=game.gear.fish(game.p.eye,i,'')
		fish.motion(0.,0.)
		fish.position=Vector3(0,0,-1.02)
		fish.rotation.y=-PI/2
		await capture('front%d'%i)
		fish.free()
	print('FRONT PASS')
	quit()
