extends "res://tools/CheckedTree.gd"
## CI: (?m)^Spinning bail: 75 checks, 7 casts, 0 failures, no writes$
## Headless input replay, not physical keyboard, touch-screen or render proof.
## Use the same isolated Linux 4.8 CI copy as DirectFightTrial.
const LAKE := preload("res://Lake.tscn")
const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT
const TOUCH := InputEvent.DEVICE_ID_EMULATION
const CENTER := Vector2(640, 360)

var lake: Node
var checks := 0
var failures := 0
var casts := 0
var mask := 0


## These replays pin one fish and one wait. What the water, the hour and the
## bait thrown in before do to a draw has its own trials.
func _still_water() -> void:
	lake.f._bite_traits = {}
	lake.f.ground.clear()
	lake.f.schools.stations.clear()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BAIL_FAIL ", label, " ", lake.screen, "/", lake.f.phase)


func _key(code: Key, down: bool, repeat := false, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	e.echo = repeat
	e.ctrl_pressed = ctrl
	root.push_input(e, true)


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _mouse(button: MouseButton, down: bool, pos := CENTER, device := 0) -> void:
	var e := InputEventMouseButton.new()
	var flag := MOUSE_BUTTON_MASK_LEFT if button == LEFT else MOUSE_BUTTON_MASK_RIGHT
	mask = (mask | flag) if down else (mask & ~flag)
	e.device = device
	e.button_index = button
	e.button_mask = mask
	e.pressed = down
	e.position = pos
	e.global_position = pos
	root.push_input(e, true)


func _touch(at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = down
	e.canceled = canceled
	root.push_input(e, true)


func _pad(down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 1
	e.button_index = JOY_BUTTON_Y
	e.pressed = down
	root.push_input(e, true)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _until(phase: String, limit: int) -> bool:
	for i in limit:
		await physics_frame
		if lake.screen != "play":
			return false
		if lake.f.phase == phase:
			return true
	return false


func _guard() -> void:
	var f = lake.f
	var button: Button = lake.bail_control
	_tap(KEY_V)
	_check(not f.bail_open and not button.visible and "릴" in lake.hint.text, "closed at intro")
	_tap(KEY_ENTER)
	_check(lake.screen == "play" and button.is_visible_in_tree() and "잠김" in button.accessibility_name and button.modulate.a == 1.0
			and button.focus_mode == Control.FOCUS_NONE, "live closed control without focus")
	_key(KEY_V, true, false, true)
	_key(KEY_V, false)
	_key(KEY_V, true, true)
	_key(KEY_V, false)
	_check(not f.bail_open, "modified and repeated V do not toggle")
	_still_water()
	seed(92146)
	var next := randi()
	_still_water()
	seed(92146)
	var target: Vector3 = f.target
	_mouse(LEFT, true)
	_check(f.phase == "idle" and not f.held and "릴" in lake.message.text, "closed never charges")
	_key(KEY_V, true)
	_key(KEY_V, true)
	_key(KEY_V, true, true)
	_key(KEY_V, false)
	_mouse(LEFT, false)
	_check(f.bail_open and "풀림" in button.accessibility_name and button.modulate.a < 0.6 and f.phase == "idle" and not f.held
			and f.target == target and randi() == next, "one opening; no cast or RNG from held left")
	_mouse(LEFT, true)
	await _ticks(4)
	var was_compact: bool = lake._bail_compact
	lake._bail_compact = false
	lake._refresh_bail()
	var wide_ok: bool = button.text == "" and button.accessibility_name.begins_with("릴 풀림")
	lake._bail_compact = true
	lake._refresh_bail()
	var compact_ok: bool = button.text == "" and button.accessibility_name.begins_with("릴 풀림")
	lake._bail_compact = was_compact
	lake._refresh_bail()
	_check(f.phase == "charge" and f.power > 0.0 and wide_ok and compact_ok,
			"opened physical charge with truthful cancel guide at both sizes")
	_tap(KEY_V)
	_mouse(LEFT, false)
	_check(not f.bail_open and f.phase == "idle" and not f.held and f.target == target,
			"close cancels a charge without phantom release")
	_pad(true)
	_pad(true)
	_pad(false)
	_check(f.bail_open, "one north-button edge")
	_mouse(LEFT, true)
	await _ticks(3)
	lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_tap(KEY_V)
	_mouse(LEFT, false)
	_check(lake.screen == "pause" and f.phase == "idle" and f.bail_open
			and not button.visible and not lake.pointer.down, "focus pause and late release")
	_tap(KEY_ENTER)
	_tap(KEY_T)
	_tap(KEY_V)
	_check(lake.screen == "tank" and f.bail_open and not button.visible, "tank owns input")
	_tap(KEY_ESCAPE)
	_tap(KEY_ENTER)
	_check(lake.screen == "play" and f.bail_open and not f.held, "neutral re-entry")
	var at := button.get_global_rect().get_center()
	_mouse(LEFT, true, at, TOUCH)
	_check(f.bail_open and not lake.pointer.down, "synthetic-first does not switch or arm")
	_touch(at, true)
	_touch(at, true)
	_touch(CENTER, false, true)
	_mouse(LEFT, false, CENTER, TOUCH)
	_check(not f.bail_open and f.phase == "idle" and not lake.pointer.down,
			"one true touch down, no second activation at cancel or synthetic release")
	_touch(at, true)
	_mouse(LEFT, true, at, TOUCH)
	_mouse(LEFT, false, at, TOUCH)
	_touch(at, false)
	_check(f.bail_open and f.phase == "idle" and not f.held, "touch-first opens once")
	_mouse(LEFT, true, CENTER, TOUCH)
	var drag := InputEventMouseMotion.new()
	drag.device = TOUCH
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = at
	drag.relative = at - CENTER
	root.push_input(drag, true)
	_mouse(LEFT, false, at, TOUCH)
	_check(f.bail_open and f.phase == "idle" and not f.held and not lake.pointer.down,
			"look drag crossing the control cannot switch or cast")


func _cast() -> bool:
	_tap(KEY_R)
	await _ticks(20)
	_still_water()
	seed(309)
	_mouse(LEFT, true)
	await _ticks(52)
	_mouse(LEFT, false)
	_check(lake.f.phase == "flight" and lake.f.bail_open and lake.f.target.z < 22.7,
			"open normal cast to legal water")
	if lake.f.phase != "flight": return false
	casts += 1
	_tap(KEY_V)
	_check(lake.f.bail_open, "no in-flight interruption")
	if not (await _until("wait", 150)): return false
	_check(lake.f.bail_open and lake.ring_at.is_equal_approx(lake.f.target)
			and lake.f.index == 4 and absf(lake.f.timer + 7.005922) < 0.001,
			"unchanged launch, splash and seeded fish")
	# Bring the seeded wait to its bite without waiting out its lead in real time.
	if lake.f.story != null: lake.f.story.ends = lake.f.FloatBite.TAKE
	lake.f.coming = 0.0
	lake.f.timer = maxf(lake.f.timer, -0.02)
	if not (await _until("bite", 120)): return false
	_check(lake.f.phase == "bite" and not lake.f.held and lake.strike_words() == "챔질",
			"the wait stays unheld until a bite")
	lake.f.timer = maxf(lake.f.timer, lake.f.strike_window().x + 0.02)
	return true


func _fight() -> bool:
	var f = lake.f
	if not (await _cast()): return false
	_mouse(LEFT, true)
	await _ticks(10)
	_check(f.phase == "bite" and not f.bail_open and not f.held,
			"first LMB on an open-bail bite only latches throughout the hold")
	_mouse(LEFT, false)
	_mouse(LEFT, true)
	await _ticks(4)
	_check(f.phase == "fight" and not f.bail_open and f.held and f.tech.winding and f.tech.grip > 0
			and not f.tech.brake, "fresh press in the still-open bite window strikes and reels")
	_mouse(LEFT, false)
	_tap(KEY_V)
	await _ticks(3)
	_check(f.phase == "fight" and f.bail_open and not f.held and not f.tech.winding and f.tech.grip == 0,
			"opening drops winding immediately")
	_mouse(LEFT, true)
	await _ticks(14)
	_check(not f.bail_open and not f.held and not f.tech.winding,
			"first fight LMB closes only; a held press does not wind")
	_tap(KEY_V)
	_check(f.bail_open and not f.held, "V reopens the just-latched fight without inheriting LMB")
	_tap(KEY_V)
	await _ticks(14)
	_check(not f.bail_open and not f.held and not f.tech.winding, "explicit V reclose does not inherit left")
	_mouse(LEFT, false)
	_mouse(LEFT, true)
	await _ticks(3)
	_check(f.held and f.tech.winding and f.tech.grip > 0, "new crank engages")
	_mouse(LEFT, false)
	_tap(KEY_V)
	lake._reset_hand()
	lake.f.cancel()
	if not (await _cast()): return false
	_mouse(RIGHT, true)
	await _ticks(7)
	_check(lake.f.phase == "bite" and lake.p.zoom and not lake.f.pulling and not lake.f.held,
			"right button looks closer at a float bite and never strikes")
	_mouse(RIGHT, false)
	await _ticks(1)
	_mouse(LEFT, true)
	_check(not f.bail_open and f.phase == "bite" and not f.held, "first bite tap latches without strike")
	_mouse(LEFT, false)
	_mouse(LEFT, true)
	await _ticks(4)
	_check(f.phase == "fight" and f.held, "second bite press strikes")
	_tap(KEY_V)
	_mouse(LEFT, false)
	await _ticks(1)
	_mouse(RIGHT, true)
	await _ticks(4)
	_check(lake.f.phase == "fight" and lake.f.bail_open and lake.f.pulling and lake.f.tech.lift > 0
			and not lake.f.tech.winding, "open bail right lifts and cannot reel")
	_tap(KEY_V)
	_mouse(LEFT, true)
	await _ticks(3)
	_check(not lake.f.bail_open and lake.f.pulling and lake.f.held and lake.f.tech.winding, "closed lift and crank together")
	_mouse(RIGHT, false)
	await _ticks(3)
	_check(not lake.f.pulling and lake.f.held and lake.f.tech.winding, "closed downstroke reels")
	lake._reset_hand()
	lake.f.cancel()
	_mouse(LEFT, false)
	return lake.f.phase == "idle" and not lake.f.bail_open and not lake.f.held and not lake.f.pulling


## Real input through Lake, with a fixed seed and untouched physical path.
func _latch_cases() -> bool:
	var f=lake.f
	for mode in ["air_tap", "air_hold", "water_hold", "touch_hold"]:
		_tap(KEY_R)
		await _ticks(20)
		# Off the side of the jetty: straight ahead a float falls so close to its
		# end that winding it at all brings it over the planks.
		lake.p.rotation.y += .7
		if not f.bail_open: _tap(KEY_V)
		_still_water()
		seed(309)
		_mouse(LEFT, true)
		await _ticks(52)
		_mouse(LEFT, false)
		if f.phase != "flight": return false
		casts += 1
		var target: Vector3=f.target
		_tap(KEY_V)
		_check(f.bail_open and f.phase == "flight", mode + ": V leaves flight alone")
		if mode in ["air_tap", "air_hold"]:
			_mouse(LEFT, true)
			_check(f.bail_open and f._latch_at_splash and f.phase == "flight", mode + ": airborne request")
			if mode == "air_tap": _mouse(LEFT, false)
		if not (await _until("wait", 150)): return false
		_check(f.target.is_equal_approx(target) and lake.ring_at.is_equal_approx(target),
				mode + ": unchanged splash")
		if mode == "water_hold": _mouse(LEFT, true)
		elif mode == "touch_hold": _pair(CENTER, true)
		await _ticks(45)
		_check(f.phase == "wait" and not f.bail_open and not f.held and not f.tech.winding
				and Vector2(f.bob.x, f.bob.z).distance_to(Vector2(target.x, target.z)) < .02,
				mode + ": first LMB holds only latch, no retrieve or motion for 45 ticks")
		if mode != "air_tap":
			# Explicit V and pad route edges while the physical gesture still
			# belongs to the first contact. Neither can authorize a crank.
			_tap(KEY_V)
			_pad(true)
			_pad(false)
			await _ticks(20)
			_check(f.phase == "wait" and not f.bail_open and not f.held and not f.tech.winding,
					mode + ": mixed V/pad toggle does not inherit first contact")
			if mode=="touch_hold": _pair(CENTER,false)
			else: _mouse(LEFT,false)
		f.loose_line = 0.0 # HookedTrial winds up what the throw left slack.
		var before: Vector3=f.bob
		if mode=="touch_hold": _pair(CENTER,true)
		else: _mouse(LEFT,true)
		await _ticks(48)
		_check(f.phase == "retrieve" and f.held and Vector2(before.x,before.z).distance_to(Vector2(f.bob.x,f.bob.z)) > .25,
				mode + ": only a fresh press winds measurable distance")
		if mode=="touch_hold": _pair(CENTER,false)
		else: _mouse(LEFT,false)
		var stopped:Vector3=f.bob
		await _ticks(20)
		_check(f.phase == "wait" and not f.held and Vector2(stopped.x,stopped.z).distance_to(Vector2(f.bob.x,f.bob.z)) < .02,
				mode + ": release stops over water")
		_tap(KEY_Q)
		if not await _until("idle",250): return false
		_check(not f.held and lake.pending.is_empty(), mode + ": explicit Q gathers without catch")
	return true


func _pair(at: Vector2, down: bool) -> void:
	# One physical finger and the same viewport's emulated left-button twin.
	_touch(at, down)
	_mouse(LEFT, down, at, TOUCH)


func _touch_loop() -> bool:
	var f = lake.f
	var at: Vector2 = lake.bail_control.get_global_rect().get_center()
	_pair(CENTER, true)
	_pair(CENTER, false)
	_check(f.phase == "idle" and not f.held and not f.bail_open and "릴" in lake.message.text,
			"closed touch tap cannot cast")
	_pair(at, true)
	_pair(at, false)
	_check(f.bail_open and not lake.pointer.down and not f.held and f.phase == "idle",
			"touch pair opens once with world released")
	_still_water()
	seed(309)
	_pair(CENTER, true)
	await _ticks(52)
	_check(f.phase == "charge" and lake.pointer.uses_drag and lake.pointer.down
			and is_equal_approx(f.timer, 52.0 / 60.0), "stationary touch holds uninterrupted charge")
	_pair(CENTER, false)
	if f.phase != "flight": return false
	casts += 1
	if not (await _until("wait", 150)): return false
	_check(f.bail_open and f.index == 4 and absf(f.timer + 7.005922) < 0.001
			and lake.ring_at.is_equal_approx(f.target), "touch splash preserves seeded draw")
	_pair(at, true)
	_pair(at, false)
	_check(not f.bail_open and not f.held and not lake.pointer.down and f.phase == "wait",
			"touch closes once after splash without cast or wind")
	if f.story != null: f.story.ends = f.FloatBite.TAKE
	f.coming = 0.0
	f.timer = maxf(f.timer, -0.02)
	if not (await _until("bite", 120)): return false
	f.timer = maxf(f.timer, f.strike_window().x + 0.02)
	_pair(CENTER, true)
	_check(f.phase == "bite" and not f.held and lake.strike_words() == "떼면 챔질",
			"touch down is pending strike")
	_pair(CENTER, false)
	_check(f.phase == "fight" and not f.held and not f.tech.winding and not lake.pointer.down,
			"touch release strikes, not a stale crank")
	_pair(CENTER, true)
	await _ticks(4)
	_check(f.phase == "fight" and f.held and f.tech.winding and f.tech.grip > 0,
			"fresh touch hold reels")
	_pair(CENTER, false)
	await _ticks(2)
	_check(not f.held and not f.tech.winding and not lake.pointer.down and not f.bail_open,
			"touch release stops winding")
	return f.phase == "fight"


func _run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040800 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or data != home.path_join("data")
			or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("BAIL_FAIL: isolated Linux CI copy required")
		quit(2)
		return
	var folder := DirAccess.create_temp("sanbit-bail-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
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
	# The seeded launches below were chosen against the original nine-species draw.
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1]
	await physics_frame
	await _guard()
	var completed: bool = await _fight()
	if completed:
		completed = await _touch_loop()
	# Non-destructive test recovery after the last touch fight; preserve no-write checks.
	if lake.f.phase in ["fight","land"]:
		lake._reset_hand()
		lake.f.cancel()
	else: _tap(KEY_Q)
	if completed:
		completed = await _latch_cases()
	_check(completed and mask == 0 and casts == 7 and lake.records.is_empty()
			and lake.pending.is_empty() and not lake.pointer.down, "clean three original casts and four latch-only cases")
	lake.free()
	var untouched := folder.get_files().is_empty() and folder.get_directories().is_empty()
	folder = null
	if DirAccess.remove_absolute(path) != OK or not untouched or checks != 75 or failures != 0:
		printerr("BAIL_FAIL coverage ", checks, " failures=", failures, " empty=", untouched)
		quit(1)
		return
	print("Spinning bail: %d checks, %d casts, %d failures, no writes" % [checks, casts, failures])
	quit(0)


func _initialize() -> void:
	_run.call_deferred()
