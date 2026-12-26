extends SceneTree
## CI: (?m)^NEGRO_WALK_TRIAL checks=\d+, failures=0$
## A real Walker goes from the dock to the veranda, down the steps to the sand,
## to the great kapok and all the way back without one jump. The gangway's treads
## once stood over each other and its edge over the sand: who stepped off could
## not come back, and nobody got up to the house.
const DT := 1.0 / 60.0
var map: Node3D
var man
var checks := 0
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('FAILED: %s (stands at %s)' % [what, man.position])


func hold(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)


## Walks straight at the place; true when he comes within half a metre.
func go(to: Vector3, most := 900) -> bool:
	hold(true)
	for i in most:
		var d := Vector2(to.x - man.position.x, to.z - man.position.z)
		if d.length() < .5:
			hold(false)
			return true
		man.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
		man.step(DT, true)
	hold(false)
	return false


func run() -> void:
	map = load('res://maps/MapCatalog.gd').create('amazon_blackwater')
	map.scanned = true
	root.add_child(map)
	man = load('res://Walker.gd').new()
	root.add_child(man)
	man.bound = map.walk_radius
	man.wade = map.wade
	man.position = map.spawn().position
	for i in 30:
		await physics_frame
		man.step(DT, true)
	check(await go(Vector3(0, 0, 31.8)), 'from the dock up the gangway to the veranda')
	check(absf(man.position.y - map.FLOOR_Y) < .06, 'stands on the veranda')
	var steps := map.get_node_or_null('Negro_bank_steps') as Node3D
	check(steps != null, 'the gangway has steps to the sand')
	if steps != null:
		var z := steps.position.z
		for lane: float in [0.0, -.33, .33]:
			check(await go(Vector3(0, 0, z + lane)), 'to the head of the steps, lane %.2f' % lane)
			check(await go(Vector3(-4.2, 0, z + lane)), 'down the steps, lane %.2f' % lane)
			check(absf(man.position.y - map.drawn_height(man.position.x, man.position.z)) < .12, 'stands on the sand, lane %.2f' % lane)
			check(await go(Vector3(-.2, 0, z + lane)), 'up the steps, lane %.2f' % lane)
			check(man.position.y > steps.position.y - .2, 'stands on the gangway, lane %.2f' % lane)
		check(await go(Vector3(0, 0, z)) and await go(Vector3(-4.2, 0, z)), 'down again')
		check(await go(map.KAPOK + Vector3(6.6, 0, -3), 1800), 'through the wood to the kapok')
		check(await go(Vector3(-4.2, 0, z), 1800), 'back from the kapok to the steps')
		check(await go(Vector3(0, 0, z)), 'up on the gangway')
	check(await go(Vector3(0, 0, 14.0), 1500), 'back on the dock')
	# The third flock is no bird of this river; the weather may not bring it back.
	map.hear('day', 'clear')
	check(map._flocks[2].node.multimesh.visible_instance_count == 0, 'the unknown flock stays away on a clear day')
	print('NEGRO_WALK_TRIAL checks=%d, failures=%d' % [checks, failures])
	quit(1 if failures else 0)
