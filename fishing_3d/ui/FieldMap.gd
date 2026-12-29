extends "res://ui/Page.gd"
## The wide map, over the water like the bag. North of a real place, or +Y of a
## local grid, is up. It draws what it is handed (MapData, FieldPins) and marks
## nothing in the world. No fish, school or bite is ever drawn here.

signal opened

const GeoFrame := preload("res://scripts/geo/GeoFrame.gd")
const FieldPins := preload("res://scripts/geo/FieldPins.gd")
const MapData := preload("res://scripts/geo/MapData.gd")
const CompassStrip := preload("res://ui/CompassStrip.gd")
const ZOOMS := [1.0, 2.0, 4.0]
const DRAG_FROM := 6.0
const PICK := 14.0
const ROWS := 8

var geo: GeoFrame
var pins: FieldPins
var data: MapData = MapData.new()
## The angler's own catches here: [flat spot, name of the fish].
var catches: Array = []
## Returns {screen, phase, helm_up, at: Vector2 (flat x, z), yaw}.
var state := Callable()
## Returns true when Tab may open the map now.
var can_open := Callable()
var canvas := Control.new()
var zoom_step := 0
var center := Vector2.ZERO
var here_label: Label
var target_label: Label
var source_label: Label
var rows: Array[Label] = []
var _press := Vector2.INF
var _dragged := false


func setup(frame_of: GeoFrame, field: FieldPins, picture: MapData, from: Callable) -> void:
	geo = frame_of
	pins = field
	data = picture if picture != null else MapData.new()
	state = from
	name = "FieldMap"
	frame("지도")
	closed.connect(_shut)
	add_child(canvas)
	canvas.name = "Canvas"
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.offset_left = 48
	canvas.offset_top = 88
	canvas.offset_right = -352
	canvas.offset_bottom = -48
	canvas.draw.connect(_draw_map)
	var board := PanelContainer.new()
	board.name = "Board"
	board.add_theme_stylebox_override("panel", Kit.skin("paper"))
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.anchor_left = 1.0
	board.anchor_right = 1.0
	board.anchor_bottom = 1.0
	board.offset_left = -336
	board.offset_right = -48
	board.offset_top = 88
	board.offset_bottom = -48
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	board.add_child(list)
	here_label = _line(list, 17)
	target_label = _line(list, 17)
	target_label.add_theme_color_override("font_color", Kit.GOLD)
	for i in ROWS:
		rows.append(_line(list, 14))
	source_label = _line(list, 14)
	var keys := _line(list, 14)
	keys.text = "Tab·Esc 닫기 · 휠 확대 · 끌기 이동 · Space 내 위치\n클릭 목표/표시 · 우클릭 해제 · P 다음 핀"


func _line(list: VBoxContainer, big: int) -> Label:
	var label := say("", big)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(240, 0)
	list.add_child(label)
	return label


func open() -> void:
	show()
	zoom_step = 0
	center = area().get_center()
	_press = Vector2.INF
	refresh()
	opened.emit()


func close() -> void:
	if visible:
		closed.emit()


func _shut() -> void:
	_press = Vector2.INF
	hide()


func _now() -> Dictionary:
	return state.call() if state.is_valid() else {"at": Vector2.ZERO, "yaw": 0.0}


## The flat metres the whole view covers.
func area() -> Rect2:
	if data.is_ready():
		# A long cast from the rim lands past the picture.
		var whole := data.bounds
		for one: Array in catches: whole = whole.expand(one[0])
		for pin: Dictionary in pins.all(): whole = whole.expand(pin.at)
		return whole
	var out: Rect2 = Rect2(_now().at, Vector2.ZERO)
	for pin: Dictionary in pins.all():
		out = out.expand(pin.at)
	out = out.grow(20.0)
	var short := Vector2(maxf(80.0 - out.size.x, 0.0), maxf(80.0 - out.size.y, 0.0))
	return out.grow_individual(short.x * .5, short.y * .5, short.x * .5, short.y * .5)


func scale_px() -> float:
	var covers := area()
	return maxf(minf(canvas.size.x / covers.size.x, canvas.size.y / covers.size.y), .01) * float(ZOOMS[zoom_step])


func to_screen(at: Vector2) -> Vector2:
	return canvas.size * .5 + (at - center) * scale_px()


func to_world(point: Vector2) -> Vector2:
	return center + (point - canvas.size * .5) / scale_px()


func _hold_center() -> void:
	var covers := area()
	center = center.clamp(covers.position, covers.end)


func zoom_to(step: int, point: Vector2) -> void:
	var under := to_world(point)
	zoom_step = clampi(step, 0, ZOOMS.size() - 1)
	center += under - to_world(point)
	_hold_center()
	refresh()


func pan(by: Vector2) -> void:
	center -= by / scale_px()
	_hold_center()
	refresh()


func recenter() -> void:
	center = _now().at
	refresh()


func click(point: Vector2) -> void:
	var best := ""
	var near := PICK
	for pin: Dictionary in pins.all():
		var far := to_screen(pin.at).distance_to(point)
		if far <= near:
			near = far
			best = pin.id
	if best != "":
		pins.select(best)
	else:
		pins.mark(to_world(point))
	refresh()


## First drops the chosen pin, then the mark.
func right_click() -> void:
	if pins.target != "" and pins.target != FieldPins.MARK:
		pins.target = ""
	else:
		pins.unmark()
	refresh()


## True when the map took the event. While open it keeps every plain key, so
## no game key acts behind it.
func handle_input(e: InputEvent) -> bool:
	if not visible:
		return false
	if e is InputEventKey:
		var key := e as InputEventKey
		if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
			return false
		if not key.pressed:
			return false # The game must still see a held key let go.
		if key.echo:
			return true
		match key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode:
			KEY_ESCAPE, KEY_TAB:
				close()
			KEY_SPACE:
				recenter()
			KEY_P:
				pins.step(-1 if key.shift_pressed else 1)
				refresh()
		return true
	if e is InputEventMouseButton:
		var mouse := e as InputEventMouseButton
		var point := mouse.position - canvas.global_position
		var inside := Rect2(Vector2.ZERO, canvas.size).has_point(point)
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				if not inside:
					return false # The close button takes its own click.
				_press = point
				_dragged = false
				return true
			if _press == Vector2.INF:
				return false
			if not _dragged:
				click(point)
			_press = Vector2.INF
			return true
		if not inside or not mouse.pressed:
			return false
		match mouse.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom_to(zoom_step + 1, point)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_to(zoom_step - 1, point)
			MOUSE_BUTTON_RIGHT:
				right_click()
		return true
	if e is InputEventMouseMotion and _press != Vector2.INF:
		var motion := e as InputEventMouseMotion
		if _dragged or (motion.position - canvas.global_position).distance_to(_press) > DRAG_FROM:
			_dragged = true
			pan(motion.relative)
		return true
	return false


func _input(e: InputEvent) -> void:
	if visible:
		if handle_input(e):
			get_viewport().set_input_as_handled()
		return
	if not e is InputEventKey:
		return
	var key := e as InputEventKey
	if not key.pressed or key.echo or key.physical_keycode != KEY_TAB:
		return
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed or key.shift_pressed:
		return
	if can_open.is_valid() and can_open.call():
		open()
		get_viewport().set_input_as_handled()


func _toward(at: Vector2, yaw: float, to: Vector2) -> String:
	return "%d m · %s" % [roundi(at.distance_to(to)),
		GeoFrame.relative_words(GeoFrame.relative_deg(at, yaw, to))]


func refresh() -> void:
	var now := _now()
	var at: Vector2 = now.at
	var yaw := float(now.yaw)
	var facing := ""
	if geo.is_real():
		facing = "방위 %d° · UTM52N 격자북 기준" % (roundi(GeoFrame.heading_deg(yaw)) % 360)
	here_label.text = ("지금 위치\n%s\n%s" % [geo.place_words(at), facing]).strip_edges()
	var pin := pins.target_pin()
	target_label.text = "목표 없음" if pin.is_empty() else "목표: %s\n%s" % [pin.label, _toward(at, yaw, pin.at)]
	var list := pins.all()
	for i in ROWS:
		rows[i].visible = i < list.size()
		if i < list.size():
			rows[i].text = "%s · %s" % [list[i].label, _toward(at, yaw, list[i].at)]
	# Only a real place owes its data a name.
	source_label.text = "" if not geo.is_real() else "지도 자료: %s" % data.source if data.is_ready() else "지도 자료 없음"
	canvas.queue_redraw()


func _draw_map() -> void:
	canvas.draw_style_box(Kit.skin("paper"), Rect2(Vector2.ZERO, canvas.size))
	var px := scale_px()
	if data.is_ready():
		canvas.draw_texture_rect(data.texture, Rect2(to_screen(data.bounds.position), data.bounds.size * px), false)
	var step := 10.0 if px >= 4.0 else (20.0 if px >= 2.0 else 50.0)
	var faint := Color(Kit.CREAM, .12)
	var x := ceilf(to_world(Vector2.ZERO).x / step) * step
	while x <= to_world(canvas.size).x:
		canvas.draw_line(Vector2(to_screen(Vector2(x, 0)).x, 0), Vector2(to_screen(Vector2(x, 0)).x, canvas.size.y), faint)
		if not geo.is_real():
			canvas.draw_string(Kit.FONT, Vector2(to_screen(Vector2(x, 0)).x + 3, 13), str(roundi(x) + GeoFrame.CORNER), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Kit.CREAM, .6))
		x += step
	var z := ceilf(to_world(Vector2.ZERO).y / step) * step
	while z <= to_world(canvas.size).y:
		canvas.draw_line(Vector2(0, to_screen(Vector2(0, z)).y), Vector2(canvas.size.x, to_screen(Vector2(0, z)).y), faint)
		if not geo.is_real():
			canvas.draw_string(Kit.FONT, Vector2(4, to_screen(Vector2(0, z)).y - 3), str(roundi(-z) + GeoFrame.CORNER), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Kit.CREAM, .6))
		z += step
	if not data.is_ready():
		canvas.draw_string(Kit.FONT, Vector2(0, canvas.size.y * .5), "지도 자료 없음", HORIZONTAL_ALIGNMENT_CENTER,
			canvas.size.x, 17, Kit.CREAM_SOFT)
	for one: Array in catches:
		canvas.draw_circle(to_screen(one[0]), 3.5, Color(Kit.CREAM, .85))
		if zoom_step > 0:
			canvas.draw_string(Kit.FONT, to_screen(one[0]) + Vector2(7, 4), str(one[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Kit.CREAM, .85))
	var now := _now()
	var me := to_screen(now.at)
	var chosen := pins.target_pin()
	if not chosen.is_empty():
		canvas.draw_dashed_line(me, to_screen(chosen.at), Kit.GOLD, 2.0, 8.0)
	for pin: Dictionary in pins.all():
		var at := to_screen(pin.at)
		var tone: Color = Kit.GOLD if pin.id == pins.target else Kit.CREAM
		CompassStrip.draw_pin(canvas, at, pin.kind, tone, 7.0)
		canvas.draw_string(Kit.FONT, at + Vector2(11, 5), pin.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tone)
	var yaw := float(now.yaw)
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-ahead.y, ahead.x)
	canvas.draw_colored_polygon(PackedVector2Array([me + ahead * 13.0, me - ahead * 7.0 + side * 8.0,
		me - ahead * 7.0 - side * 8.0]), Kit.GOLD)
	var foot := Vector2(16, canvas.size.y - 16)
	canvas.draw_line(foot, foot + Vector2(step * px, 0), Kit.CREAM, 2.0)
	canvas.draw_string(Kit.FONT, foot + Vector2(0, -6), "%d m" % roundi(step), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Kit.CREAM)
