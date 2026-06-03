extends CanvasLayer
class_name DepthGauge

## 낚시 중 우측 수심 게이지. 바닥(bottom) 대비 찌(bait)와 물고기(fish) 위치 표시.


@onready var _bg_bar: ColorRect
@onready var _fill_bar: ColorRect
@onready var _bait_marker: ColorRect
@onready var _fish_marker: ColorRect
@onready var _label: Label

var _visible_gauge := false
var _bottom_depth := 0.0
var _bait_depth := 0.0
var _fish_depth := 0.0

const BAR_WIDTH := 18.0
const BAR_HEIGHT := 150.0
const BAR_MARGIN := 24.0
const MARKER_W := 12.0
const MARKER_H := 3.0


func _ready() -> void:
	layer = 25
	_ensure_children()
	hide()
	get_viewport().size_changed.connect(_on_viewport_resized)


func _ensure_children() -> void:
	if _bg_bar == null or not is_instance_valid(_bg_bar):
		_bg_bar = ColorRect.new()
		_bg_bar.name = "BgBar"
		_bg_bar.color = Color(0, 0, 0, 0.35)
		add_child(_bg_bar)
	if _fill_bar == null or not is_instance_valid(_fill_bar):
		_fill_bar = ColorRect.new()
		_fill_bar.name = "FillBar"
		_fill_bar.color = Color(0.25, 0.55, 0.90, 0.45)
		add_child(_fill_bar)
	if _bait_marker == null or not is_instance_valid(_bait_marker):
		_bait_marker = ColorRect.new()
		_bait_marker.name = "BaitMarker"
		_bait_marker.color = Color(1.0, 0.95, 0.20, 0.95)
		add_child(_bait_marker)
	if _fish_marker == null or not is_instance_valid(_fish_marker):
		_fish_marker = ColorRect.new()
		_fish_marker.name = "FishMarker"
		_fish_marker.color = Color(1.0, 0.30, 0.30, 0.95)
		add_child(_fish_marker)
	if _label == null or not is_instance_valid(_label):
		_label = Label.new()
		_label.name = "DepthLabel"
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label.add_theme_font_size_override("font_size", 12)
		_label.add_theme_color_override("font_color", Color("#e0f0ff"))
		add_child(_label)


func set_depth(bottom: float, bait: float, fish: float) -> void:
	_bottom_depth = bottom
	_bait_depth = bait
	_fish_depth = fish
	_update_layout()


func show_gauge() -> void:
	_visible_gauge = true
	show()
	_update_layout()


func hide_gauge() -> void:
	_visible_gauge = false
	hide()


func _bar_top_left() -> Vector2:
	var vp_size := get_viewport().get_visible_rect().size
	return Vector2(vp_size.x - BAR_WIDTH - BAR_MARGIN, (vp_size.y - BAR_HEIGHT) * 0.5)


func _update_layout() -> void:
	if not _visible_gauge or _bottom_depth <= 0.0:
		hide_gauge()
		return
	_ensure_children()
	var top_left := _bar_top_left()

	# Background bar
	_bg_bar.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_bg_bar.position = top_left

	# Fill bar: from bottom up to bait depth
	var bait_ratio := clampf(_bait_depth / _bottom_depth, 0.0, 1.0)
	var fill_height := BAR_HEIGHT * bait_ratio
	_fill_bar.size = Vector2(BAR_WIDTH, fill_height)
	_fill_bar.position = top_left + Vector2(0.0, BAR_HEIGHT - fill_height)
	_fill_bar.visible = fill_height > 1.0

	# Bait marker
	var bait_y := top_left.y + BAR_HEIGHT * (1.0 - bait_ratio)
	_bait_marker.position = Vector2(
		top_left.x + (BAR_WIDTH - MARKER_W) * 0.5,
		bait_y - MARKER_H * 0.5
	)
	_bait_marker.size = Vector2(MARKER_W, MARKER_H)
	_bait_marker.visible = _bait_depth > 0.0

	# Fish marker
	var fish_ratio := clampf(_fish_depth / _bottom_depth, 0.0, 1.0)
	var fish_y := top_left.y + BAR_HEIGHT * (1.0 - fish_ratio)
	_fish_marker.position = Vector2(
		top_left.x + (BAR_WIDTH - MARKER_W) * 0.5,
		fish_y - MARKER_H * 0.5
	)
	_fish_marker.size = Vector2(MARKER_W, MARKER_H)
	_fish_marker.visible = _fish_depth > 0.0

	# Label
	_label.text = "수심 %.1fm\n바닥 %.1fm" % [_bait_depth, _bottom_depth]
	_label.size = Vector2(80, 32)
	_label.position = Vector2(top_left.x - 84, top_left.y + BAR_HEIGHT + 6)


func _on_viewport_resized() -> void:
	if _visible_gauge:
		_update_layout()
