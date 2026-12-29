extends "res://tools/CheckedTree.gd"
## CI: Casimbu riffle: 17 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/CasimbuRiffleTrial.gd
## The pool in front of the rock shelf takes a float, while the rapids above,
## the turtles' rock and the rocks and shrubs of the islands downstream refuse
## one. Clear water beside an island stays open: reviews landed a float inside
## the first island's rocks, and then saw open water 3 m from them refused.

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
	# Built as the game builds it, on the construction random stream.
	var map = preload('res://maps/MapCatalog.gd').create('casimbu_riffle')
	root.add_child(map)
	await process_frame
	# Open pool in front of the shelf and down toward the first island.
	for z in [-6.0, 2.0, 10.0, 20.0]:
		var p := Vector3(map.cx(z) - 4.0, 0, z)
		check(open_water(map, p), 'pool open at %s' % p)
	check(map.cast_blocked(Vector3(map.cx(-25.0), 0, -25.0)), 'rapids refused')
	check(map.cast_blocked(map.TURTLE_ROCK), 'turtle rock refused')
	# Every island has rocks at the surface, and their middles refuse a float.
	for c in map._islands:
		var near: Array = map._snags.filter(func(s): return absf(s.y - c.z) < 7.0)
		check(near.size() >= 8, 'island at z %s has its rocks and shrubs' % c.z)
		check(near.all(func(s): return map.cast_blocked(Vector3(s.x, 0, s.y))), 'island at z %s refuses its rocks' % c.z)
	# The two reviewed landings by the first island.
	check(map.cast_blocked(Vector3(-1.852, 0, 35.819)), 'landing inside the first island refused')
	check(open_water(map, Vector3(-0.481, 0, 29.979)), 'clear water 3 m from the first island open')
	check(open_water(map, Vector3(-0.479, 0, 28.422)), 'clear water before the first island open')
	map.queue_free()
	await process_frame
	print('Casimbu riffle: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
