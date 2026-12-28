extends "res://tests/TugFightTrial.gd"
## CI: (?m)^TUG_SURFACE_CUE_TRIAL: [1-9]\d* checks, 0 failures$
## CI: (?m)^TUG_SURFACE_CUE_LAKE: 52cm carp, seed=2, distant run and dive, no rest cue$
## Geometry/lifetime checks plus stock Lake with keyboard/mouse, no direct
## position or mode edits for the integration. Graphics judgement is separate.

const SurfaceCue := preload("res://scripts/fishing/TugSurfaceCue.gd")


class TestWater extends Node3D:
	var water := MeshInstance3D.new()
	var dry := false

	func _init() -> void:
		var plane := PlaneMesh.new()
		plane.size = Vector2(120.0, 120.0)
		water.mesh = plane
		water.position.y = 0.7
		add_child(water)

	func height(_x: float, _z: float) -> float:
		return 1.0 if dry else -2.0

	func swell_at(x: float, z: float) -> float:
		return 0.07 * x - 0.05 * z


func _cue_checks() -> void:
	var world := TestWater.new()
	root.add_child(world)
	var cue := SurfaceCue.new()
	world.add_child(cue)
	var lip := Vector3(8.0, -2.0, -13.0)
	var motion := Vector3.ZERO
	var run_count := 0
	var run_mesh: Mesh
	var seen := false
	for _i in 300:
		motion.x += DT * 1.8
		cue.step(DT, &"run", 0.73, 42.0, motion, lip, world)
		if cue.visible and not seen:
			run_count += 1
			run_mesh = cue.mesh
			check(cue.kind == &"run" and is_equal_approx(cue.global_position.x, lip.x)
				and is_equal_approx(cue.global_position.z, lip.z) and is_equal_approx(cue.global_position.y,
				world.water.global_position.y + world.swell_at(lip.x, lip.z) + SurfaceCue.LIFT),
				"far V uses the rendered lip XZ on the actual surface (not real uncompressed fish site)")
			check(cue.global_basis.z.normalized().dot(Vector3.RIGHT) > 0.99 and cue.layers == 2,
				"V follows horizontal fish direction, never the mirror")
		seen = cue.visible
	check(run_count == 3, "sustained run bounded to three short pulses in five seconds")
	cue.step(DT, &"rest", 0.7, 42.0, motion, lip, world)
	check(not cue.visible and cue.kind == &"", "rest does not keep or start a directional cue")
	for _i in 24:
		lip.x += 0.15
		cue.step(DT, &"run", 0.7, 42.0, motion, lip, world)
	cue.clear()
	for _i in 24:
		lip.x += 0.15
		cue.step(DT, &"run", 0.7, 42.0, motion, lip, world)
	check(not cue.visible, "apparent lip travel without real fish travel is not a run")

	var dive_count := 0
	var impact := Vector3.ZERO
	seen = false
	for i in 150:
		motion.z -= 1.2 * DT
		lip.z -= 1.2 * DT
		cue.step(DT, &"dive", 0.65 + 0.008 * i, 42.0, motion, lip, world)
		if cue.visible and not seen:
			dive_count += 1
			impact = cue.global_position
			check(cue.kind == &"dive" and cue.mesh != run_mesh and cue.global_basis.z.normalized().dot(Vector3.FORWARD) > 0.99
				and absf(impact.z - lip.z) < 0.001, "dive uses distinct crescent at descending lip, in swim direction")
		if seen and cue.visible:
			check(cue.global_position.distance_to(impact) < 0.001, "dive mark stays at its entry point as fish advances")
		seen = cue.visible
	check(dive_count == 1 and not cue.visible, "one short pulse per sustained dive")
	cue.clear()
	for _i in 45:
		motion.x += 2.0 * DT
		cue.step(DT, &"dive", 0.7, 42.0, motion, lip, world)
	check(not cue.visible, "a dive label without increasing depth cannot make a dive mark")
	cue.clear()
	for _i in 24:
		motion.x += 2.0 * DT
		cue.step(DT, &"run", 0.7, 4.0, motion, lip, world)
	check(not cue.visible, "near stock surface activity is not overlaid")
	cue.clear()
	world.dry = true
	for _i in 24:
		motion.x += 2.0 * DT
		cue.step(DT, &"run", 0.7, 42.0, motion, lip, world)
	check(not cue.visible, "no projected marks over a dry shore")
	world.free()


func _real_cues(path: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("scratch.json")
	root.add_child(lake)
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1]
	await physics_frame
	_button(LEFT, true)
	_button(LEFT, false)
	await _ticks(2)
	check(lake.screen == "play" and not lake.f.tug_mode and lake.landing._tug_surface == null,
		"default has no cue node")
	lake.f.tug_mode = true
	if not (await _to_bite(331)):
		lake.free()
		return
	check(lake.f.index == 1, "natural seeded carp draw")
	lake.f.tug_length_cm = 52.0
	lake.f.tug_seed = SHOWN_SEED
	_button(LEFT, true)
	_button(LEFT, false)
	lake.f.appearance_seed = MATCHED_LOOK
	await _ticks(2)
	var f: TugFight = lake.f.tug
	if f == null:
		check(false, "real tap creates tug")
		lake.free()
		return
	for _i in TugFight.DRAG_DEFAULT:
		_wheel(false)
	var last: StringName = &""
	var first_run := -1.0
	var far_run := -1.0
	var dive := -1.0
	var quiet := true
	var tracked := true
	var samples := 0
	for _i in 60 * 28:
		await physics_frame
		var cue: SurfaceCue = lake.landing._tug_surface
		if cue == null:
			continue
		if f.mode == "rest":
			quiet = quiet and not cue.visible
		if cue.visible:
			if cue.kind == &"run":
				tracked = tracked and Vector2(cue.global_position.x, cue.global_position.z).distance_to(
					Vector2(lake.f.hook.x, lake.f.hook.z)) < 0.001
			if cue.kind != last:
				print("TUG_SURFACE_FRAME %s t=%.3fs reach=%.2fm depth=%.2fm mark=(%.2f,%.2f,%.2f) yaw=%.2f" %
					[cue.kind, f.time, f.reach(), f.fz, cue.global_position.x, cue.global_position.y, cue.global_position.z, cue.rotation.y])
				if cue.kind == &"run" and first_run < 0.0:
					first_run = f.time
				if cue.kind == &"run" and f.reach() >= 30.0:
					far_run = f.reach()
				if cue.kind == &"dive":
					dive = f.reach()
			samples += 1
		last = cue.kind
	check(quiet and tracked and lake.f.phase == "fight" and f.drag_step == 0,
		"real rest stays quiet, V is on lip and actual wheel lowered drag")
	check(first_run >= 0.0 and far_run >= 30.0 and dive >= SurfaceCue.MIN_REACH and samples > 60,
		"both forms renderable during real distant fight (%.2fm run, %.2fm dive, %d samples)" %
		[far_run, dive, samples])
	lake._reset_hand()
	lake.f.cancel()
	await _ticks(2)
	check(lake.f.phase == "idle" and not lake.landing._tug_surface.visible, "ordinary cancel immediately clears cue")
	check(not FileAccess.file_exists(lake.save_path), "no change to even the disposable save")
	if failures == 0:
		print("TUG_SURFACE_CUE_LAKE: 52cm carp, seed=2, distant run and dive, no rest cue")
	lake.free()


func _run() -> void:
	_cue_checks()
	var folder := DirAccess.create_temp("tug-surface-cue")
	if folder != null:
		await _real_cues(folder.get_current_dir())
	else:
		check(false, "temporary folder")
	print("TUG_SURFACE_CUE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
