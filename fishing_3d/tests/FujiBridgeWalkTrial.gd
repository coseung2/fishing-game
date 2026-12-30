extends "res://tools/CheckedTree.gd"
## CI: (?m)^FUJI_BRIDGE_WALK_TRIAL checks=\d+, failures=0$
## A real Walker goes from the promenade over the taiko bridge to the shrine
## island and back, on foot and without a hop. The deck once ended a metre over
## water the walker will not enter: who went to the shrine could not come back.
## Then, from the island, runs hopping at the water on four sides: each time the
## walker ends on dry ground and can walk back.
const WALKER := preload("res://Walker.gd")
const DT := 1.0 / 60.0
const MIDDLE := Vector2(33.5, -16.7)
var map: Node3D
var man
var checks := 0
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('FUJI_BRIDGE_WALK_FAIL: %s (stands at %s)' % [what, man.position])


func hold(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Nothing here moves but the walker, so many steps fit one frame.
var per_frame := 1
var _steps := 0


func tread() -> void:
	_steps += 1
	if _steps % per_frame == 0: await physics_frame
	man.step(DT, true)


func face(to: Vector2) -> void:
	man.rotation.y = atan2(man.position.x - to.x, man.position.z - to.y)


## Walks straight at the place; true when the walker comes within half a metre.
func go(to: Vector2, most := 900) -> bool:
	hold(KEY_W, true)
	for i in most:
		if Vector2(man.position.x, man.position.z).distance_to(to) < .5:
			hold(KEY_W, false)
			return true
		face(to)
		await tread()
	hold(KEY_W, false)
	return false


func stand(frames: int) -> void:
	for i in frames:
		await tread()


func run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run FujiBridgeWalkTrial with --headless --audio-driver Dummy.")
		quit(2)
		return
	map = load("res://maps/MapCatalog.gd").create("fuji_lake")
	map.scanned = true
	root.add_child(map)
	await process_frame
	await physics_frame
	man = WALKER.new()
	root.add_child(man)
	await process_frame
	man.bound = map.walk_radius
	man.wade = map.wade
	man.set_physics_process(false)
	man.set_process(false)
	man.position = Vector3(30.0, float(map.drawn_height(30.0, 12.0)) + .15, 12.0)
	man.clear_walk_recovery()
	await stand(30)
	check(man.is_on_floor(), "stands on the promenade")

	# Out: the deck's crown, its island end, down the steps and up to the shrine's path.
	check(await go(Vector2(30, 8)), "reaches the foot of the bridge")
	check(await go(Vector2(30, -1)), "reaches the middle of the bridge")
	check(man.position.y > 2.3, "is on the deck there, not under it")
	check(await go(Vector2(30, -10.6)), "reaches the island end of the deck")
	check(await go(Vector2(30, -13.9)), "comes down onto the island")
	check(man.position.y > -.04 and man.is_on_floor(), "stands on dry ground there")
	check(await go(MIDDLE), "walks up the island")

	# Back the same way.
	check(await go(Vector2(30, -13.9)), "comes back down to the steps")
	check(await go(Vector2(30, -10.6)), "climbs the steps onto the deck")
	check(man.position.y > .75, "stands on the deck, not in the water under it")
	check(await go(Vector2(30, -1)), "reaches the middle again")
	check(man.position.y > 2.3, "is on the deck there on the way back")
	check(await go(Vector2(30, 8)) and await go(Vector2(30, 12)), "is home on the promenade")

	# The island again, then hops at the water all round it.
	check(await go(Vector2(30, -1)) and await go(Vector2(30, -10.6)) and await go(Vector2(30, -13.9)) and await go(MIDDLE), "goes out a second time")
	for out: Vector2 in [Vector2(26, -17), Vector2(32, -9), Vector2(42, -14), Vector2(27, -22)]:
		hold(KEY_SPACE, true)
		await go(out, 240)
		hold(KEY_SPACE, false)
		await stand(90)
		check(man.position.y > -.05 and man.is_on_floor(), "is on dry ground after hopping toward %s" % out)
		check(await go(MIDDLE), "walks back from the shore toward %s" % out)

	# The jetty has no rail, so nothing unseen stands along its edge: one steps
	# off it into the shallows, or is set back where the water is too deep.
	const JETTY := -24.0
	per_frame = 20
	var shut := []
	var lost := []
	for z in [-5.0, -3.0, -1.0, 1.0, 3.0, 5.0]:
		for side in [-1.0, 1.0]:
			man.position = Vector3(JETTY, map.WALK - .2, z)
			man.velocity = Vector3.ZERO
			man.clear_walk_recovery()
			await stand(20)
			var past := false
			face(Vector2(JETTY + side * 4.0, z))
			hold(KEY_W, true)
			for i in 90:
				await tread()
				past = past or absf(man.position.x - JETTY) > 1.2
			hold(KEY_W, false)
			await stand(60)
			if not past: shut.append([z, side])
			if not man.is_on_floor() or not await go(Vector2(JETTY, 11.0), 900): lost.append([z, side, man.position])
	check(shut.is_empty(), "the jetty's edge is open: shut at %s" % [shut])
	check(lost.is_empty(), "and one always walks home from it: %s" % [lost])

	print("FUJI_BRIDGE_WALK_TRIAL checks=%d, failures=%d" % [checks, failures])
	quit(1 if failures else 0)
