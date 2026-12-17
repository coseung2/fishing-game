extends RefCounted
## Coordinates trusted gestures and Godot input. The browser owns lock state.
## On the Web, game menus and touch never request a lock implicitly.
const DRAG_DISTANCE_SQ := 64.0
const CAPTURE_SETTLE_MS := 100
enum Release { IGNORE, FISH, DRAG }

# The default Godot 4.6.1 shell uses canvas#canvas. Its mouse callbacks are
# synchronous in our single-thread export; requestLock() runs on that stack.
# Browser listeners are installed once per page. Leave them in place to release
# a lock granted after a pause, even if the Godot scene has already exited.
const BROWSER := """
(() => {
	if (window.__sanbitPointer) return;
	const state = { mode: 'idle' };
	let canvas = null;
	let attempt = null;
	let dx = 0;
	let dy = 0;
	let ignoreMotionUntil = 0;
	const clearMotion = () => { dx = 0; dy = 0; };
	const own = () => !!canvas && document.pointerLockElement === canvas;

	function exit() {
		if (own() && document.exitPointerLock) document.exitPointerLock();
	}
	function stop(mode) {
		// Retire the ticket, even if the browser never emits an event or settles.
		attempt = null;
		state.mode = mode;
		clearMotion();
		exit();
	}
	function deny(ticket) {
		if (ticket && attempt === ticket) stop('drag');
	}
	function complete(ticket) {
		if (attempt === ticket) {
			ticket.confirmed = true;
			sync();
			return;
		}
		// An older grant must not confirm the current Promise. Let any current
		// confirmation in this turn run before releasing orphaned ownership.
		if (!own() || state.mode === 'locked') return;
		const current = attempt;
		window.setTimeout(() => {
			if (attempt === current && own() && state.mode !== 'locked') {
				stop(state.mode === 'pending' ? 'drag' : state.mode);
			}
		}, 0);
	}
	function sync() {
		if (own()) {
			if (attempt && state.mode === 'pending') {
				// The untagged event can precede Promise fulfillment; wait for
				// this ticket. Legacy void can only use current explicit intent
				// and canvas ownership, not the identity of a DOM event.
				if (attempt.kind !== 'legacy' && !attempt.confirmed) return state.mode;
				attempt = null;
				state.mode = 'locked';
				ignoreMotionUntil = performance.now() + %d;
				clearMotion();
			} else if (state.mode !== 'locked') {
				attempt = null;
				exit();
			}
		} else if (state.mode === 'locked') {
			stop('lost');
		}
		return state.mode;
	}
	function interrupt() {
		if (state.mode !== 'idle') stop('lost');
	}

	state.begin = (requestLock) => {
		if (state.mode === 'locked' && own() && requestLock) return 'locked';
		stop('drag');
		if (document.hidden) {
			stop('lost');
			return state.mode;
		}
		if (!canvas) {
			canvas = document.getElementById('canvas');
			if (!(canvas instanceof HTMLCanvasElement)) canvas = null;
			if (canvas) canvas.addEventListener('blur', interrupt);
		}
		if (!requestLock || document.pointerLockElement ||
			!canvas || typeof canvas.requestPointerLock !== 'function') return state.mode;

		const ticket = { kind: 'unknown', confirmed: false };
		attempt = ticket;
		state.mode = 'pending';
		try {
			const result = canvas.requestPointerLock();
			if (result && typeof result.then === 'function') {
				ticket.kind = 'promise';
				result.then(() => complete(ticket), () => deny(ticket));
			} else {
				ticket.kind = 'legacy';
			}
			// A missing callback expires to drag, never an automatic re-lock.
			// The next explicit gesture may create a fresh ticket.
			window.setTimeout(() => {
				if (attempt === ticket) stop('drag');
			}, 1400);
		} catch (_) {
			deny(ticket);
		}
		return sync();
	};
	// Godot 4.6.1 applies its canvas-enter/exit gate to mouse motion even
	// under pointer lock. Read the browser's relative deltas directly when
	// this exact canvas owns the lock, and leave unlocked/touch input to Godot.
	window.addEventListener('pointermove', (event) => {
		if (state.mode !== 'locked' || !own() || event.pointerType === 'touch' ||
			performance.now() < ignoreMotionUntil) return;
		dx += event.movementX;
		dy += event.movementY;
	});
	state.takeMotion = (width, height) => {
		if (!own() || state.mode !== 'locked') {
			clearMotion();
			return null;
		}
		if (!dx && !dy) return null;
		const rect = canvas.getBoundingClientRect();
		const motion = [dx * width / Math.max(rect.width, 1), dy * height / Math.max(rect.height, 1)];
		clearMotion();
		return motion;
	};
	state.end = () => stop('idle');
	state.poll = sync;
	document.addEventListener('pointerlockchange', sync);
	document.addEventListener('pointerlockerror', () => {
		// An untagged legacy error may conservatively fall back to drag.
		// A modern error is associated with a ticket by its rejection.
		if (attempt && attempt.kind === 'legacy') deny(attempt);
	});
	document.addEventListener('visibilitychange', () => {
		if (document.hidden) interrupt();
	});
	window.addEventListener('blur', interrupt);
	window.__sanbitPointer = state;
})();
"""

var mode := "idle"
var down := false
var dragging := false
var _start := Vector2.ZERO
var _device := 0
var uses_drag := false
var _web := OS.has_feature("web")
var _browser
var _look_after := 0


func setup() -> void:
	if _web:
		JavaScriptBridge.eval(BROWSER % CAPTURE_SETTLE_MS, true)
		_browser = JavaScriptBridge.get_interface("__sanbitPointer")


func begin(capture_click: bool) -> void:
	reset_gesture()
	if _web:
		_observe(str(_browser.begin(capture_click)) if _browser != null else "drag")
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_observe("locked")


func stop() -> void:
	reset_gesture()
	mode = "idle"
	if _web:
		if _browser != null:
			_browser.end()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func poll() -> bool:
	if _web and _browser != null:
		_observe(str(_browser.poll()))
	return mode != "lost"


func _observe(next_mode: String) -> void:
	if next_mode == "locked" and mode != next_mode:
		# Ignore queued mouse motion and the browser/OS cursor warp on capture.
		_look_after = Time.get_ticks_msec() + CAPTURE_SETTLE_MS
	mode = next_mode


func web_motion(viewport_size: Vector2) -> Vector2:
	if not _web or _browser == null or mode != "locked":
		return Vector2.ZERO
	var motion = _browser.takeMotion(viewport_size.x, viewport_size.y)
	if motion == null or (down and uses_drag):
		return Vector2.ZERO
	return Vector2(float(motion[0]), float(motion[1]))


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
		return delta if not _web and Time.get_ticks_msec() >= _look_after else Vector2.ZERO
	if not down or _device != device or not uses_drag:
		return Vector2.ZERO
	if not dragging:
		delta = position - _start
		if delta.length_squared() < DRAG_DISTANCE_SQ:
			return Vector2.ZERO
		dragging = true
	return delta
