extends "res://tools/CheckedTree.gd"
func _initialize(): shot.call_deferred()
func save(tag):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png('user://shot_'+tag+'.png')
func shot():
	var a=load('res://Lake.tscn').instantiate()
	a.save_path='user://shot_'+str(Time.get_ticks_usec())+'.json'
	root.add_child(a)
	await process_frame
	var f=a.f
	a.menu('play')
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	f.phase='fight'
	f.index=4
	f.timer=.5
	f.power=.8
	f.hooked_cm=38.
	f.initial=42.
	f.start=a.p.eye.global_position
	f.target=f.start-a.p.basis.z*20
	f.target.y=0
	f.state={'fish':f.catalog[4],'distance':30.,'slack':0.,'tension':45.,'stamina':100.,'fish_depth':.8,'bait_depth':.65}
	f.tech.begin(f.catalog[4],false)
	for i in 40: await physics_frame
	await save('fight')
	a.landed(4,38.0)
	if a.screen!='lift': print('SHOT FAIL no lift ',a.screen); quit(1); return
	await save('lift')
	await create_timer(2.4).timeout
	await save(a.screen)
	print('SHOT ',a.screen,' tank ',a.tank.get_child_count()-3,' dir ',OS.get_user_data_dir())
	DirAccess.remove_absolute(a.save_path)
	quit(0 if a.screen=='result' else 2)
