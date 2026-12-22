extends RefCounted
## The one set of real materials every screen is built from: photographed
## wood, paper, leather, enamel, cut out by tools/ui/make_ui_kit.py. Panels
## and buttons are nine-slices of ui/kit/*.webp; pictures are ui/art/icon_*.
## No box, button or window is drawn in code.

const FONT := preload('res://Gowun.ttf')
const CREAM := Color('fff4dd')
const GOLD := Color('ffd38c')
## Writing on paper.
const INK := Color('3a2a1c')
const INK_SOFT := Color('6b5540')
const INK_WARM := Color('8a4b1c')
## By sheet: the shadow round it in the picture, the part of each side that
## must not stretch, and the room its edge needs before the contents.
const SHEETS := {
	'board': {'pad': 26, 'cut': Vector2(74, 74), 'room': Vector2(56, 50)},
	'plank': {'pad': 12, 'cut': Vector2(76, 22), 'room': Vector2(60, 8)},
	'paper': {'pad': 10, 'cut': Vector2(34, 34), 'room': Vector2(26, 22)},
	'slip': {'pad': 6, 'cut': Vector2(18, 14), 'room': Vector2(16, 8)},
	'leather': {'pad': 8, 'cut': Vector2(20, 18), 'room': Vector2(18, 8)},
	'wood': {'pad': 8, 'cut': Vector2(18, 16), 'room': Vector2(16, 7)},
	'tin': {'pad': 8, 'cut': Vector2(26, 22), 'room': Vector2(20, 6)},
	'key': {'pad': 3, 'cut': Vector2(12, 12), 'room': Vector2(7, 1)},
	'disc': {'pad': 6, 'cut': Vector2.ZERO, 'room': Vector2(6, 6)},
}


static func skin(sheet: String, light := Color.WHITE) -> StyleBoxTexture:
	var cut: Dictionary = SHEETS[sheet]
	var s := StyleBoxTexture.new()
	s.texture = load('res://ui/kit/%s.webp' % sheet)
	s.modulate_color = light
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var across: bool = side in [SIDE_LEFT, SIDE_RIGHT]
		s.set_expand_margin(side, cut.pad)
		if cut.cut != Vector2.ZERO: s.set_texture_margin(side, cut.pad + (cut.cut.x if across else cut.cut.y))
		s.set_content_margin(side, cut.room.x if across else cut.room.y)
	return s


## The same sheet with its own room for the contents.
static func roomy(sheet: String, room: Vector2, light := Color.WHITE) -> StyleBoxTexture:
	var s := skin(sheet, light)
	for side in [SIDE_LEFT, SIDE_RIGHT]: s.set_content_margin(side, room.x)
	for side in [SIDE_TOP, SIDE_BOTTOM]: s.set_content_margin(side, room.y)
	return s


## A button cut from the sheet: lighter under the pointer, darker pressed in.
static func dress(b: Button, sheet := 'wood', room := Vector2.INF) -> void:
	var looks := {&'normal': Color(1, 1, 1), &'hover': Color(1.22, 1.20, 1.14), &'pressed': Color(.72, .70, .68),
		&'hover_pressed': Color(.80, .78, .75), &'disabled': Color(.62, .57, .52, .85)}
	for state: StringName in looks:
		var s := skin(sheet, looks[state]) if room == Vector2.INF else roomy(sheet, room, looks[state])
		if state in [&'pressed', &'hover_pressed']:
			s.content_margin_top += 2
			s.content_margin_bottom = maxf(0.0, s.content_margin_bottom - 2)
		b.add_theme_stylebox_override(state, s)
	b.add_theme_stylebox_override(&'focus', focus(sheet))
	b.add_theme_color_override(&'font_color', CREAM)
	b.add_theme_color_override(&'font_hover_color', Color('ffffff'))
	b.add_theme_color_override(&'font_pressed_color', GOLD)
	b.add_theme_color_override(&'font_hover_pressed_color', GOLD)
	b.add_theme_color_override(&'font_disabled_color', Color('b9ada0'))
	b.add_theme_color_override(&'font_outline_color', Color('1d120a99'))
	b.add_theme_constant_override(&'outline_size', 4)


## Where the keyboard stands: the button's own shape, glowing warm.
static func focus(sheet: String) -> StyleBoxTexture:
	return skin(sheet, Color(1.45, 1.20, .78, .55))


static func icon(id: String) -> Texture2D:
	return load('res://ui/art/icon_%s.png' % id)
