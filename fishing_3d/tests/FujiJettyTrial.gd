extends SceneTree
## CI: (?m)^FUJI_JETTY_TRIAL: [1-9]\d* checks, 0 failures$
## The boat hire's jetty joins the bank: an angler walks out on it from the
## promenade to its end and back without a drop, and its boats lie on the water
## clear of the deck. No save file is opened.

const FujiLake := preload("res://maps/FujiLake.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FUJI_JETTY_FAIL: ", name)


func run() -> void:
	var map: Node3D = load("res://maps/MapCatalog.gd").create("fuji_lake")
	root.add_child(map)
	for i in 3: await physics_frame
	var space := map.get_world_3d().direct_space_state
	var at := FujiLake.JETTY
	var last := INF
	for x: float in [-.8, 0.0, .8]:
		last = INF
		var z := at.z + 9.0
		while z > at.z - 5.9:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x + x, 6, z), Vector3(at.x + x, -6, z))
			var hit := space.intersect_ray(ray)
			var y: float = hit.position.y if hit else -9.0
			check(y > .5, "a floor at %.1f, %.1f" % [at.x + x, z])
			check(last == INF or absf(y - last) < .12, "no step at %.1f, %.1f (%.2f)" % [at.x + x, z, y - last])
			last = y
			z -= .1
	check(float(map.shore(at.x, at.z - 6.0)) < -8.0, "the far end stands over deep water")
	check(map.cast_blocked(at) and map.cast_blocked(at + Vector3(0, 0, -6)), "no float comes down on the deck")
	print("FUJI_JETTY_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
