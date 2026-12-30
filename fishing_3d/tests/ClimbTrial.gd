extends "res://tools/CheckedTree.gd"
## CI: (?m)^CLIMB_TRIAL: \d+ checks, 0 failures$
## A rail is climbed over where there is something to stand on behind it, a low
## edge is stepped onto, and neither leads into deep water or through a wall.
## Headless: --script tests/ClimbTrial.gd
const Walker := preload("res://Walker.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0
var p
var made: Array[Node] = []


func _initialize() -> void:
	_run_all.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("CLIMB_TRIAL: " + what)


func press(key: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	made.append(body)


## Floor before (top at y = 1), what stands at z = -1, and the floor behind it.
func lay(wall: Vector2, behind: float) -> void:
	for one in made: one.free()
	made.clear()
	box(Vector3(6, 1, 4), Vector3(0, .5, 1))
	box(Vector3(6, wall.x, wall.y), Vector3(0, 1.0 + wall.x * .5, -1.0 - wall.y * .5))
	if is_finite(behind): box(Vector3(6, 1, 5), Vector3(0, behind - .5, -3.5 - wall.y))
	p.clear_walk_recovery()
	p.global_position = Vector3(0, 1.02, -.3)
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0
	p.wait_for_keys = false
	await physics_frame
	await physics_frame


## Forward for some seconds, with or without the hop at the wall.
func go(seconds: float, hop: bool) -> Vector3:
	press(KEY_W, true)
	for i in roundi(seconds / DT):
		if hop and i == 20: press(KEY_SPACE, true)
		if hop and i == 24: press(KEY_SPACE, false)
		p.step(DT, true)
	press(KEY_W, false)
	press(KEY_SPACE, false)
	return p.global_position


func _run_all() -> void:
	p = Walker.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.wade = .85
	await process_frame
	await lay(Vector2(1.2, .1), 1.0)
	check(go(1.5, false).z > -1.0, "walking on does not pass a rail")
	await lay(Vector2(1.2, .1), 1.0)
	var at := go(1.8, true)
	check(at.z < -1.4 and absf(at.y - 1.0) < .1, "the hop takes one over it: %s" % at)
	await lay(Vector2(1.2, .1), -.5)
	at = go(1.8, true)
	check(at.z < -1.4 and absf(at.y + .5) < .1, "and down to lower ground: %s" % at)
	await lay(Vector2(1.2, .8), -.5)
	at = go(1.05, true)
	check(p.climb_to(Vector3.FORWARD) == Vector3.INF and at.y > 1.9, "a broad wall is stood on: %s" % at)
	await lay(Vector2(1.2, .1), INF)
	check(go(1.8, true).z > -1.0, "never where there is nothing behind it")
	await lay(Vector2(1.2, .1), -3.0)
	check(go(1.8, true).z > -1.0, "nor into deep water")
	await lay(Vector2(1.8, .1), 1.0)
	check(go(1.8, true).z > -1.0, "a wall is too high")
	await lay(Vector2(1.2, .1), 1.0)
	box(Vector3(6, .1, 6), Vector3(0, 3.0, -1))
	await physics_frame
	await physics_frame
	check(go(1.8, true).z > -1.0, "and there has to be room over the rail")
	await lay(Vector2(.3, 6.0), INF)
	at = go(1.2, false)
	check(at.z < -1.5 and absf(at.y - 1.3) < .05, "a step of thirty centimetres is walked up: %s" % at)
	p.step_up = 0.0
	await lay(Vector2(.3, 6.0), INF)
	check(go(1.2, false).z > -1.0, "which the capsule alone does not")
	p.step_up = Walker.STEP_UP
	await lay(Vector2(.6, 6.0), INF)
	check(go(1.2, false).z > -1.0, "sixty is no step")
	print("CLIMB_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
