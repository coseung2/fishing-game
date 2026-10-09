extends Control
class_name CastingPowerGauge

## 세로형 파워 게이지. 좌클릭 차징 중 0→1→0→1 왕복.

var power := 0.0
var _bg: TextureRect
var _fill: TextureRect
var _power_label: Label

const GAUGE_WIDTH := 22.0
const GAUGE_HEIGHT := 160.0
const GAUGE_MARGIN := 100.0

# v02 UI 스킨 팔레트: v08 타일셋과 통일
const COLOR_LOW := Color(0.32, 0.79, 0.29)    # GRASS_LIGHT
const COLOR_MID := Color(1.0, 0.85, 0.35)     # YELLOW
const COLOR_HIGH := Color(0.9, 0.29, 0.29)    # RED
const COLOR_BG := Color(0.54, 0.42, 0.25, 0.55) # BORDER_MD 반투명
const COLOR_FRAME := Color(0.54, 0.42, 0.25)  # BORDER_MD
var _skin := preload("res://scripts/ui/NauticalSkin.gd").new()


func _draw() -> void:
	_skin.draw_panel(self, "normal", Rect2(-4, 0, GAUGE_WIDTH + 16, GAUGE_HEIGHT + 16))


func _material_texture(region: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = _skin.texture
	texture.region = region
	return texture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(GAUGE_WIDTH + 8, GAUGE_HEIGHT + 16)
	_ensure_children()
	hide()


func _ensure_children() -> void:
	# Background bar
	if _bg == null or not is_instance_valid(_bg):
		_bg = TextureRect.new()
		_bg.name = "Background"
		_bg.texture = _material_texture(Rect2(90, 620, 580, 200))
		_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_bg)
	_bg.size = Vector2(GAUGE_WIDTH, GAUGE_HEIGHT)
	_bg.position = Vector2(4, 8)

	# Fill bar
	if _fill == null or not is_instance_valid(_fill):
		_fill = TextureRect.new()
		_fill.name = "Fill"
		_fill.texture = _material_texture(Rect2(860, 630, 550, 190))
		_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_fill)
	_fill.size = Vector2(GAUGE_WIDTH, 0.0)
	_fill.position = Vector2(4, 8 + GAUGE_HEIGHT)

	# Power label
	if _power_label == null or not is_instance_valid(_power_label):
		_power_label = Label.new()
		_power_label.name = "PowerLabel"
		_power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_power_label.add_theme_font_size_override("font_size", 12)
		_power_label.add_theme_color_override("font_color", Color("#fffaf0"))
		add_child(_power_label)
	_power_label.size = Vector2(GAUGE_WIDTH + 8, 16)
	_power_label.position = Vector2(0, GAUGE_HEIGHT + 10)


func show_for_charge(_anchor_screen: Vector2) -> void:
	_ensure_children()
	var viewport_size := get_viewport_rect().size
	var gauge_x: float = viewport_size.x - GAUGE_WIDTH - GAUGE_MARGIN
	var gauge_y: float = (viewport_size.y - GAUGE_HEIGHT) * 0.5
	position = Vector2(gauge_x, gauge_y)
	power = 0.0
	_update_visuals()
	show()


func set_power(value: float) -> void:
	power = clampf(value, 0.0, 1.0)
	_update_visuals()


func hide_gauge() -> void:
	hide()
	power = 0.0


func set_warning(active: bool) -> void:
	_fill.modulate = Color(0.9, 0.2, 0.2, 0.6) if active else COLOR_HIGH


func reset() -> void:
	power = 0.0
	_update_visuals()
	hide()


func _update_visuals() -> void:
	var fill_height: float = GAUGE_HEIGHT * power
	_fill.size.y = fill_height
	_fill.position.y = 8.0 + GAUGE_HEIGHT - fill_height
	_fill.modulate = _color_for_power(power)
	_power_label.text = "%d%%" % (power * 100.0)


func _color_for_power(value: float) -> Color:
	if value < 0.45:
		return COLOR_LOW
	if value < 0.75:
		return COLOR_MID
	return COLOR_HIGH
