extends Node
## A bounded examination camera. Owns no player, catch, exhibit, or pointer-lock state.
signal exit_requested

const Kit := preload("res://ui/Kit.gd")
const VIEW_SPEED := 1.02
const TURN_SPEED := 0.77
const DRAG_LIMIT_SQUARED := 64.0
const MOUSE_RADIANS := 0.00255
const LATERAL_LIMIT := 0.86
const VERTICAL_LIMIT := 0.23
const INWARD_LIMIT := 1.10
const ABS_MIN_DEPTH := 2.46
const YAW_LIMIT := 0.26
const PITCH_LIMIT := 0.21
# #24's untouched 20 m × 12 m backdrop stands at local z=-2.0.
const BACK_WALL_Z := -1.94
const WALL_HALF_SIZE := Vector2(9.70, 5.70)
const UI_FONT := preload("res://Gowun.ttf")

var _camera: Camera3D
var _home := Transform3D.IDENTITY
var _home_fov := 48.0
var _position := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _changed := false
var _opened := false
var _editing := false
var _exiting := false
var _keys: Dictionary[int, bool] = {}
var _pad_move: Dictionary[int, Vector3] = {}
var _gesture_mouse := MOUSE_BUTTON_NONE
var _gesture_touch := -1
var _drag_start := Vector2.ZERO
var _started_look := false
var _mouse_ui := false
var _ui_touches: Dictionary[int, bool] = {}
var _touch_active := false

var _overlay: Control
var _return: Button
var _guide: Label
var _pad: GridContainer
var _buttons: Array[Button] = []


func _ready() -> void:
	set_process(false)
	get_window().focus_exited.connect(clear_input)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input()


func _exit_tree() -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()


func setup(camera: Camera3D, canvas: CanvasLayer) -> void:
	if is_instance_valid(_camera):
		return
	_camera = camera
	_home = camera.transform
	_home_fov = camera.fov
	_position = _home.origin
	_build_controls(canvas)
	_refresh_guide()
	camera.get_viewport().size_changed.connect(_viewport_resized)


func set_opened(opened: bool) -> void:
	if not is_instance_valid(_camera) or opened == _opened:
		return
	clear_input()
	_opened = opened
	_exiting = false
	_editing = false
	_changed = false
	_yaw = 0.0
	_pitch = 0.0
	_position = _home.origin
	_camera.transform = _home
	_camera.fov = _home_fov
	_overlay.visible = opened
	_refresh_guide()
	set_process(opened)


## The view that R restores and that movement is bounded around. The tank
## room uses a higher, tilted one while decorating.
func set_home(view: Transform3D, fov: float) -> void:
	_home = view
	_home_fov = fov
	_position = view.origin
	_yaw = 0.0
	_pitch = 0.0
	_changed = false
	if _opened and is_instance_valid(_camera):
		_camera.transform = view
		_camera.fov = fov


func set_editing(editing: bool) -> void:
	if not _opened or editing == _editing:
		return
	clear_input()
	_editing = editing
	_refresh_guide()


func clear_input() -> void:
	_keys.clear()
	_pad_move.clear()
	_gesture_mouse = MOUSE_BUTTON_NONE
	_gesture_touch = -1
	_drag_start = Vector2.ZERO
	_started_look = false
	_mouse_ui = false
	_ui_touches.clear()
	# Drop an armed click as well as keyboard focus. The next activation must
	# be a fresh press; no button may fire from a release after a focus loss.
	for button in _buttons:
		if is_instance_valid(button):
			button.release_focus()
			button.disabled = true
			button.disabled = false


## An active world gesture keeps its matching move/up even over new controls.
func owns_pointer(event: InputEvent) -> bool:
	if not _opened:
		return false
	if event is InputEventMouseMotion:
		return _gesture_mouse != MOUSE_BUTTON_NONE and event.device != InputEvent.DEVICE_ID_EMULATION
	if event is InputEventMouseButton:
		return _gesture_mouse != MOUSE_BUTTON_NONE and event.button_index == _gesture_mouse \
			and event.device != InputEvent.DEVICE_ID_EMULATION
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return _gesture_touch >= 0 and event.index == _gesture_touch
	return false


## Call once when no world gesture owns the event; let Godot's GUI receive
## matching events unmarked. Keep presses and releases with the same receiver.
func wants_gui(event: InputEvent) -> bool:
	if not _opened:
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_ui = _hits_control(event.position)
		var owns := _mouse_ui
		if not event.pressed:
			_mouse_ui = false
		return owns
	if event is InputEventMouseMotion:
		return _mouse_ui
	if event is InputEventScreenTouch:
		if event.pressed:
			_reveal_touch_pad()
			if _hits_control(event.position):
				_ui_touches[event.index] = true
		var owns := _ui_touches.has(event.index)
		if not event.pressed:
			_ui_touches.erase(event.index)
		return owns
	if event is InputEventScreenDrag:
		return _ui_touches.has(event.index)
	if event is InputEventKey and is_instance_valid(_return) and _return.has_focus():
		return not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	return false


## Raw stage input. The caller owns Viewport.set_input_as_handled().
func handle_input(event: InputEvent) -> bool:
	if not _opened or _exiting:
		return false
	if event is InputEventKey:
		return _key(event)
	if event is InputEventMouseButton:
		return _mouse_button(event)
	if event is InputEventMouseMotion:
		if _gesture_mouse == MOUSE_BUTTON_NONE or event.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		var inside_press: bool = (int(event.button_mask) & (1 << (int(_gesture_mouse) - 1))) != 0
		if not inside_press:
			_end_gesture()
		else:
			_look(event.position, event.relative)
		return true
	if event is InputEventScreenTouch:
		_reveal_touch_pad()
		if _editing:
			return false
		if event.pressed and not event.is_canceled() and _gesture_mouse == MOUSE_BUTTON_NONE and _gesture_touch == -1:
			_gesture_touch = event.index
			_start_look(event.position)
		elif event.index == _gesture_touch and (not event.pressed or event.is_canceled()):
			_end_gesture()
		return true
	if event is InputEventScreenDrag and event.index == _gesture_touch:
		_look(event.position, event.relative)
		return true
	return false


func _key(event: InputEventKey) -> bool:
	var code := int(event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	var move_key := code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_PAGEUP, KEY_PAGEDOWN]
	var turn_key := code in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN] and not _editing
	if not event.pressed:
		_keys.erase(code)
	# Never eat browser/system shortcuts, and don't reactivate a key held
	# through a focus change simply because the OS sends an autorepeat.
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return false
	if event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER] or (code == KEY_T and not _editing):
		if event.pressed and not event.echo:
			_leave()
		return true
	if code == KEY_R and not _editing:
		if event.pressed and not event.echo:
			_restore()
		return true
	if move_key or turn_key:
		if event.pressed and not event.echo:
			_keys[code] = true
		return true
	return false


func _mouse_button(event: InputEventMouseButton) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		# Godot delivers touch separately. Its emulated peer must never arm look.
		return not _editing
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and not event.is_canceled():
			_move(Vector3(0.0, 0.0, -0.155 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.155))
		return true
	if (event.button_index != MOUSE_BUTTON_RIGHT and event.button_index != MOUSE_BUTTON_LEFT) \
			or (_editing and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	if event.pressed and not event.is_canceled() and _gesture_touch < 0 and _gesture_mouse == MOUSE_BUTTON_NONE:
		_gesture_mouse = event.button_index
		_start_look(event.position)
	elif event.button_index == _gesture_mouse and (not event.pressed or event.is_canceled()):
		_end_gesture()
	return true


func _start_look(start: Vector2) -> void:
	_return.release_focus()
	_drag_start = start
	_started_look = false


func _end_gesture() -> void:
	_gesture_touch = -1
	_gesture_mouse = MOUSE_BUTTON_NONE
	_started_look = false


func _look(position: Vector2, relative: Vector2) -> void:
	if not position.is_finite() or not relative.is_finite():
		return
	if not _started_look:
		relative = position - _drag_start
		if relative.length_squared() < DRAG_LIMIT_SQUARED:
			return
		_started_look = true
	var bounded := relative.limit_length(180.0)
	_turn(-bounded.x * MOUSE_RADIANS, -bounded.y * MOUSE_RADIANS)


func _process(dt: float) -> void:
	if not _opened or _exiting:
		return
	var step := clampf(dt, 0.0, 0.05)
	var movement := Vector3(_axis(KEY_A, KEY_D), _axis(KEY_PAGEDOWN, KEY_PAGEUP), _axis(KEY_W, KEY_S))
	for direction in _pad_move.values():
		movement += direction
	if movement.length_squared() > 0.0:
		_move(movement.limit_length() * VIEW_SPEED * step)
	var turn := Vector2(_axis(KEY_RIGHT, KEY_LEFT), _axis(KEY_DOWN, KEY_UP))
	if not _editing and turn.length_squared() > 0.0:
		turn = turn.limit_length() * TURN_SPEED * step
		_turn(turn.x, turn.y)


func _axis(negative: int, positive: int) -> float:
	return float(_keys.has(positive)) - float(_keys.has(negative))


func _move(by: Vector3) -> void:
	if not by.is_finite():
		return
	var next := _position + by
	next.x = clampf(next.x, _home.origin.x - LATERAL_LIMIT, _home.origin.x + LATERAL_LIMIT)
	next.y = clampf(next.y, _home.origin.y - VERTICAL_LIMIT, _home.origin.y + VERTICAL_LIMIT)
	# The old swim loop is centered at z=±.44; even a maximum-scale fish
	# stays well behind the examination rail. Props finish before z=2.03.
	next.z = clampf(next.z, maxf(ABS_MIN_DEPTH, _home.origin.z - INWARD_LIMIT), _home.origin.z)
	if next == _position:
		return
	_position = next
	_apply_view()


func _turn(yaw_change: float, pitch_change: float) -> void:
	var yaw := clampf(_yaw + yaw_change, -YAW_LIMIT, YAW_LIMIT)
	var pitch := clampf(_pitch + pitch_change, -PITCH_LIMIT, PITCH_LIMIT)
	if yaw == _yaw and pitch == _pitch:
		return
	_yaw = yaw
	_pitch = pitch
	_apply_view()


func _restore() -> void:
	clear_input()
	_position = _home.origin
	_yaw = 0.0
	_pitch = 0.0
	_changed = false
	_camera.transform = _home
	_camera.fov = _home_fov


func _viewport_resized() -> void:
	if _opened and _changed:
		_apply_view()


func _apply_view() -> void:
	var orientation := _home.basis * Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var projection := _home_fov
	var dimensions := _camera.get_viewport().get_visible_rect().size
	var aspect := dimensions.x / maxf(1.0, dimensions.y)
	# Keep the original lens unless at a very wide aspect/look angle. Then
	# narrow it just enough that all four rays still hit the opaque backdrop.
	if not _frustum_in_room(orientation, projection, aspect):
		var lower := 2.0
		var upper := _home_fov
		for n in range(14):
			var mid := (lower + upper) * 0.5
			if _frustum_in_room(orientation, mid, aspect):
				lower = mid
			else:
				upper = mid
		projection = lower
	_camera.transform = Transform3D(orientation, _position)
	_camera.fov = projection
	_changed = true


func _frustum_in_room(orientation: Basis, fov: float, aspect: float) -> bool:
	var slope := tan(deg_to_rad(fov * 0.5))
	var horizontal := slope * aspect
	var vertical := slope
	if _camera.keep_aspect == Camera3D.KEEP_WIDTH:
		horizontal = slope
		vertical = slope / maxf(0.01, aspect)
	for x in [-horizontal, horizontal]:
		for y in [-vertical, vertical]:
			var ray := orientation * Vector3(x, y, -1.0)
			if ray.z >= -0.001:
				return false
			var hit := _position + ray * ((BACK_WALL_Z - _position.z) / ray.z)
			if absf(hit.x) > WALL_HALF_SIZE.x or absf(hit.y) > WALL_HALF_SIZE.y:
				return false
	return true


func _leave() -> void:
	if not _opened or _exiting:
		return
	_exiting = true
	clear_input()
	exit_requested.emit()


func _hits_control(pos: Vector2) -> bool:
	for button in _buttons:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(pos):
			return true
	return false


func _theme_button(text: String, size: int, minimum: Vector2) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = minimum
	button.add_theme_font_override(&"font", UI_FONT)
	button.add_theme_font_size_override(&"font_size", size)
	button.add_theme_color_override(&"font_color", Color("fff4dd"))
	for state in [&"normal", &"hover", &"pressed", &"focus"]:
		var skin := Kit.focus("wood") if state == &"focus" else Kit.skin("wood", Color.WHITE if state == &"normal" else Color(1.22,1.20,1.14))
		button.add_theme_stylebox_override(state, skin)
	_buttons.append(button)
	return button


func _build_controls(canvas: CanvasLayer) -> void:
	_overlay = Control.new()
	_overlay.name = &"AquariumNavigatorUI"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var upper := VBoxContainer.new()
	upper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(upper)
	upper.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	upper.offset_left = -289.0
	upper.offset_right = -27.0
	upper.offset_top = 19.0
	upper.add_theme_constant_override(&"separation", 6)
	_return = _theme_button("수조 목록 (Esc)", 24, Vector2(228.0, 51.0))
	_return.name = &"AquariumReturn"
	_return.tooltip_text = "수조 목록으로 돌아가요."
	_return.pressed.connect(_leave)
	upper.add_child(_return)
	_guide = Label.new()
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_guide.add_theme_font_override(&"font", UI_FONT)
	_guide.add_theme_font_size_override(&"font_size", 17)
	_guide.add_theme_color_override(&"font_color", Color("eee8d7"))
	upper.add_child(_guide)
	_pad = GridContainer.new()
	_pad.name = &"AquariumTouchMovement"
	_pad.columns = 3
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.add_theme_constant_override(&"h_separation", 5)
	_pad.add_theme_constant_override(&"v_separation", 5)
	_overlay.add_child(_pad)
	_pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_pad.offset_left = -281.0
	_pad.offset_right = -28.0
	_pad.offset_top = -211.0
	_pad.offset_bottom = -40.0
	var touch_size := Vector2(81.0, 81.0)
	_pad_space(touch_size)
	_add_pad("↑", 0, Vector3.FORWARD, touch_size)
	_pad_space(touch_size)
	_add_pad("←", 1, Vector3.LEFT, touch_size)
	_add_pad("↓", 2, Vector3.BACK, touch_size)
	_add_pad("→", 3, Vector3.RIGHT, touch_size)
	_touch_active = DisplayServer.is_touchscreen_available()
	if _touch_active:
		_reveal_touch_pad()
	_overlay.hide()


func _pad_space(spacing: Vector2) -> void:
	var blank := Control.new()
	blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blank.custom_minimum_size = spacing
	_pad.add_child(blank)


func _add_pad(text: String, id: int, direction: Vector3, minimum: Vector2) -> void:
	var button := _theme_button(text, 36, minimum)
	button.focus_mode = Control.FOCUS_NONE
	button.button_down.connect(func() -> void:
		if _opened and not _editing:
			_pad_move[id] = direction
			_move(direction * 0.128))
	button.button_up.connect(func() -> void: _pad_move.erase(id))
	_pad.add_child(button)


func _reveal_touch_pad() -> void:
	if not is_instance_valid(_pad):
		return
	_touch_active = true
	_return.custom_minimum_size.y = 81.0
	_refresh_guide()


func _refresh_guide() -> void:
	if not is_instance_valid(_guide):
		return
	_pad.visible = _touch_active and not _editing
	if _editing:
		_guide.text = "WASD 이동  오른쪽 끌어 둘러보기"
	elif _pad.visible:
		_guide.text = "끌어서 둘러보기"
	else:
		_guide.text = "WASD  끌어서 둘러보기  R 처음"
