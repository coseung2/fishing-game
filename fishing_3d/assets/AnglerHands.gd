extends Node3D
## Both hands on the rod. The right one holds the grip with the reel's stem
## between its middle and ring fingers and never leaves it; the left one turns
## the crank by its knob.
const Hand := preload('res://assets/AnglerHand.gd')
const GRIP_RADIUS := .0172
## 견지대 손잡이(지름 15 mm): 손잡이가 손바닥을 가로질러 새끼손가락 쪽으로 빠지고,
## 검지는 앞으로 뻗어 얹으며, 중지·약지·새끼손가락이 감는다. 손 좌표 기준.
const GYEONJI_AXIS := Vector3(0.0, 0.62, -0.78)
const GYEONJI_CENTRE := Vector3(-0.014, -0.020, -0.050)
## 손가락을 살짝 더 조여 실제 반지름 7.5 mm 바깥에 손끝이 닿게 하는 닫힘 반경.
const GYEONJI_CLOSE := 0.0058
## 손잡이 축 둘레 손 회전: 엄지를 손잡이 위에 두고 검지를 스풀 곁에 얹은 채
## 손등과 손가락 마디가 화면에 보이고, 팔뚝이 손 오른쪽 아래로 이어지는 각.
const GYEONJI_ROLL := 1.5707963267948966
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
	_right_spin = right.transform
	_grip_along = frame.inverse() * Vector3.FORWARD
	pose_spinning()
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

## The right hand closing round a handle of another thickness (m). The finger
## joints close until they touch it, so a 15 mm gyeonji grip is held, not just
## rested against by fingers shaped for the spinning rod's cork.
var _grip_along := Vector3.FORWARD
var _right_spin := Transform3D.IDENTITY
var _holding_gyeonji := false
func grip_right(radius: float) -> void:
	right.grip(HELD, _grip_along, radius, Hand.FINGERS, {'Index': .10, 'Middle': .07, 'Ring': -.10, 'Little': -.10})
	right.oppose(HELD, _grip_along, radius, .10)

## Spinning rod's cork grip (reel stem between middle and ring fingers).
func pose_spinning() -> void:
	_holding_gyeonji = false
	right.transform = _right_spin
	right.open()
	grip_right(GRIP_RADIUS)

## Gyeonji rod's 15 mm handle: across the palm toward the little finger, middle,
## ring and little fingers closed round it, the index extending forward on top.
func pose_gyeonji(roll := GYEONJI_ROLL) -> void:
	_holding_gyeonji = true
	var axis := GYEONJI_AXIS.normalized()
	var spin_b := _right_spin.basis.orthonormalized()
	# Roll the hand about its own X so the parent rod axis (-Z) runs along the
	# palm-crossing GYEONJI_AXIS; then an optional twist round the handle.
	var signed := atan2(_grip_along.cross(axis).dot(Vector3.RIGHT), _grip_along.dot(axis))
	var b := spin_b * Basis(Vector3.RIGHT, -signed)
	if is_finite(roll):
		b = b * Basis(axis, roll)
	right.transform = Transform3D(b, Vector3(0, 0, GRIP_AT) - b * GYEONJI_CENTRE)
	right.open()
	right.grip(GYEONJI_CENTRE, axis, GYEONJI_CLOSE, ["Middle", "Ring", "Little"], {"Middle": .07, "Ring": -.10, "Little": -.10})
	right.oppose(GYEONJI_CENTRE, axis, GYEONJI_CLOSE, .10)
	right.bend("Index_Proximal", .15, .10)
	right.bend("Index_Intermediate", .12)
	right.bend("Index_Distal", .08)

## Tidal flat hoe's 3 cm wooden handle: all four fingers and the thumb close
## around the measured radius, not the 15 mm gyeonji grip.
func pose_worm_hoe(radius: float, roll := GYEONJI_ROLL) -> void:
	_holding_gyeonji = true
	var axis := GYEONJI_AXIS.normalized()
	var spin_b := _right_spin.basis.orthonormalized()
	var signed := atan2(_grip_along.cross(axis).dot(Vector3.RIGHT), _grip_along.dot(axis))
	var b := spin_b * Basis(Vector3.RIGHT, -signed)
	if is_finite(roll):
		b = b * Basis(axis, roll)
	right.transform = Transform3D(b, Vector3(0, 0, GRIP_AT) - b * GYEONJI_CENTRE)
	right.open()
	var r := clampf(radius, .006, .022)
	right.grip(GYEONJI_CENTRE, axis, r, Hand.FINGERS, {"Index": .04, "Middle": .02, "Ring": -.04, "Little": -.07})
	right.oppose(GYEONJI_CENTRE, axis, r, .08)

## The left hand leaves the crank and closes round something in the world: a
## net's grip or a fish. `axis` runs through the fist, out at the thumb.
const FIST := Vector3(.0315, .030, -.070)
func reach(to: Vector3, amount: float, axis := Vector3.UP, thick := .019) -> void:
	var rod: Node3D = right.get_parent()
	var eye: Transform3D = rod.transform.affine_inverse()
	var at := rod.to_local(to)
	var from := eye * SHOULDER_LEFT
	var thumb := (rod.global_basis.inverse() * axis).normalized()
	# Fingers lead away from the shoulder, square to what they close on.
	var ahead := (at - from).normalized() + eye.basis * Vector3(.55, 0, 0)
	ahead = (ahead - thumb * ahead.dot(thumb)).normalized()
	var turn := Basis(ahead.cross(thumb), thumb, -ahead).orthonormalized()
	_close(thick)
	var there := Transform3D(turn, at - turn * FIST)
	left.transform = left.transform.orthonormalized().interpolate_with(there, amount)
	left.visible = true
	left.reach_from(from, eye.basis * Vector3(-.75, -1.0, .1))
	_mix(amount)


## The fingers' two holds, on the crank's knob and round a bar this thick,
## worked out once each.
var _on_knob: Array[Quaternion] = []
var _in_fist: Array[Quaternion] = []
var _fist := 0.0
var _mixed := 0.0

func _pose_of(hand: Hand) -> Array[Quaternion]:
	var all: Array[Quaternion] = []
	for i in hand.skeleton.get_bone_count(): all.append(hand.skeleton.get_bone_pose_rotation(i))
	return all


func _close(thick: float) -> void:
	if absf(_fist - thick) < .003: return
	if _on_knob.is_empty(): _on_knob = _pose_of(left)
	_fist = thick
	left.open()
	left.grip(FIST, Vector3.UP, thick)
	left.oppose(FIST, Vector3.UP, thick)
	_in_fist = _pose_of(left)


func _mix(amount: float) -> void:
	_mixed = amount
	var to := smoothstep(.1, .8, amount)
	for i in _on_knob.size(): left.skeleton.set_bone_pose_rotation(i, _on_knob[i].slerp(_in_fist[i], to))


## Back on the crank.
func let_go() -> void:
	if _mixed > 0.0 and not _on_knob.is_empty(): _mix(0.0)

func preview() -> void:
	pose(0.0, 0.0, 1.0, 0.0)

## `back` is how far the arm is drawn behind the shoulder and `out` how far it
## is thrown forward; `on_crank` whether the left hand holds the knob (1) or
## hangs clear of the cast (0).
func pose(back: float, out: float, on_crank: float, turns: float) -> void:
	var eye: Transform3D = right.get_parent().transform.affine_inverse()
	if _holding_gyeonji:
		# 견지: 팔꿈치를 옆구리·화면 오른쪽 아래에 두고 팔뚝을 손등(+Z) 방향과
		# 거의 한 줄로 맞춘다. 손목 굽힘은 15도 안팎.
		var wrist_r: Vector3 = right.transform * Hand.WRIST
		var back_r: Vector3 = right.transform.basis.z.normalized()
		var span: float = (Hand.FOREARM + Hand.UPPER_ARM) * .97
		right.reach_from(wrist_r + back_r * span, eye.basis * Vector3(.2, -.6, .4))
	else:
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
