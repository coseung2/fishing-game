extends SceneTree
## Local full-game walk check on estuary_breakwater with the new hill window kit.
## Usage: godot --headless --path fishing_3d --audio-driver Dummy
##        --script res://tools/scenery/harbour_village/HillWindowsWalkCheck.gd

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error("HILL_WINDOWS_WALK_FAIL: " + message)

func _key_w(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _walk_to(walker, target: Vector2, max_frames := 280) -> bool:
	_key_w(true)
	for i in max_frames:
		await physics_frame
		var d: Vector2 = target - Vector2(walker.position.x, walker.position.z)
		if d.length() <= 0.22:
			_key_w(false)
			walker.velocity = Vector3.ZERO
			return walker.is_on_floor()
		walker.rotation.y = atan2(-d.x, -d.y)
		walker.step(1.0 / 60.0, true)
	_key_w(false)
	return false

func _run() -> void:
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = "user://hill-windows-walk-%s.json" % Time.get_ticks_usec()
	root.add_child(lake)
	await process_frame
	lake.set_physics_process(false)
	lake.set_process_input(false)
	lake.f.toggle_bail()
	_check(lake.travel("estuary_breakwater"), "travel to estuary_breakwater")
	for i in 30:
		await physics_frame
	_check(str(lake.map_id) == "estuary_breakwater", "map id " + str(lake.map_id))
	var walker = lake.p
	print("HILL_WINDOWS_WALK spawn ", walker.position, " map=", lake.map_id, " floors=", walker.is_on_floor())
	var route: Array = [Vector2(1.3, -12.0), Vector2(1.3, -8.0), Vector2(1.3, -12.0), Vector2(1.3, -16.0)]
	for target: Vector2 in route:
		var ok: bool = await _walk_to(walker, target)
		print("HILL_WINDOWS_WALK leg ", target, " at ", walker.position, " floor=", walker.is_on_floor(), " ok=", ok)
		if not ok:
			_check(false, "blocked walking to %s at %s" % [target, walker.position])
			break
	_check(walker.position.distance_to(Vector3(1.3, 1.99, -16.0)) < 1.2, "walked back to the breakwater spawn")
	print("HILL_WINDOWS_WALK failures=", _failures, " end=", walker.position)
	quit(0 if _failures == 0 else 1)
