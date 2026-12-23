extends Node3D
## Both hands on the rod. The right one holds the grip with the reel's stem
## between its middle and ring fingers and never leaves it; the left one turns
## the crank by its knob.
const Hand := preload('res://assets/AnglerHand.gd')
const GRIP_RADIUS := .0172
## Where the grip lies in the right hand, and where on the rod that is.
const HELD := Vector3(-.0315, .030, -.070)
const GRIP_AT := -.214
## The shoulders, in the eye's space. The right one turns back with the body
## as the arm is drawn over it, and forward again behind the throw.
const SHOULDER_RIGHT := Vector3(.215, -.245, .02)
const SHOULDER_BACK := Vector3(.225, -.225, .08)
const SHOULDER_OUT := Vector3(.150, -.215, -.13)
const SHOULDER_LEFT := Vector3(-.200, -.270, -.05)
## Which way each elbow points: beside the ribs at rest, up and ahead when the
## hand is behind the shoulder.
const ELBOW_DOWN := Vector3(1.05, -1.0, .15)
const ELBOW_AHEAD := Vector3(-.12, -.30, -1.0)
## Where the left hand waits, out of the way of a cast.
const LEFT_AWAY := Vector3(-.17, -.62, -.30)
var right: Hand
var left: Hand
var _reel
var _pinch := Transform3D.IDENTITY

func setup(rod: Node3D, reel) -> void:
	_reel = reel
	right = Hand.new()
	right.name = 'CastingHand'
	rod.add_child(right)
	right.setup('r')
	# Across the palm on a slant: the knuckles look down the rod and below it.
	var slant := deg_to_rad(22.0)
	var frame := Basis(Vector3.RIGHT, Vector3(0, cos(slant), -sin(slant)), Vector3(0, sin(slant), cos(slant)))
	frame = Basis(Vector3.BACK, deg_to_rad(24.0)) * frame
	right.transform = Transform3D(frame, Vector3(0, 0, GRIP_AT) - frame * HELD)
	var along := frame.inverse() * Vector3.FORWARD
	right.grip(HELD, along, GRIP_RADIUS, Hand.FINGERS, {'Index': .10, 'Middle': .07, 'Ring': -.10, 'Little': -.10})
	right.oppose(HELD, along, GRIP_RADIUS, .10)
	left = Hand.new()
	left.name = 'WindingHand'
	rod.add_child(left)
	left.setup('l')
	var fingers := Vector3(.42, -.10, -.90).normalized()
	var palm := Vector3(.80, -.45, .30)
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var turn := Basis(palm, (-fingers).cross(palm), -fingers)
	var knob_in := Vector3(.036, .050, -.092)
	_pinch = Transform3D(turn, -(turn * knob_in))
	var spin := turn.inverse() * Vector3.RIGHT
	left.grip(knob_in, spin, .0115, ['Index', 'Middle'])
	left.grip(knob_in, spin, .0115, ['Ring', 'Little'], {}, {'Ring': .62, 'Little': .55})
	left.oppose(knob_in, spin, .0115)

func knob() -> Vector3:
	return _reel.transform * (_reel.crank.transform * Vector3(-.088, -.042, .037))

## The left hand leaves the crank for a place in the world: a net's grip, or a
## fish hanging on the line.
func reach(to: Vector3, amount: float) -> void:
	var rod: Node3D = right.get_parent()
	var eye: Transform3D = rod.transform.affine_inverse()
	var at := rod.to_local(to)
	var from := eye * SHOULDER_LEFT
	var ahead := (at - from).normalized()
	var palm := (eye.basis * Vector3(.9, -.1, -.1))
	palm = (palm - ahead * palm.dot(ahead)).normalized()
	var turn := Basis(palm, (-ahead).cross(palm), -ahead).orthonormalized()
	var there := Transform3D(turn, at - ahead * .09)
	left.transform = left.transform.orthonormalized().interpolate_with(there, amount)
	left.visible = true
	left.reach_from(from, eye.basis * Vector3(-.75, -1.0, .1))

func preview() -> void:
	pose(0.0, 0.0, 1.0, 0.0)

## `back` is how far the arm is drawn behind the shoulder and `out` how far it
## is thrown forward; `on_crank` whether the left hand holds the knob (1) or
## hangs clear of the cast (0).
func pose(back: float, out: float, on_crank: float, turns: float) -> void:
	var eye: Transform3D = right.get_parent().transform.affine_inverse()
	right.reach_from(eye * SHOULDER_RIGHT.lerp(SHOULDER_BACK, back).lerp(SHOULDER_OUT, out),
		eye.basis * ELBOW_DOWN.lerp(ELBOW_AHEAD, smoothstep(.15, .85, back)))
	# The hand carries the knob round; the wrist gives a little each turn.
	var a := turns * TAU
	var wrist := Basis(Vector3.RIGHT, .13 * sin(a)) * Basis(Vector3.UP, .10 * cos(a))
	var held := Transform3D(wrist, knob()) * _pinch
	if on_crank < 1.0:
		var ease_in := smoothstep(0.0, 1.0, on_crank)
		var away := eye * Transform3D(Basis(Vector3.RIGHT, -.7), LEFT_AWAY)
		held = away.interpolate_with(held.orthonormalized(), ease_in)
	left.transform = held
	left.visible = on_crank > .02
	left.reach_from(eye * SHOULDER_LEFT, eye.basis * Vector3(-.75, -1.0, .1))
