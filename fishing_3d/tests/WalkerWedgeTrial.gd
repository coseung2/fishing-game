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
	for k in 24:
		var from := Vector2(-1.4 + k * .04, 3.6)
		var near: float = await _walk(p, from, Vector2(1.4, -2.6), 7.0)
		check(near < .3, "from %s stopped %.2f m short at %s" % [from, near, p.position])
	var near: float = await _walk(p, Vector2(-1.0, 0.0), Vector2(-4.0, 0.0), 3.0)
	check(p.position.x > -2.5 + .3 and near > 1.7, "the wall was passed: %s" % p.position)
	check(absf(p.position.y - _height(p.position.x, p.position.z)) < .06, "lifted at the wall: %s" % p.position)
	print("WALKER_WEDGE_TRIAL checks=%d, failures=%d" % [checks, failures])
	quit(1 if failures else 0)
