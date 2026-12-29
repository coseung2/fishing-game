extends "res://tools/CheckedTree.gd"
## CI: (?m)^Cast line: 53 checks, 0 failures$
## Opt-in exact Lake trial. --headless --audio-driver Dummy --script tests/CastLineTrial.gd
## Use throwaway HOME/XDG paths; no engine settings, user records or force-selected fish.
const LAKE := preload("res://Lake.tscn")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const DT := 1.0 / 60.0
const TOL := 0.0003
const SECTIONS := 6
const SIDES := 5
var lake: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CAST_LINE_FAIL: ", label)

func mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(root.size) * 0.5
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)

func tick() -> void:
	# Dispatch exactly one unchanged Lake real-physics handler inside each physics frame.
	await physics_frame
	lake._physics_process(DT)

## Whether a drawn line begins at the tip and ends at `bob`.
func joined(line: MeshInstance3D, tip: Vector3, bob: Vector3) -> bool:
	if not line.visible or not line.mesh is ImmediateMesh or line.mesh.get_surface_count() != 1: return false
	var near_tip := INF
	var near_bob := INF
	for vertex: Vector3 in line.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		near_tip = minf(near_tip, line.to_global(vertex).distance_to(tip))
		near_bob = minf(near_bob, line.to_global(vertex).distance_to(bob))
	return near_tip < .03 and near_bob < .03


## A line just landed: tied to the tip and the float, beginning to hang below
## the straight way between them and never under the water.
func hangs(line: MeshInstance3D, tip: Vector3, bob: Vector3) -> bool:
	if not line.visible or not line.mesh is ImmediateMesh or line.mesh.get_surface_count() != 1: return false
	var near_tip := INF
	var near_bob := INF
	var below := 0.0
	for vertex: Vector3 in line.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := line.to_global(vertex)
		near_tip = minf(near_tip, at.distance_to(tip))
		near_bob = minf(near_bob, at.distance_to(bob))
		var along := clampf((at - tip).dot(bob - tip) / (bob - tip).length_squared(), 0.0, 1.0)
		below = maxf(below, tip.lerp(bob, along).y - at.y)
		if at.y < minf(bob.y, 0.0) - .02: return false
	return near_tip < .03 and near_bob < .03 and below > 0.0


func straight_joins(line: MeshInstance3D, tip: Vector3, bob: Vector3) -> bool:
	return line.visible and line.mesh is CylinderMesh and line.to_global(Vector3.UP).distance_to(tip) < TOL \
		and line.to_global(Vector3.DOWN).distance_to(bob) < TOL

func mesh_bow(line: MeshInstance3D, tip: Vector3, bob: Vector3, heading: Vector3) -> float:
	# Read the actual dependency-free low-poly surface even under Godot Dummy storage.
	if not line.mesh is ImmediateMesh or line.mesh.get_surface_count() != 1:
		return -1.0
	var arrays := line.mesh.surface_get_arrays(0)
	if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return -1.0
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() != SECTIONS * SIDES * 6:
		return -1.0
	var most_bow := 0.0
	for i in (SECTIONS + 1):
		var centre := Vector3.ZERO
		for j in SIDES:
			var v := (i * SIDES + j) * 6 if i < SECTIONS else ((i - 1) * SIDES + j) * 6 + 4
			var point := line.to_global(vertices[v])
			if not point.is_finite():
				return -1.0
			centre += point
		centre /= SIDES
		var base := tip.lerp(bob, float(i) / SECTIONS)
		var bow := base.y - centre.y
		# Ring centres cannot reverse along the cast or detach at either endpoint.
		if absf((centre - base).dot(heading)) > TOL or bow < -TOL:
			return -1.0
		if (i == 0 or i == SECTIONS) and centre.distance_to(base) > TOL:
			return -1.0
		if minf(tip.y, bob.y) >= 0.0 and centre.y < -TOL:
			return -1.0
		most_bow = maxf(most_bow, bow)
	return most_bow

## The pool this cast draws from: place weights, the bait, the spot it landed
## in and the rig on the line (Angling._species_pool's own conditions).
func pool_for(bait: String) -> Array:
	var f = lake.f
	var conditions: Dictionary = f.bite_conditions.duplicate()
	conditions.merge(f.spot_conditions, true)
	conditions.merge(Rigs.conditions(f.rig), true)
	if conditions.get("spot", "") == "shallows": conditions.erase("column")
	var style := Styles.condition(str(lake.w.get("place_id")), conditions)
	if not style.is_empty(): conditions["style"] = style
	return BiteModel.pool(BiteModel.odds(f.catalog, f.species_weights, bait, conditions, f._bite_traits))


## A throw worked out here on its own: how long it is in the air, and where it
## is by then under gravity with the way ahead slowed by the air.
func air_of(from: Vector3, to: Vector3) -> float:
	return .62 + .055 * Vector2(to.x - from.x, to.z - from.z).length()

func thrown_to(from: Vector3, to: Vector3, since: float) -> Vector3:
	var air := air_of(from, to)
	var t := clampf(since, 0.0, air)
	var ahead := (1.0 - exp(-.8 * t / air)) / (1.0 - exp(-.8))
	var at := from.lerp(to, ahead)
	# Up at the speed that brings it down on time.
	var rise := (to.y - from.y) / air + 4.9 * air
	at.y = from.y + rise * t - 4.9 * t * t
	return at

func exercise_cast(charge_ticks: int, rng_seed: int, label: String) -> void:
	key(KEY_R) # Stock safe dock reset, no arbitrary player/bob pose or fish selector.
	await tick()
	var f = lake.f
	if not f.bail_open: key(KEY_V)
	var gear = lake.gear
	var line: MeshInstance3D = gear.line
	seed(rng_seed)
	mouse(true)
	for i in charge_ticks:
		await tick()
	check(f.phase == "charge" and not line.visible, label + ": charge still hides the line")
	var pre_pitch: float = gear.rod.rotation.x
	var pre_tip: Vector3 = gear.tip.global_position
	mouse(false)
	# Sample the launch pose before the first physics tick, with the genuine input state.
	gear.update_gear(f)
	var start: Vector3 = f.start
	var end: Vector3 = f.target
	var heading := ((end - start) * Vector3(1, 0, 1)).normalized()
	# The dock cast reads its spot now, so the draw follows the pool it landed in.
	var pool: Array = pool_for(f.baits[f.bait])
	seed(rng_seed)
	var quiet: float = f.EMPTY_WATER if f.Schools.enabled(f._spot_place) and not f.spot_conditions.has('school') else 1.0
	var gathered_before: float = 0.0
	if f._spot_place in f.Groundbait.PLACES and f._cast_rig != 'lure':
		gathered_before = f.ground.gathered(f.target)
	var expected_wait: float
	if f.learning():
		expected_wait = randf_range(6.0, 10.0)
	elif f._spot_place in f.Groundbait.PLACES:
		if f._cast_rig == 'bottom':
			var hour := str(f.bite_conditions.get('time', 'day'))
			expected_wait = randf_range(20.0, 48.0) * (1.0 - .6 * gathered_before) * float(f.BOTTOM_WAIT_TIME.get(hour, 1.0)) * quiet
		else:
			expected_wait = randf_range(11.0, 34.0) * (1.0 - .35 * gathered_before) * quiet
	else:
		expected_wait = randf_range(11.0, 34.0) * quiet
	var expected_index: int = pool.pick_random()
	var expected_next := randf()
	seed(rng_seed)
	check(f.phase == "flight" and gear.bob.position.distance_to(gear.tip.global_position) < TOL
		and is_equal_approx(gear.rod.rotation.x, pre_pitch) and gear.tip.global_position.distance_to(pre_tip) < TOL,
		label + ": release remains anchored to the charged rod")
	check(not line.visible, label + ": no line before the float leaves the tip")
	var previous_pitch: float = gear.rod.rotation.x
	var max_pitch_step := 0.0
	var bows_ok := true
	var trajectory_ok := true
	var forward_ok := true
	var peak_bow := 0.0
	var near_taut := false
	var rod_loaded := false
	var flight_ticks := 0
	var whipped := 0.0
	var pitch_let_go := 9.0
	for i in 180:
		await tick()
		max_pitch_step = maxf(max_pitch_step, absf(gear.rod.rotation.x - previous_pitch))
		previous_pitch = gear.rod.rotation.x
		if f.phase != "flight":
			break
		flight_ticks += 1
		var u: float = f.flown()
		var held: bool = f.timer <= f.RELEASE_S
		if held: start = f.start
		var float_pos: Vector3 = f.bob
		var tip_pos: Vector3 = gear.tip.global_position
		trajectory_ok = trajectory_ok and float_pos.is_equal_approx(thrown_to(start, end, f.timer - f.RELEASE_S)) \
			and gear.bob.position.distance_to(tip_pos if held else float_pos) < TOL
		if held:
			whipped = minf(whipped, gear.tip.position.y * -1.0)
			pitch_let_go = gear.rod.rotation.x
		if line.visible:
			forward_ok = forward_ok and (float_pos - tip_pos).dot(heading) > 0.0
			if line.mesh is ImmediateMesh:
				var bow := mesh_bow(line, tip_pos, float_pos, heading)
				bows_ok = bows_ok and bow >= 0.0
				peak_bow = maxf(peak_bow, bow)
			elif u >= 0.96:
				near_taut = near_taut or straight_joins(line, tip_pos, float_pos)
		rod_loaded = rod_loaded or gear.tip.position.y < -0.05
	check(trajectory_ok and absi(flight_ticks - ceili((f.RELEASE_S + air_of(start, end)) / DT)) <= 1, label + ": stock float arc on every flight tick")
	check(forward_ok and bows_ok and peak_bow > 0.15 and near_taut, label + ": attached forward line bows then straightens")
	# A touch only flicks the tip; the arm comes over for a real throw.
	check(whipped < (-.25 if charge_ticks >= 60 else -.03) and pitch_let_go < 1.0 and (charge_ticks < 60 or pre_pitch > 2.3),
		label + ": the rod goes back over the shoulder and bows as it is driven forward")
	check(max_pitch_step < 0.26 and rod_loaded, label + ": bounded follow-through and a real rod bend")
	check(f.phase == "wait" and f.bob.is_equal_approx(end) and lake.ring_at.is_equal_approx(end) and lake.ring_time == 0.0,
		label + ": unchanged actual splash position")
	check(is_equal_approx(gear.rod.rotation.x, 0.18) and gear.tip.position.y < .02 and gear.tip.position.y > -.2
		and hangs(line, gear.tip.global_position, end), label + ": waiting line begins to hang from the tip to the float")
	check(is_equal_approx(f.timer, -expected_wait) and f.index == expected_index and randf() == expected_next,
		label + ": waiting time, species and next RNG draw unchanged")
	key(KEY_Q)
	await tick()
	check(f.phase == "retrieve" and f.spin == null, label + ": Q starts winding the float in")
	for _i in 600:
		if f.phase != "retrieve": break
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
	lake.gear.update_gear(f, 0.0)
	check(f.phase == "idle" and not line.visible and not gear.bob.visible, label + ": wound-in float clears tackle")

func exercise_cancels() -> void:
	key(KEY_R)
	await tick()
	if not lake.f.bail_open: key(KEY_V)
	mouse(true)
	await tick()
	key(KEY_Q)
	mouse(false)
	await tick()
	check(lake.f.phase == "idle" and not lake.gear.line.visible, "late release after charge cancel cannot cast")
	mouse(true)
	await tick()
	mouse(false)
	for i in 24:
		await tick()
	check(lake.f.phase == "flight" and lake.gear.line.visible and lake.gear.line.mesh is ImmediateMesh,
		"negative starts with an actual paid-out curve")
	var previous_ring: Vector3 = lake.ring_at
	key(KEY_Q)
	mouse(false)
	await tick()
	check(lake.f.phase == "idle" and not lake.gear.line.visible and not lake.gear.bob.visible
		and lake.gear.line.mesh is CylinderMesh, "mid-flight cancel hides and restores straight mesh next update")
	for i in 66:
		await tick()
	check(lake.f.phase == "idle" and not lake.gear.line.visible and lake.ring_at == previous_ring and lake.ring_time > 0.65,
		"late mouse release cannot resurrect flight or splash")

## Shift with the press winds up to 130%; without it a hold stops at 100%.
func exercise_power() -> void:
	for strong in [false, true]:
		key(KEY_R)
		await tick()
		if not lake.f.bail_open: key(KEY_V)
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.shift_pressed = strong
		root.push_input(e, true)
		for i in 140: await tick()
		var most := 1.3 if strong else 1.0
		check(lake.f.phase == "charge" and is_equal_approx(lake.f.power, most), "a held cast stops at %d%%" % roundi(most * 100))
		mouse(false)
		var thrown: Vector3 = (lake.f.target - lake.f.cast_from) * Vector3(1, 0, 1)
		check(lake.f.phase == "flight" and is_equal_approx(thrown.length(), 29.6 if strong else 26.0), "and flies as far as it says")
		key(KEY_Q)
		await tick()

func exercise_endpoint_edges() -> void:
	# Direct visual-helper inputs only for exact degenerate points, not a seeded cast.
	var gear = lake.gear
	var line: MeshInstance3D = gear.line
	var tip: Vector3 = gear.tip.global_position
	gear._connect_cast_line(tip, Vector3.FORWARD, 0.25, 1.0)
	check(not line.visible, "zero length cannot create a visible line")
	gear._connect_cast_line(tip + Vector3.UP * 0.1, Vector3.FORWARD, 0.25, 1.0)
	check(not line.visible, "exact forward crossing stays hidden at zero width")
	gear._connect_cast_line(tip + Vector3.FORWARD * 0.0001, Vector3.FORWARD, 0.25, 1.0)
	check(not line.visible, "near-zero forward span stays hidden")
	var end := tip + Vector3.FORWARD * 0.06 + Vector3.UP * 0.03
	gear._connect_cast_line(end, Vector3.FORWARD, 0.25, 1.0)
	check(line.visible and mesh_bow(line, tip, end, Vector3.FORWARD) >= 0.0,
		"first narrow visible tube is finite and stays attached")
	gear.update_gear(lake.f)
	check(not line.visible and line.mesh is CylinderMesh, "idle update removes the direct edge probe")

## Metres between the knob's middle and the line from thumb tip to index tip.
func _pinch_gap(hands) -> float:
	var knob: Vector3 = hands.left.transform.affine_inverse() * hands.knob()
	var near := Geometry3D.get_closest_point_to_segment(knob, hands.left._tip('Thumb'), hands.left._tip('Index'))
	return near.distance_to(knob)

func exercise_roller() -> void:
	var gear = lake.gear
	var reel = gear.reel
	var state := {'phase':'fight', 'timer':0.0, 'bob':Vector3.ZERO, 'bail_open':false,
		'tech':{'winding':true,'grip':0.0,'side':0.0,'lift':0.0,'brake':false}, 'state':{'tension':42.0}}
	var initial: Vector3 = reel.line_exit()
	gear._on_crank = 1.0
	var attached := true
	var on_knob := true
	var in_guides: bool = gear._guide_eyes.size() == 6
	for i in 60:
		gear.update_gear(state, DT)
		attached = attached and gear._last_exit.is_equal_approx(reel.line_exit())
		on_knob = on_knob and gear.hands.left.visible and _pinch_gap(gear.hands) < .030
		for j in gear._guide_eyes.size():
			var eye: Node3D = gear._guide_eyes[j]
			var contact := eye.to_local(gear.rod.to_global(gear._thread_path[j+1]))
			in_guides = in_guides and absf(contact.y) < .00001 and contact.length() <= gear._guide_limits[j]+.00001
	check(in_guides, "winding stays inside all six guide bores")
	check(attached and not initial.is_equal_approx(reel.line_exit()), "roller tracks winding at constant bend")
	check(on_knob, "the left hand carries the knob all the way round")
	check(is_equal_approx(reel.turns, 1.25), "one second of winding advances crank")
	check(is_equal_approx(reel.spool.position.z, -.006), "spool reaches forward limit at half cycle")
	var stopped: Vector3 = reel.line_exit()
	state.bail_open = true
	gear.update_gear(state, DT)
	check(is_equal_approx(reel.turns, 1.25), "open bail suppresses winding")
	check(reel.bail.rotation.x < 0 and reel.bail.rotation.x > -1.48, "wire moves progressively")
	for i in 10: gear.update_gear(state, DT)
	check(reel.line_exit().is_equal_approx(Vector3(0,-.038,-.309)), "open line exits at moving lip")
	state.bail_open = false
	state.tech.winding = false
	state.state.tension = 80.0
	for i in 10: gear.update_gear(state, DT)
	check(is_zero_approx(reel.bail.rotation.x), "wire closes on the same pivots")
	check(stopped.is_equal_approx(reel.line_exit()), "bending alone cannot turn the roller")
	check(is_equal_approx(reel.spool.position.z, -.006), "release holds the spool at the last stroke")


func run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run CastLineTrial with --headless --audio-driver Dummy.")
		quit(2)
		return
	var folder := "user://cast-line-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("journal.json")
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process(false)
	lake.landing.set_process(false)
	await process_frame
	# Schools and the hook lean the draw and the wait (HooksTrial); here the cast alone is measured.
	lake.f.schools.stations.clear()
	mouse(true)
	mouse(false)
	check(lake.screen == "play" and lake.f.phase == "idle", "stock enter does not cast")
	key(KEY_V)
	await exercise_cast(1, 92146, "short cast")
	await exercise_cast(81, 48123, "full cast")
	await exercise_cancels()
	await exercise_power()
	exercise_endpoint_edges()
	exercise_roller()
	var old_swell: float = lake.w.swell
	lake.w.swell = .4
	var sample := Vector3(8.0, -.09, 13.0)
	var wave: float = lake.w.swell_at(sample.x, sample.z)
	var bite := {'phase':'bite', 'timer':0.0, 'bob':sample, 'bail_open':false}
	lake.gear.update_gear(bite)
	check(bite.bob == sample and is_equal_approx(lake.gear.bob.position.y, sample.y + wave), "visual swell preserves bite depth")
	check(is_equal_approx(lake.gear.float_finish.get_shader_parameter('water_height'), wave), "float waterline shares the swell clock")
	lake.w.swell = old_swell
	check(lake.records.is_empty() and not FileAccess.file_exists(lake.save_path), "no journal written by the trial")
	lake.free()
	check(DirAccess.remove_absolute(folder) == OK, "empty isolated profile removed")
	if checks != 53:
		failures += 1
		printerr("CAST_LINE_FAIL: incomplete exercise")
	print("Cast line: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
