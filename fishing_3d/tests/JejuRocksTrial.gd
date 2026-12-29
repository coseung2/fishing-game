extends "res://tools/CheckedTree.gd"
## CI: Jeju rocks: 20 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/JejuRocksTrial.gd
## The basalt point drops into deep water in front of the ledge, so a float
## lands in open, deep sea straight ahead; each offshore rock (yeo) and the
## wash round it refuse a float, while clear water a few metres beyond the
## wash stays open. The spawn stands on the flat ledge at the tip of the point.

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('JEJU_ROCKS_FAIL: ', description)

func open_water(map, p: Vector3) -> bool:
	return map.height(p.x, p.z) <= -0.12 and not map.cast_blocked(p)

func run() -> void:
	var map = preload('res://maps/MapCatalog.gd').create('jeju_rocks')
	root.add_child(map)
	await process_frame
	var at: Vector3 = map.spawn().position
	# Straight out from the ledge: open water, deep within a short cast.
	for dz in [6.0, 12.0, 20.0]:
		var p := Vector3(at.x, 0, map.zs(at.x) - dz)
		check(open_water(map, p), 'open %s m off the point' % dz)
	check(map.height(at.x, map.zs(at.x) - 10.0) < -5.0, 'deep 10 m off the point')
	# Every yeo stands out of the water and refuses a float, wash and all.
	for r in map.YEO:
		check(map.height(r.x, r.z) > -1.0, 'yeo at %s rises to the surface' % r)
		check(map.cast_blocked(r) and map.cast_blocked(r + Vector3(3.6, 0, 0)), 'yeo at %s and its wash refused' % r)
		check(open_water(map, r + Vector3(0, 0, -7.0)), 'clear water beyond the yeo at %s open' % r)
	# The spawn is on the ledge at the tip, by the water.
	check(absf(map.height(at.x, at.z) - map.LEDGE_TOP) < .05, 'spawn on the flat ledge')
	check(map.shore(at.x, at.z) > 0.0 and map.shore(at.x, at.z) <= 6.0, 'ledge at the water')
	# Every column footing goes at least .3 m below the floor under its site:
	# a head whose bottom sits above the ground reads as a floating block.
	var bottoms: Array = map.column_footings()
	check(not bottoms.is_empty(), 'column footings were generated')
	var floating := 0
	for c in bottoms:
		var p: Vector2 = c[0]
		var down: float = c[1]
		if down >= map.height(p.x, p.y) - .30: floating += 1
	check(floating == 0, 'column bottoms below their floor (%d floating of %d)' % [floating, bottoms.size()])
	map.queue_free()
	await process_frame
	print('Jeju rocks: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
