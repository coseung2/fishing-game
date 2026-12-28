extends "res://tests/CastLineTrial.gd"
## CI: (?m)^Cast gesture: short and full arcs, steady release, abort and focus, linked hand and tip, no writes$
## Production Lake and 60 Hz with native injected input. Not OS/GPU/latency evidence.
const REST := Vector3(.275, -.295, -.42)
var hand: Node3D


func _initialize() -> void:
	_run_gesture.call_deferred()


func _at_rest() -> bool:
	return lake.gear.rod.position.is_equal_approx(REST) \
		and lake.gear.rod.rotation.is_equal_approx(Vector3(.18,.096,0))


func _both(short: bool) -> void:
	key(KEY_R)
	await tick()
	if not lake.f.bail_open: key(KEY_V)
	var f = lake.f
	var gear = lake.gear
	var rod_node: Node3D = gear.rod
	var line_node: MeshInstance3D = gear.line
	var hand_bind := hand.transform
	seed(92146 if short else 48123)
	mouse(true)
	for i in (1 if short else 81):
		await tick()
	var charged := rod_node.transform
	var charged_tip: Vector3 = gear.tip.global_position
	var charged_hand := hand.global_transform
	var local_grip := Vector3(.033, -.008, -.023)
	var charged_grip := hand.to_global(local_grip)
	if not short:
		var held_clock: float = f.timer
		mouse(true)
		check(f.phase == "charge" and f.timer == held_clock and rod_node.transform.is_equal_approx(charged),
			"a duplicate held down cannot reset or release the stroke")
	check(f.phase == "charge" and not line_node.visible and not gear.bob.visible
		and charged.origin.z > REST.z + (0.0 if short else .25) and charged.origin.y > REST.y
		and rod_node.rotation.x > (.185 if short else 2.30),
		"hold draws hand and rod back without casting")
	mouse(false)
	gear.update_gear(f) # Real accepted input, sampled once at exactly t=0.
	var start: Vector3 = f.start
	var target: Vector3 = f.target
	var heading := ((target - start) * Vector3(1,0,1)).normalized()
	check(f.phase == "flight" and f.timer == 0.0 and f.bob.is_equal_approx(start)
		and rod_node.transform.is_equal_approx(charged) and hand.global_transform.is_equal_approx(charged_hand)
		and gear.tip.global_position.distance_to(charged_tip) < TOL and not line_node.visible,
		"fresh release retains loaded hand, rod and tip before first physics tick")
	if f.phase != "flight":
		return
	var stroke := false
	var flick := 0.0
	var settled := false
	var forward_link := false
	var all_ok := true
	var frames_in_air := 0
	var previous_pose := charged
	var previous_pitch := rod_node.rotation.x
	for i in 180:
		await tick()
		if f.phase != "flight": break
		frames_in_air += 1
		var travel: float = f.flown()
		var held: bool = f.timer <= f.RELEASE_S
		if held: start = f.start
		var tip_pos: Vector3 = gear.tip.global_position
		var float_pos: Vector3 = f.bob
		# The throw worked out here on its own: a second of air for each 18 m on
		# top of .62 s, slowed by the air, falling at 9.8.
		if not held:
			var air := .62 + .055 * Vector2(target.x - start.x, target.z - start.z).length()
			var t := clampf(f.timer - f.RELEASE_S, 0.0, air)
			var due := start.lerp(target, (1.0 - exp(-.8 * t / air)) / (1.0 - exp(-.8)))
			due.y = start.y + ((target.y - start.y) / air + 4.9 * air) * t - 4.9 * t * t
			all_ok = all_ok and float_pos.distance_to(due) < .02
		all_ok = all_ok \
			and absf(rod_node.rotation.x - previous_pitch) < .26 \
			and previous_pose.origin.distance_to(rod_node.position) < .12 \
			and hand.get_parent() == rod_node and hand.transform.is_equal_approx(hand_bind)
		previous_pose = rod_node.transform
		previous_pitch = rod_node.rotation.x
		if f.timer >= .38 and f.timer <= .49:
			# A touch is a flick of the wrist; a full cast brings the arm over.
			if short:
				flick = maxf(flick, hand.to_global(local_grip).distance_to(charged_grip))
				stroke = stroke or (rod_node.rotation.x < charged.basis.get_euler().x - .05 and flick > .02)
			else: stroke = stroke or (rod_node.position.z <= REST.z - .02 and rod_node.position.y >= REST.y + .12
				and rod_node.rotation.x < .08 and hand.to_global(local_grip).distance_to(charged_grip) > .40)
		if travel >= .94:
			settled = settled or _at_rest()
		if line_node.visible:
			var joins := mesh_bow(line_node, tip_pos, float_pos, heading) >= 0.0 if line_node.mesh is ImmediateMesh \
				else straight_joins(line_node, tip_pos, float_pos)
			all_ok = all_ok and joins and (float_pos - tip_pos).dot(heading) > 0
			forward_link = forward_link or joins
		if not short and i == 7:
			var paused := rod_node.transform
			var timer: float = f.timer
			key(KEY_ESCAPE)
			for j in 3:
				await tick()
			check(lake.screen == "pause" and not rod_node.visible and f.phase == "flight"
				and f.timer == timer and rod_node.transform.is_equal_approx(paused), "valid flight freezes when paused")
			key(KEY_ENTER)
			check(lake.screen == "play" and f.timer == timer and rod_node.transform.is_equal_approx(paused),
				"resume preserves the stroke instead of kicking it again")
	check(stroke and settled and forward_link and all_ok and absi(frames_in_air - ceili((f.RELEASE_S + f.air_s()) * 60.0)) <= 1,
		"quick forward drive, continuous stock arc, linked tip and rest before splash")
	check(f.phase == "wait" and f.bob.is_equal_approx(target) and lake.ring_at.is_equal_approx(target)
		and lake.ring_time == 0.0 and _at_rest() and hangs(line_node, gear.tip.global_position, target),
		"same real splash and neutral waiting rod")
	if short:
		key(KEY_Q)
		await tick()


func _fight_after_full_cast() -> void:
	var f = lake.f
	var gear = lake.gear
	var rod_node: Node3D = gear.rod
	if f.phase == "wait" and f.story != null:
		f.story.ends = f.FloatBite.TAKE
		f.coming = 0.0
		f.timer = maxf(f.timer, -0.02)
	for _i in 120:
		if f.phase != "wait": break
		await tick()
	check(f.phase == "bite", "normal wait reaches a bite")
	if f.phase != "bite": return
	f.timer = maxf(f.timer, f.strike_window().x + 0.01)
	mouse(true)
	var unchanged := true
	for _i in 8:
		await tick()
		if f.phase != "fight":
			unchanged = false
			break
		# The rod leans back as hard as the fish pulls, and bends down to it.
		var pull: float = pow(clampf(f.state.tension / f.line_limit(), 0, 1), .8)
		var pitch: float = .18 + .34 * pull + .24 * f.tech.grip + .52 * f.tech.lift - (.21 if f.tech.brake else 0.0)
		var fish: Node3D = lake.landing.specimen
		unchanged = unchanged and is_instance_valid(fish) and rod_node.position.is_equal_approx(REST) \
			and absf(rod_node.rotation.x - pitch) < TOL and absf(rod_node.rotation.y - (.096 - .48 * f.tech.side)) < TOL \
			and gear.tip.position.y < -.02 and gear.tip.position.y > -1.2
		if is_instance_valid(fish):
			unchanged = unchanged and joined(gear.line, gear.tip.global_position, fish.to_global(Vector3(.47,0,0)))
	check(unchanged, "the rod leans and bends with the pull, its line joined to the fish, during a real fight")
	lake._reset_hand()
	lake.f.cancel()
	mouse(false)
	await tick()


func _poll_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _abort_while_visible(which: String) -> void:
	key(KEY_R)
	await tick()
	if which == "dry":
		_poll_key(KEY_LEFT, true)
		for _i in 99: await tick()
		_poll_key(KEY_LEFT, false)
		check(lake.p.global_basis.z.z < -.98, "ordinary view turned toward dry land")
	var gear = lake.gear
	var rod_node: Node3D = gear.rod
	var ring: Vector3 = lake.ring_at
	mouse(true)
	for _i in 58: await tick()
	check(lake.f.phase == "charge" and rod_node.rotation.x > .80, which + ": visible load")
	if which == "dry":
		mouse(false)
		check(lake.f.phase == "idle" and lake.message.text.contains("탁 트인 수면"), "real dry release refused")
	else:
		key(KEY_Q)
		mouse(false)
	var previous := rod_node.rotation.x
	var retracts := true
	for _i in 20:
		await tick()
		retracts = retracts and lake.f.phase == "idle" and rod_node.rotation.x <= previous + .001 \
			and previous - rod_node.rotation.x < .14 and rod_node.position.z >= REST.z - TOL \
			and not gear.bob.visible and not gear.line.visible and lake.ring_at.is_equal_approx(ring)
		previous = rod_node.rotation.x
	check(retracts and _at_rest(), which + ": returned without forward motion, line or splash")


func _emulated_button(down: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.device = InputEvent.DEVICE_ID_EMULATION
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = pos
	e.global_position = pos
	root.push_input(e, true)


func _drag_abort() -> void:
	key(KEY_R)
	await tick()
	var centre := Vector2(root.size) * .5
	var ring: Vector3 = lake.ring_at
	_emulated_button(true, centre)
	for _i in 30: await tick()
	check(lake.f.phase == "charge" and not _at_rest(), "drag begins as loaded touch-fallback press")
	var e := InputEventMouseMotion.new()
	e.device = InputEvent.DEVICE_ID_EMULATION
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.relative = Vector2(57, 0)
	e.position = centre + e.relative
	e.global_position = e.position
	root.push_input(e, true)
	check(lake.pointer.dragging and lake.f.phase == "idle", "real pointer swipe cancels the load")
	_emulated_button(false, e.position)
	var retracted := true
	for _i in 20:
		await tick()
		retracted = retracted and lake.f.phase == "idle" and lake.gear.rod.position.z >= REST.z - TOL
	check(retracted and _at_rest() and not lake.gear.bob.visible and not lake.gear.line.visible
		and lake.ring_at.is_equal_approx(ring), "late drag-up cannot throw or splash")


func _interrupt(via: String) -> void:
	key(KEY_R)
	await tick()
	mouse(true)
	for _i in 19: await tick()
	check(lake.f.phase == "charge" and not _at_rest(), via + ": charge was visibly held")
	match via:
		"escape": key(KEY_ESCAPE)
		"focus": lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		"loss": lake.pointer.mode = "lost" # Native injection of the observed browser-loss state.
	await tick()
	check(lake.screen == "pause" and lake.f.phase == "idle" and not lake.gear.rod.visible and _at_rest(),
		via + ": discarded load before the hidden rod can be shown again")
	mouse(false)
	key(KEY_ENTER)
	check(lake.screen == "play" and lake.gear.rod.visible and _at_rest(),
		via + ": immediately neutral before the first resumed physics tick")
	await tick()
	check(lake.f.phase == "idle" and not lake.gear.bob.visible and not lake.gear.line.visible,
		via + ": held button/re-entry cannot create a launch")


func _run_gesture() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040601 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or data != home.path_join("data")
			or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("Run CastGestureTrial in the isolated Linux CI copy at 60 Hz.")
		quit(2)
		return
	var folder := DirAccess.create_temp("sanbit-gesture-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null or not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("journal.json")
	lake.aquarium_save_path = path.path_join("decor.json")
	lake._shop_profile_dir = path
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process(false)
	lake.landing.set_process(false)
	await process_frame
	mouse(true)
	mouse(false)
	check(lake.screen == "play" and lake.f.phase == "idle", "entry click is not a cast")
	hand = lake.gear.rod.get_node_or_null("CastingHand") as Node3D
	var parts := hand.find_children('*', 'MeshInstance3D', true, false) if is_instance_valid(hand) else []
	var first_person := parts.size() == 2
	for part: MeshInstance3D in parts:
		first_person = first_person and part.layers == 2 and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(first_person, "a glove and its sleeve on the first-person layer")
	if failures == 0:
		lake.f.toggle_bail() # Open: only an open bail can load and throw.
		await _both(true)
		await _both(false)
		lake.f.toggle_bail() # Close after splash so the strike can reel.
		await _fight_after_full_cast()
		lake.f.toggle_bail() # Reopen for the aborted loads below.
		await _abort_while_visible("dry")
		await _abort_while_visible("recall")
		await _drag_abort()
		for via in ["escape", "focus", "loss"]:
			await _interrupt(via)
	_poll_key(KEY_LEFT,false)
	check(lake.records.is_empty() and folder.get_files().is_empty() and folder.get_directories().is_empty(),
		"empty isolated profile, no disposition or save")
	lake.free()
	folder = null
	if DirAccess.remove_absolute(path) != OK or failures != 0 or checks != 37:
		printerr("CAST_GESTURE_FAIL: ", checks, " checks, ", failures, " failures")
		quit(1)
		return
	print("Cast gesture: short and full arcs, steady release, abort and focus, linked hand and tip, no writes")
	quit(0)
