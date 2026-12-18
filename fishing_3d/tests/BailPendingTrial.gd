extends "res://tests/SpinningBailTrial.gd"
## CI: (?m)^Bail pending: 30 checks, 1 cast, 0 failures, no writes$
## Headless Lake / FishingPointer replay. Only browser return values are
## simulated. PointerBridgeTrial.mjs owns timeout / Promise test cases.
## This is not evidence of DOM capture, rendered layout, or device input.

class Bridge:
	extends RefCounted

	var state := "idle"
	var requests := 0

	func begin(capture: bool) -> String:
		if capture:
			requests += 1
		state = "pending" if capture else "drag"
		return state

	func poll() -> String:
		return state

	func end() -> void:
		state = "idle"

	func takeMotion(_width: float, _height: float) -> Variant:
		return null


var bridge := Bridge.new()


func _neutral(mode: String, phase: String, opened: bool) -> bool:
	var f = lake.f
	return (lake.screen == "play" and lake.pointer.mode == mode and f.phase == phase
			and f.bail_open == opened and not lake.pointer.down and not lake._tap_to_strike
			and not lake._closed_tap and not lake._right_down and not lake.p.zoom
			and not f.held and not f.pulling and not f.tech.winding)


func _resume_click() -> void:
	_tap(KEY_ESCAPE)
	_mouse(LEFT, true)
	_mouse(LEFT, false)


func _entry_edges() -> void:
	_mouse(LEFT, true)
	_mouse(LEFT, false)
	_check(bridge.requests == 1 and _neutral("pending", "idle", false)
			and lake.pointer_help.visible and "고정하는 중" in lake.pointer_help.text,
			"real menu entry waits for lock without fishing")
	var at: Vector2 = lake.bail_control.get_global_rect().get_center()
	_tap(KEY_V)
	_check(_neutral("pending", "idle", false), "pending V cannot open")
	_pad(true)
	_pad(false)
	_check(_neutral("pending", "idle", false), "pending Y cannot open")
	_mouse(LEFT, true, at)
	_mouse(LEFT, false, at)
	_check(_neutral("pending", "idle", false), "pending button cannot open")
	_mouse(RIGHT, true)
	_check(_neutral("pending", "idle", false), "pending right cannot zoom")
	_mouse(RIGHT, false)
	_pair(at, true)
	_check(_neutral("pending", "idle", false), "pending touch plus mouse peer cannot open")
	bridge.state = "drag"
	_pair(at, false)
	_check(_neutral("drag", "idle", false) and lake._bail_contacts.is_empty(),
			"denial before twin releases cannot activate")
	_pair(at, true)
	_pair(at, false)
	_check(_neutral("drag", "idle", true), "first fresh touch opens in fallback")

	_resume_click()
	_mouse(LEFT, true)
	_key(KEY_V, true)
	_check(_neutral("pending", "idle", true), "pending open spool cannot charge or close")
	lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_key(KEY_V, false)
	_mouse(LEFT, false)
	_check(lake.screen == "pause" and bridge.state == "idle" and lake.f.bail_open
			and not lake.pointer.down and lake._bail_contacts.is_empty(), "focus clears contacts")

	_mouse(LEFT, true)
	bridge.state = "locked"
	_mouse(LEFT, false)
	_check(_neutral("locked", "idle", true) and bridge.requests == 3,
			"confirmation before entry up cannot arm an open spool")
	_mouse(RIGHT, true)
	_check(lake.p.zoom and lake._right_down, "intentional locked zoom is preserved")
	_mouse(RIGHT, false)
	_tap(KEY_V)
	_check(_neutral("locked", "idle", false), "fresh locked V closes")
	_tap(KEY_V)
	_check(_neutral("locked", "idle", true), "fresh locked V reopens")


func _hook_edges() -> bool:
	var f = lake.f
	# Existing input helper: R, V already open, 18 held ticks, seed 309.
	# Observe the real throw, wait, bite and existing seeded species guard.
	if not (await _cast()): return false
	_resume_click()
	_check(bridge.requests == 4 and _neutral("pending", "bite", true),
			"pause and resume reach pending without replacing the bite")
	_mouse(LEFT, true)
	_mouse(LEFT, false)
	_check(_neutral("pending", "bite", true), "pending left cannot strike")
	_mouse(RIGHT, true)
	_check(_neutral("pending", "bite", true), "pending right cannot strike or lift")
	_mouse(RIGHT, false)
	if f.phase != "bite": return false

	# Confirmation occurs on this event: the very first valid down must work.
	bridge.state = "locked"
	_mouse(RIGHT, true)
	await _ticks(4)
	_check(lake.pointer.mode == "locked" and f.phase == "fight" and f.pulling
			and f.tech.lift > 0 and not f.held, "fresh confirmed right hooks and lifts")
	_mouse(RIGHT, false)
	_tap(KEY_V)
	_check(_neutral("locked", "fight", false), "close ready for a deliberate crank")

	_resume_click()
	_mouse(LEFT, true)
	_check(bridge.requests == 5 and _neutral("pending", "fight", false),
			"pending left cannot wind")
	_mouse(LEFT, false)
	_mouse(RIGHT, true)
	_check(_neutral("pending", "fight", false), "pending right cannot pull")
	bridge.state = "drag"
	_mouse(RIGHT, false)
	_check(_neutral("drag", "fight", false), "late release remains neutral")
	_mouse(LEFT, true)
	await _ticks(4)
	_check(f.phase == "fight" and f.held and f.tech.winding and f.tech.grip > 0,
			"first fallback crank winds with a closed bail")
	bridge.state = "lost"
	_tap(KEY_V)
	_mouse(LEFT, false)
	_check(lake.screen == "pause" and bridge.state == "idle" and not f.bail_open
			and not f.held and not f.pulling and not f.tech.winding and not lake.pointer.down,
			"lost ownership before V pauses and drops the crank")
	_tap(KEY_ENTER)
	_check(_neutral("drag", "fight", false) and bridge.requests == 5,
			"Enter resumes without requesting a lock or inheriting held input")
	_tap(KEY_Q)
	return _neutral("drag", "idle", false)


func _initialize() -> void:
	_run_pending.call_deferred()


func _run_pending() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040601 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or data != home.path_join("data")
			or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("BAIL_PENDING_FAIL: isolated Linux CI copy required")
		quit(2)
		return
	var folder := DirAccess.create_temp("sanbit-pointer-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null or not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	root.size = Vector2i(1280, 720)
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("catch.json")
	lake.aquarium_save_path = path.path_join("decor.json")
	lake._shop_profile_dir = path
	root.add_child(lake)
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1] # Nine-species seeded draw.
	await physics_frame
	# Native setup is complete. Substitute only the JS callback surface.
	lake.pointer._web = true
	lake.pointer._browser = bridge
	_entry_edges()
	var done: bool = await _hook_edges()
	_check(done and casts == 1 and mask == 0 and lake.records.is_empty()
			and lake.pending.is_empty() and lake._bail_contacts.is_empty(), "complete without records")
	lake.free()
	var untouched := folder.get_files().is_empty() and folder.get_directories().is_empty()
	folder = null
	if DirAccess.remove_absolute(path) != OK or not untouched or checks != 30 or failures != 0:
		printerr("BAIL_PENDING_FAIL checks=", checks, " failures=", failures, " empty=", untouched)
		quit(1)
		return
	print("Bail pending: %d checks, %d cast, %d failures, no writes" % [checks, casts, failures])
	quit(0)
