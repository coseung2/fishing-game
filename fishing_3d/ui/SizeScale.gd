extends Control
## Young to trophy on one line, with a mark where a fish of this length stands.
const Kit := preload("res://ui/Kit.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Profile := preload("res://scripts/data/SanbitCatchProfile.gd")

var _share := -1.0
var _size := -1


func _init() -> void:
	custom_minimum_size = Vector2(0, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## A fish of catalog row `id`; no mark for a length of 0.
func show_length(id: int, cm: float) -> void:
	_share = share(id, cm) if cm > 0.0 else -1.0
	_size = SizeClass.of(id, cm) if cm > 0.0 else -1
	queue_redraw()


## Where this length stands between a young fish and the longest there is, 0..1.
static func share(id: int, cm: float) -> float:
	var usual := Profile.nominal_cm_for(id)
	if usual <= 0:
		return 0.5
	var ratio := cm / float(usual)
	var steps := [0.5, SizeClass.FROM[1], SizeClass.FROM[2], SizeClass.FROM[3], 1.70]
	for i in 4:
		if ratio < steps[i + 1]:
			return clampf((i + (ratio - steps[i]) / (steps[i + 1] - steps[i])) / 4.0, 0.0, 1.0)
	return 1.0


func _draw() -> void:
	var y := 8.0
	draw_line(Vector2(0, y), Vector2(size.x, y), Color(Kit.CREAM_SOFT, .45), 3.0, true)
	for i in 5:
		var x := size.x * i / 4.0
		draw_line(Vector2(x, y - 4), Vector2(x, y + 4), Color(Kit.CREAM_SOFT, .7), 2.0, true)
		if i < 4:
			var at := Vector2(x, y + 22)
			var width := size.x / 4.0
			draw_string(Kit.FONT, at + Vector2(0, 1), SizeClass.NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, width, 14, Kit.SHADOW)
			draw_string(Kit.FONT, at, SizeClass.NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, width, 14,
				Kit.CREAM if _size == i else Kit.CREAM_SOFT)
	if _share >= 0.0:
		var at := Vector2(size.x * _share, y)
		draw_circle(at, 7.0, Kit.GOLD, true, -1.0, true)
		draw_circle(at, 3.0, Color("3a2a1c"), true, -1.0, true)
