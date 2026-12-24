extends SceneTree
## CI: Tidal flat: 23 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/TidalFlatTrial.gd
## The creek down the middle of the mudflat takes a float all the way out,
## while the wet mud either side, the rills cut into it and the water under
## the sluice apron refuse one. The angler's spawn is on the apron at the
## creek head, and the stranded boat sits on the mud, never on the creek.

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('TIDAL_FLAT_FAIL: ', description)

func open_water(map, p: Vector3) -> bool:
	return map.height(p.x, p.z) <= -0.12 and not map.cast_blocked(p)

func run() -> void:
	var map = preload('res://maps/MapCatalog.gd').create('tidal_flat')
	root.add_child(map)
	await process_frame
	# The creek is open from below the apron out toward the sea.
	for z in [12.0, 0.0, -20.0, -50.0, -90.0, -130.0]:
		var p := Vector3(map.cx(z), 0, z)
		check(open_water(map, p), 'creek open at %s' % p)
		# It is at least 1.5 m deep in the middle, so bottom rigs reach it.
		check(map.height(p.x, p.z) < -1.5, 'creek deep at %s' % p)
	# The flats beside it are mud above the water and refuse a float.
	for z in [5.0, -30.0, -80.0]:
		for side in [-1.0, 1.0]:
			var x: float = map.cx(z) + side * (map.half_width(z) + 8.0)
			check(map.height(x, z) > -0.12, 'mud at x %.1f z %.1f is above a float' % [x, z])
	# Water under the apron is refused; the spawn stands on it, by the creek.
	check(map.cast_blocked(Vector3(0, 0, map.FRONT + .2)), 'under the apron refused')
	var at: Vector3 = map.spawn().position
	check(map.shore(at.x, at.z) <= 6.0 and at.y > map.APRON_TOP, 'spawn on the apron at the creek head')
	check(map.creek(map.cx(map.HEAD_Z), map.HEAD_Z - 1.0) < 0.0, 'the creek reaches the sluice')
	# What the eye draws under the feet on the mud stays within 2 cm of what
	# the angler walks on: the height function is the same for every mesh ring.
	var worst := 0.0
	for i in 25:
		var dx := (i % 5 - 2) * 0.8
		var dz := (i / 5 - 2) * 0.8
		var px := -12.0 + dx
		var pz := 3.0 + dz
		worst = maxf(worst, absf(map.drawn_height(px, pz) - map.height(px, pz)))
	check(worst <= 0.02, 'drawn ground under the feet matches walking height (max %.3f m)' % worst)
	# Beyond the flats the open sea is water again.
	check(map.shore(0, map.SEA_Z - 10.0) < 0.0, 'open sea beyond the flats')
	map.queue_free()
	await process_frame
	print('Tidal flat: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
