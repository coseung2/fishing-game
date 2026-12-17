extends SceneTree
## CI: (?m)^SHOP_INTEGRATION_TRIAL [1-9]\d* checks, 0 failures$

# These tests use the actual Lake scene, Walker collider/physics and Viewport
# input routing; native physics inputs below are scripted, not hardware.
var lake
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _assert(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SHOP_INTEGRATION_FAIL ", detail)


func _key(code: Key, pressed: bool, echoing := false, modified := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echoing
	event.ctrl_pressed = modified
	root.push_input(event, true)


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _walk_key(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.keycode = KEY_W
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _drive(target: Vector2) -> bool:
	var walker: CharacterBody3D = lake.p
	_walk_key(true)
	for _frame in 200:
		await physics_frame
		var delta := target - Vector2(walker.position.x,walker.position.z)
		if delta.length() <= .12:
			break
		walker.rotation.y=atan2(-delta.x,-delta.y)
		walker.step(1.0/60.0,true)
	_walk_key(false)
	walker.velocity=Vector3.ZERO
	return target.distance_to(Vector2(walker.position.x,walker.position.z)) <= .12 and walker.is_on_floor()


func _aim(east: bool) -> void:
	lake.p.rotation.y=-PI*.5 if east else PI*.5
	lake.p.eye.rotation.x=-.10
	lake.p.force_update_transform()
	lake.p.eye.force_update_transform()


func _run() -> void:
	lake=load("res://Lake.tscn").instantiate()
	var suffix := str(Time.get_ticks_usec())
	lake.save_path="user://shop-integration-route-"+suffix+".json"
	lake.aquarium_save_path="user://shop-integration-decor-"+suffix+".json"
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process(false)
	await process_frame
	lake.menu("play")
	lake.p.position=Vector3(3.6,.66,42)
	for _step in 20:
		await physics_frame
		lake.p.step(1.0/60.0,true)
	_aim(true)
	_assert(not lake._can_open_shop(),"outside west door cannot open shop")
	_tap(KEY_E)
	_assert(lake.screen=="play","outside E is not the old aquarium shortcut")
	_assert(await _drive(Vector2(7.5,42.0)),"actual capsule walks through west door to counter")
	print("SHOP_COUNTER_IN_WORLD ",lake.p.position)
	_aim(false)
	_assert(not lake._can_open_shop(),"facing away cannot open")
	_tap(KEY_E)
	_assert(lake.screen=="play","facing away E is ignored")
	_aim(true)
	_assert(lake._can_open_shop(),"settled player facing counter can open")
	_key(KEY_E,true,true)
	_key(KEY_E,false)
	_assert(lake.screen=="play","repeat cannot open shop")
	_key(KEY_E,true,false,true)
	_key(KEY_E,false,false,true)
	_assert(lake.screen=="play","modified E cannot open shop")
	lake.f.phase="fight"
	_tap(KEY_E)
	_assert(lake.screen=="play" and lake.f.phase=="fight","active fish cannot enter or change state")
	lake.f.cancel()
	_tap(KEY_E)
	_assert(lake.screen=="shop" and lake.f.phase=="idle" and not lake.pointer.down,"only deliberate counter E opens quiet shop")
	_assert(lake.p.eye.current and not lake.tank_cam.current,"counter retains lake camera, not aquarium")
	_assert(not lake.hud.visible and not lake.title.visible,"one modal UI, not stacked captions")
	_tap(KEY_T)
	_assert(lake.screen=="shop","T while shopping does not enter another modal")
	_tap(KEY_ESCAPE)
	_assert(lake.screen=="pause" and not lake.pointer.down and lake.f.phase=="idle","shop return goes to neutral pause")
	_tap(KEY_ENTER)
	_assert(lake.screen=="play" and not lake.pointer.down and lake.f.phase=="idle","separate deliberate Enter resumes without casting")
	_tap(KEY_T)
	_assert(lake.screen=="tank" and lake.tank_cam.current,"T from lake still opens aquarium")
	_tap(KEY_ESCAPE)
	_assert(lake.screen=="pause","aquarium exit remains neutral pause")
	_tap(KEY_ENTER)
	_aim(false)
	var walk_out: bool = await _drive(Vector2(3.6,42))
	_assert(walk_out,"capsule can walk back out without geometry changes")
	_assert(lake.records.is_empty() and not FileAccess.file_exists(lake.save_path),"buyless shop visit did not rewrite catch history")
	print("SHOP_INTEGRATION_TRIAL ",checks," checks, ",failures," failures")
	lake.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
