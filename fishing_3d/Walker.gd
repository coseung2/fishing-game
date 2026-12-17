extends CharacterBody3D
var eye := Camera3D.new()
var lamp := SpotLight3D.new()
var stride := 0.0
var zoom := false
const CAST_RADIUS := 1.2
var wait_for_keys := false
@onready var footsteps := preload("res://scripts/audio/SurfaceFootsteps.gd").new()
## Set by the current place; the angler stays within this many metres of its centre.
var bound := 71.0

func _controls_down() -> bool:
	for key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_SHIFT]:
		if Input.is_physical_key_pressed(key): return true
	return false

func stop_actions() -> void:
	if is_instance_valid(footsteps): footsteps.hush()
	wait_for_keys = _controls_down()
	zoom = false
	velocity.x = 0.0
	velocity.z = 0.0

func _supported() -> bool:
	# A capsule can slide partway past a pier edge; check below its center, too.
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP*.16, global_position - Vector3.UP*.2)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.position.y >= 0.0 and hit.normal.y >= cos(floor_max_angle)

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
	eye.add_child(lamp)
	lamp.light_color = Color('ffdfa2')
	lamp.light_energy = 5
	lamp.spot_range = 24
	lamp.spot_angle = 23
	lamp.hide()
	add_child(footsteps)
func look(delta: Vector2):
	var k = .001 if zoom else .0024
	rotate_y(-delta.x*k)
	eye.rotation.x = clampf(eye.rotation.x-delta.y*k,-1.43,1.43)
func step(dt, can_walk, stance = null):
	if wait_for_keys and not _controls_down(): wait_for_keys = false
	var planted := stance is Vector3
	var grounded := is_on_floor()
	var dir = Vector3.ZERO
	if not wait_for_keys and (can_walk or (planted and grounded)):
		dir = basis * Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).normalized()
		if can_walk and Input.is_key_pressed(KEY_SPACE) and grounded: velocity.y = 4.5
	rotate_y((float(Input.is_key_pressed(KEY_LEFT))-float(Input.is_key_pressed(KEY_RIGHT)))*dt*1.9)
	var speed = 1.55 if planted else (5.8 if Input.is_key_pressed(KEY_SHIFT) else 3.1)
	velocity.x = move_toward(velocity.x,dir.x*speed,dt*28)
	velocity.z = move_toward(velocity.z,dir.z*speed,dt*28)
	velocity.y -= dt*14
	var old = position
	move_and_slide()
	var unsafe := Vector2(position.x,position.z).length()>bound or position.y < -.04
	if planted and (position.x!=old.x or position.z!=old.z):
		var offset := Vector2(position.x-stance.x,position.z-stance.z)
		unsafe = unsafe or offset.length_squared()>CAST_RADIUS*CAST_RADIUS or not _supported()
	if unsafe:
		position = old
		velocity = Vector3.ZERO
		if planted: apply_floor_snap()
	if footsteps.enabled: footsteps.travel(self, old, dir, grounded, dt)
	if is_on_floor(): stride += position.distance_to(old)*2.7
	eye.position.y = lerpf(eye.position.y,(1.12 if Input.is_key_pressed(KEY_C) else 1.59)+sin(stride)*.026,dt*11)
	eye.fov = lerpf(eye.fov,39 if zoom else 68,dt*10)
