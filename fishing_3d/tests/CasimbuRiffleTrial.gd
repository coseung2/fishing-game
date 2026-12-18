extends SceneTree
## CI: Casimbu riffle: 16 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/CasimbuRiffleTrial.gd
## The pool in front of the rock shelf takes a float, while the rapids above,
## the turtles' rock and every rock island downstream refuse one, including
## the spot inside the first island that a review once landed on.

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('CASIMBU_FAIL: ', description)

func open_water(map, p: Vector3) -> bool:
	return map.height(p.x, p.z) <= -0.12 and not map.cast_blocked(p)

func run() -> void:
	var map = load('res://maps/CasimbuRiffle.gd').new()
	map.noise.seed = 4471
	# Open pool in front of the shelf and down toward the first island.
	for z in [-6.0, 2.0, 10.0, 20.0]:
		var p := Vector3(map.cx(z) - 4.0, 0, z)
		check(open_water(map, p), 'pool open at %s' % p)
	check(map.cast_blocked(Vector3(map.cx(-25.0), 0, -25.0)), 'rapids refused')
	check(map.cast_blocked(map.TURTLE_ROCK), 'turtle rock refused')
	# Each island: its middle and the four edges of its boulder field.
	for c in map._islands:
		var mid := Vector3(map.cx(c.z) + c.x, 0, c.z)
		check(map.cast_blocked(mid), 'island middle refused at %s' % mid)
		var edges := [mid + Vector3(6.3, 0, 0), mid + Vector3(-6.3, 0, 0), mid + Vector3(0, 0, 4.5), mid + Vector3(0, 0, -4.5)]
		check(edges.all(func(e): return map.cast_blocked(e)), 'island edges refused near %s' % mid)
	check(map.cast_blocked(Vector3(-1.852, 0, 35.819)), 'reviewed landing inside the first island refused')
	# Water still flows between the islands' sides and the banks.
	var z := 52.0
	var side := Vector3(map.cx(z) + 6.0 - 11.0, 0, z)
	check(not map.cast_blocked(side), 'channel beside the second island stays open')
	# Unbuilt, the map's sun, mirror camera and reflection viewport sit outside the tree.
	for node in [map.sun, map.mirror, map.reflection]:
		if is_instance_valid(node) and not node.is_inside_tree(): node.free()
	map.free()
	print('Casimbu riffle: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
