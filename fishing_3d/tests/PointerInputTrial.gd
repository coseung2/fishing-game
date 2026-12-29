extends "res://tools/CheckedTree.gd"
## CI: Fishing pointer: [1-9]\d* checks, 0 failures

const Pointer = preload("res://scripts/input/FishingPointer.gd")
const TOUCH := InputEvent.DEVICE_ID_EMULATION
var _checks := 0
var _failed := 0


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(label)


func _initialize() -> void:
	var pointer := Pointer.new()
	var center := Vector2(400, 300)
	var delta := Vector2(45, -20)

	for inactive in ["idle", "pending", "lost"]:
		pointer.mode = inactive
		_check(not pointer.press(0, center), "no press in " + inactive)
		_check(pointer.motion(0, center, delta) == Vector2.ZERO, "no turn in " + inactive)

	pointer.mode = "pending"
	pointer._observe("locked")
	_check(pointer.motion(0, center, delta) == Vector2.ZERO, "cursor warp during capture is ignored")
	pointer._look_after = Time.get_ticks_msec() - 1
	_check(pointer.release(0, center) == Pointer.Release.IGNORE, "initial mouse-up ignored")
	_check(pointer.motion(0, center, delta) == delta, "relative look with zero buttons")
	_check(pointer.press(0, center), "fresh click arms fishing")
	_check(not pointer.press(0, center), "duplicate down ignored")
	_check(pointer.motion(0, center, delta) == delta, "aim while charging")
	_check(pointer.release(0, center + delta) == Pointer.Release.FISH, "locked aim doesn't cancel cast")
	_check(pointer.release(0, center) == Pointer.Release.IGNORE, "duplicate up ignored")
	pointer.press(0, center)
	pointer.reset_gesture()
	_check(pointer.release(0, center) == Pointer.Release.IGNORE, "focus loss invalidates held press")

	pointer.mode = "drag"
	_check(pointer.motion(0, center + delta, delta) == Vector2.ZERO, "fallback hover never drifts")
	pointer.press(0, center)
	_check(pointer.motion(0, center + Vector2.ONE, Vector2.ONE) == Vector2.ZERO, "ignore hand jitter")
	_check(pointer.release(0, center + Vector2.ONE) == Pointer.Release.FISH, "stationary fallback cast")
	pointer.press(0, center)
	_check(pointer.motion(0, center + delta, delta) == delta, "drag turn starts at threshold")
	_check(pointer.motion(0, center, -delta) == -delta, "return drag doesn't revert to click")
	_check(pointer.release(0, center) == Pointer.Release.DRAG, "drag cannot cast")
	pointer.press(0, center)
	_check(pointer.release(0, center + delta) == Pointer.Release.DRAG, "drag classified even if motion was missed")

	for mode in ["drag", "locked"]:
		pointer.mode = mode
		_check(pointer.press(TOUCH, center), "touch active in " + mode)
		_check(pointer.motion(0, center + delta, delta) == Vector2.ZERO, "no double turn from mouse emulation")
		_check(pointer.release(0, center) == Pointer.Release.IGNORE, "unrelated mouse can't finish touch")
		_check(pointer.motion(TOUCH, center + delta, delta) == delta, "touch drag retained")
		_check(pointer.release(TOUCH, center) == Pointer.Release.DRAG, "touch swipe cannot cast")
		_check(pointer.press(TOUCH, center), "fresh touch follows swipe")
		_check(pointer.release(TOUCH, center) == Pointer.Release.FISH, "stationary touch still fishes")

	print("Fishing pointer: %d checks, %d failures" % [_checks, _failed])
	quit(0 if _failed == 0 else 1)
