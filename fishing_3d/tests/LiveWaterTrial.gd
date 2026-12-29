extends "res://tools/CheckedTree.gd"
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
	live.material = ShaderMaterial.new()
	live._card = Live.Card.new()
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

	# Inside one broad thing from end to end, and two that lie across each other.
	for box: Array in [[Vector3(0, 0, 60), Vector3(30, 2, 2)], [Vector3(-2, 0, 80), Vector3(4, 2, 2)], [Vector3(0, 0, 80), Vector3(4, 2, 2)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = box[1]
		body.add_child(shape)
		body.position = box[0]
		root.add_child(body)
	for i in 3: await physics_frame
	var space: PhysicsDirectSpaceState3D = live.get_world_3d().direct_space_state
	ok(Live._row(space, Vector3(-12.8, .02, 60), Vector3(12.8, .02, 60), .1).count(255) == Live.ROWS, "water inside a thing broader than the square")
	var both: PackedByteArray = Live._row(space, Vector3(-12.8, .02, 80), Vector3(12.8, .02, 80), .1)
	ok(both[90] == 255 and both[128] == 255 and both[146] == 255 and both[84] == 0 and both[152] == 0, "two things across each other are not one")

	# Two that share the face they are gone into by, and a shell of triangles.
	for box: Array in [[Vector3(1, 0, 100), Vector3(2, 2, 2)], [Vector3(2, 0, 100), Vector3(4, 2, 2)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = box[1]
		body.add_child(shape)
		body.position = box[0]
		root.add_child(body)
	for far: Array in [[120.0, 3.0], [140.0, 40.0], [160.0, 40.0], [180.0, 40.0]]:
		var shell := StaticBody3D.new()
		var skin := CollisionShape3D.new()
		var solid := BoxMesh.new()
		solid.size = Vector3(far[1], 2, 2)
		skin.shape = solid.create_trimesh_shape()
		shell.add_child(skin)
		shell.position = Vector3(12.0 if far[0] == 140.0 else 0.0, 3.0 if far[0] == 180.0 else 0.0, far[0])
		root.add_child(shell)
	for i in 3: await physics_frame
	var shared: PackedByteArray = Live._row(space, Vector3(-12.8, .02, 100), Vector3(12.8, .02, 100), .1)
	ok(shared[60] == 0 and shared[124] == 0 and shared[132] == 255 and shared[160] == 255 and shared[172] == 0, "two things that share a face are not told right")
	var hollow: PackedByteArray = Live._row(space, Vector3(-12.8, .02, 120), Vector3(12.8, .02, 120), .1)
	ok(hollow[108] == 0 and hollow[118] == 255 and hollow[138] == 255 and hollow[148] == 0, "a shell of triangles is not told right")
	var bank: PackedByteArray = Live._row(space, Vector3(-12.8, .02, 140), Vector3(12.8, .02, 140), .1)
	ok(bank[40] == 0 and bank[52] == 255 and bank[255] == 255, "a shell that runs out of the row is not told right")
	var inland: PackedByteArray = Live._row(space, Vector3(-12.8, .02, 160), Vector3(12.8, .02, 160), .1)
	ok(inland[0] == 255 and inland[128] == 255 and inland[255] == 255, "a row wholly under a bank is taken for water")
	var under_deck: PackedByteArray = Live._row(space, Vector3(-12.8, .02, 180), Vector3(12.8, .02, 180), .1)
	ok(under_deck[0] == 0 and under_deck[128] == 0 and under_deck[255] == 0, "the water under a deck is taken for ground")

	# Alternate solid, shell and empty rows with the same survey objects. The
	# previous ray's direction or ending point must not affect the next row.
	for z: float in [0.0, 140.0, 180.0, 100.0, 0.0]:
		var a := Vector3(-12.8, .02, z)
		var b := Vector3(12.8, .02, z)
		ok(Live._row(space, a, b, .1, live._survey_ray, live._survey_point) == Live._row(space, a, b, .1), "a reused survey query changed row %.0f" % z)

	# On a stream at 120 frames a second: a ring already on the card must go
	# down with the water, smoothly, however the square is carried about.
	live._strikes.clear()
	live._once.clear()
	live._map_row = Live.ROWS
	live.material.set_shader_parameter("flow", Vector2(.31, -.17))
	live.material.set_shader_parameter("live_at", Vector4.ZERO)
	live.strike(Vector3(200, 0, 200), 1.0)
	live._moved = Vector2i.ZERO
	var mark := Vector2(200, 200)
	var cell := Vector2.INF
	var shown := Vector4.ZERO
	var began := Vector2.ZERO
	var time := 0.0
	var worst := 0.0
	for i in 480:
		if i == 200: live.strike(Vector3(206.5, 0, 200), 1.0)
		live._sent = Vector2i.ONE * 9999
		live._process(1.0 / 120.0)
		var now: Vector4 = live.material.get_shader_parameter("live_at")
		if live._sent == Vector2i.ONE * 9999:
			ok(now == shown, "it was told of a new place with no step to carry it there")
			time += 1.0 / 120.0
			continue
		time += 1.0 / 120.0
		if cell == Vector2.INF:
			cell = (mark - Vector2(now.x, now.y)) / Live.CELL
			began = mark - Vector2(.31, -.17) * time
		else: cell -= Vector2(live._sent)
		shown = now
		worst = maxf(worst, (Vector2(now.x, now.y) + cell * Live.CELL).distance_to(began + Vector2(.31, -.17) * time))
	ok(cell != Vector2.INF and worst < .004, "a ring jumped %.3f m off its way down the stream" % worst)
	ok(live._live_bound and shown != Vector4.ZERO, "an active ripple binds the square")
	live._rest = 0.0
	for i in 120: live._process(1.0 / 120.0)
	ok(not live._live_bound and live.material.get_shader_parameter("live_at") == Vector4.ZERO, "idle hides the ripple square")
	live.strike(Vector3(206.5, 0, 200), 1.0)
	live._process(Live.STEP)
	ok(live._live_bound and live.material.get_shader_parameter("live_at") != Vector4.ZERO, "a new strike binds the square again")
	live._drift = Vector2(.75, 0)
	live._origin = Vector2i.ZERO
	ok(live._cell_of(Vector2(10.2, 1.0) * Live.CELL) == Vector2i(9, 1), "the height is read from another cell than it lies in")
	ok(live._cell_of(Vector2(-1, 5)).x == -1 and live._cell_of(Vector2(5, -1)).x == -1 and live._cell_of(Vector2(5, 99)).x == -1, "a height is read from outside the square")
	live._rest = 5.0
	live._card.told = .03
	live._card.told_at = Vector2(5, 5)
	ok(live.height_at(Vector3(5.1, 0, 5)) == .03 and live.height_at(Vector3(9, 0, 5)) == 0.0, "a float is lifted by what was heard elsewhere")
	live._origin = Vector2i.ONE * 512
	live._card.told_at = Vector2(5, 5)
	ok(live.height_at(Vector3(5.1, 0, 5)) == 0.0, "a float outside the square is lifted by an old answer")
	live.free()
	var drops: String = load("res://maps/photoreal/SplashDrops.gdshader").code
	var splash := load("res://maps/photoreal/Splash.gd") as GDScript
	ok(drops.contains("const int ALL = %d;" % splash.DROPS_ALL) and drops.contains("const int BIG = %d;" % splash.BIG) and drops.contains("AMOUNT_RATIO"), "the drops' shader and Splash.gd count differently")
	if wrong == 0: print("LIVE WATER PASS %d checks" % checks)
	quit(1 if wrong else 0)
