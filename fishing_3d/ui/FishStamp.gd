extends Control
## The auction scale's stamp for one kind: a red imprint, slightly tilted and
## smudged, with the first day and longest length weighed. With no stamp it is
## an empty stamped outline, with no words to explain it.

const Kit := preload("res://ui/Kit.gd")
const MarketStamps := preload("res://scripts/shop/MarketStamps.gd")

const BIG := Vector2(118, 74)
const SMALL := Vector2(74, 44)
const TILT := -0.105

var big := true
var data := {}


func _init(is_big := true) -> void:
	big = is_big
	custom_minimum_size = BIG if big else SMALL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_stamp(stamp: Dictionary) -> void:
	data = stamp.duplicate()
	queue_redraw()


func stamp() -> Dictionary:
	return data


## A short press: the new mark comes down into its place, without a hand.
func reveal(duration := 0.3) -> void:
	if not is_inside_tree(): return
	modulate.a = 0.35
	scale = Vector2(1.12, 1.12)
	_tween_reveal.call_deferred(duration)


func _tween_reveal(duration: float) -> void:
	if not is_inside_tree(): return
	pivot_offset = size * 0.5
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var center := size * 0.5
	draw_set_transform(center, TILT, Vector2.ONE)
	var rect := Rect2(-center, size)
	if data.is_empty():
		_draw_empty(rect)
	else:
		_draw_stamp(rect)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_empty(rect: Rect2) -> void:
	var quiet := Color(Kit.CREAM_SOFT, 0.22)
	draw_style_box(Kit.stamp_box(quiet, 0.025, 1, 4), rect)
	draw_style_box(Kit.stamp_box(Color(Kit.CREAM_SOFT, 0.10), 0.0, 1, 2), rect.grow(-4.0))


func _draw_stamp(rect: Rect2) -> void:
	var center := size * 0.5
	var ink := Kit.STAMP
	# Ink that seeped past the edge and a wash inside it.
	draw_style_box(Kit.stamp_box(Color(ink, 0.10), 0.04, 2, 4), Rect2(rect.position + Vector2(1.6, 0.9), rect.size))
	draw_style_box(Kit.stamp_box(Color(ink, 0.07), 0.03, 2, 4), Rect2(rect.position + Vector2(-1.0, 0.7), rect.size))
	draw_style_box(Kit.stamp_box(Color(ink, 0.14), 0.035, 1, 4), rect.grow(1.4))
	draw_style_box(Kit.stamp_box(Color(ink, 0.86), 0.055, 2, 4), rect)
	draw_style_box(Kit.stamp_box(Color(ink, 0.48), 0.0, 1, 2), rect.grow(-4.0))
	var specks := [[-.42, -.36, 1.2], [.41, -.32, 1.0], [-.39, .33, 1.4], [.44, .28, 1.1],
		[-.46, .04, 0.9], [.47, -.06, 1.0], [.10, .43, 0.9]]
	for speck: Array in specks:
		draw_circle(Vector2(rect.size.x * float(speck[0]), rect.size.y * float(speck[1])), float(speck[2]), Color(ink, 0.18))
	var date := MarketStamps.date_words(int(data.get("day", 0)))
	var length := "%.1f cm" % float(data.get("cm", 0.0))
	if big:
		_word(Kit.FONT, Vector2(-center.x, -center.y + 20.0), "위판장", 14, Color(ink, 0.76), center.x * 2.0)
		_word(Kit.BOLD, Vector2(-center.x, 2.0), date, 14, Color(ink, 0.92), center.x * 2.0)
		_word(Kit.BOLD, Vector2(-center.x, center.y - 10.0), length, 17, Color(ink, 0.96), center.x * 2.0)
	else:
		_word(Kit.BOLD, Vector2(-center.x, -center.y + 18.0), date, 14, Color(ink, 0.92), center.x * 2.0)
		_word(Kit.BOLD, Vector2(-center.x, center.y - 8.0), length, 14, Color(ink, 0.96), center.x * 2.0)


func _word(font: Font, at: Vector2, text: String, size: int, color: Color, width: float) -> void:
	# A faint second pass makes the letters bleed a little like rubber ink.
	draw_string(font, at + Vector2(0.7, 0.5), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(Kit.STAMP, 0.18))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)
