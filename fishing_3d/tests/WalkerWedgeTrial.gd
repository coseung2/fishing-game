extends "res://tools/CheckedTree.gd"
## CI: (?m)^WALKER_WEDGE_TRIAL checks=\d+, failures=0$
## A bank of the Solgae stream and one of its stones, as measured in the game.
## Walking past the stone's corner, the physics refused the capsule every way
## though it stood on plain ground. It has to come past; a wall still stops it.
const WALKER := preload("res://Walker.gd")
const DT := 1.0 / 60.0
## Ground heights a metre apart, x from -3 to 3 in a row, z from -4 to 5.
const GROUND := [
	0.775200, 0.765400, 0.754100, 0.718700, 0.724300, 0.698200, 0.659400,
	0.695600, 0.714600, 0.705900, 0.684300, 0.673000, 0.554300, 0.308900,
	0.438500, 0.464000, 0.458000, 0.382600, 0.334100, 0.103500, -0.022400,
	-0.051900, -0.008400, 0.019700, 0.056800, -0.056000, -0.133000, -0.139900,
	-0.121400, -0.140200, -0.147900, -0.162300, -0.165800, -0.183500, -0.200300,
	-0.198100, -0.207700, -0.206000, -0.211400, -0.220000, -0.234700, -0.251900,
	-0.251300, -0.249500, -0.264200, -0.264200, -0.266700, -0.275000, -0.304000,
	-0.292500, -0.293300, -0.290100, -0.284300, -0.278700, -0.294200, -0.336000,
	-0.326000, -0.318000, -0.303800, -0.294700, -0.303100, -0.315800, -0.338000,
	-0.326000, -0.330600, -0.316500, -0.311700, -0.314000, -0.317600, -0.338000]
## The near side of a round stone in Mist Valley, x y z about its middle. A hop
## down along it left the capsule hanging there, refused every way.
const ROUND_STONE := [
	-1.0164, -0.0734, 0.0000, -0.9957, 0.1584, 0.0000, -0.9768, -0.3611, 0.0000,
	-0.9585, 0.3570, 0.0000, -0.9392, -0.0734, -0.4852, -0.9152, -0.6261, -0.4727,
	-0.9099, -0.3611, -0.4700, -0.9041, 0.3554, -0.4670, -0.8758, -0.6261, 0.0000,
	-0.8302, 0.1484, -0.4288, -0.7865, -0.8517, 0.0000, -0.7647, -0.8517, -0.3950,
	-0.6518, -1.0239, -0.3367, -0.6290, -1.0239, 0.0000, -0.5424, 0.1577, -0.8405,
	-0.5383, -0.0734, -0.8341, -0.5255, 0.3567, -0.8144, -0.5224, -0.3611, -0.8096,
	-0.5049, -0.6261, -0.7825, -0.4611, -1.1317, 0.0000, -0.4392, -0.8517, -0.6806,
	-0.4313, -1.1317, -0.2228, -0.3715, -1.0239, -0.5757, -0.2407, -1.1317, -0.3730,
	0.0000, -1.1684, 0.0000, -0.0000, -1.1317, -0.3988, -0.0000, -1.0239, -0.5857,
	-0.0000, -0.8517, -0.6985, -0.0000, -0.6261, -0.7701, -0.0000, -0.3611, -0.8016,
	-0.0000, -0.0734, -0.8867, -0.0000, 0.1521, -0.8215, -0.0000, 0.3518, -0.8328,
	0.2554, -1.1317, -0.3958, 0.3642, -1.0239, -0.5645, 0.4140, -0.8517, -0.6415,
	0.4472, -1.1317, -0.2310, 0.4602, -0.6261, -0.7132, 0.4624, -1.1317, 0.0000,
	0.4958, 0.1508, -0.7683, 0.5003, -0.3611, -0.7754, 0.5067, 0.3502, -0.7852,
	0.5096, -0.0734, -0.7898, 0.6295, -1.0239, -0.3252, 0.7033, -1.0239, 0.0000,
	0.7309, -0.8517, -0.3775, 0.7588, -0.8517, 0.0000, 0.8161, -0.6261, -0.4216,
	0.8711, 0.3489, -0.4500, 0.8715, -0.3611, -0.4502, 0.9076, 0.1550, -0.4689,
	0.9104, -0.0734, -0.4703, 0.9146, -0.6261, 0.0000, 0.9197, 0.3497, 0.0000,
	0.9228, 0.1525, 0.0000, 0.9482, -0.0734, 0.0000, 0.9659, -0.3611, 0.0000]
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ", what)


func _initialize() -> void:
	_run.call_deferred()


func _height(x: float, z: float) -> float:
	var i := clampi(floori(x + 3.0), 0, 5)
	var j := clampi(floori(z + 4.0), 0, 8)
	var u := x + 3.0 - i
	var v := z + 4.0 - j
	return lerpf(lerpf(GROUND[j * 7 + i], GROUND[j * 7 + i + 1], u), lerpf(GROUND[j * 7 + i + 7], GROUND[j * 7 + i + 8], u), v)


func _solid(shape: Shape3D, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	var piece := CollisionShape3D.new()
	piece.shape = shape
	body.add_child(piece)
	body.transform = at
	root.add_child(body)


## Drops the walker along the stone from many spots; how many times it was left
## hanging, and how many of those it could not get away from.
func _hang(p: Node3D) -> Vector2i:
	var points := PackedVector3Array()
	for i in range(0, ROUND_STONE.size(), 3): points.append(Vector3(ROUND_STONE[i], ROUND_STONE[i + 1], ROUND_STONE[i + 2]))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var at := Vector3(40, 0, 0)
	_solid(hull, Transform3D(Basis(Vector3.UP, .43633), at + Vector3(0, .275, 0)))
	await physics_frame
	var hung := 0
	var kept := 0
	for i in 40:
		p.position = at + Vector3(.4 + (i % 8 - 4) * .01, .3, -1.19 + (i / 8 - 2) * .01)
		p.velocity = Vector3.ZERO
		for q in 40:
			await physics_frame
			p.step(DT, true)
		if p.position.y < -1.0: continue
		hung += 1
		var from := p.position
		_press(true)
		for h in 8:
			p.rotation.y = h * TAU / 8.0
			for q in 30:
				await physics_frame
				p.step(DT, true)
		_press(false)
		await physics_frame
		if from.distance_to(p.position) < .3: kept += 1
	return Vector2i(hung, kept)


func _press(down: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.keycode = KEY_W
	key.pressed = down
	Input.parse_input_event(key)


## Walks towards `to`; how near it came.
func _walk(p: Node3D, from: Vector2, to: Vector2, seconds: float) -> float:
	p.position = Vector3(from.x, _height(from.x, from.y) + .2, from.y)
	p.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
		p.step(DT, true)
	_press(true)
	var near := INF
	for i in int(seconds * 60.0):
		var here := Vector2(p.position.x, p.position.z)
		near = minf(near, here.distance_to(to))
		if near < .3: break
		p.rotation.y = atan2(here.x - to.x, here.y - to.y)
		await physics_frame
		p.step(DT, true)
	_press(false)
	await physics_frame
	return near


func _run() -> void:
	# Eight times the pace; each step is still a sixtieth of a second.
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = 8.0
	var faces := PackedVector3Array()
	for j in 9:
		for i in 6:
			var a := Vector3(i - 3, GROUND[j * 7 + i], j - 4)
			var b := Vector3(i - 2, GROUND[j * 7 + i + 1], j - 4)
			var c := Vector3(i - 2, GROUND[j * 7 + i + 8], j - 3)
			var d := Vector3(i - 3, GROUND[j * 7 + i + 7], j - 3)
			faces.append_array([a, b, c, a, c, d])
	var ground := ConcavePolygonShape3D.new()
	ground.set_faces(faces)
	_solid(ground, Transform3D())
	var stone := BoxShape3D.new()
	stone.size = Vector3(1.11309, 1.116486, 1.019116)
	_solid(stone, Transform3D(Basis(Vector3(.625239, 0, .780434), Vector3(-.0153, .999808, .012257), Vector3(-.780284, -.019604, .625119)), Vector3(1.306568, .318671, -.052809)))
	var wall := BoxShape3D.new()
	wall.size = Vector3(.2, 4, 6)
	_solid(wall, Transform3D(Basis(), Vector3(-2.6, 0, 0)))
	var p := WALKER.new()
	p.wade = .42
	root.add_child(p)
	await physics_frame
	# The stone's corner juts into this way: many starts, a hair apart.
	for k in 12:
		var from := Vector2(-1.4 + k * .08, 3.6)
		var near: float = await _walk(p, from, Vector2(1.4, -2.6), 7.0)
		check(near < .3, "from %s stopped %.2f m short at %s" % [from, near, p.position])
	var near: float = await _walk(p, Vector2(-1.0, 0.0), Vector2(-4.0, 0.0), 3.0)
	check(p.position.x > -2.5 + .3 and near > 1.7, "the wall was passed: %s" % p.position)
	check(absf(p.position.y - _height(p.position.x, p.position.z)) < .06, "lifted at the wall: %s" % p.position)
	# Shut in on every side, however high: back to where it came from.
	near = await _walk(p, Vector2(-1.0, 3.6), Vector2(-1.0, 1.6), 3.0)
	check(near < .3, "did not come to be shut in: %s" % p.position)
	var came: Vector3 = p.position
	var pit := StaticBody3D.new()
	for i in 8:
		var side := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(.5, 4, .3)
		side.shape = box
		side.transform = Transform3D(Basis(Vector3.UP, i * TAU / 8.0), Vector3.ZERO).translated_local(Vector3(0, 0, -.465))
		pit.add_child(side)
	pit.position = came
	root.add_child(pit)
	await physics_frame
	_press(true)
	for i in 90:
		await physics_frame
		p.step(DT, true)
	_press(false)
	check(p.position.distance_to(came) > .6 and p.position.distance_to(came) < 2.5, "still shut in, or put far away: %s from %s" % [p.position, came])
	pit.queue_free()
	await physics_frame
	p.wade = 50.0
	var hung: Vector2i = await _hang(p)
	check(hung.x > 0, "the round stone no longer catches anyone: this case checks nothing")
	check(hung.y == 0, "left hanging at the round stone %d times of %d" % [hung.y, hung.x])
	print("WALKER_WEDGE_TRIAL checks=%d, failures=%d" % [checks, failures])
	quit(1 if failures else 0)
