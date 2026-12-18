extends SceneTree
## CI: Open sea: 54 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/OpenSeaTrial.gd
## The boat is the only floor: the angler stands on its stern deck, the deck
## is walled by bulwarks, and the water all round is deep and open while the
## hull itself refuses a float. There is no shore anywhere.

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('OPEN_SEA_FAIL: ', description)

func open_water(map, p: Vector3) -> bool:
	return map.height(p.x, p.z) <= -0.12 and not map.cast_blocked(p)

func run() -> void:
	var map = preload('res://maps/MapCatalog.gd').create('open_sea')
	root.add_child(map)
	await process_frame
	# Open, deep water every way round the boat.
	for a in 8:
		var dir := Vector3(sin(a * TAU / 8.0), 0, cos(a * TAU / 8.0))
		for r in [12.0, 30.0, 60.0]:
			var p: Vector3 = dir * r
			check(open_water(map, p), 'open at %s' % p)
			check(map.height(p.x, p.z) < -10.0, 'deep at %s' % p)
	# The hull refuses a float, bow to stern.
	for z in [map.BOW_Z, 0.0, map.STERN_Z]:
		check(map.cast_blocked(Vector3(0, 0, z)), 'hull refused at z %s' % z)
	# No shore anywhere: the spawn is on the deck, over the sea.
	var at: Vector3 = map.spawn().position
	check(map.shore(at.x, at.z) < 0.0 and map.shore(300, -300) < 0.0, 'no land')
	check(absf(at.x) < map.HALF_BEAM and at.z < map.STERN_Z and at.z > map.BOW_Z and at.y > map.DECK, 'spawn on the stern deck')
	# Facing aft, the cast goes out over open water.
	var ahead := Vector3(-sin(map.spawn().yaw), 0, -cos(map.spawn().yaw))
	check(open_water(map, at + ahead * 12.0), 'water ahead of the spawn is open')
	map.queue_free()
	await process_frame
	print('Open sea: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
