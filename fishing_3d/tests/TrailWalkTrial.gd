extends "res://tools/CheckedTree.gd"
## CI: (?m)^TRAIL_WALK_TRIAL checks=\d+, failures=0$
## Headless Walker walk along the whole EstuaryBreakwater footpath, from the
## beach to the village, on the real terrain and tree-trunk colliders.
const WALKER := preload("res://Walker.gd")
const DT := 1.0 / 60.0
## The footpath centreline, the same points the forest rules use.
const TRAIL := [Vector2(-36.0,42.5),Vector2(-29.0,45.5),Vector2(-23.0,51.0),Vector2(-18.0,57.5),Vector2(-13.0,62.0),Vector2(-8.0,62.5),Vector2(-4.9,61.25)]
## Trunk collider half-width .31 + Walker capsule radius .32.
const TRUNK_WALKER_CLEAR := .31 + .32
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TRAIL_WALK_FAIL: ", what)

func _key_w(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_W
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _trail_distance(p: Vector2) -> float:
	var best := INF
	for i in TRAIL.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, TRAIL[i], TRAIL[i + 1])))
	return best

func _settle(walker: CharacterBody3D, map, p: Vector2) -> void:
	_key_w(false)
	walker.velocity = Vector3.ZERO
	walker.rotation.y = atan2(-(TRAIL[1].x - p.x), -(TRAIL[1].y - p.y))
	walker.global_position = Vector3(p.x, float(map.drawn_height(p.x, p.y)) + .15, p.y)
	walker.clear_walk_recovery()
	for i in 24:
		await physics_frame
		walker.step(DT, false)

func _floor_y(walker: CharacterBody3D) -> float:
	var query := PhysicsRayQueryParameters3D.create(walker.global_position + Vector3.UP * 2.0, walker.global_position - Vector3.UP * 3.0)
	query.exclude = [walker.get_rid()]
	var hit := walker.get_world_3d().direct_space_state.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() else -INF

func run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run TrailWalkTrial with --headless --audio-driver Dummy.")
		quit(2)
		return
	var map = load("res://maps/MapCatalog.gd").create("estuary_breakwater")
	map.scanned = true
	root.add_child(map)
	await process_frame
	await physics_frame
	var trunks := 0
	var nearest_trunk := INF
	for child in map.get_children():
		if child is StaticBody3D:
			var cs := (child as StaticBody3D).get_child(0) as CollisionShape3D
			if cs != null and cs.shape is BoxShape3D:
				var sz := (cs.shape as BoxShape3D).size
				if absf(sz.x - .62) < .001 and absf(sz.z - .62) < .001:
					trunks += 1
					nearest_trunk = minf(nearest_trunk, _trail_distance(Vector2(child.position.x, child.position.z)))
	check(trunks > 100, "forest trunk colliders exist (%d)" % trunks)
	check(nearest_trunk >= TRUNK_WALKER_CLEAR, "no trunk collider within %.2f m of the footpath (nearest %.3f m)" % [TRUNK_WALKER_CLEAR, nearest_trunk])
	var walker: CharacterBody3D = WALKER.new()
	root.add_child(walker)
	await process_frame
	walker.bound = 100.0
	walker.set_physics_process(false)
	walker.set_process(false)
	await physics_frame
	await _settle(walker, map, TRAIL[0])
	check(walker.is_on_floor(), "walker stands on the beach footpath start")
	var stalls := 0
	var frames := 0
	var max_pen := 0.0
	var max_dy := 0.0
	var max_eye_step := 0.0
	var floor_frames := 0
	var min_eye := INF
	var max_eye := -INF
	var reached := 0
	_key_w(true)
	for i in range(1, TRAIL.size()):
		var target: Vector2 = TRAIL[i]
		var seg_reached := false
		for t in 420:
			await physics_frame
			var delta := target - Vector2(walker.global_position.x, walker.global_position.z)
			if delta.length() <= .22:
				seg_reached = true
				break
			walker.rotation.y = atan2(-delta.x, -delta.y)
			var old := walker.global_position
			var old_eye := float(walker.eye.global_position.y)
			walker.step(DT, true)
			frames += 1
			var p := walker.global_position
			var horiz := Vector2(p.x - old.x, p.z - old.z).length()
			if horiz < .002:
				stalls += 1
			max_dy = maxf(max_dy, absf(p.y - old.y))
			max_eye_step = maxf(max_eye_step, absf(float(walker.eye.global_position.y) - old_eye))
			var fy := _floor_y(walker)
			if is_finite(fy):
				max_pen = maxf(max_pen, fy - p.y)
			if walker.is_on_floor():
				floor_frames += 1
			var gap := float(walker.eye.global_position.y) - p.y
			min_eye = minf(min_eye, gap)
			max_eye = maxf(max_eye, gap)
		if seg_reached:
			reached += 1
		else:
			check(false, "reached footpath point %d %s (stuck at %.1f,%.1f)" % [i, target, walker.global_position.x, walker.global_position.z])
	_key_w(false)
	walker.velocity = Vector3.ZERO
	check(reached == TRAIL.size() - 1, "walked every footpath point (%d/%d)" % [reached, TRAIL.size() - 1])
	check(nearest_trunk >= TRUNK_WALKER_CLEAR, "trunk edge leaves Walker radius clear (%.3f m >= %.2f m)" % [nearest_trunk, TRUNK_WALKER_CLEAR])
	check(stalls <= 20, "walker did not snag on the footpath (stalls %d)" % stalls)
	check(max_dy <= .12, "walker moved smoothly on the path (max dy %.3f)" % max_dy)
	check(max_pen <= .05, "walker feet did not sink into the path (max %.3f m)" % max_pen)
	var floor_pct := float(floor_frames) / float(maxi(1, frames))
	check(floor_pct >= .94, "walker stayed on the ground (%.0f%%)" % (floor_pct * 100.0))
	check(min_eye >= 1.54 and max_eye <= 1.65, "eye height followed the ground (%.2f..%.2f)" % [min_eye, max_eye])
	check(max_eye_step <= .06, "eye did not snap on the slope (%.3f)" % max_eye_step)
	walker.queue_free()
	map.queue_free()
	await process_frame
	print("TRAIL_WALK_TRIAL checks=%d, failures=%d" % [checks, failures])
	print("TRAIL_WALK_SUMMARY frames=%d stalls=%d max_pen=%.3f max_dy=%.3f floor=%.0f%% eye=%.2f..%.2f nearest_trunk=%.3f" % [
		frames, stalls, max_pen, max_dy, floor_pct * 100.0, min_eye, max_eye, nearest_trunk])
	quit(0 if failures == 0 else 1)
