class_name AquariumInventoryUI
extends Control
##
# AquariumInventoryUI — 보유 장식 인벤토리.
# 클릭으로 "배치 모드" 활성화 → 수조 안에서 좌클릭하면 그 자리에 장식 배치.
##

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")

signal close_requested
signal place_requested(item_id: String, surface: int)

var _inventory: Dictionary = {}  # item_id -> count
var _editor: Node = null          # DecorationEditor (장착용)
var _active_item: String = ""

var _root: VBoxContainer = null
var _grid: GridContainer = null
var _label_status: Label = null


func _ready() -> void:
	_build_ui()


func set_inventory(inv: Dictionary) -> void:
	_inventory = inv
	_refresh()


func set_editor(e: Node) -> void:
	_editor = e


func _build_ui() -> void:
	custom_minimum_size = Vector2(280, 360)
	anchor_left = 1.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -300.0
	offset_top = 60.0
	offset_right = -10.0
	offset_bottom = -80.0

	var panel := PanelContainer.new()
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	add_child(panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.14, 0.92)
	sb.border_color = Color(0.4, 0.7, 0.9, 1.0)
	sb.set_border_width_all(2.0)
	sb.set_corner_radius_all(8.0)
	panel.add_theme_stylebox_override("panel", sb)

	_root = VBoxContainer.new()
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.offset_left = 8.0
	_root.offset_top = 8.0
	_root.offset_right = -8.0
	_root.offset_bottom = -8.0
	_root.add_theme_constant_override("separation", 4)
	panel.add_child(_root)

	var top := HBoxContainer.new()
	_root.add_child(top)
	var title := Label.new()
	title.text = "인벤토리"
	title.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0, 1.0))
	title.add_theme_font_size_override("font_size", 16)
	top.add_child(title)
	top.add_spacer(false)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(28, 28)
	close.pressed.connect(func(): visible = false; close_requested.emit())
	top.add_child(close)

	_label_status = Label.new()
	_label_status.text = "배치할 아이템을 선택하세요"
	_label_status.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 1.0))
	_label_status.add_theme_font_size_override("font_size", 11)
	_root.add_child(_label_status)

	_scroll := ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 2
	_scroll.add_child(_grid)


var _scroll: ScrollContainer = null


func _refresh() -> void:
	if _grid == null:
		return
	for c in _grid.get_children():
		c.queue_free()

	if _inventory.is_empty():
		var empty := Label.new()
		empty.text = "보유한 장식이 없습니다.\n샵에서 구매하세요."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7, 1.0))
		_grid.add_child(empty)
		return

	for iid in _inventory.keys():
		var cnt: int = int(_inventory[iid])
		if cnt <= 0:
			continue
		var info: Dictionary = AquariumCatalogScript.ITEMS.get(iid, {})
		var card := Button.new()
		card.custom_minimum_size = Vector2(120, 64)
		var label_text: String = "%s\nx%d" % [String(info.get("label", iid)), cnt]
		card.text = label_text
		card.pressed.connect(_on_item_pressed.bind(iid))
		if iid == _active_item:
			card.modulate = Color(1.2, 1.2, 0.8, 1.0)
		_grid.add_child(card)


func _on_item_pressed(item_id: String) -> void:
	_active_item = item_id
	var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
	var surfaces: Array = info.get("surfaces", [AquariumDataRef.Surface.FLOOR])
	var default_surface: int = int(surfaces[0])
	if _editor != null:
		_editor.set_place_item_id(item_id, default_surface)
		_editor.set_enabled(true)
	if _label_status != null:
		_label_status.text = "수조 안을 좌클릭해 %s 배치" % String(info.get("label", item_id))
	place_requested.emit(item_id, default_surface)
	_refresh()
