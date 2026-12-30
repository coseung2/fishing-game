extends CharacterBody3D
var eye := Camera3D.new()
const Torch := preload("res://assets/Torch.gd")
var torch := Torch.new()
var stride := 0.0
var zoom := false
const WIDE := 68.0
const CLOSER := 39.0
## What the closer look is at, or INF: a small float far out is looked at more
## closely than one at the feet, so that its tip reads the same.
var zoom_on := Vector3.INF
## The narrowest view, and the metres across it for each metre a thing is away.
const CLOSEST := 5.0
const ACROSS := 1.7
const CAST_RADIUS := 1.2
const WALK_WATER_LIMIT := -.04
## The eye's height over the feet on foot, and the height it is set to at the
## upper helm (UpperHelm's eye anchor).
const EYE_HEIGHT := 1.59
var eye_height := EYE_HEIGHT
## Crouched with C (or on a seat): places that listen to steps read this.
var low := false
## Hoe work lowers the eye to work_eye (0.80 m) at work_eye_rate (m/s).
## TidalWorms sets these while the hoe is up and clears them on leave/seat;
## the seat and C crouch still take priority over work_eye.
var work_eye := 0.0
var work_eye_rate := 0.0
var _work_was := false
## How deep the place lets the angler wade (m); water drags at the legs.
var wade := .04
## A layer the angler's body meets and the line's rays (layers 1 and 10) do not.
## Queries with the body's own or the default mask still see it.
const BODY_ONLY := 1 << 10
const SUBMERGED_STALL_TIME := .15
## Pushing this long and getting less than WEDGE_LIFT away: perhaps wedged.
const WEDGED_TIME := .15
## In the air it must be longer than a hop hangs at its top.
const HANGING_TIME := .4
const WEDGE_LIFT := .03
const WEDGE_STEP := .12
## The highest edge walked up without a hop (m): a kerb, a stair, a flat stone.
const STEP_UP := .42
## How far onto it the foot is set.
const STEP_ON := .12
const STEP_SEE := .42
var step_up := STEP_UP
## A rail or a wall up to so high is climbed over with the hop, where there is
## something to stand on behind it (or on it), no farther down than FALL (m).
const CLIMB := 1.35
## Out of the water one pulls up onto a quay a little higher than that: who has
## stepped off its edge into the shallows is not shut in there.
const CLIMB_WET := 1.65
const CLIMB_FAR := 1.7
const FALL := 5.0
const CLIMB_TIME := .55
var _climb_from := Vector3.INF
var _climb_to := Vector3.INF
var _climb_top := 0.0
var _climbed := 0.0
var _wedged_for := 0.0
var _wedged_at := Vector3.INF
var _hanging := false
## The last few spots walked over, half a step apart, the newest last.
var _trail: Array[Vector3] = []
var wait_for_keys := false
## On the camp stool: the eye is low and the feet stay put.
var seated := false
@onready var footsteps := preload("res://scripts/audio/SurfaceFootsteps.gd").new()
## Set by the current place; the angler stays within this many metres of its centre.
var bound := 71.0
## The last point with ground beneath the capsule centre, not just a lip.
var _walk_anchor := Vector3.INF
var _water_blocked_for := 0.0

func clear_walk_recovery() -> void:
	_walk_anchor = Vector3.INF
	_climb_from = Vector3.INF
	_climb_to = Vector3.INF
	_water_blocked_for = 0.0

func _controls_down() -> bool:
	for key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_SHIFT]:
		if Input.is_physical_key_pressed(key): return true
	return false

func stop_actions() -> void:
	_water_blocked_for = 0.0
	if is_instance_valid(footsteps): footsteps.hush()
	wait_for_keys = _controls_down()
	zoom = false
	velocity.x = 0.0
	velocity.z = 0.0

func _supported_at(at: Vector3, walking_layers_only := false) -> bool:
	# A capsule can slide partway past a pier edge; check below its center, too.
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP*.16, at - Vector3.UP*.2)
	# A fishing-only line/reef proxy is not a floor the capsule can stand on.
	if walking_layers_only:
		query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.position.y >= minf(0.0, .04 - wade) and hit.normal.y >= cos(floor_max_angle)

func _roofed(lift: float) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.89, global_position+Vector3.UP*(1.77+lift), collision_mask, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Whether the capsule, set a finger's breadth above `at`, is refused every way.
func _shut(at: Vector3) -> bool:
	var there := Transform3D(global_basis, at+Vector3.UP*WEDGE_LIFT)
	for i in 8:
		if not test_move(there, Vector3.FORWARD.rotated(Vector3.UP, i*TAU/8.0)*WEDGE_STEP): return false
	return true


## Touching a stone's corner while standing on the ground, the capsule can be
## refused ways that are open a finger's breadth higher, a hop too. It is then
## carried that little over. A wall is as shut higher up: nothing happens there.
## Caught against a stone in the air, or shut in on every side, any way out will
## do, from as high as a step; failing that, back to where it came walking.
func _unwedge(dir: Vector3, hanging: bool) -> void:
	var shut := _shut(global_position)
	var any := hanging or shut
	for lift: float in ([WEDGE_LIFT, .1, .2, .3, .45] if any else [WEDGE_LIFT]):
		if any and _roofed(lift): break
		var lifted := global_transform.translated(Vector3.UP*lift)
		for turn: float in ([0.0, .6, -.6, 1.1, -1.1, 1.7, -1.7, 2.4, -2.4, PI] if any else [0.0, .6, -.6, 1.1, -1.1]):
			var step := dir.rotated(Vector3.UP, turn)*WEDGE_STEP
			if test_move(lifted, step): continue
			global_position = lifted.origin + step
			return
	if not shut: return
	for i in range(_trail.size()-1, -1, -1):
		if _trail[i].distance_to(global_position)<.3 or _shut(_trail[i]): continue
		global_position = _trail[i]+Vector3.UP*WEDGE_LIFT
		velocity = Vector3.ZERO
		reset_physics_interpolation()
		return

func in_water() -> bool: return global_position.y < -.2


func climb_height() -> float: return CLIMB_WET if in_water() else CLIMB


## Where a climb straight on would set the feet, or INF: then a hop is a hop.
func climb_to(dir: Vector3) -> Vector3:
	var hit := KinematicCollision3D.new()
	if dir.length_squared() < .5 or not test_move(global_transform.translated(Vector3.UP * .05), dir * .45): return Vector3.INF
	var hop := global_transform.translated(Vector3.UP * .70)
	# A hop is enough. Out of the water it may only set the feet on a bank too steep
	# to stand on: that one is climbed. On dry land such a bank keeps its way round.
	var steep := false
	if not test_move(hop, dir * .45):
		steep = in_water() and test_move(hop.translated(dir * .45), Vector3.DOWN * .75, hit) and hit.get_normal().y < cos(floor_max_angle)
		if not steep: return Vector3.INF
	var climb := climb_height()
	if test_move(global_transform, Vector3.UP * (climb + .05)): return Vector3.INF
	var above := global_transform.translated(Vector3.UP * (climb + .05))
	var far := .45
	while far <= CLIMB_FAR:
		if test_move(above, dir * far): return Vector3.INF
		var over := above.translated(dir * far)
		far += .1
		if not test_move(over, Vector3.DOWN * (climb + FALL), hit) or hit.get_normal().y < cos(floor_max_angle): continue
		var there := over.origin + hit.get_travel()
		if Vector2(there.x, there.z).length() > bound: return Vector3.INF
		# A thin rail is no place to stand: there is floor before and behind.
		if steep and there.y < global_position.y + .5: continue # Not a hollow in the bank.
		if _supported_at(there) and _supported_at(there + dir * .14) and _supported_at(there - dir * .14): return there
	return Vector3.INF


func climbing() -> bool: return _climb_to.is_finite()


## Up, over and onto it; a fall behind the wall is left to the ordinary fall.
func _climb(dt: float) -> void:
	_climbed = minf(1.0, _climbed + dt / CLIMB_TIME)
	var over := _climb_top
	var at := _climb_from.lerp(Vector3(_climb_to.x, _climb_from.y, _climb_to.z), smoothstep(.35, 1.0, _climbed))
	at.y = lerpf(_climb_from.y, over, smoothstep(0.0, .5, _climbed))
	global_position = at
	velocity = Vector3.ZERO
	if _climbed < 1.0: return
	_climb_from = Vector3.INF
	_climb_to = Vector3.INF


## The round foot of the capsule stops dead at anything over nine centimetres.
## An edge it walked against is stepped onto instead, if there is room above it
## and a floor on it. `gone` is what the walk itself got done this frame.
func _step_onto(dir: Vector3, wanted: float, gone: Vector3) -> bool:
	if step_up <= 0.0 or wanted < .001: return false
	if (gone * Vector3(1, 0, 1)).dot(dir) > wanted * .5: return false
	var on := dir * maxf(wanted, STEP_ON)
	var hit := KinematicCollision3D.new()
	# Head room first: under a low roof the step is only as high as fits.
	var up := step_up
	if test_move(global_transform, Vector3.UP * up, hit): up = hit.get_travel().y
	if up < .05: return false
	var above := global_transform.translated(Vector3.UP * up)
	if test_move(above, dir * STEP_SEE): return false
	# There is a floor to stand on farther in, not only an edge.
	var inside := above.translated(dir * STEP_SEE)
	if not test_move(inside, Vector3.DOWN * up, hit): return false
	if up - absf(hit.get_travel().y) < .03 or not _supported_at(inside.origin + hit.get_travel()): return false
	var over := above.translated(on)
	if not test_move(over, Vector3.DOWN * up, hit): return false
	var rise := up - absf(hit.get_travel().y)
	if rise < .03 or hit.get_normal().y < cos(floor_max_angle): return false
	global_position = over.origin + hit.get_travel()
	# The eye rises with the leg, not with the stone's edge.
	eye.position.y -= rise
	return true


func _ready():
	collision_mask |= BODY_ONLY
	var col = CollisionShape3D.new()
	col.shape = CapsuleShape3D.new()
	col.shape.radius = .32
	col.shape.height = 1.76
	col.position.y = .89
	add_child(col)
	floor_snap_length = .38
	add_child(eye)
	eye.position.y = 1.59
	eye.rotation.x = -.11
	eye.near = .035
	eye.far = 420
	eye.add_child(torch)
	add_child(footsteps)
func _view() -> float:
	if not zoom: return WIDE
	if not zoom_on.is_finite(): return CLOSER
	var away := maxf(1.0, eye.global_position.distance_to(zoom_on))
	return clampf(rad_to_deg(2.0 * atan(ACROSS * .5 / away)), CLOSEST, CLOSER)

func look(delta: Vector2):
	var k = .0024 if not zoom else .001 * minf(1.0, eye.fov / CLOSER)
	rotate_y(-delta.x*k)
	eye.rotation.x = clampf(eye.rotation.x-delta.y*k,-1.43,1.43)
## The deck carried the angler round the boat's centre: feet, heading and the
## last sure footing all turn with it.
func carried(turn: float) -> void:
	if turn == 0.0: return
	var b := Basis(Vector3.UP, turn)
	global_position = b * global_position
	rotation.y += turn
	if _walk_anchor.is_finite(): _walk_anchor = b * _walk_anchor
func step(dt, can_walk, stance = null, landing_support := false):
	if wait_for_keys and not _controls_down(): wait_for_keys = false
	if seated: can_walk = false
	if climbing():
		_climb(dt)
		return
	var planted := stance is Vector3 and not seated
	var grounded := is_on_floor()
	if can_walk and not planted and grounded and Vector2(position.x,position.z).length()<=bound and _supported_at(global_position):
		_walk_anchor = global_position
	var dir = Vector3.ZERO
	if not wait_for_keys and (can_walk or (planted and grounded)):
		dir = basis * Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).normalized()
		if can_walk and Input.is_key_pressed(KEY_SPACE) and grounded and not wait_for_keys:
			var there := Vector3.INF if planted else climb_to(dir if dir.length_squared() > .5 else -basis.z)
			if there.is_finite():
				_climb_from = global_position
				_climb_to = there
				_climb_top = maxf(global_position.y + climb_height(), there.y) + .05
				_climbed = 0.0
			else: velocity.y = 4.5
	rotate_y((float(Input.is_key_pressed(KEY_LEFT))-float(Input.is_key_pressed(KEY_RIGHT)))*dt*1.9)
	var speed = 1.55 if planted else (5.8 if Input.is_key_pressed(KEY_SHIFT) else 3.1)
	if wade > .04: speed *= lerpf(1.0, .5, smoothstep(.05, wade, -position.y))
	velocity.x = move_toward(velocity.x,dir.x*speed,dt*28)
	velocity.z = move_toward(velocity.z,dir.z*speed,dt*28)
	velocity.y -= dt*14
	var old: Vector3 = position
	var wanted: float = Vector2(velocity.x, velocity.z).length() * dt
	move_and_slide()
	if can_walk and not planted and grounded and dir.length_squared() > .5 and is_on_wall():
		_step_onto(dir, wanted, position - old)
	if can_walk and not planted and dir.length_squared()>.5 and position.distance_to(_wedged_at)<WEDGE_LIFT:
		_wedged_for += dt
		if _hanging==is_on_floor():
			_hanging = not _hanging
			_wedged_for = 0.0
		if _wedged_for>=(HANGING_TIME if _hanging else WEDGED_TIME):
			_wedged_for = 0.0
			_unwedge(dir, _hanging)
	else:
		_wedged_for = 0.0
		_wedged_at = position
		if is_on_floor() and (_trail.is_empty() or _trail[-1].distance_to(position)>.4):
			# Set down elsewhere: what was walked before is no way back.
			if not _trail.is_empty() and _trail[-1].distance_to(position)>3.0: _trail.clear()
			_trail.append(position)
			if _trail.size()>4: _trail.pop_front()
	var limit := minf(WALK_WATER_LIMIT, -wade)
	var below_limit := position.y < limit
	# A few submerged ledges still report a floor. Recover only if the
	# player keeps trying to move at the cutoff and every attempt is rejected.
	var can_recover: bool = can_walk and not planted
	var near_cutoff := old.y < limit+.015
	if can_recover and below_limit and grounded and near_cutoff and dir.length_squared()>.5:
		_water_blocked_for += dt
	else:
		_water_blocked_for = 0.0
	var unsafe := Vector2(position.x,position.z).length()>bound or below_limit
	if planted and (position.x!=old.x or position.z!=old.z):
		var offset := Vector2(position.x-stance.x,position.z-stance.z)
		unsafe = unsafe or offset.length_squared()>CAST_RADIUS*CAST_RADIUS or not _supported_at(global_position, landing_support)
	if unsafe:
		# An airborne fall can leave `old` floating just above the water guard.
		# Returning there every frame strands the angler without floor or jump.
		var stuck := not grounded or _water_blocked_for >= SUBMERGED_STALL_TIME
		if below_limit and can_recover and stuck and _walk_anchor.is_finite() and _supported_at(_walk_anchor):
			global_position = _walk_anchor
			velocity = Vector3.ZERO
			reset_physics_interpolation()
			apply_floor_snap()
			stop_actions()
			return
		position = old
		velocity = Vector3.ZERO
		if planted: apply_floor_snap()
	if footsteps.enabled: footsteps.travel(self, old, dir, grounded, dt)
	if is_on_floor(): stride += position.distance_to(old)*2.7
	low = seated or Input.is_key_pressed(KEY_C) or work_eye > 0.0001 or _work_was
	if seated:
		eye.position.y = lerpf(eye.position.y, 1.14 + sin(stride)*.026, dt*11)
	elif Input.is_key_pressed(KEY_C):
		eye.position.y = lerpf(eye.position.y, 1.12 + sin(stride)*.026, dt*11)
	elif work_eye > 0.0001:
		# The hoe bends the body from standing height to 0.80 m in 0.35 s.
		var rate := work_eye_rate if work_eye_rate > 0.0 else absf(eye_height - work_eye) / .35
		eye.position.y = move_toward(eye.position.y, work_eye, rate * dt)
		_work_was = true
	elif _work_was:
		# Straightening after filling, stepping back or standing from work.
		var rise := (eye_height - .80) / .35
		var stand_y := eye_height + sin(stride)*.026
		eye.position.y = move_toward(eye.position.y, stand_y, maxf(rise, 1.2) * dt)
		if absf(eye.position.y - stand_y) <= .001:
			_work_was = false
	else:
		eye.position.y = lerpf(eye.position.y, eye_height + sin(stride)*.026, dt*11)
	eye.fov = lerpf(eye.fov, _view(), dt*10)
