extends Node
class_name FishingInput

signal cast_charge_started(screen_pos: Vector2)
signal cast_released(screen_pos: Vector2)
signal hook_requested()
signal reel_changed(pressed: bool)
signal rod_lift_changed(pressed: bool)
signal drag_changed(delta: int)
signal aim_changed(screen_pos: Vector2, relative: Vector2)
signal float_depth_changed(delta_m: float)
signal landing_requested()

const VIEW_FISHERY := 0

const PHASE_NONE := 0
const PHASE_AIMING := 1
const PHASE_CASTING := 2
const PHASE_WAITING := 3
const PHASE_HOOK := 4
const PHASE_FIGHT := 5
const PHASE_LANDING := 6

const FLOAT_DEPTH_STEP := 0.5

var _cast_charging := false
var _reeling := false
var _rod_lifting := false


func reset_gestures() -> void:
	_cast_charging = false
	_reeling = false
	_rod_lifting = false
	reel_changed.emit(false)
	rod_lift_changed.emit(false)


func process_input(event: InputEvent, phase: int, view_mode: int, field_accepts_mouse: bool = true) -> bool:
	if event is InputEventMouseMotion:
		return _process_mouse_motion(event as InputEventMouseMotion, view_mode, field_accepts_mouse)
	if event is InputEventMouseButton:
		return _process_mouse_button(event as InputEventMouseButton, phase, view_mode, field_accepts_mouse)
	if event is InputEventKey:
		return _process_key(event as InputEventKey)
	return false


func _process_mouse_motion(event: InputEventMouseMotion, view_mode: int, field_accepts_mouse: bool) -> bool:
	if not _accepts_fishing_mouse(view_mode, field_accepts_mouse):
		return false
	if event.relative == Vector2.ZERO:
		return false
	aim_changed.emit(event.position, event.relative)
	return true


func _process_mouse_button(event: InputEventMouseButton, phase: int, view_mode: int, field_accepts_mouse: bool) -> bool:
	if not _accepts_fishing_mouse(view_mode, field_accepts_mouse):
		return false

	match event.button_index:
		MOUSE_BUTTON_LEFT:
			return _process_left_button(event, phase)
		MOUSE_BUTTON_RIGHT:
			return _process_rod_lift_button(event, phase)
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed:
				drag_changed.emit(1)
				return true
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				drag_changed.emit(-1)
				return true

	return false


func _process_left_button(event: InputEventMouseButton, phase: int) -> bool:
	if event.pressed:
		if phase == PHASE_NONE:
			_cast_charging = true
			cast_charge_started.emit(event.position)
			return true
		if phase == PHASE_WAITING or phase == PHASE_HOOK or phase == PHASE_FIGHT:
			if phase == PHASE_WAITING or phase == PHASE_HOOK:
				hook_requested.emit()
				return true
			return set_reel_pressed(true)
		if phase == PHASE_LANDING:
			landing_requested.emit()
			return true
	elif _cast_charging:
		_cast_charging = false
		cast_released.emit(event.position)
		return true
	elif phase == PHASE_FIGHT:
		return set_reel_pressed(false)

	return false


func _process_rod_lift_button(event: InputEventMouseButton, phase: int) -> bool:
	if phase != PHASE_FIGHT:
		return false
	if _rod_lifting == event.pressed:
		return false
	_rod_lifting = event.pressed
	rod_lift_changed.emit(event.pressed)
	return true


func _process_key(event: InputEventKey) -> bool:
	if not event.pressed or event.echo:
		return false
	if event.keycode != KEY_C:
		return false
	float_depth_changed.emit(-FLOAT_DEPTH_STEP if event.shift_pressed else FLOAT_DEPTH_STEP)
	return true


func set_reel_pressed(pressed: bool) -> bool:
	if _reeling == pressed:
		return false
	_reeling = pressed
	reel_changed.emit(pressed)
	return true


func _accepts_fishing_mouse(view_mode: int, field_accepts_mouse: bool) -> bool:
	return field_accepts_mouse and view_mode == VIEW_FISHERY
