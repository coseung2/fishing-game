extends RefCounted
## Coordinates trusted gestures and Godot input. Play captures the mouse;
## an emulated (touch) pointer drags to look instead.
const DRAG_DISTANCE_SQ := 64.0
const CAPTURE_SETTLE_MS := 100
enum Release { IGNORE, FISH, DRAG }

var mode := "idle"
var down := false
var dragging := false
var _start := Vector2.ZERO
var _device := 0
var uses_drag := false
var _look_after := 0


func setup() -> void:
	pass


func begin(_capture_click: bool) -> void:
	reset_gesture()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_observe("locked")


func stop() -> void:
	reset_gesture()
	mode = "idle"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func poll() -> bool:
	return mode != "lost"


func _observe(next_mode: String) -> void:
	if next_mode == "locked" and mode != next_mode:
		# Ignore queued mouse motion and the OS cursor warp on capture.
		_look_after = Time.get_ticks_msec() + CAPTURE_SETTLE_MS
	mode = next_mode


func reset_gesture() -> void:
	down = false
	dragging = false


func press(device: int, position: Vector2) -> bool:
	if down or mode in ["idle", "pending", "lost"]:
		return false
	down = true
	dragging = false
	_device = device
	_start = position
	uses_drag = mode != "locked" or device == InputEvent.DEVICE_ID_EMULATION
	return true


func release(device: int, position: Vector2) -> Release:
	if not down or device != _device:
		return Release.IGNORE
	var was_drag := dragging or (uses_drag and position.distance_squared_to(_start) >= DRAG_DISTANCE_SQ)
	reset_gesture()
	return Release.DRAG if was_drag else Release.FISH


func motion(device: int, position: Vector2, delta: Vector2) -> Vector2:
	if mode == "locked" and device != InputEvent.DEVICE_ID_EMULATION and (not down or not uses_drag):
		return delta if Time.get_ticks_msec() >= _look_after else Vector2.ZERO
	if not down or _device != device or not uses_drag:
		return Vector2.ZERO
	if not dragging:
		delta = position - _start
		if delta.length_squared() < DRAG_DISTANCE_SQ:
			return Vector2.ZERO
		dragging = true
	return delta
