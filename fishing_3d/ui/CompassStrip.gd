extends Control
## A small strip for a pin the player cares about. Off by default: it shows
## while the wide map is open, or on the water while a pin is chosen or a mark
## stands and the rod rests, so nothing on it changes when a fish takes.

const Kit := preload("res://ui/Kit.gd")
const GeoFrame := preload("res://scripts/geo/GeoFrame.gd")
const FieldPins := preload("res://scripts/geo/FieldPins.gd")
## Degrees shown each side of the view.
const HALF := 90.0
## In the 1280x720 base: 420x54 px at 1920x1080.
const SIZE := Vector2(280, 36)
const TOP := 16.0
## Over the wide map it sits just inside the map's upper edge.
const NAMES := ["북", "동", "남", "서"]

var geo: GeoFrame
var pins: FieldPins
## Returns {screen, phase, helm_up, at: Vector2 (flat x, z), yaw}.
var state := Callable()
var line := Label.new()
var where := Label.new()
var _now: Dictionary = {}


static func shows(now: Dictionary, field: FieldPins) -> bool:
	var screen := str(now.get("screen", ""))
	if field.target == "" and field.mark_pin().is_empty():
		return false
	return screen == "play" and str(now.get("phase", "")) == "idle" and not bool(now.get("helm_up", false))


func setup(frame_of: GeoFrame, field: FieldPins, from: Callable) -> void:
	geo = frame_of
	pins = field
	state = from
	name = "CompassStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 10 # Above the map page.
	anchor_left = .5
	anchor_right = .5
	offset_left = -SIZE.x * .5
	offset_right = SIZE.x * .5
	_place(TOP)
	for label: Label in [line, where]:
		Kit.words(label, 14)
		label.add_theme_font_override("font", Kit.FONT)
		label.clip_text = true
		add_child(label)
	line.position = Vector2(8, 17)
	line.size = Vector2(128, 18)
	where.position = Vector2(138, 17)
	where.size = Vector2(134, 18)
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hide()


func _place(top: float) -> void:
	offset_top = top
	offset_bottom = top + SIZE.y


func _process(_dt: float) -> void:
	if not state.is_valid():
		hide()
		return
	var now: Dictionary = state.call()
	visible = shows(now, pins)
	if visible:
		update(now)


func update(now: Dictionary) -> void:
	_now = now
	var at: Vector2 = now.at
	var pin := pins.target_pin()
	if pin.is_empty():
		pin = pins.mark_pin()
	if pin.is_empty():
		line.text = ""
	else:
		var to: Vector2 = pin.at
		line.text = "%s · %d m" % [pin.label, roundi(at.distance_to(to))]
	where.text = geo.place_words(at)
	queue_redraw()


func _draw() -> void:
	draw_style_box(Kit.skin("tin"), Rect2(Vector2.ZERO, size))
	if _now.is_empty():
		return
	var at: Vector2 = _now.at
	var yaw := float(_now.yaw)
	var mid := size.x * .5
	var per := (mid - 16.0) / HALF
	if geo.is_real():
		var head := GeoFrame.heading_deg(yaw)
		for i in NAMES.size():
			var off := wrapf(i * 90.0 - head, -180.0, 180.0)
			if absf(off) <= HALF:
				draw_string(Kit.FONT, Vector2(mid + off * per - 10, 14), NAMES[i],
					HORIZONTAL_ALIGNMENT_CENTER, 20, 14, Kit.CREAM_SOFT)
	else:
		# A local grid has no north: plain ticks that turn with the view.
		for i in 12:
			var off := wrapf(i * 30.0 + rad_to_deg(yaw), -180.0, 180.0)
			if absf(off) <= HALF:
				draw_line(Vector2(mid + off * per, 11), Vector2(mid + off * per, 14), Kit.CREAM_SOFT, 1.0)
	draw_line(Vector2(mid, 0), Vector2(mid, 4), Kit.CREAM, 2.0)
	for pin: Dictionary in pins.all():
		var chosen: bool = pin.id == pins.target
		if not chosen and pin.id != FieldPins.MARK:
			continue
		var off := GeoFrame.relative_deg(at, yaw, pin.at)
		if absf(off) > HALF:
			if not chosen:
				continue
			off = clampf(off, -HALF, HALF)
			var tip := Vector2(mid + off * per + signf(off) * 9.0, 9)
			draw_line(tip - Vector2(signf(off) * 4.0, 4), tip, Kit.GOLD, 2.0)
			draw_line(tip - Vector2(signf(off) * 4.0, -4), tip, Kit.GOLD, 2.0)
		draw_pin(self, Vector2(mid + off * per, 9), pin.kind, Kit.GOLD if chosen else Kit.CREAM, 3.5)


## Kinds differ by shape, not by colour.
static func draw_pin(on: CanvasItem, at: Vector2, kind: String, tone: Color, big := 4.0) -> void:
	match kind:
		"lodge":
			on.draw_rect(Rect2(at - Vector2(big, big), Vector2(big, big) * 2.0), tone)
		"sign":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -big * 1.2),
				at + Vector2(big, big), at + Vector2(-big, big)]), tone)
		"start":
			on.draw_arc(at, big, 0.0, TAU, 20, tone, 2.0, true)
		"rod":
			on.draw_line(at + Vector2(-big, big), at + Vector2(big, -big), tone, 2.5, true)
		"mark":
			on.draw_line(at + Vector2(-big, -big), at + Vector2(big, big), tone, 2.5, true)
			on.draw_line(at + Vector2(-big, big), at + Vector2(big, -big), tone, 2.5, true)
		_:
			on.draw_circle(at, big, tone)


func _input(e: InputEvent) -> void:
	if not e is InputEventKey:
		return
	var key := e as InputEventKey
	if not key.pressed or key.echo or key.physical_keycode != KEY_P:
		return
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	# Only while it shows on the water; the map reads its own keys.
	if not state.is_valid():
		return
	var now: Dictionary = state.call()
	if str(now.get("screen", "")) != "play" or not shows(now, pins):
		return
	pins.step(-1 if key.shift_pressed else 1)
	get_viewport().set_input_as_handled()
