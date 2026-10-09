extends Control
## Presentation only. Main owns fish, currency, ticket price and saved decor.
const NauticalSkinScript := preload("res://scripts/ui/NauticalSkin.gd")
const Catalog := preload("res://scripts/data/AquariumCatalog.gd")
const DECOR_IDS := ["plant_narrow", "stone_medium", "shell"]
var game: Node
var skin := NauticalSkinScript.new()
var active_tab := 0
var selected_id := ""
var selected_decor := "plant_narrow"
var panel: PanelContainer
var heading: Label
var rows: VBoxContainer
var preview: TextureRect
var details: Label
var status: Label
var primary: Button
var secondary: Button
var ticket: Button
var tab_buttons: Array[Button] = []
var _signature := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", skin.style("dark"))
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	heading = Label.new()
	heading.text = "수족관 관리"
	heading.add_theme_font_size_override("font_size", 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	var close := _button("닫기  Esc", close_ledger)
	top.add_child(close)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	box.add_child(tabs)
	for index in 3:
		var button := _button(["가방", "전시 물고기", "수조 꾸미기"][index], _switch_tab.bind(index))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		tab_buttons.append(button)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	box.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 390
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var detail_box := VBoxContainer.new()
	detail_box.add_theme_constant_override("separation", 12)
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(detail_box)
	preview = TextureRect.new()
	preview.custom_minimum_size = Vector2(290,150)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_box.add_child(preview)
	details = Label.new()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_font_size_override("font_size", 16)
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_box.add_child(details)
	primary = _button("", _perform_primary)
	detail_box.add_child(primary)
	secondary = _button("", _perform_secondary)
	detail_box.add_child(secondary)
	var footer := HBoxContainer.new()
	box.add_child(footer)
	status = Label.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(status)
	ticket = _button("", _change_ticket)
	footer.add_child(ticket)
	hide()
	resized.connect(_layout)
	_layout()


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	skin.apply_button(button)
	button.pressed.connect(action)
	return button


func _layout() -> void:
	panel.size = Vector2(minf(960,size.x-48),minf(620,size.y-92))
	panel.position = (size-panel.size)*.5


func open_ledger() -> void:
	show()
	_layout()
	refresh()
	tab_buttons[active_tab].grab_focus()


func close_ledger() -> void:
	hide()
	get_viewport().gui_release_focus()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_ledger()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible or game == null:
		return
	var signature := "%s/%s/%s/%d/%d/%d" % [game.bag,game.aquarium,game.owned_decor_ids(),int(game.gold),game.ticket_price,active_tab]
	if signature != _signature:
		_signature = signature
		_update_details()


func _switch_tab(index: int) -> void:
	active_tab = index
	selected_id = ""
	refresh()


func refresh() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for index in tab_buttons.size():
		tab_buttons[index].add_theme_stylebox_override("normal", skin.style("focus" if index == active_tab else "normal"))
	var items: Array = DECOR_IDS if active_tab == 2 else game.bag if active_tab == 0 else game.aquarium
	if active_tab < 2 and not items.is_empty() and _selected_fish().is_empty():
		selected_id = String(items[0].get("individual_id", ""))
	for item in items:
		var is_decor := active_tab == 2
		var id := String(item) if is_decor else String(item.get("individual_id", ""))
		var label := String(Catalog.ITEMS[id]["label"]) if is_decor else "%s · %dcm" % [item["name"],item.get("size",0)]
		if is_decor:
			label += "  ·  설치됨" if game.owned_decor_ids().has(id) else "  ·  %dG" % Catalog.ITEMS[id]["cost"]
		var button := _button(label, _select.bind(id))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 66)
		button.icon = game.decor_texture(id) if is_decor else _fish_texture(item)
		button.custom_minimum_size = Vector2(370,64)
		if id == (selected_decor if is_decor else selected_id):
			button.add_theme_stylebox_override("normal",skin.style("focus"))
		rows.add_child(button)
	if items.is_empty():
		var empty := Label.new()
		empty.text = "가방이 비었습니다.\n물고기를 잡아 이곳에 데려오세요." if active_tab == 0 else "전시 중인 물고기가 없습니다.\n가방에서 물고기를 골라 전시하세요."
		rows.add_child(empty)
	_update_details()


func _select(id: String) -> void:
	if active_tab == 2:
		selected_decor = id
	else:
		selected_id = id
	refresh()


func _selected_fish() -> Dictionary:
	var items: Array = game.bag if active_tab == 0 else game.aquarium
	for fish in items:
		if String(fish.get("individual_id", "")) == selected_id:
			return fish
	return {}


func _fish_texture(fish: Dictionary) -> Texture2D:
	var asset: Dictionary = game.fish_asset(fish)
	if asset.is_empty():
		return null
	var texture := AtlasTexture.new()
	texture.atlas = asset["texture"]
	texture.region = game.fish_asset_region(asset)
	return texture


func _update_details() -> void:
	heading.text = "수족관 관리  ·  %dG" % int(game.gold)
	status.text = "전시 %d/%d · 방문객 %.0f명/분 · 수익 %.1fG/s\n%s" % [game.aquarium.size(),game.tank_limit,game.visitors_per_minute(),game.income_per_second(),game.status_text]
	ticket.text = "입장료 %dG  ·  변경" % game.ticket_price
	if active_tab == 2:
		var data: Dictionary = Catalog.ITEMS[selected_decor]
		var owned: bool = game.owned_decor_ids().has(selected_decor)
		preview.texture = game.decor_texture(selected_decor)
		details.text = "%s\n\n%s\n매력 +%d · 전시 수익 증가\n수조 안에 즉시 배치됩니다." % [data["label"],data["desc"],data["appeal"]]
		primary.text = "설치 완료" if owned else "구매 · %dG" % data["cost"]
		primary.disabled = owned or game.gold < int(data["cost"])
		secondary.visible = false
		return
	var fish := _selected_fish()
	preview.texture = _fish_texture(fish) if not fish.is_empty() else null
	primary.disabled = fish.is_empty() or (game.aquarium.size() >= game.tank_limit if active_tab == 0 else game.bag.size() >= 8)
	primary.text = "선택 물고기 전시" if active_tab == 0 else "가방으로 데려오기"
	secondary.visible = active_tab == 0
	secondary.disabled = fish.is_empty()
	secondary.text = "선택 물고기 판매 · %dG" % int(fish.get("value",0))
	if fish.is_empty():
		details.text = "물고기를 선택하세요."
		return
	details.text = "%s  ·  %dcm\n%s · %s\n\n전시 매력 %.1f\n판매가 %dG\n\n%s" % [fish["name"],fish.get("size",0),game.rarity_label(String(fish.get("rarity","common"))),game.habitat_label(String(fish.get("habitat","lake"))),float(fish.get("appeal",0))+float(fish.get("size",0))/36.0,fish.get("value",0),"같은 서식지 3마리를 모으면 전시 보너스가 붙습니다." if active_tab == 0 else "가방으로 회수하면 전시 수익과 세트 보너스가 바뀝니다."]


func _perform_primary() -> void:
	if active_tab == 2:
		game.buy_aquarium_decor(selected_decor)
	else:
		game.move_selected_fish(selected_id, active_tab == 0)
	refresh()


func _perform_secondary() -> void:
	game.sell_selected_fish(selected_id)
	refresh()


func _change_ticket() -> void:
	game.change_ticket_price()
	_update_details()
