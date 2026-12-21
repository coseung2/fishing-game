extends SceneTree

func _initialize(): run.call_deferred()

func run():
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path='user://surface_trial_%s.json'%Time.get_ticks_usec()
	root.add_child(lake)
	await process_frame
	lake.menu('play')
	lake.set_physics_process(false)
	var fx=lake.fx
	var point=Vector3(0,0,30)
	fx.impact(point,1.)
	fx.advance(.22,point,Vector3.ZERO,false)
	assert(fx.drops.visible)
	fx.impact(point+Vector3.RIGHT,.34)
	fx.advance(.1,point,Vector3.RIGHT*.15,true)
	assert(is_equal_approx(fx.previous.z,.32) and fx.velocity.x>0)
	assert(not fx.drops.visible)
	fx.advance(.2,point,Vector3.ZERO,false)
	assert(fx.velocity==Vector2.ZERO)
	var key=InputEventKey.new()
	key.physical_keycode=KEY_G
	key.pressed=true
	lake._input(key)
	assert(not fx.detailed and not lake.w.sun.shadow_enabled)
	lake.stock({'id':1,'cm':53.})
	var fish=lake.tank.get_child(3)
	assert(not fish.coating.get_shader_parameter('detail'))
	lake._input(key)
	assert(fish.coating.get_shader_parameter('detail') and fish.coating.get_shader_parameter('aquarium'))
	lake.menu('tank')
	for i in 4: await process_frame
	if DisplayServer.get_name()!='headless':
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png('user://shot_tank_fx.png')
	print('SURFACE PASS')
	quit()
