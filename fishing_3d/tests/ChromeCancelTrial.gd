extends "res://tools/CheckedTree.gd"
## CI: (?m)^Chrome cancel: 10 checks, 0 failures$
## The play corner buttons own only the contacts that started on them. A
## canceled release of one of those ends there; any other cancel goes on to
## the game's own hand reset, so a canceled charge never launches a cast.
var checks := 0
var failures := 0
var lake


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _mouse(at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.canceled = canceled
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = at
	e.global_position = at
	root.push_input(e, true)


func _touch(at: Vector2, index: int, down: bool, canceled := false) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = down
	e.canceled = canceled
	e.position = at
	return e


func run() -> void:
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = "user://chrome-cancel-trial-%d.json" % Time.get_ticks_usec()
	root.add_child(lake)
	await _frames(3)
	lake.menu("play")
	lake.pointer.mode = "drag"
	lake.f.bail_open = true
	await _frames(4)
	var chrome = lake.chrome
	var bag: Vector2 = chrome._corner_buttons["bag"].get_global_rect().get_center()
	var centre := Vector2(root.size) * 0.5

	# A press on a corner button belongs to the chrome, and so does its cancel.
	_mouse(bag, true)
	check(chrome._contacts.size() == 1 and lake.f.phase == "idle", "A corner press is the chrome's contact")
	_mouse(bag, false, true)
	check(chrome._contacts.is_empty() and lake.screen == "play", "The chrome's own cancel ends there and opens nothing")
	_mouse(bag, false)
	await _frames(2)
	check(lake.f.phase == "idle" and lake.screen == "play", "A release after the chrome's cancel neither casts nor opens the bag")

	# A press in the world is the fishing hand's, and its cancel resets the hand.
	_mouse(centre, true)
	check(lake.f.phase == "charge" and chrome._contacts.is_empty(), "A world press charges a cast and is not the chrome's")
	_mouse(centre, false, true)
	check(lake.f.phase == "idle" and not lake.f.held, "The game's own cancel resets the charge")
	_mouse(centre, false)
	await _frames(3)
	check(lake.f.phase == "idle", "A release after a canceled charge does not launch a cast")

	# Touches: each finger is its own contact, owned only where it started.
	check(chrome.route_play(_touch(bag, 0, true)), "A touch on a corner button is taken")
	check(not chrome.route_play(_touch(centre, 1, false, true)), "A canceled touch the chrome never owned goes on to the game")
	check(chrome._contacts.size() == 1, "Another finger's cancel leaves the corner touch owned")
	check(chrome.route_play(_touch(bag, 0, false, true)) and chrome._contacts.is_empty(), "The corner touch's own cancel ends there")

	var saved: String = lake.save_path
	lake.queue_free()
	await _frames(2)
	if FileAccess.file_exists(saved):
		DirAccess.remove_absolute(saved)
	print("Chrome cancel: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
