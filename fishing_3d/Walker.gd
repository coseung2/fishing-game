extends CharacterBody3D
var eye := Camera3D.new()
var lamp := SpotLight3D.new()
var stride := 0.0
var zoom := false
var turn := 0.0
func _ready():
	var col = CollisionShape3D.new()
	col.shape = CapsuleShape3D.new()
	col.shape.radius = .32
	col.shape.height = 1.70
	col.position.y = .85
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
func look(e):
	var k = .001 if zoom else .0024
	rotate_y(-e.relative.x*k)
	eye.rotation.x = clampf(eye.rotation.x-e.relative.y*k,-1.43,1.43)
	turn = 0
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not (OS.has_feature("web") and JavaScriptBridge.eval("!!document.pointerLockElement")):
		turn = 1 if e.position.x < 12 else (-1 if e.position.x > get_viewport().get_visible_rect().size.x-12 else 0)
func step(dt, free_walk):
	var dir = Vector3.ZERO
	dir = basis * Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).normalized()
	if free_walk and Input.is_key_pressed(KEY_SPACE) and is_on_floor(): velocity.y = 4.5
	rotate_y((turn+float(Input.is_key_pressed(KEY_LEFT))-float(Input.is_key_pressed(KEY_RIGHT)))*dt*1.9)
	var speed = (5.8 if Input.is_key_pressed(KEY_SHIFT) else 3.1) if free_walk else 2.25
	velocity.x = move_toward(velocity.x,dir.x*speed,dt*28)
	velocity.z = move_toward(velocity.z,dir.z*speed,dt*28)
	velocity.y -= dt*14
	var old = position
	move_and_slide()
	if Vector2(position.x,position.z).length()>71 or position.y < -.04:
		position = old
		velocity = Vector3.ZERO
	if is_on_floor(): stride += position.distance_to(old)*2.7
	eye.position.y = lerpf(eye.position.y,(1.12 if Input.is_key_pressed(KEY_C) else 1.59)+sin(stride)*.026,dt*11)
	eye.fov = lerpf(eye.fov,39 if zoom else 68,dt*10)
