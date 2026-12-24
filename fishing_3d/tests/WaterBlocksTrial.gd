extends SceneTree
## CI: (?m)^WATER_BLOCKS_TRIAL: [1-9]\d* checks, 0 failures$
## What is drawn through the water meets what stands in it (WaterBlocks): the
## line lies over a stone or round it and never through, a lure climbs one and
## goes round another, weed and water stop nothing, and a lure is caught fast
## very seldom and always comes free.
const Blocks := preload("res://maps/WaterBlocks.gd")
const Spinning := preload("res://scripts/fishing/Spinning.gd")
const ROCK := preload("res://assets/photoreal/mossy_rock_diff.webp")
const WORLD := """extends Node3D
var blocks
func height(x, _z): return -3.0
func spawn(): return {"position": Vector3(0, 1, 12)}
"""

var checks := 0
var failures := 0
var world: Node3D
var stones


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WATER_BLOCKS_FAIL: ", what)


func rocks(places: Array, clear := false) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ROCK
	if clear: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	for one: Array in places:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		node.transform = Transform3D(Basis.from_scale(one[1]), one[0])
		world.add_child(node)


## No part of the way from one end to the other lies inside a stone.
func clear_of_stone(path: PackedVector3Array) -> bool:
	for i in path.size() - 1:
		var hit: Dictionary = stones._hit(path[i], path[i + 1], Blocks.LAYER)
		if not hit.is_empty(): return false
	return true


func line(a: Vector3, b: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a]) + stones.bends(a, b) + PackedVector3Array([b])


func run() -> void:
	var script := GDScript.new()
	script.source_code = WORLD
	script.reload()
	world = script.new()
	root.add_child(world)
	# One under the water, one that stands far out of it, and weed.
	rocks([[Vector3(0, -2.6, 0), Vector3(1.6, 1.4, 1.2)], [Vector3(8, -.5, 0), Vector3(1.3, 6.5, 1.3)], [Vector3(0, -40, 0), Vector3.ONE], [Vector3(0, -1, 300), Vector3.ONE]])
	rocks([[Vector3(-8, -1.5, 0), Vector3.ONE * 1.4]], true)
	stones = Blocks.new()
	world.add_child(stones)
	stones.gather(world)
	stones._read_on(stones.FOREVER)
	check(stones._queue.size() == 2, "only what is hard and near and in the water is taken: %d" % stones._queue.size())
	stones.finish()
	world.blocks = stones
	for i in 3: await physics_frame
	check(absf(stones.top(0, 0) + 1.2) < .12 and stones.stands(8, 0) and not stones.stands(0, 0) and not stones.stands(5, 0) and stones.top(-8, 0) == -INF, "each is where it looks: %.2f" % stones.top(0, 0))

	var tip := Vector3(0, 2.4, 10)
	check(stones.bends(tip, Vector3(-4, -1.0, -6)).is_empty(), "in open water the line is straight")
	var over := line(tip, Vector3(0, -2.8, -4))
	check(over.size() > 2 and clear_of_stone(over), "it lies over a sunken stone: %s" % over)
	var longer := 0.0
	for i in over.size() - 1: longer += over[i].distance_to(over[i + 1])
	check(longer < tip.distance_to(over[-1]) + 1.0, "and no longer than it must be")
	stones._over = -1
	var around := line(Vector3(8, 2.4, 10), Vector3(8.2, -1.0, -5))
	check(around.size() > 2 and clear_of_stone(around), "it goes round one that stands out")
	check(around[1].x > 8.0, "on the nearer side")
	check(absf(around[1].y - lerpf(2.4, -1.0, .6)) < 1.2, "and not over the top of it")
	var straight := true
	for i in 60:
		var at := Vector3(8.2 + i * .05, -1.0, -5)
		straight = straight and clear_of_stone(line(Vector3(8, 2.4, 10), at))
	check(straight, "and so all the while what is on it swims clear")

	# A lure wound in over the first and past the second.
	for lane: float in [0.0, .2, 8.0, 8.4, 7.7]:
		var lure := Spinning.new()
		lure.dice.seed = 4
		lure.drop(Vector3(lane, 0, -7))
		var feet := Vector3(lane, 1, 12)
		for i in 60: lure.step(1.0 / 60.0, false, feet, world)
		var inside := 0
		var aside := 0.0
		var steps := 0
		while not lure.home and steps < 6000:
			lure.step(1.0 / 60.0, true, feet, world)
			steps += 1
			if lure.stuck: lure._tries = 0
			var top: float = stones.top(lure.at.x, lure.at.z)
			inside += int(lure.at.y < top - .06 or (lane > 5.0 and stones.stands(lure.at.x, lure.at.z)))
			aside = maxf(aside, absf(lure.at.x - lane))
		check(lure.home, "the lure comes home along %.1f" % lane)
		check(inside == 0, "and never through the stone: %d steps in it along %.1f" % [inside, lane])
		check(aside > .6 if lane > 5.0 else aside < .4, "%s: %.2f m aside" % ["round it" if lane > 5.0 else "over it", aside])

	# In a bay of standing rocks, open only to the sea, it is not left for good.
	rocks([[Vector3(20, -.5, 0), Vector3(1.0, 1.6, 1.0)], [Vector3(18.6, -.5, -1.2), Vector3(1.0, 1.6, 1.0)], [Vector3(21.4, -.5, -1.2), Vector3(1.0, 1.6, 1.0)]])
	var more := Blocks.new()
	world.add_child(more)
	more.gather(world)
	more.finish()
	world.blocks = more
	for i in 3: await physics_frame
	var shut := Spinning.new()
	shut.drop(Vector3(20, 0, -5))
	var wound := 0
	while not shut.home and wound < 4000:
		shut.step(1.0 / 60.0, true, Vector3(20, 1, 12), world)
		wound += 1
	check(shut.home, "a lure in a corner of the rocks still comes home: %d steps" % wound)
	world.blocks = stones
	more.free()
	for i in 3: await physics_frame

	# A fish kept from under a stone's feet.
	var by: Vector3 = stones.aside(Vector3(8.1, -.3, 0), Vector3(8, 1, 12), Vector3.ZERO)
	check(by.length() > .5 and not stones.stands(8.1 + by.x, by.z), "a fish is led round")
	check(stones.aside(Vector3(3, -.3, 0), Vector3(3, 1, 12), Vector3.ZERO) == Vector3.ZERO, "and left be in open water")

	# Caught fast: seldom, and it always comes free.
	var caught := 0
	var lure := Spinning.new()
	lure.dice.seed = 9
	for i in 20000:
		lure.winding = true
		lure.at = Vector3(0, -1.2, 0)
		lure.bed = 3.0
		lure._on_stone = false
		lure._meets(1.8)
		caught += int(lure.stuck)
		lure.stuck = false
	check(caught > 60 and caught < 260, "it sticks %.2f times in a hundred stones" % (caught / 200.0))
	lure.stuck = true
	lure._tries = 2
	lure._slack_for = 0.0
	var held := lure.at
	for i in 120: lure.step(1.0 / 60.0, true, Vector3(0, 1, 12), world)
	check(lure.stuck and lure.at == held and lure.load > .5, "wound at, it holds and the rod bends")
	for pull in 2:
		lure.pull(true)
		for i in 10: lure.step(1.0 / 60.0, false, Vector3(0, 1, 12), world)
		lure.pull(false)
		for i in 10: lure.step(1.0 / 60.0, false, Vector3(0, 1, 12), world)
	check(not lure.stuck, "two pulls free it")
	lure.stuck = true
	lure._tries = 2
	for i in 100: lure.step(1.0 / 60.0, false, Vector3(0, 1, 12), world, false, 1.0, true)
	check(not lure.stuck, "or slack line does")

	world.free()
	print("WATER_BLOCKS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(mini(failures, 1))
