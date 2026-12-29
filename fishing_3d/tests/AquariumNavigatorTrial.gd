extends "res://tools/CheckedTree.gd"
## CI: (?m)^Aquarium navigator: 57 checks, 0 failures$
## Standalone camera, gesture ownership, and projection checks, no catch/save changes.
const Navigator := preload("res://scripts/aquarium/AquariumNavigator.gd")
const WALL_Z := -1.94
var nav: Node
var tank := Node3D.new()
var eye := Camera3D.new()
var view := SubViewport.new()
var ui := CanvasLayer.new()
var original := Transform3D.IDENTITY
var total := 0
var failed := 0
var exits := 0


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, what: String) -> void:
	total += 1
	if not ok:
		failed += 1
		push_error(what)


func key(code: Key, down := true, echo := false, mod := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	event.meta_pressed = mod
	return event


func mouse(pos: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, device := 0) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.device = device
	event.position = pos
	return event


func motion(pos: Vector2, rel: Vector2, mask := MOUSE_BUTTON_MASK_LEFT) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.relative = rel
	event.button_mask = mask
	return event


func touch(index: int, pos: Vector2, down := true) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = down
	return event


func drag(index: int, pos: Vector2, rel: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	event.relative = rel
	return event


func advance(frames := 24) -> void:
	for i in range(frames):
		nav._process(1.0 / 60.0)


func frustum_inside() -> bool:
	for x in [0, view.size.x]:
		for y in [0, view.size.y]:
			var ray := eye.project_ray_normal(Vector2(x,y))
			if ray.z >= 0.0:
				return false
			var hit := eye.position + ray * ((WALL_Z - eye.position.z) / ray.z)
			if absf(hit.x)>9.72 or absf(hit.y)>5.72:
				return false
	return true


func open() -> void:
	nav.set_opened(false)
	nav.set_opened(true)


func run() -> void:
	root.add_child(view)
	view.size = Vector2i(1280,720)
	view.add_child(tank)
	view.add_child(ui)
	tank.position = Vector3(0,220,0)
	tank.add_child(eye)
	eye.position.z = 3.6
	eye.fov = 48.0
	eye.current = true
	original = eye.transform
	nav = Navigator.new()
	view.add_child(nav)
	nav.setup(eye,ui)
	var initial_count := tank.get_child_count()
	nav.exit_requested.connect(func() -> void:
		exits+=1
		nav.set_opened(false))
	expect(not nav.handle_input(key(KEY_W)), "Closed navigator consumed world input")
	expect(tank.get_child_count()==initial_count, "Controls occupy fish entries")
	nav.set_opened(true)
	await process_frame
	var exit_button := ui.find_child("AquariumReturn",true,false) as Button
	expect(exit_button!=null and exit_button.is_visible_in_tree(), "Missing visible accessible Return")
	expect(eye.transform==original and eye.fov==48.0, "On entry the showcase camera must be exact")
	expect(not nav.handle_input(key(KEY_T,true,false,true)) and exits==0, "OS Meta+T was intercepted")
	expect(not nav.handle_input(key(KEY_W,true,false,true)), "OS Meta+W was intercepted")
	advance()
	expect(eye.transform==original, "Unowned/modifier shortcuts moved the camera")

	expect(nav.handle_input(key(KEY_W)), "W wasn't routed")
	advance(200)
	nav.handle_input(key(KEY_W,false))
	expect(is_equal_approx(eye.position.z,2.50), "Forward moves to a safe stop")
	nav.handle_input(key(KEY_A));advance(120);nav.handle_input(key(KEY_A,false))
	expect(is_equal_approx(eye.position.x,-0.86), "Left is real lateral movement with a stop")
	nav.handle_input(key(KEY_PAGEUP));advance(100);nav.handle_input(key(KEY_PAGEUP,false))
	expect(is_equal_approx(eye.position.y,.23), "Height remains constrained")
	nav.handle_input(key(KEY_R))
	expect(eye.transform==original and eye.fov==48.0, "R doesn't restore exact showcase")
	var p := Vector2(640,360)
	nav.handle_input(mouse(p,true))
	nav.handle_input(motion(p+Vector2(4,0),Vector2(4,0)))
	nav.handle_input(mouse(p+Vector2(4,0),false))
	expect(eye.transform==original and exits==0, "Stationary tap or sub-threshold motion navigated")
	expect(nav.handle_input(mouse(p,true)), "Raw world drag not consumed")
	nav.handle_input(motion(p+Vector2(75,-12),Vector2(75,-12)))
	expect(eye.transform!=original, "Held mouse drag didn't look")
	var gui_center := exit_button.get_global_rect().get_center()
	var up := mouse(gui_center,false)
	expect(nav.owns_pointer(up) and not nav.wants_gui(up), "World release over Return lost its original owner")
	nav.handle_input(up)
	expect(exits==0 and not nav.owns_pointer(up), "World drag erroneously activated Return")
	var ui_press := mouse(gui_center,true)
	expect(nav.wants_gui(ui_press) and nav.wants_gui(up), "Return didn't keep its own press/release")
	expect(not nav.owns_pointer(ui_press), "Camera stole a fresh GUI pointer")
	nav.handle_input(key(KEY_R))

	nav.handle_input(key(KEY_D))
	nav.handle_input(mouse(p,true))
	nav.handle_input(motion(p+Vector2(60,0),Vector2(60,0)))
	advance()
	var on_blur := eye.transform
	nav.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	expect(not nav.owns_pointer(up), "Focus loss retained the drag")
	nav.handle_input(key(KEY_D,true,true))
	nav.handle_input(motion(p+Vector2(80,0),Vector2(80,0)))
	advance()
	expect(eye.transform==on_blur and exits==0, "Blur/autorepeat kept camera moving or closed room")
	nav.handle_input(key(KEY_D))
	advance(6)
	expect(eye.transform!=on_blur, "Fresh press after blur didn't work")
	nav.handle_input(key(KEY_R))

	nav.set_editing(true)
	expect(not nav.handle_input(mouse(p,true)), "Camera stole the décor left-click")
	expect(not nav.handle_input(touch(0,p)), "Camera stole the décor touch")
	expect(not nav.handle_input(key(KEY_LEFT)), "Camera stole a décor edit arrow")
	expect(not nav.handle_input(key(KEY_R)), "Camera stole décor rotation key")
	expect(nav.handle_input(mouse(p,true,MOUSE_BUTTON_RIGHT)), "Right drag wasn't available in edit")
	nav.handle_input(motion(p+Vector2(120,30),Vector2(120,30),MOUSE_BUTTON_MASK_RIGHT))
	expect(eye.transform!=original, "Edit-mode right drag didn't turn camera")
	nav.set_editing(false)
	expect(not nav.owns_pointer(motion(p,Vector2(10,0),MOUSE_BUTTON_MASK_RIGHT)), "Mode switch retained stale drag")
	nav.handle_input(key(KEY_R))
	nav.handle_input(touch(0,p))
	expect(nav.handle_input(mouse(p,true,MOUSE_BUTTON_LEFT,InputEvent.DEVICE_ID_EMULATION)), "Duplicate mouse peer escaped")
	nav.handle_input(drag(1,p+Vector2(55,45),Vector2(55,45)))
	expect(eye.transform==original, "Unowned finger steered camera")
	nav.handle_input(drag(0,p+Vector2(55,45),Vector2(55,45)))
	expect(eye.transform!=original, "One-finger drag didn't change actual camera")
	nav.handle_input(touch(0,p,false))
	var pad := ui.find_child("AquariumTouchMovement",true,false) as GridContainer
	expect(pad!=null and pad.is_visible_in_tree(), "Touch movement pad wasn't visible")
	var z_before := eye.position.z
	var forward_button := pad.get_child(1) as Button
	forward_button.button_down.emit()
	forward_button.button_up.emit()
	expect(eye.position.z < z_before, "Touch tap didn't move camera")
	nav.set_editing(true)
	expect(not pad.is_visible_in_tree(), "Touch pad overlapped décor editing")
	nav.set_editing(false)
	expect(pad.is_visible_in_tree(), "Touch movement pad didn't return after edit")
	nav.handle_input(key(KEY_ESCAPE))
	expect(exits==1 and not exit_button.is_visible_in_tree(), "Escape didn't close exactly once")
	nav.handle_input(key(KEY_ESCAPE,true,true))
	expect(exits==1 and eye.transform==original, "Close repeated or failed to reset")
	open()
	nav.handle_input(key(KEY_T))
	expect(exits==2, "Explicit T did not return once")
	open()
	nav.handle_input(key(KEY_ENTER))
	expect(exits==3, "The existing Enter return was lost")

	open()
	for resolution in [Vector2i(1280,720),Vector2i(960,720),Vector2i(844,390),Vector2i(1920,540)]:
		view.size=resolution
		await process_frame
		for sign in [-1,1]:
			nav.handle_input(key(KEY_R))
			nav.handle_input(key(KEY_A if sign<0 else KEY_D));advance(180);nav.clear_input()
			nav.handle_input(key(KEY_PAGEUP if sign<0 else KEY_PAGEDOWN));advance(180);nav.clear_input()
			nav.handle_input(key(KEY_UP if sign<0 else KEY_DOWN));advance(180);nav.clear_input()
			nav.handle_input(key(KEY_LEFT if sign<0 else KEY_RIGHT));advance(180);nav.clear_input()
			expect(frustum_inside(),"Extreme rear view could see beyond glass on "+str(resolution))
			nav.handle_input(key(KEY_W));advance(180);nav.clear_input()
			expect(frustum_inside() and eye.position.z>=2.49, "Extreme inward view could clip or escape on "+str(resolution))
	nav.set_opened(false)
	expect(eye.transform==original and eye.fov==48.0, "Closing at ultrawide didn't restore exact lens")
	print("Aquarium navigator: %d checks, %d failures" % [total,failed])
	quit(0 if failed==0 else 1)
