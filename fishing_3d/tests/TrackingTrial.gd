extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path='user://tracking_%d.json'%Time.get_ticks_usec()
	root.add_child(lake)
	await process_frame
	lake.menu('play')
	lake.set_physics_process(false)
	var p=lake.p
	var f=lake.f
	p.position=Vector3(0,.65,34)
	p.rotation.y=0
	f.click(true,p,lake.w)
	f.tick(.8,p)
	f.click(false,p,lake.w)
	assert(f.phase=='flight')
	var target=f.target
	var key=InputEventKey.new()
	key.physical_keycode=KEY_W
	key.pressed=true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	for i in 48:
		await physics_frame
		lake._physics_process(1./60)
	assert(p.position.z<33 and f.phase=='wait' and f.target==target)
	f.timer=0
	f.tick(.01,p)
	var button=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_RIGHT
	button.pressed=true
	lake._input(button)
	assert(f.phase=='fight' and f.rod_down and not f.held)
	var z=p.position.z
	f.tech.move='side'
	f.tech.heading=1
	var motion=InputEventMouseMotion.new()
	motion.relative=Vector2(-100,0)
	lake.look_after=0
	lake._input(motion)
	for i in 45:
		await physics_frame
		lake._physics_process(1./60)
	assert(f.tech.responses>0 and p.position.z<z-1)
	key.pressed=false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	button.button_index=MOUSE_BUTTON_WHEEL_DOWN
	lake._input(button)
	assert(f.drag_level==4)
	lake.menu('pause')
	assert(not f.rod_down and f.sweep==0)
	print('TRACKING PASS')
	quit()
