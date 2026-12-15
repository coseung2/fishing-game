extends SceneTree

var lake
var w: CharacterBody3D
var failures := 0
var keys := {}

func _initialize() -> void:
	_run.call_deferred()

func input_w(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _run() -> void:
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = "user://route-probe-never-written.json"
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process_input(false)
	w = lake.p
	w.position = Vector3(6.4, 0.72, 42)
	for i in 20:
		await physics_frame
		w.step(1.0/60.0, true)
	print("ROUTE_START ", w.position, " floor=", w.is_on_floor())
	var exit_ok := await _drive("west door exit", Vector2(3.6, 42.0))
	var pier_ok := await _drive("landfall", Vector2(0.0, 38.8))
	var dock_ok := await _drive("dock hero shot", Vector2(0, 35.9))
	# Return to the intended aim, then exercise the ordinary cast model.
	w.rotation.y = 0
	lake.f.click(true, w, lake.w)
	lake.f.tick(0.70, w)
	lake.f.click(false, w, lake.w)
	var cast_ok: bool = lake.f.phase == "flight"
	print("ROUTE_CAST ", cast_ok, " target=", lake.f.target)
	lake.f.cancel()
	var walkback_ok := await _drive("landfall return", Vector2(0.0, 38.8))
	var toward_door_ok := await _drive("outside door", Vector2(3.6, 42.0))
	var lodge_ok := await _drive("west door ingress", Vector2(6.4, 42.0))
	print("ROUTE_SUMMARY ", JSON.stringify({"exit":exit_ok,"landfall":pier_ok,"dock":dock_ok,
		"landfall_return":walkback_ok,"outside_return":toward_door_ok,"ingress":lodge_ok,"cast":cast_ok}))
	quit(0 if exit_ok and pier_ok and dock_ok and walkback_ok and toward_door_ok and lodge_ok and cast_ok else 1)

func _drive(label: String, target: Vector2) -> bool:
	var start := w.position
	var steps := 0
	var hit_static := 0
	input_w(true)
	for i in 260:
		await physics_frame
		steps = i + 1
		var delta := target - Vector2(w.position.x, w.position.z)
		if delta.length() <= 0.17:
			break
		w.rotation.y = atan2(-delta.x,-delta.y)
		w.step(1.0/60.0, true)
		if w.get_slide_collision_count() > 1:
			hit_static += 1
	input_w(false)
	w.velocity = Vector3.ZERO
	var passed := target.distance_to(Vector2(w.position.x, w.position.z)) <= 0.17
	print("ROUTE_LEG ", label, " ok=", passed, " start=", start, " end=", w.position, " floor=", w.is_on_floor(), " steps=", steps, " contacts=", hit_static)
	return passed
