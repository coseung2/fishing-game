extends SceneTree
const Model := preload("res://scripts/fishing/LurePhysicsModel.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var landings: Array[Vector2] = []
	for fps in [30, 60, 144]:
		var target := Vector2(680, 450)
		var state := Model.initial_state(Vector2(800, 250), target, 0.9)
		var peak := 250.0
		while not Model.is_landed(state) and float(state["age"]) < 4.0:
			state = Model.step(state, 1.0 / fps)
			peak = minf(peak, state["pos"].y)
		var landing: Vector2 = state["landed_pos"]
		landings.append(landing)
		if absf(landing.x - target.x) > 10.0 or absf(landing.y - target.y) > 0.01 or peak < 100.0:
			failures.append("%dfps missed target or left viewport: %s / peak %.2f" % [fps, landing, peak])
		print("LURE %dfps landing=%s peak=%.2f" % [fps, landing, peak])
	if landings[0].distance_to(landings[2]) > 5.0:
		failures.append("trajectory changes with frame rate")
	if failures.is_empty():
		print("LURE_PHYSICS_CHECK_OK")
	else:
		push_error("; ".join(failures))
	quit(0 if failures.is_empty() else 1)
