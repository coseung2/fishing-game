extends RefCounted
## The part of a fish that says it is alive: jaw, gill covers, barbels, and the
## fits it throws. Only models built with a "jaw" in their spec have the bones
## (tools/fish/build_fish.py); for any other fish of() answers null.
##
## Everything here is laid over the swimming cycle once a frame. It draws no
## random numbers, so what bites next never depends on what is on screen.

## rate: breaths, radians a second. gape: how far the mouth hangs open anyway.
## jaw, gill: how far a breath opens each. fit: the bend of the body in one.
const TEMPERS := {
	&"calm": {"rate": 2.5, "gape": .015, "jaw": .10, "gill": .11, "fit": 0.0, "every": 9.0},
	&"fight": {"rate": 6.5, "gape": .15, "jaw": .10, "gill": .17, "fit": .16, "every": 1.7},
	&"held": {"rate": 3.6, "gape": .05, "jaw": .30, "gill": .20, "fit": .34, "every": 3.4},
}
const FIT_S := .85
const SETTLE := 5.0

var temper := &"calm"
var _skeleton: Skeleton3D
var _jaw := {}
var _wide := 1.0 # A small mouth parts; only a big one gapes.
var _gills: Array[Dictionary] = []
var _barbels: Array[Dictionary] = []
var _spine: Array[Dictionary] = []
var _breath := 0.0
var _age := 0.0
var _since := 0.0
var _now := {}


static func of(skeleton: Skeleton3D, phase := 0.0) -> RefCounted:
	if skeleton == null or skeleton.find_bone("jaw") < 0:
		return null
	var face = load("res://scripts/fishing/FishFace.gd").new()
	face._take(skeleton, phase)
	return face


func _take(skeleton: Skeleton3D, phase: float) -> void:
	_skeleton = skeleton
	_breath = phase * TAU
	_age = phase * 7.0
	_now = TEMPERS[temper].duplicate()
	_jaw = _bone("jaw", Vector3.FORWARD)
	var hinge := skeleton.get_bone_global_rest(skeleton.find_bone("jaw")).origin
	_wide = clampf((.5 - hinge.x) / .08, .5, 1.0)
	_gills = [_bone("gill_L", Vector3.DOWN), _bone("gill_R", Vector3.UP)]
	for i in 7:
		_spine.append(_bone("spine%d" % i, Vector3.UP))
	for bone in skeleton.get_bone_count():
		var tag := skeleton.get_bone_name(bone)
		if tag.begins_with("barbel"):
			var hung := _bone(tag, Vector3.UP)
			hung["across"] = _axis(bone, Vector3.FORWARD)
			hung["tip"] = tag.ends_with("_b")
			hung["late"] = float(tag.unicode_at(6)) * 1.7 + (.9 if "_L" in tag else 0.0)
			_barbels.append(hung)


func _axis(bone: int, world: Vector3) -> Vector3:
	return (_skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse() * world).normalized()


func _bone(tag: String, world: Vector3) -> Dictionary:
	var bone := _skeleton.find_bone(tag)
	return {"bone": bone, "axis": _axis(bone, world),
		"rest": _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()}


func feel(next: StringName) -> void:
	if next == temper or not TEMPERS.has(next): return
	temper = next
	_since = 0.0


## The jaw and the covers take turns: water goes in at the mouth, out at the gill.
func breath() -> Vector2:
	return Vector2(pow(maxf(0.0, sin(_breath)), 1.4), pow(maxf(0.0, sin(_breath - 1.25)), 1.4))


## How hard it throws itself about just now. A fish in the hand tires.
func fit() -> float:
	var into := fposmod(_since, float(TEMPERS[temper].every))
	if into >= FIT_S: return 0.0
	var tired := 1.0 if temper != &"held" else maxf(.25, 1.0 - _since / 16.0)
	return sin(PI * into / FIT_S) * tired


func gape() -> float:
	return float(_now.gape) + float(_now.jaw) * breath().x


func live(dt: float) -> void:
	_age += dt
	_since += dt
	for key: String in _now:
		_now[key] = lerpf(float(_now[key]), float(TEMPERS[temper][key]), 1.0 - exp(-dt * SETTLE))
	_breath = fposmod(_breath + dt * float(_now.rate), TAU)


## After the swimming cycle has set its joints for this frame.
func lay() -> void:
	var taken := breath()
	var thrown := fit() * float(_now.fit)
	_swing(_jaw, (gape() + thrown * .45) * _wide)
	for cover in _gills:
		_swing(cover, float(_now.gill) * taken.y + thrown * .35)
	for hung in _barbels:
		var swing := .10 * sin(_age * 1.9 + float(hung.late)) + thrown * .8 * sin(_age * 21.0 + float(hung.late))
		var drift := .07 * sin(_age * 1.3 + float(hung.late) * 2.0)
		if hung.tip:
			swing *= 1.7
			drift *= 1.9
		_skeleton.set_bone_pose_rotation(hung.bone, hung.rest
			* Quaternion(hung.axis, swing) * Quaternion(hung.across, drift))
	if thrown > 0.0:
		for i in _spine.size():
			var joint: Dictionary = _spine[i]
			_skeleton.set_bone_pose_rotation(joint.bone, _skeleton.get_bone_pose_rotation(joint.bone)
				* Quaternion(joint.axis, thrown * sin(_age * 19.0 - i * .55)))


func _swing(part: Dictionary, angle: float) -> void:
	_skeleton.set_bone_pose_rotation(part.bone, part.rest * Quaternion(part.axis, angle))
