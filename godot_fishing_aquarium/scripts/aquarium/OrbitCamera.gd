class_name OrbitCamera
extends Node3D
##
# OrbitCamera — 마우스 우클릭+드래그로 카메라 궤도 회전, 휠로 줌.
# AquariumViewer3D의 자식으로 부착. 자체 Camera3D를 만들어 view에 attach.
# Editor에서 카메라 미리보기로도 사용 가능.
##

const MIN_DIST := 1.5
const MAX_DIST := 25.0
const PITCH_MIN := -89.0
const PITCH_MAX := 89.0
const YAW_SENS := 0.25
const PITCH_SENS := 0.25
const ZOOM_STEP := 0.5
const DEFAULT_DIST := 8.0
const DEFAULT_PITCH := -15.0
const DEFAULT_YAW := 0.0
const SMOOTH := 8.0

var camera: Camera3D = null
var target: Vector3 = Vector3.ZERO
var _yaw_deg: float = DEFAULT_YAW
var _pitch_deg: float = DEFAULT_PITCH
var _distance: float = DEFAULT_DIST
var _target_yaw: float = DEFAULT_YAW
var _target_pitch: float = DEFAULT_PITCH
var _target_dist: float = DEFAULT_DIST
var _enabled: bool = true

var _dragging: bool = false


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "OrbitCamera3D"
	camera.fov = 60.0
	camera.current = true
	add_child(camera)
	_apply()


func set_target(p: Vector3) -> void:
	target = p
	_apply()


func set_enabled(v: bool) -> void:
	_enabled = v
	# 비활성화돼도 카메라 자체는 남겨둠 (UI는 별도 처리)


func _unhandled_input(event: InputEvent) -> void:
	if not _enabled:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_dist = clampf(_target_dist - ZOOM_STEP, MIN_DIST, MAX_DIST)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_dist = clampf(_target_dist + ZOOM_STEP, MIN_DIST, MAX_DIST)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event
		_target_yaw -= mm.relative.x * YAW_SENS
		_target_pitch = clampf(_target_pitch - mm.relative.y * PITCH_SENS, PITCH_MIN, PITCH_MAX)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_equal_approx(_yaw_deg, _target_yaw) \
			or not is_equal_approx(_pitch_deg, _target_pitch) \
			or not is_equal_approx(_distance, _target_dist):
		_yaw_deg = lerpf(_yaw_deg, _target_yaw, clampf(SMOOTH * delta, 0.0, 1.0))
		_pitch_deg = lerpf(_pitch_deg, _target_pitch, clampf(SMOOTH * delta, 0.0, 1.0))
		_distance = lerpf(_distance, _target_dist, clampf(SMOOTH * delta, 0.0, 1.0))
		_apply()


func _apply() -> void:
	var yaw_rad := deg_to_rad(_yaw_deg)
	var pitch_rad := deg_to_rad(_pitch_deg)
	var offset := Vector3(
		_distance * cos(pitch_rad) * sin(yaw_rad),
		-_distance * sin(pitch_rad),
		_distance * cos(pitch_rad) * cos(yaw_rad)
	)
	if camera:
		camera.global_position = target + offset
		camera.look_at(target, Vector3.UP)
