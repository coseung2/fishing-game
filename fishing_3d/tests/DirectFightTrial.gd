extends "res://tools/CheckedTree.gd"
## CI: (?m)^Direct fight replay: 7 casts, movement and aim paired, pull and reel, break and catch, no writes$
## CI: (?m)^Shop to rod: B and N, refused owner, 1 minnow cast, footwork and reel, no writes$
## Stock Lake, native 4.8, 60 Hz. Injected events, not OS/GPU/latency proof.
## Run after import only in a disposable CI HOME (project below HOME/fishing_3d,
## XDG_DATA_HOME=HOME/data): --headless --audio-driver Dummy --script tests/DirectFightTrial.gd

const LAKE := preload("res://Lake.tscn")
const Land := preload("res://tests/Land.gd")
const STRAIGHT := 309 # Rainbow trout from the nine-species worm draw.
const SIDE := 331
const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT
const REPLAYED_POWER := 1.1818
var lake: Node
var mask = 0
var frames := 0
var joins := 0
var casts := 0
var fault := ""


## These replays pin one fish and one wait. What the water, the hour and the
## bait thrown in before do to a draw has its own trials.
func _still_water() -> void:
	lake.f._bite_traits = {}
	lake.f.ground.clear()
	lake.f.schools.stations.clear()


func _need(ok: bool, label: String) -> bool:
	if not ok and fault.is_empty():
		fault = label
		printerr("DIRECT_FIGHT_FAIL: ", label, " cast=", casts, " tick=", frames,
			" screen=", lake.screen, " phase=", lake.f.phase, " actor=", lake.p.position)
	return fault.is_empty()


func _key(code: Key, down: bool, polled: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	if polled:
		# push_input alone never updates Walker's physical-key polling map.
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		_need(Input.is_physical_key_pressed(code) == down, "physical key map")
	else:
		root.push_input(e, true)


func _tap(code: Key) -> void:
	_key(code, true, false)
	_key(code, false, false)


func _button(button: MouseButton, down: bool, canceled := false) -> void:
	var e := InputEventMouseButton.new()
	var flag := MOUSE_BUTTON_MASK_LEFT if button == LEFT else MOUSE_BUTTON_MASK_RIGHT
	mask = (mask | flag) if down else (mask & ~flag)
	e.button_index = button
	e.canceled = canceled
	e.button_mask = mask
	e.pressed = down
	e.position = Vector2(root.size) * 0.5
	e.global_position = e.position
	root.push_input(e, true)


func _turn(dx: float) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = mask
	e.position = Vector2(root.size) * 0.5
	e.global_position = e.position
	e.relative = Vector2(dx, 0)
	e.screen_relative = e.relative
	root.push_input(e, true)


func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _connected() -> bool:
	var line: MeshInstance3D = lake.gear.line
	var fish: Node3D = lake.landing.specimen
	var drawn := line.mesh as ImmediateMesh
	if not _need(is_instance_valid(fish) and drawn != null and drawn.get_surface_count() == 1
			and line.visible and fish.visible, "missing live fish or line"):
		return false
	# However it hangs, the line begins at the tip and ends in the fish's mouth.
	var tip: Vector3 = lake.gear.tip.global_position
	var lip := fish.to_global(Vector3(0.47, 0, 0))
	joins += 1
	var near_tip := INF
	var near_mouth := INF
	for vertex: Vector3 in drawn.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := line.to_global(vertex)
		near_tip = minf(near_tip, at.distance_to(tip))
		near_mouth = minf(near_mouth, at.distance_to(lip))
	return _need(near_tip < .03 and near_mouth < .03 and absf(lake.f.span_m - tip.distance_to(lip)) < 0.0001,
		"physical tip / mouth / span mismatch")


const HURRY := 6
func _hurry(times: int) -> void:
	Engine.physics_ticks_per_second = 60 * times
	Engine.time_scale = times
	Engine.max_physics_steps_per_frame = 8 * times


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame
		frames += 1
		if lake.screen == "play" and lake.f.phase == "fight" and not _connected():
			return
		if not fault.is_empty():
			return


func _until(screen: String, phase: String, limit: int) -> bool:
	for _i in limit:
		await _ticks(1)
		if not fault.is_empty():
			return false
		if lake.screen == screen and lake.f.phase == phase:
			return true
	return _need(false, "timeout awaiting " + screen + "/" + phase)


func _cast(roll: int, after_shop := false) -> bool:
	if not _need(mask == 0 and lake.screen == "play" and lake.f.phase == "idle", "dirty start"):
		return false
	casts += 1
	# R provides a known heading. Actually walk 12 m; don't land under the pier at R.
	_tap(KEY_R)
	await _ticks(39)
	var start: Vector3 = lake.p.position
	_key(KEY_W, true, true)
	_hurry(HURRY)
	await _ticks(238)
	_hurry(1)
	_key(KEY_W, false, true)
	await _ticks(18)
	var end: Vector3 = lake.p.position
	if not _need(lake.p is CharacterBody3D and lake.p.is_on_floor() and absf(start.z - 36) < 0.01
			and absf(end.x) < 0.02 and absf(end.z - 23.7033) < 0.06 and end.y > 0.55,
			"ordinary W walk to dry dock head"):
		return false
	_tap(KEY_V)
	_still_water()
	lake.f.hook_size = 5
	seed(roll)
	_button(LEFT, true)
	await _ticks(52)
	if not _need(lake.f.phase == "charge" and is_equal_approx(lake.f.timer, 52.0 / 60.0), "52 real charge ticks"):
		return false
	# These replays are fights at 16.8 m, whatever a float's own reach is now.
	lake.f.power = REPLAYED_POWER
	_button(LEFT, false)
	if not _need(lake.f.phase == "flight" and absf(lake.f.target.z - 6.885) < 0.07,
			"unchanged legal cast outside pier"):
		return false
	if not (await _until("play", "wait", 126)):
		return false
	if after_shop:
		# Same seed and nine-species catalog: worm draws 4, shrimp 8, minnow 7.
		return _need(roll == STRAIGHT and lake.f.index == 7 and absf(lake.f.timer + 7.005922) < 0.001
			and not lake.f._managed_cast and lake.f._cast_loadout.line_strength == 102
			and lake._shop_wallet == null and not lake._can_offer_catch_reward(), "ordinary line and uncoupled minnow draw, index %d timer %f" % [lake.f.index, lake.f.timer])
	return _need(lake.f.index == (4 if roll == STRAIGHT else 1)
		and absf(lake.f.timer + (7.005922 if roll == STRAIGHT else 8.889406)) < 0.001,
		"unforced seeded draw and wait time")


func _hook(roll: int) -> bool:
	if not (await _cast(roll)):
		return false
	_tap(KEY_V) # Close after splash. The same physical left strike can now reel.
	if lake.f.story != null: lake.f.story.ends = lake.f.FloatBite.TAKE
	lake.f.coming = 0.0
	lake.f.timer = maxf(lake.f.timer, -0.02)
	if not (await _until("play", "bite", 120)):
		return false
	lake.f.hook_size = 12 # After the draw: a leader made for these fish.
	lake.f.timer = maxf(lake.f.timer, lake.f.strike_window().x + 0.01)
	await _ticks(6)
	_button(LEFT, true)
	await _ticks(1)
	return _need(lake.f.phase == "fight" and lake.f.held and lake.f.tech.winding,
		"fresh left strike starts reeling")


func _recover() -> bool:
	lake._reset_hand()
	lake.f.cancel()
	if mask & MOUSE_BUTTON_MASK_LEFT:
		_button(LEFT, false)
	if mask & MOUSE_BUTTON_MASK_RIGHT:
		_button(RIGHT, false)
	await _ticks(2)
	return _need(lake.screen == "play" and lake.f.phase == "idle" and not lake.f.held
		and not lake.f.pulling and not lake.gear.line.visible and lake.pending.is_empty(),
		"controller cleanup and late releases cannot recast or latch")


func _sample() -> Dictionary:
	var fish: Node3D = lake.landing.specimen
	var lip := fish.to_global(Vector3(0.47, 0, 0))
	# Correct for legitimate solver gain. Compare the remaining XZ difference
	# to catch a bob lerped from the actor instead of the cast anchor.
	var along := clampf(lake.f.state.distance / lake.f.initial, 0.12, 1.25)
	var anchor := _xz(lake.f.start.lerp(lake.f.target, along))
	return {"body": _xz(lake.p.position), "drift": _xz(lake.f.bob) - anchor, "aim": lake.p.rotation.y,
		"fish_axis": fish.global_basis.x.normalized(), "lip": lip,
		"range": lake.gear.tip.global_position.distance_to(lip),
		"delta": lake.f.line_delta, "load": lake.f.state.tension,
		"side": lake.f.tech.side, "debt": lake.f.state.distance}


func _body() -> bool:
	var sample := []
	for code in [KEY_NONE, KEY_W, KEY_S]:
		if not (await _hook(STRAIGHT)):
			return false
		if code != KEY_NONE:
			_key(code, true, true)
		await _ticks(10)
		if not _need(lake.f.phase == "fight" and lake.f.beginner, "assisted effort"):
			return false
		sample.append(_sample())
		if code != KEY_NONE:
			# W reaches the water-facing edge. S reaches the footwork radius on land.
			await _ticks(60)
			var blocked: Vector3 = lake.p.position
			await _ticks(5)
			var radius := _xz(blocked).distance_to(_xz(lake.f.stance))
			var boundary := (blocked.z >= 22.998 and blocked.z < 23.48) if code == KEY_W else (radius > 1.10 and radius <= 1.2001)
			if not _need(boundary and blocked.y > 0.55 and lake.p.is_on_floor()
					and _xz(lake.p.position).distance_to(_xz(blocked)) < 0.002
					and lake.p.position.y > 0.55 and absf(lake.f.line_delta) < 0.001,
					"held at boundary: no drop, no phantom displacement"):
				return false
			_key(code, false, true)
		if code == KEY_S:
			_button(RIGHT, true)
			await _ticks(2)
		if not (await _recover()):
			return false
	var still: Dictionary = sample[0]
	var front: Dictionary = sample[1]
	var back: Dictionary = sample[2]
	print("Direct W/neutral/S tip ranges: ", front.range, "/", still.range, "/", back.range,
		" m; tension: ", front.load, "/", still.load, "/", back.load)
	# Real physical separation, not f.state.distance (a virtual spool debt).
	return _need(front.body.y < still.body.y - 0.16 and back.body.y > still.body.y + 0.16
		and absf(front.aim - back.aim) < 0.001 and absf(still.aim) < 0.001
		and front.range < still.range - 0.10 and back.range > still.range + 0.10
		and front.delta < -0.01 and back.delta > 0.01
		and front.load < still.load - 0.1 and back.load > still.load + 0.1
		and front.drift.distance_to(still.drift) < 0.001 and back.drift.distance_to(still.drift) < 0.001,
		"footwork changes tension and tip range without dragging the fish along")


func _aim() -> bool:
	var sample := []
	for sign_dir in [-1, 1]:
		if not (await _hook(SIDE)):
			return false
		var heading: int = lake.f.tech.heading
		var before := _xz(lake.p.position)
		# Temperament weights can open on another pull; this fixture checks a side run.
		if lake.f.tech.move != "side":
			lake.f.tech.move = "side"
			lake.f.tech.side = 0.0
			lake.f.tech.window = 2.5
			lake.f.tech.recovery = false
		if not _need(lake.f.tech.move == "side" and Time.get_ticks_msec() >= lake.pointer._look_after,
				"natural lateral run and open camera gate"):
			return false
		# Counter the observed side first, then repeat the SAME roll steering with it.
		_turn(sign_dir * heading * 150.0)
		await _ticks(1)
		var row := _sample()
		await _ticks(47)
		if not _need(lake.f.phase == "fight" and _xz(lake.p.position).distance_to(before) < 0.002
				and row.aim * sign_dir * heading < -0.25
				and lake.f.tech.side * sign_dir * heading > 0.5, "view-only steer without walking"):
			return false
		row["load"] = lake.f.state.tension
		row["debt"] = lake.f.state.distance
		row["wins"] = lake.f.tech.responses
		row["heading"] = heading
		sample.append(row)
		if not (await _recover()):
			return false
	var good: Dictionary = sample[0]
	var wrong: Dictionary = sample[1]
	return _need(good.heading == wrong.heading and good.body.distance_to(wrong.body) < 0.002
		and good.fish_axis.dot(wrong.fish_axis) > 0.999 and good.lip.distance_to(wrong.lip) < 0.02
		and good.wins == 1 and wrong.wins == 0 and good.load < wrong.load
		and good.debt < wrong.debt, "countersteering changes actual fight, not fish orientation")


func _break_line() -> bool:
	_tap(KEY_H)
	if not (await _hook(STRAIGHT)):
		return false
	if not _need(not lake.f.beginner, "manual mode"):
		return false
	# Temperament weights can open on another pull; this fixture checks a run.
	if lake.f.tech.move != "run":
		lake.f.tech.move = "run"
		lake.f.tech.window = 2.5
		lake.f.tech.recovery = false
	if not _need(lake.f.tech.move == "run", "same natural run"):
		return false
	if not (await _until("play", "idle", 210)):
		return false
	_button(LEFT, false)
	if not _need(lake.f.state.result == "line_break" and lake.f.state.tension >= 106.4
			and lake.pending.is_empty() and not lake.gear.line.visible, "manual overload must break"):
		return false
	_tap(KEY_H)
	return _need(lake.f.beginner, "restored assistance")


func _resume(panel: String) -> bool:
	if not _need(lake.screen == panel and not lake.f.held and not lake.f.pulling, "menu clears grips"):
		return false
	var frozen: float = lake.f.timer
	var paused := _xz(lake.p.position)
	_button(LEFT, false)
	_button(RIGHT, false)
	await _ticks(3)
	if not _need(lake.screen == panel and lake.f.timer == frozen, "late releases stay paused"):
		return false
	if panel == "tank":
		# The aquarium leaves straight for the water, with nothing pressed.
		_tap(KEY_ESCAPE)
		if not _need(lake.screen == "play" and lake.f.timer == frozen, "aquarium exits to the water"):
			return false
	else:
		_button(LEFT, true)
		_button(LEFT, false)
	await _ticks(4)
	_key(KEY_S, false, true)
	await _ticks(1)
	return _need(_xz(lake.p.position).distance_to(paused) < 0.001
		and lake.screen == "play" and lake.f.phase == "fight" and not lake.f.held
		and not lake.f.pulling and not lake.f.tech.winding, "entry click is not a reel")


func _hands(after_shop := false) -> bool:
	if not (await _cast(STRAIGHT, after_shop)):
		return false
	var target: Vector3 = lake.f.target
	_button(RIGHT, true)
	_key(KEY_D, true, true)
	await _ticks(70)
	var side: Vector3 = lake.p.position
	await _ticks(5)
	_key(KEY_D, false, true)
	_tap(KEY_V)
	if not _need(lake.f.phase == "wait" and lake.p.zoom and side.x > 0.75 and side.x < 1.06
			and _xz(side).distance_to(_xz(lake.p.position)) < 0.005 and lake.p.is_on_floor()
			and _xz(lake.f.bob).distance_to(_xz(target)) < 0.001, "wait footwork stopped by actual rail"):
		return false
	# Bite footwork: the float is left to the fish with no press held over it.
	if lake.f.story != null: lake.f.story.ends = lake.f.FloatBite.TAKE
	lake.f.coming = 0.0
	lake.f.timer = maxf(lake.f.timer, -0.02)
	if not (await _until("play", "bite", 120)):
		return false
	lake.f.hook_size = 12 # After the draw: a leader made for these fish.
	var before := _xz(lake.p.position)
	_key(KEY_W, true, true)
	await _ticks(8)
	_key(KEY_W, false, true)
	_button(RIGHT, false)
	if not _need(lake.f.phase == "bite" and not lake.f.held and not lake.f.pulling
			and _xz(lake.p.position).distance_to(before) > 0.07
			and _xz(lake.f.bob).distance_to(_xz(target)) < 1.5,
			"bite footwork leaves the float to the fish, no pre-held strike"):
		return false
	var at_bite := _xz(lake.p.position)
	lake.f.timer = maxf(lake.f.timer, lake.f.strike_window().x + 0.01)
	_button(LEFT, true)
	if after_shop:
		_key(KEY_S, true, true)
	_button(RIGHT, true)
	await _ticks(18)
	if after_shop:
		_key(KEY_S, false, true)
		if not _need(_xz(lake.p.position).y > at_bite.y + 0.16 and lake.f.line_delta > 0.01,
				"post-shop backstep moves the rod under load"):
			return false
	if not _need(lake.f.phase == "fight" and not lake.p.zoom and lake.f.held and lake.f.pulling
			and lake.f.tech.winding and lake.f.tech.lift > 0.65, "fresh left strike and right lift together"):
		return false
	var raised: float = lake.gear.rod.rotation.x
	_button(RIGHT, false)
	await _ticks(21)
	if not _need(lake.f.held and not lake.f.pulling and lake.f.tech.winding
			and lake.gear.rod.rotation.x < raised - 0.05, "release right lowers rod and reels"):
		return false
	if after_shop:
		return await _recover()
	for code in [KEY_ESCAPE, KEY_T, KEY_NONE]:
		if not (mask & MOUSE_BUTTON_MASK_LEFT):
			_button(LEFT, true)
		_button(RIGHT, true)
		await _ticks(2)
		_key(KEY_S, true, true) # Held across both pause and re-entry.
		if code == KEY_NONE:
			lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		else:
			_tap(code)
		if not (await _resume("tank" if code == KEY_T else "pause")):
			return false
	_button(LEFT, true)
	# Winding it all the way in is a long wait with nothing new pressed: the
	# same 1/60 s steps, run faster than the clock.
	_hurry(HURRY)
	for _i in 6000:
		await physics_frame
		if lake.f.phase not in ["fight", "land"] or lake.screen != "play": break
	_hurry(1)
	_button(LEFT, false)
	if lake.f.phase == "land":
		Land.finish(lake.f, lake.p, lake.w)
	if not _need(lake.screen == "lift" and lake.f.phase == "idle" and lake.pending.get("id") == 4
			and lake.f.bank_at.z < 23.0, "assisted rod and reel land over open water"):
		return false
	if not (await _until("result", "idle", 240)):
		return false
	return _need(lake.card.visible and lake.pending.get("id") == 4 and lake.records.is_empty(),
		"live result stays undecided")


func _exercise() -> bool:
	await physics_frame
	_button(LEFT, true)
	_button(LEFT, false)
	if not _need(lake.screen == "play" and lake.f.phase == "idle" and lake.f.beginner, "clean entry"):
		return false
	_tap(KEY_V)
	_button(LEFT, true)
	await _ticks(3)
	_button(LEFT, false, true)
	_button(LEFT, false)
	if not _need(lake.f.phase == "idle" and not lake.f.held, "canceled charge must not launch"):
		return false
	_tap(KEY_V)
	if not (await _body()):
		return false
	if not (await _aim()):
		return false
	if not (await _break_line()):
		return false
	return await _hands()


func _refused_owner() -> bool:
	return false


func _counter(path: String, refused: bool) -> bool:
	lake.save_path = path.path_join("counter.json")
	lake.aquarium_save_path = path.path_join("decor.json")
	if refused:
		if not _need(lake.configure_shop_profile(_refused_owner, path), "register negative owner"):
			return false
	else:
		lake._shop_profile_dir = path # Isolate storage without registering an owner.
	root.add_child(lake)
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1] # Same nine-species pool as the first replay.
	await physics_frame
	_button(LEFT, true)
	_button(LEFT, false)
	_tap(KEY_R)
	await _ticks(39)
	# Follow the dock to land, then the diagonal approach and west doorway.
	_key(KEY_S, true, true)
	await _ticks(54)
	_key(KEY_S, false, true)
	await _ticks(18)
	_key(KEY_D, true, true)
	_key(KEY_S, true, true)
	await _ticks(90)
	_key(KEY_S, false, true)
	_key(KEY_D, false, true)
	await _ticks(18)
	_key(KEY_D, true, true)
	await _ticks(80)
	_key(KEY_D, false, true)
	await _ticks(18)
	for _i in 3:
		_turn(PI / (6.0 * 0.0024))
	await _ticks(2)
	if not _need(lake._can_open_shop() and lake.p.is_on_floor(), "walk up to the shut door and face it"):
		return false
	var shop: Node = lake.station_shop
	_tap(KEY_B)
	if not _need(lake.screen == "gear" and lake.f.chosen_bait() == "worm" and not lake.f.minnow_equipped,
			"B opens the bait cell without changing bait"):
		return false
	_tap(KEY_B)
	if refused:
		_tap(KEY_N)
		if not _need(lake.screen == "gear" and lake.f.chosen_bait() == "worm" and not lake.f.minnow_equipped,
				"N opens the bait cell without changing bait"):
			return false
		_tap(KEY_N)
	if not _need(lake.screen == "play" and lake.f.phase == "idle", "bait keys return to the water"):
		return false
	_tap(KEY_E)
	if not _need(lake.screen == "shop" and lake._shop_wallet == null and not lake._can_offer_catch_reward()
			and shop._shrimp_buy.disabled and shop._line_buy.disabled and shop._shrimp_equip.disabled,
			"no wallet, credit or purchase"):
		return false
	if refused:
		return _need(lake._protected_tackle_requested and lake._shop_owner.is_valid()
			and lake.f.bait == 0 and not lake.f.minnow_equipped and shop._legacy_bait_display.is_empty()
			and not shop._summary.text.begins_with("무료 "), "refused launcher must not display ordinary B/N")
	if not _need(lake.f.chosen_bait() == "worm" and lake.f.purse.points == 0
			and shop.shelf._rows["shrimp"].buy.disabled and shop.shelf._rows[7].buy.disabled,
			"an empty purse has the worm, and nothing to buy with"):
		return false
	var here := _xz(lake.p.position)
	_key(KEY_S, true, true)
	_tap(KEY_ESCAPE)
	if not _need(lake.screen == "play", "shop exits to the water"):
		return false
	await _ticks(6)
	_key(KEY_S, false, true)
	await _ticks(2)
	if not _need(lake.screen == "play" and _xz(lake.p.position).distance_to(here) < 0.001
			and not lake.p.wait_for_keys and not lake.pointer.down and not lake._right_down, "no inherited input"):
		return false
	_tap(KEY_E)
	if not _need(lake.screen == "shop" and lake.f.chosen_bait() == "worm", "shop reopens from the water"):
		return false
	_tap(KEY_B) # Shop owns the keyboard, not Angling.
	_tap(KEY_N)
	if not _need(lake.screen == "shop" and not lake.f.minnow_equipped and lake.f.chosen_bait() == "worm"
			and shop.shelf._rows["shrimp"].buy.disabled and lake._shop_wallet == null,
			"nor a live fish, on the second visit"):
		return false
	_tap(KEY_ESCAPE)
	# One live fish in the bucket, and a purse that leaves the disk alone.
	lake.f.purse.path = ""
	lake.f.purse.bait = {"minnow": 1}
	_tap(KEY_N)
	var minnow_at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "minnow")
	var picked: bool = minnow_at >= 0 and lake.tackle_bench.choose_index(minnow_at)
	_tap(KEY_N)
	if not _need(picked and lake.screen == "play" and lake.f.chosen_bait() == "minnow", "N opens the bait cell and puts the one live fish on"):
		return false
	_tap(KEY_ENTER)
	return await _hands(true)


func _run() -> void:
	# The outer launcher must use its own disposable HOME before starting Godot,
	# including platform-specific log paths. Never run against a player profile.
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040800 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or data != home.path_join("data")
			or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("DIRECT_FIGHT_FAIL: use isolated CI copy with Linux headless 4.8 at 60 Hz")
		quit(2)
		return
	var folder := DirAccess.create_temp("sanbit-input-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null or not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("scratch.json")
	root.add_child(lake)
	# The seeded rolls below were chosen against the original nine-species draw.
	# Keep that pool so a larger catalog does not change which fish bites.
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1]
	var passed: bool = await _exercise()
	for code in [KEY_W, KEY_S, KEY_D]:
		_key(code, false, true)
	passed = _need(joins > 200 and casts == 7 and mask == 0 and lake.records.is_empty()
		and folder.get_files().is_empty() and folder.get_directories().is_empty(), "coverage or disk") and passed
	lake.free()
	# Keep the original seven casts and their coverage check independent.
	for refused in [true, false]:
		if not passed:
			break
		lake = LAKE.instantiate()
		passed = await _counter(path, refused)
		for code in [KEY_W, KEY_S, KEY_D]:
			_key(code, false, true)
		passed = _need(casts == (7 if refused else 8) and mask == 0 and lake.records.is_empty()
			and folder.get_files().is_empty() and folder.get_directories().is_empty(), "counter coverage or disk") and passed
		lake.free()
	folder = null
	if DirAccess.remove_absolute(path) != OK or not passed:
		quit(1)
		return
	print("Shop to rod: B and N, refused owner, 1 minnow cast, footwork and reel, no writes")
	print("Direct fight replay: 7 casts, movement and aim paired, pull and reel, break and catch, no writes")
	quit(0)


func _initialize() -> void:
	_run.call_deferred()
