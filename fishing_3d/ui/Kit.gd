extends RefCounted
## The one look every screen is built from: dark translucent panes with
## straight edges, hairline buttons, one accent colour, and photographs of
## the things themselves (ui/art/icon_*). Boxes are made here and nowhere
## else, so that a change of look is a change of this file.

const FONT := preload('res://Gowun.ttf')
## Titles, screen names and fish names.
const BOLD: FontVariation = preload('res://ui/BoldFont.tres')
const BACKDROP := preload('res://ui/Backdrop.gdshader')
const CREAM := Color('f3f5f4')
## The accent: what is picked, what is on, how much is left.
const GOLD := Color('74d3b4')
const INK := CREAM
const INK_SOFT := Color('c9d1cf')
## A warning that is not yet a danger.
const INK_WARM := Color('f2b35c')
const RED := Color('ff6b57')
## The quieter red ink of the auction hall's scale stamp, and the faint dark
## wash inside it that keeps the letters readable over a fish's scales.
const STAMP := Color('d65a4b')
const STAMP_WASH := Color(0.02, 0.03, 0.04, 0.34)
## Quieter words: the names of figures, second lines.
const CREAM_SOFT := Color('c9d1cf')
const SHADOW := Color('00000066')
const DARK := Color('0c1012')
## By name: the fill, the hairline (colour, width by side: left, top, right,
## bottom), the corner and the room before the contents.
const SHEETS := {
	'board': {'fill': Color('0f1416db'), 'room': Vector2(40, 30)},
	'plank': {'fill': Color('0f1416c4'), 'room': Vector2(28, 8)},
	'paper': {'fill': Color('12181ae6'), 'room': Vector2(24, 20)},
	'slip': {'fill': Color('ffffff14'), 'room': Vector2(14, 8)},
	'hide': {'fill': Color('ffffff12'), 'room': Vector2(24, 20)},
	'leather': {'fill': Color('74d3b433'), 'edge': GOLD, 'sides': [0, 0, 0, 2], 'room': Vector2(16, 8)},
	'wood': {'fill': Color('ffffff0d'), 'edge': Color('ffffff73'), 'sides': [1, 1, 1, 1], 'room': Vector2(16, 7)},
	'tin': {'fill': Color('0c1012a6'), 'room': Vector2(18, 7)},
	'key': {'fill': Color('0c1012b8'), 'edge': Color('ffffff8c'), 'sides': [1, 1, 1, 1], 'corner': 3, 'room': Vector2(6, 0)},
	'disc': {'fill': Color('0c1012a6'), 'corner': 64, 'room': Vector2(6, 6)},
}


## light: brighter than one lifts the fill towards white, darker sinks it; its
## alpha thins the whole.
static func skin(sheet: String, light := Color.WHITE) -> StyleBoxFlat:
	var cut: Dictionary = SHEETS[sheet]
	var s := StyleBoxFlat.new()
	var fill: Color = cut.fill
	var lift := (light.r + light.g + light.b) / 3.0
	if lift > 1.0:
		fill = Color(fill.lerp(Color.WHITE, minf(lift - 1.0, .5)), minf(1.0, fill.a + (lift - 1.0) * .55))
	elif lift < 1.0:
		fill = Color(fill.darkened((1.0 - lift) * .5), fill.a)
	fill.a *= light.a
	s.bg_color = fill
	var sides: Array = cut.get('sides', [0, 0, 0, 0])
	var edge: Color = cut.get('edge', Color.TRANSPARENT)
	edge.a *= light.a * minf(1.0, .35 + .65 * lift)
	s.border_color = edge
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		s.set_border_width(side, sides[side])
		s.set_content_margin(side, cut.room.x if side in [SIDE_LEFT, SIDE_RIGHT] else cut.room.y)
	s.set_corner_radius_all(int(cut.get('corner', 2)))
	s.anti_aliasing = true
	return s


## A rounded stamp border and wash in one ink, for the auction scale's mark.
static func stamp_box(ink: Color, fill := 0.0, width := 2, corner := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(ink.r, ink.g, ink.b, fill)
	s.border_color = ink
	s.set_border_width_all(width)
	s.set_corner_radius_all(corner)
	s.anti_aliasing = true
	return s


## The faint dark backing inside a stamp, so its red letters read over scales.
static func stamp_backing(corner := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = STAMP_WASH
	s.set_corner_radius_all(corner)
	s.anti_aliasing = true
	return s


## The same pane with its own room for the contents.
static func roomy(sheet: String, room: Vector2, light := Color.WHITE) -> StyleBoxFlat:
	var s := skin(sheet, light)
	for side in [SIDE_LEFT, SIDE_RIGHT]: s.set_content_margin(side, room.x)
	for side in [SIDE_TOP, SIDE_BOTTOM]: s.set_content_margin(side, room.y)
	return s


## A cell that is not picked: a pane so thin that only its place shows.
static func faint(_sheet := 'leather', room := Vector2.INF) -> StyleBoxFlat:
	return skin('hide') if room == Vector2.INF else roomy('hide', room)


## A button: a hairline round its word, filled lightly under the pointer and
## with the accent while held.
static func dress(b: Button, sheet := 'wood', room := Vector2.INF) -> void:
	var looks := {&'normal': Color(1, 1, 1), &'hover': Color(1.25, 1.25, 1.25), &'pressed': Color(1.1, 1.1, 1.1),
		&'hover_pressed': Color(1.2, 1.2, 1.2), &'disabled': Color(.6, .6, .6, .45)}
	for state: StringName in looks:
		var held: bool = state in [&'pressed', &'hover_pressed']
		var s := skin('leather' if held else sheet, looks[state])
		var kept := skin(sheet) if room == Vector2.INF else roomy(sheet, room)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: s.set_content_margin(side, kept.get_content_margin(side))
		b.add_theme_stylebox_override(state, s)
	b.add_theme_stylebox_override(&'focus', focus(sheet))
	b.add_theme_color_override(&'font_color', CREAM)
	b.add_theme_color_override(&'font_hover_color', Color('ffffff'))
	b.add_theme_color_override(&'font_pressed_color', GOLD)
	b.add_theme_color_override(&'font_hover_pressed_color', GOLD)
	b.add_theme_color_override(&'font_disabled_color', Color('aab4b27a'))
	b.add_theme_constant_override(&'outline_size', 0)


## Where the keyboard stands: the accent round the button.
static func focus(sheet: String) -> StyleBoxFlat:
	var s := skin(sheet)
	s.bg_color = Color.TRANSPARENT
	s.border_color = GOLD
	s.set_border_width_all(1)
	return s


## The game behind a page, blurred and dimmed, filling its parent.
static func backdrop(dim := .66) -> ColorRect:
	var back := ColorRect.new()
	var blur := ShaderMaterial.new()
	blur.shader = BACKDROP
	blur.set_shader_parameter(&'dim', dim)
	back.material = blur
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return back


## A straight line, 1 thick across or down.
static func rule(down := false, color := Color('ffffff40')) -> ColorRect:
	var one := ColorRect.new()
	one.color = color
	one.custom_minimum_size = Vector2(1, 0) if down else Vector2(0, 1)
	one.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return one


## How much of a thing is left, as a line that shortens: fill it with level().
static func bar(thick := 3.0) -> Control:
	var whole := Control.new()
	whole.custom_minimum_size = Vector2(40, thick)
	whole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for tone: Color in [Color('ffffff24'), GOLD]:
		var strip := ColorRect.new()
		strip.color = tone
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		whole.add_child(strip)
		strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return whole


static func level(whole: Control, left: float) -> void:
	var full: ColorRect = whole.get_child(1)
	full.anchor_right = clampf(left, 0.0, 1.0)
	full.color = worn(left)


## The colour of what is left: the accent, then a warning, then red.
static func worn(left: float) -> Color:
	return GOLD if left >= .6 else INK_WARM if left > .25 else RED


static func icon(id: String) -> Texture2D:
	return load('res://ui/art/icon_%s.png' % id)


## A label on a pane or on the game itself, with a shadow to lift it.
static func words(label: Label, size: int, color := CREAM) -> Label:
	label.add_theme_font_size_override(&'font_size', size)
	label.add_theme_color_override(&'font_color', color)
	label.add_theme_color_override(&'font_shadow_color', SHADOW)
	label.add_theme_constant_override(&'shadow_offset_x', 0)
	label.add_theme_constant_override(&'shadow_offset_y', 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## A pool of light to stand a fish's picture in, so a dark one shows too.
static func glow(strength := .34) -> TextureRect:
	var light := Gradient.new()
	light.set_color(0, Color(.86, .95, .95, strength * .62))
	light.set_color(1, Color(.80, .92, .92, 0.0))
	light.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var pool := GradientTexture2D.new()
	pool.gradient = light
	pool.fill = GradientTexture2D.FILL_RADIAL
	pool.fill_from = Vector2(.5, .5)
	pool.fill_to = Vector2(1.0, .5)
	pool.width = 256
	pool.height = 128
	var rect := TextureRect.new()
	rect.texture = pool
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.show_behind_parent = true
	return rect
