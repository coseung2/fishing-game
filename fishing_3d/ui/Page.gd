extends Control
## The frame every page stands in: the game behind it out of focus, a lighter
## strip across the top with the page's name in the middle, a quiet note on
## its left and the way out on its right. The page puts its own things in
## `body`.
signal closed

const Kit := preload("res://ui/Kit.gd")
const STRIP := 64.0

var body := MarginContainer.new()
var heading := Label.new()
var note := Label.new()
var _back := Button.new()


func _init() -> void:
	hide()


func frame(title: String) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var look := Theme.new()
	look.default_font = Kit.FONT
	theme = look
	var back := Kit.backdrop()
	add_child(back)
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var strip := Panel.new()
	strip.name = &"Strip"
	strip.add_theme_stylebox_override(&"panel", Kit.skin("slip"))
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(strip)
	strip.anchor_right = 1.0
	strip.offset_bottom = STRIP
	Kit.words(heading, 28)
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.words(note, 15, Kit.CREAM_SOFT)
	for one: Label in [heading, note]:
		one.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(one)
		one.anchor_right = 1.0
		one.offset_bottom = STRIP
		one.offset_left = 48
	heading.offset_left = 0
	_back.name = &"Back"
	_back.text = "닫기  Esc"
	_back.focus_mode = FOCUS_NONE
	_back.add_theme_font_size_override(&"font_size", 16)
	Kit.dress(_back, "wood", Vector2(16, 6))
	_back.pressed.connect(closed.emit)
	add_child(_back)
	_back.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_back.offset_left = -152
	_back.offset_right = -48
	_back.offset_top = 14
	_back.offset_bottom = STRIP - 14
	add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.offset_top = STRIP
	body.mouse_filter = MOUSE_FILTER_IGNORE
	for side: Array in [[&"margin_left", 48], [&"margin_right", 48], [&"margin_top", 24], [&"margin_bottom", 26]]:
		body.add_theme_constant_override(side[0], side[1])


func say(words: String, size: int, color := Kit.CREAM, bold := false) -> Label:
	var label := Kit.words(Label.new(), size, color)
	label.text = words
	if bold: label.add_theme_font_override(&"font", Kit.BOLD)
	return label


func button(words: String, action: Callable, room := Vector2(14, 6), sheet := "wood") -> Button:
	var b := Button.new()
	b.text = words
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 16)
	Kit.dress(b, sheet, room)
	b.pressed.connect(action)
	return b
