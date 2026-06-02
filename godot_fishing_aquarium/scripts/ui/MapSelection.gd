class_name MapSelection
extends CanvasLayer

# 4개 지역 맵 선택 모달
# - MapSelection.new()로 인스턴스화 → add_child 후 open()/close()
# - map_selected(region_key) 시그널로 외부에서 수신
# - ESC로 닫기

signal map_selected(region_key: String)
signal closed()

const DataDBScript := preload("res://scripts/data/DataDB.gd")
const PANEL_MIN_SIZE := Vector2(560, 360)
const BUTTON_MIN_SIZE := Vector2(240, 120)

var dim: ColorRect
var panel: PanelContainer
var grid: GridContainer
var buttons: Dictionary = {}
var title_label: Label
var current_highlight: String = ""

# 모달이 입력 이벤트 가로채기 (닫기/탐색 외에는 막지 않음)
func _ready() -> void:
	layer = 100
	_build_ui()
	visible = false
	set_process_unhandled_input(true)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				_navigate(-2)  # 한 열 위
				get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				_navigate(2)
				get_viewport().set_input_as_handled()
			KEY_LEFT, KEY_A:
				_navigate(-1)
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				_navigate(1)
				get_viewport().set_input_as_handled()
			KEY_ENTER, KEY_KP_ENTER, KEY_F:
				if current_highlight != "":
					_on_card_selected(current_highlight)
					get_viewport().set_input_as_handled()


func open(highlight_key: String = "") -> void:
	current_highlight = highlight_key
	_refresh()
	visible = true


func close() -> void:
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


# ---- 내부 ----

func _build_ui() -> void:
	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.anchor_left = 0.0
	dim.anchor_right = 1.0
	dim.anchor_top = 0.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.anchor_left = 0.0
	center.anchor_right = 1.0
	center.anchor_top = 0.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	panel = PanelContainer.new()
	panel.custom_minimum_size = PANEL_MIN_SIZE
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	title_label = Label.new()
	title_label.text = "맵 선택"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title_label)

	grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	vbox.add_child(grid)

	_build_buttons()

	var hint := Label.new()
	hint.text = "←→↑↓ / WASD: 이동   Enter/F: 선택   ESC: 닫기"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(1, 1, 1, 0.75)
	vbox.add_child(hint)


func _build_buttons() -> void:
	buttons.clear()
	for key in DataDBScript.get_map_selection_keys():
		var entry: Dictionary = DataDBScript.get_map_selection_entry(key)
		var btn := Button.new()
		btn.custom_minimum_size = BUTTON_MIN_SIZE
		btn.text = "%s\n%s" % [entry.get("label", key), entry.get("subtitle", "")]
		btn.set_meta("map_key", key)
		btn.focus_mode = Control.FOCUS_NONE  # 키보드 nav는 우리가 처리
		btn.pressed.connect(_on_card_selected.bind(key))
		grid.add_child(btn)
		buttons[key] = btn


func _refresh() -> void:
	for key in buttons.keys():
		var btn: Button = buttons[key]
		if key == current_highlight:
			btn.modulate = Color(1.0, 0.95, 0.6)
		else:
			btn.modulate = Color(1, 1, 1)


func _on_card_selected(key: String) -> void:
	if not DataDBScript.is_map_selection_key(key):
		return
	map_selected.emit(key)
	close()


func _navigate(delta: int) -> void:
	var keys := DataDBScript.get_map_selection_keys()
	if keys.is_empty():
		return
	var idx := keys.find(current_highlight)
	if idx < 0:
		current_highlight = String(keys[0])
	else:
		idx = (idx + delta) % keys.size()
		if idx < 0:
			idx += keys.size()
		current_highlight = String(keys[idx])
	_refresh()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()
