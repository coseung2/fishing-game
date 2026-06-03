class_name AquariumShopUI
extends Control
##
# AquariumShopUI — 장식 샵 UI.
# 카테고리 탭 + 아이템 그리드 + 가격 + 구매 버튼.
# 구매 시 코인 차감, 인벤토리에 1개 추가.
##

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")

signal purchased(item_id: String)
signal close_requested

var _inventory: Dictionary = {}     # item_id -> count
var _coin_provider: Callable = Callable()  # () -> int
var _coin_setter: Callable = Callable()    # (int) -> void
var _inventory_setter: Callable = Callable()  # (item_id, delta) -> bool

var _root: VBoxContainer = null
var _tabs: HBoxContainer = null
var _grid: GridContainer = null
var _label_coins: Label = null
var _active_category: String = "rock"
var _btn_close: Button = null


func _ready() -> void:
	_build_ui()


func set_providers(coin_get: Callable, coin_set: Callable,
		inventory_set: Callable) -> void:
	_coin_provider = coin_get
	_coin_setter = coin_set
	_inventory_setter = inventory_set


func set_inventory(inv: Dictionary) -> void:
	_inventory = inv
	_refresh()


func _build_ui() -> void:
	custom_minimum_size = Vector2(680, 360)
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -340.0
	offset_top = -180.0
	offset_right = 340.0
	offset_bottom = 180.0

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
	_root.offset_left = 12.0
	_root.offset_top = 12.0
	_root.offset_right = -12.0
	_root.offset_bottom = -12.0
	_root.add_theme_constant_override("separation", 8)
	panel.add_child(_root)

	# 상단: 제목 + 코인 + 닫기
	var top := HBoxContainer.new()
	_root.add_child(top)
	var title := Label.new()
	title.text = "수족관 샵"
	title.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0, 1.0))
	title.add_theme_font_size_override("font_size", 20)
	top.add_child(title)
	top.add_spacer(false)
	_label_coins = Label.new()
	_label_coins.text = "🪙 --"
	_label_coins.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	_label_coins.add_theme_font_size_override("font_size", 18)
	top.add_child(_label_coins)
	_btn_close = Button.new()
	_btn_close.text = "✕"
	_btn_close.custom_minimum_size = Vector2(36, 36)
	_btn_close.pressed.connect(_on_close)
	top.add_child(_btn_close)

	# 카테고리 탭
	_tabs = HBoxContainer.new()
	_root.add_child(_tabs)
	for cat in AquariumCatalogScript.CATEGORIES:
		var b := Button.new()
		b.text = AquariumCatalogScript.CATEGORY_LABELS.get(cat, cat)
		b.toggle_mode = true
		b.button_pressed = (cat == _active_category)
		b.pressed.connect(_on_category_pressed.bind(cat))
		_tabs.add_child(b)

	# 아이템 그리드
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(_grid)


func _on_category_pressed(cat: String) -> void:
	_active_category = cat
	for c in _tabs.get_children():
		if c is Button and c.text == AquariumCatalogScript.CATEGORY_LABELS.get(cat, cat):
			c.button_pressed = true
		elif c is Button:
			c.button_pressed = false
	_refresh()


func _refresh() -> void:
	if _grid == null:
		return
	for c in _grid.get_children():
		c.queue_free()

	var ids: Array[String] = AquariumCatalogScript.list_category(_active_category)
	for iid in ids:
		var info: Dictionary = AquariumCatalogScript.ITEMS[iid]
		_grid.add_child(_build_item_card(iid, info))

	if _label_coins != null and _coin_provider.is_valid():
		_label_coins.text = "🪙 %d" % _coin_provider.call()


func _build_item_card(item_id: String, info: Dictionary) -> Control:
	var card := VBoxContainer.new()
	card.custom_minimum_size = Vector2(200, 130)

	# 이름
	var lbl := Label.new()
	lbl.text = String(info.get("label", item_id))
	lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 1.0))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(lbl)

	# 설명
	var desc := Label.new()
	desc.text = String(info.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(190, 0)
	desc.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85, 1.0))
	desc.add_theme_font_size_override("font_size", 11)
	card.add_child(desc)

	# 가격
	var cost: int = int(info.get("cost", 0))
	var price := Label.new()
	price.text = "🪙 %d" % cost
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	card.add_child(price)

	# 구매 버튼
	var buy := Button.new()
	buy.text = "구매"
	buy.pressed.connect(_on_buy_pressed.bind(item_id, cost))
	card.add_child(buy)

	return card


func _on_buy_pressed(item_id: String, cost: int) -> void:
	if not _coin_provider.is_valid() or not _coin_setter.is_valid():
		return
	var current: int = int(_coin_provider.call())
	if current < cost:
		# TODO: 살짝 흔들거나 "코인 부족" 텍스트
		return
	_coin_setter.call(current - cost)
	if _inventory_setter.is_valid():
		_inventory_setter.call(item_id, +1)
	_inventory[item_id] = int(_inventory.get(item_id, 0)) + 1
	purchased.emit(item_id)
	_refresh()


func _on_close() -> void:
	visible = false
	close_requested.emit()
