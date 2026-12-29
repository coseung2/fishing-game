extends "res://tools/CheckedTree.gd"
## CI: (?m)^BAYOU_BOLES_TRIAL: [1-9]\d* checks, 0 failures$
## Nobody walks through a tree in the cypress wood. Builds the place in its
## photoreal look, whose trees stand on land, and sends a ray at the waist into
## every bole within reach. The roots that run out of the feet lie on the soil.
## Its water also returns to the day's colours after a night.

var checks := 0
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BAYOU_BOLES_FAIL: ", what)


func run() -> void:
	var map = preload("res://maps/MapCatalog.gd").create("cypress_bayou")
	map.scanned = true
	root.add_child(map)
	for i in 3: await physics_frame
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var arrival: Vector3 = map.spawn().position
	var boles := 0
	var open := 0
	for body: Node in map.find_children("Boles_*", "StaticBody3D", true, false):
		for node: CollisionShape3D in body.get_children():
			boles += 1
			var c := node.global_position - Vector3.UP * .6
			var r: float = node.shape.radius
			check(r > .15 and r < 1.8, "a bole %.2f m thick at the waist" % r)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3(r + .3, 0, 0), c))
			open += int(hit.is_empty())
			check(Vector2(c.x - arrival.x, c.z - arrival.z).length() > r + 1.0, "a tree stands clear of the arrival")
	check(boles > 60 and open == 0, "the trees within reach are solid: %d boles, %d open" % [boles, open])

	var roots := 0
	for node: Node in map.find_children("CypressTree_loose_branch_*_near_*", "MultiMeshInstance3D", true, false):
		var many: MultiMesh = node.multimesh
		roots += many.instance_count
	check(roots > 60, "roots run out of the feet: %d" % roots)
	# A first arrival by night: whatever the weather has set on the near
	# reflection is the weather's to move, and the day's depths come back.
	var water: ShaderMaterial = map.water.material_override
	var day: Variant = water.get_shader_parameter("deep")
	water.set_shader_parameter("reflect_near", Vector3(.79, .81, .81))
	map._night_water(true)
	check(water.get_shader_parameter("deep") != day, "night darkens the water")
	check(water.get_shader_parameter("reflect_near") == Vector3(.79, .81, .81), "night leaves the weather's reflection alone")
	water.set_shader_parameter("reflect_near", Vector3(.58, .61, .55))
	map._night_water(false)
	check(water.get_shader_parameter("deep") == day, "the day's depth comes back")
	check(water.get_shader_parameter("reflect_near") == Vector3(.58, .61, .55), "the day's reflection is not put back to the night's")
	print("BAYOU_BOLES_TRIAL: %d checks, %d failures" % [checks, failures])
	print("  %d boles, %d roots" % [boles, roots])
	map.queue_free()
	await process_frame
	quit(1 if failures else 0)
