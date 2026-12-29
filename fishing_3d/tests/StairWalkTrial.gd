extends "res://tools/CheckedTree.gd"
## CI: (?m)^STAIR_WALK_TRIAL checks=\d+, failures=0$
## Headless Walker test on the real HarbourVillage stone flights and their
## walk colliders: up, down, and stepping in from the side beside the flight.
## Numbers: reach target, stalls, frame step, floor penetration, eye-follow.
const VILLAGE := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
const WALKER := preload("res://Walker.gd")
const DT := 1.0 / 60.0
const BASE := 2.0
const SLOPE := 0.43
const X := 0.0
const Z0 := 0.0
const WIDE := 1.7
const TOP_Z := 9.46
var checks := 0
var failures := 0

class StairWorld:
	extends Node3D
	var solids := 0
	func _init() -> void:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var mesh := ConcavePolygonShape3D.new()
		mesh.backface_collision = true
		var a := Vector3(-4.0, BASE + SLOPE * -4.0, -4.0)
		var b := Vector3(4.0, BASE + SLOPE * -4.0, -4.0)
		var c := Vector3(4.0, BASE + SLOPE * 14.0, 14.0)
		var d := Vector3(-4.0, BASE + SLOPE * 14.0, 14.0)
		mesh.set_faces(PackedVector3Array([a, c, b, a, d, c]))
		shape.shape = mesh
		body.add_child(shape)
		add_child(body)
	func height(_x: float, z: float) -> float:
		return BASE + SLOPE * z
	func solid_at(xf: Transform3D, size: Vector3, parent: Node = null) -> StaticBody3D:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		body.transform = xf
		(parent if parent != null else self).add_child(body)
		solids += 1
		return body

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("STAIR_WALK_FAIL: ", what)

func _key_w(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_W
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _eye_gap(walker: CharacterBody3D) -> float:
	return float(walker.eye.global_position.y) - float(walker.global_position.y)

func _floor_y(walker: CharacterBody3D) -> float:
	var query := PhysicsRayQueryParameters3D.create(walker.global_position + Vector3.UP * 2.0, walker.global_position - Vector3.UP * 3.0)
	query.exclude = [walker.get_rid()]
	var hit := walker.get_world_3d().direct_space_state.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() else -INF

func _settle(walker: CharacterBody3D, x: float, z: float, yaw: float) -> void:
	_key_w(false)
	walker.velocity = Vector3.ZERO
	walker.rotation.y = yaw
	walker.global_position = Vector3(x, BASE + SLOPE * z + .12, z)
	walker.clear_walk_recovery()
	for i in 24:
		await physics_frame
		walker.step(DT, false)
	check(walker.is_on_floor(), "walker settles on floor at %.1f,%.1f" % [x, z])

## Walk to targets with W; measure progress, floor/eye tracking and jitter.
func _walk(walker: CharacterBody3D, label: String, targets: Array, max_frames: int) -> Dictionary:
	var stalls := 0
	var frames := 0
	var max_dy := 0.0
	var max_eye_step := 0.0
	var max_pen := 0.0
	var min_eye_gap := INF
	var max_eye_gap := -INF
	var floor_frames := 0
	var reversals := 0
	var prev_dy := 0.0
	var y0 := float(walker.global_position.y)
	var eye0 := float(walker.eye.global_position.y)
	var reached := false
	var target_i := 0
	var hold := 0
	_key_w(true)
	while frames < max_frames and target_i < targets.size():
		await physics_frame
		var target: Vector2 = targets[target_i]
		var delta := target - Vector2(walker.global_position.x, walker.global_position.z)
		if delta.length() <= .18:
			target_i += 1
			if target_i >= targets.size():
				reached = true
				break
			continue
		walker.rotation.y = atan2(-delta.x, -delta.y)
		var old := walker.global_position
		var old_eye := float(walker.eye.global_position.y)
		walker.step(DT, true)
		frames += 1
		var p := walker.global_position
		var horiz := Vector2(p.x - old.x, p.z - old.z).length()
		var dy := p.y - old.y
		if horiz < .002 and frames > 3:
			stalls += 1
		max_dy = maxf(max_dy, absf(dy))
		max_eye_step = maxf(max_eye_step, absf(float(walker.eye.global_position.y) - old_eye))
		if absf(dy) > .004:
			if prev_dy * dy < 0.0:
				reversals += 1
			prev_dy = dy
		var fy := _floor_y(walker)
		if is_finite(fy):
			max_pen = maxf(max_pen, fy - p.y)
		if walker.is_on_floor():
			floor_frames += 1
		var eg := _eye_gap(walker)
		min_eye_gap = minf(min_eye_gap, eg)
		max_eye_gap = maxf(max_eye_gap, eg)
	_key_w(false)
	walker.velocity = Vector3.ZERO
	var floor_pct := float(floor_frames) / float(maxi(1, frames))
	var y1 := float(walker.global_position.y)
	var eye1 := float(walker.eye.global_position.y)
	print("STAIR_WALK %s reach=%s frames=%d stalls=%d dy_max=%.3f reversals=%d pen_max=%.3f floor=%d%% eye_gap=%.2f..%.2f rise=%.2f eye_rise=%.2f eye_step=%.3f" % [
		label, str(reached), frames, stalls, max_dy, reversals, max_pen, roundi(floor_pct * 100.0),
		min_eye_gap, max_eye_gap, y1 - y0, eye1 - eye0, max_eye_step])
	return {"reached": reached, "frames": frames, "stalls": stalls, "max_dy": max_dy,
		"reversals": reversals, "max_pen": max_pen, "floor": floor_pct,
		"min_eye": min_eye_gap, "max_eye": max_eye_gap, "rise": y1 - y0,
		"eye_rise": eye1 - eye0, "eye_step": max_eye_step, "top": y1, "eye_top": eye1}

func _audit(walker: CharacterBody3D, label: String, r: Dictionary, expect_rise: float, sign_dir: float) -> void:
	check(bool(r.reached), "%s reaches target" % label)
	check(int(r.stalls) <= 6, "%s does not snag (stalls %d)" % [label, int(r.stalls)])
	check(float(r.max_dy) <= .09, "%s moves smoothly vertically (max dy %.3f)" % [label, float(r.max_dy)])
	check(int(r.reversals) <= 6, "%s does not jitter vertically (%d reversals)" % [label, int(r.reversals)])
	check(float(r.max_pen) <= .035, "%s feet not buried in steps (max %.3f m)" % [label, float(r.max_pen)])
	check(float(r.floor) >= .94, "%s stays on the floor (%.0f%%)" % [label, float(r.floor) * 100.0])
	check(float(r.min_eye) >= 1.54 and float(r.max_eye) <= 1.65, "%s eye height follows treads (%.2f..%.2f)" % [label, float(r.min_eye), float(r.max_eye)])
	check(float(r.eye_step) <= .06, "%s eye does not snap (step %.3f)" % [label, float(r.eye_step)])
	check(float(r.rise) * sign_dir > expect_rise * .75, "%s changes height %.2f m" % [label, float(r.rise)])
	check(absf(float(r.eye_rise) - float(r.rise)) <= .08, "%s eye rises with feet (eye %.2f, feet %.2f)" % [label, float(r.eye_rise), float(r.rise)])
	if is_instance_valid(walker):
		pass

func run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run StairWalkTrial with --headless --audio-driver Dummy.")
		quit(2)
		return
	var world := StairWorld.new()
	root.add_child(world)
	await process_frame
	var kit := VILLAGE.new()
	check(kit.prepare(), "village kit prepares")
	check(kit.add_steps(world, X, Z0, WIDE, 1, 0), "stone flights placed")
	check(world.solids >= 6, "stair walk colliders created (%d)" % world.solids)
	var walker: CharacterBody3D = WALKER.new()
	world.add_child(walker)
	await process_frame
	walker.bound = 100.0
	walker.set_physics_process(false)
	walker.set_process(false)
	await physics_frame
	# Up: lower ground, full flight, upper ground.
	await _settle(walker, X, -1.2, PI)
	var up := await _walk(walker, "up", [Vector2(X, 10.3)], 460)
	_audit(walker, "up", up, (TOP_Z + 1.2) * SLOPE, 1.0)
	check(float(up.top) > BASE + SLOPE * 10.0, "up ends on upper ground")
	# Down: from upper ground back to the lower lane.
	await _settle(walker, X, 10.3, 0.0)
	var down := await _walk(walker, "down", [Vector2(X, -1.2)], 460)
	_audit(walker, "down", down, (TOP_Z + 1.2) * SLOPE, -1.0)
	check(float(down.top) < BASE + SLOPE * -0.8, "down ends on lower ground")
	# Side entry: approach from the lane beside the lower flight and step on.
	await _settle(walker, -2.2, 2.0, -PI * .5)
	var side := await _walk(walker, "side", [Vector2(X, 2.0), Vector2(X, 4.6)], 300)
	check(bool(side.reached), "side enters and continues on stairs")
	check(int(side.stalls) <= 8, "side entry does not snag (stalls %d)" % int(side.stalls))
	check(float(side.max_dy) <= .09, "side entry moves smoothly (max dy %.3f)" % float(side.max_dy))
	check(float(side.max_pen) <= .035, "side entry feet not buried (max %.3f)" % float(side.max_pen))
	check(float(side.floor) >= .94, "side entry stays on floor (%.0f%%)" % (float(side.floor) * 100.0))
	check(float(side.min_eye) >= 1.54 and float(side.max_eye) <= 1.65, "side eye height follows (%.2f..%.2f)" % [float(side.min_eye), float(side.max_eye)])
	check(absf(float(side.eye_rise) - float(side.rise)) <= .12, "side eye rises with feet (eye %.2f, feet %.2f)" % [float(side.eye_rise), float(side.rise)])
	# Up and down traversed the same stair surface.
	check(absf(float(up.rise) + float(down.rise)) <= .10, "up and down cover the same rise (%.2f vs %.2f)" % [float(up.rise), float(down.rise)])
	walker.queue_free()
	world.queue_free()
	await process_frame
	print("STAIR_WALK_TRIAL checks=%d, failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
