extends SceneTree
## CI: LIVE WATER PASS
## The answering water (maps/photoreal/LiveWater.gd) without a graphics card:
## what is asked of the grid, where it lies, and what it takes to be standing
## in the water. The waves themselves run on the card and are measured by
## tools/scenery/look/wave_check.gd.
const Live := preload("res://maps/photoreal/LiveWater.gd")
var checks := 0
var wrong := 0


func ok(right: bool, what: String) -> void:
	checks += 1
	if right: return
	wrong += 1
	printerr("LIVE WATER: " + what)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var none := Live.new()
	ok(not none.setup(ShaderMaterial.new()), "runs without a rendering device")
	none.strike(Vector3.ZERO, 1.0)
	none.passing(&"rig", Vector3.ZERO, 0.0, .1, .016)
	ok(none._strikes.is_empty() and none.height_at(Vector3.ZERO) == 0.0, "keeps strikes it cannot draw")
	none.free()

	var live := Live.new()
	root.add_child(live)
	live.set_process(false)
	live.ready_to_run = true
	live.strike(Vector3(100.0, 0, -40.0), 1.0)
	var middle := (Vector2(live._origin) + Vector2.ONE * Live.N * .5) * Live.CELL
	ok(middle.distance_to(Vector2(100, -40)) < Live.SNAP * Live.CELL, "the square is not over the strike")
	ok(posmod(live._origin.x, Live.SNAP) == 0 and posmod(live._origin.y, Live.SNAP) == 0, "the square is off the cells")
	var first: Vector2i = live._origin
	live.strike(Vector3(103.0, 0, -40.0), 1.0)
	ok(live._origin == first and live._moved == Vector2i.ZERO, "it moved for a strike well inside")
	live.strike(Vector3(115.0, 0, -40.0), .08)
	ok(live._origin == first, "a small ring far off called it away")
	live.strike(Vector3(115.0, 0, -40.0), 1.0)
	ok(live._origin != first and live._moved == live._origin - first, "it did not carry its waves along")

	# A strike goes in first, springs back less, and is soon over.
	live._strikes.clear()
	live.strike(Vector3(115.0, 0, -40.0), 1.0)
	var down := 0.0
	var up := 0.0
	var steps := 0
	while not live._strikes.is_empty() and steps < 600:
		var pressed: PackedFloat32Array = live._press()
		ok(pressed.size() <= Live.PUSHES * 4, "more pushes than the buffer holds")
		if pressed.size() >= 4:
			down = minf(down, pressed[3])
			up = maxf(up, pressed[3])
			ok(pressed[0] > 0.0 and pressed[0] < Live.N and pressed[1] > 0.0 and pressed[1] < Live.N, "pressed outside the square")
		steps += 1
	ok(down < 0.0 and up > 0.0 and up < -down, "it does not go in and spring back weaker: %.4f %.4f" % [down, up])
	ok(steps < 150, "a strike presses for %d steps" % steps)
	for i in 200: live.strike(Vector3(115.0, 0, -40.0), .3)
	ok(live._press().size() <= Live.PUSHES * 4, "a crowd of strikes overruns the buffer")

	# Drawn along the top it leaves a wake; deep, still or set down elsewhere, none.
	live._strikes.clear()
	live._once.clear()
	live.passing(&"rig", Vector3(115, 0, -40), 0.0, .1, .016)
	live.passing(&"rig", Vector3(115.02, 0, -40), 0.0, .1, .016)
	ok(live._once.size() == 2 and live._once[0][2] < 0.0 and live._once[1][2] > 0.0, "what is drawn along the top does not pile water before it and leave a hollow behind")
	live.passing(&"rig", Vector3(115.02, 0, -40), 0.0, .1, .016)
	ok(live._once.size() == 2, "a wake behind what lies still")
	live.passing(&"rig", Vector3(125.0, 0, -40), 0.0, .1, .016)
	ok(live._once.size() == 2, "a wake to where it was set down anew")
	live.passing(&"deep", Vector3(115, -1, -40), -1.0, .1, .016)
	live.passing(&"deep", Vector3(115.03, -1, -40), -1.0, .1, .016)
	ok(live._once.size() == 2, "a wake over what swims a metre down")
	live.passing(&"float", Vector3(115, 0, -40), 0.0, .1, .016)
	live.passing(&"float", Vector3(115, 0, -40), -.02, .1, .016)
	ok(live._strikes.size() == 1, "a float pulled under rings nothing")
	live.passing(&"float", Vector3(115, 0, -40), -.04, .1, .016)
	ok(live._strikes.size() == 1, "one dip rings twice")

	# What stands in the water: a post, and a bank that runs out of the row.
	for box: Array in [[Vector3(3, 0, 0), Vector3(.4, 2, .4)], [Vector3(12, 0, 0), Vector3(6, 2, 4)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = box[1]
		body.add_child(shape)
		body.position = box[0]
		root.add_child(body)
	for i in 3: await physics_frame
	var row: PackedByteArray = Live._row(live.get_world_3d().direct_space_state, Vector3(-12.8, .02, 0), Vector3(12.8, .02, 0), .1)
	ok(row.size() == Live.ROWS, "a row of %d" % row.size())
	ok(row[158] == 255 and row[150] == 0 and row[166] == 0, "the post is not where it stands")
	ok(row[230] == 255 and row[255] == 255 and row[210] == 0, "the bank does not run out of the row")
	live.free()
	if wrong == 0: print("LIVE WATER PASS %d checks" % checks)
	quit(1 if wrong else 0)
