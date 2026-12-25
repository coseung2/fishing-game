extends CharacterBody3D
var eye := Camera3D.new()
const Torch := preload("res://assets/Torch.gd")
var torch := Torch.new()
var stride := 0.0
var zoom := false
const CAST_RADIUS := 1.2
const WALK_WATER_LIMIT := -.04
## The eye's height over the feet on foot, and the height it is set to at the
## upper helm (UpperHelm's eye anchor).
const EYE_HEIGHT := 1.59
var eye_height := EYE_HEIGHT
## Crouched with C (or on a seat): places that listen to steps read this.
var low := false
## How deep the place lets the angler wade (m); water drags at the legs.
var wade := .04
const SUBMERGED_STALL_TIME := .15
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

func _supported_at(at: Vector3) -> bool:
	# A capsule can slide partway past a pier edge; check below its center, too.
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP*.16, at - Vector3.UP*.2)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.position.y >= minf(0.0, .04 - wade) and hit.normal.y >= cos(floor_max_angle)

func _ready():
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
func look(delta: Vector2):
	var k = .001 if zoom else .0024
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
func step(dt, can_walk, stance = null):
	if wait_for_keys and not _controls_down(): wait_for_keys = false
	if seated: can_walk = false
	var planted := stance is Vector3 and not seated
	var grounded := is_on_floor()
	if can_walk and not planted and grounded and Vector2(position.x,position.z).length()<=bound and _supported_at(global_position):
		_walk_anchor = global_position
	var dir = Vector3.ZERO
	if not wait_for_keys and (can_walk or (planted and grounded)):
		dir = basis * Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).normalized()
		if can_walk and Input.is_key_pressed(KEY_SPACE) and grounded: velocity.y = 4.5
	rotate_y((float(Input.is_key_pressed(KEY_LEFT))-float(Input.is_key_pressed(KEY_RIGHT)))*dt*1.9)
	var speed = 1.55 if planted else (5.8 if Input.is_key_pressed(KEY_SHIFT) else 3.1)
	if wade > .04: speed *= lerpf(1.0, .5, smoothstep(.05, wade, -position.y))
	velocity.x = move_toward(velocity.x,dir.x*speed,dt*28)
	velocity.z = move_toward(velocity.z,dir.z*speed,dt*28)
	velocity.y -= dt*14
	var old: Vector3 = position
	move_and_slide()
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
		unsafe = unsafe or offset.length_squared()>CAST_RADIUS*CAST_RADIUS or not _supported_at(global_position)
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
	low = seated or Input.is_key_pressed(KEY_C)
	eye.position.y = lerpf(eye.position.y,(1.14 if seated else (1.12 if Input.is_key_pressed(KEY_C) else eye_height))+sin(stride)*.026,dt*11)
	eye.fov = lerpf(eye.fov,39 if zoom else 68,dt*10)
