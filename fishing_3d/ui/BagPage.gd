extends "res://ui/Page.gd"
## The bag (I): every fish kept in it, the newest first, each with its own
## portrait, length and weight, and the picked one large beside them.

const Purse := preload("res://scripts/shop/Purse.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Sheet := preload("res://ui/FishSheet.gd")
const FishFacts := preload("res://scripts/aquarium/AquariumFishFacts.gd")
const COLUMNS := 5
const PAGE := COLUMNS * 5
const RARITY := {"common": "일반", "uncommon": "고급", "rare": "희귀"}

var game
var portraits
var page := 0
## Which of the kept fish is shown large.
var picked := 0
var _kept: Array = []
var _grid := GridContainer.new()
var _empty: Label
var _sheet: Sheet
var _previous: Button
var _next: Button
var _page_text: Label


func setup(owner_game, pictures) -> void:
	game = owner_game
	portraits = pictures
	portraits.ready_for.connect(_portrait_ready)
	name = &"BagPage"
	frame("어망")
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override(&"separation", 16)
	body.add_child(spread)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	spread.add_child(column)
	_sheet = Sheet.new()
	_sheet.name = &"Page"
	_sheet.custom_minimum_size.x = 404
	spread.add_child(_sheet)
	_grid.columns = COLUMNS
	_grid.size_flags_vertical = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 6)
	_grid.add_theme_constant_override(&"v_separation", 6)
	column.add_child(_grid)
	_empty = say("어망에 물고기가 없어요", 20, Kit.CREAM_SOFT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_empty)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override(&"separation", 18)
	column.add_child(foot)
	_previous = button("◀", turn.bind(-1))
	_next = button("▶", turn.bind(1))
	_page_text = say("", 17)
	_page_text.custom_minimum_size.x = 70
	_page_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for one: Control in [_previous, _page_text, _next]: foot.add_child(one)


func open() -> void:
	_kept = game.f.purse.sale_rows(game.f.catalog) if game.f.purse!=null else game.catch_view().filter(func(rec: Dictionary) -> bool: return rec.get("place", "tank") == "bag" and int(rec.id) < game.f.catalog.size())
	_empty.text = "지갑 파일을 읽지 못했어요" if game.f.purse!=null and game.f.purse.locked else "어망에 물고기가 없어요"
	_kept.reverse()
	page = 0
	picked = 0
	note.text = "%d / %d" % [game.f.purse.keepnet.size(), Purse.KEEPNET_CAPACITY] if game.f.purse!=null else "어망 물고기 %d마리" % _kept.size()
	show()
	_fill()


func close() -> void:
	if visible and portraits != null: portraits.drop_pending()
	hide()


func pages() -> int:
	return maxi(1, ceili(float(_kept.size()) / PAGE))


func turn(step: int) -> void:
	var to := clampi(page + step, 0, pages() - 1)
	if to == page: return
	page = to
	picked = page * PAGE
	_fill()


## Shows one of the kept fish, on its own page of the bag.
func pick(at: int) -> void:
	at = clampi(at, 0, maxi(0, _kept.size() - 1))
	if at == picked: return
	picked = at
	if picked / PAGE != page:
		page = picked / PAGE
		_fill()
	else: _show_picked()


## Keys and the wheel; the pointer goes to the buttons. True when used up.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		return true
	if not event is InputEventKey or not event.pressed or event.is_canceled() \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	match event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode:
		KEY_LEFT, KEY_A: pick(picked - 1)
		KEY_RIGHT, KEY_D: pick(picked + 1)
		KEY_UP, KEY_W: if picked >= COLUMNS: pick(picked - COLUMNS)
		KEY_DOWN, KEY_S: if picked + COLUMNS < _kept.size(): pick(picked + COLUMNS)
		KEY_PAGEUP: turn(-1)
		KEY_PAGEDOWN: turn(1)
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_I:
			if not event.echo: closed.emit()
		_: return false
	return true


## The page as lines, one per fish, as a screen reader hears its cards.
func page_text() -> String:
	return "\n".join(PackedStringArray(_grid.get_children().filter(func(card: Control) -> bool: return card.has_meta(&"key")).map(func(card: Control) -> String: return card.accessibility_name)))


static func _key_of(rec: Dictionary) -> String:
	return "book:%d:%.1f:%d" % [int(rec.id), float(rec.cm), int(rec.get("appearance_seed", 0))]


func _fill() -> void:
	portraits.drop_pending()
	for old in _grid.get_children():
		_grid.remove_child(old)
		old.queue_free()
	var shown := _kept.slice(page * PAGE, (page + 1) * PAGE)
	for i in shown.size(): _grid.add_child(_card(shown[i], page * PAGE + i))
	# A short page keeps its cards the size of a full one's.
	for i in PAGE - shown.size() if not shown.is_empty() else 0:
		var gap := Control.new()
		gap.custom_minimum_size.y = 84
		gap.size_flags_horizontal = SIZE_EXPAND_FILL
		gap.size_flags_vertical = SIZE_EXPAND_FILL
		_grid.add_child(gap)
	_grid.visible = not shown.is_empty()
	_empty.visible = shown.is_empty()
	_page_text.text = "%d / %d" % [page + 1, pages()]
	_previous.disabled = page <= 0
	_next.disabled = page >= pages() - 1
	for one: Control in [_previous, _page_text, _next]: one.visible = pages() > 1
	_sheet.visible = not shown.is_empty()
	_show_picked()


## The picked fish, large, with what is known of it.
func _show_picked() -> void:
	if _kept.is_empty(): return
	for card in _grid.get_children():
		if card.has_meta(&"at"):
			card.add_theme_stylebox_override(&"panel", Kit.roomy("leather" if card.get_meta(&"at") == picked else "hide", Vector2(5, 4)))
	var rec: Dictionary = _kept[picked]
	var id := int(rec.id)
	var cm := float(rec.cm)
	var species: Dictionary = game.f.catalog[id]
	_sheet.title.text = str(species.name)
	_sheet.note.text = "%d / %d" % [picked + 1, _kept.size()]
	_sheet.picture.texture = portraits.picture(_key_of(rec))
	_sheet.size_scale.show_length(id, cm)
	_sheet.clear_rows()
	_sheet.add_row("길이", "%.1f cm" % cm)
	var grams := float(rec.get("grams", 0))
	if grams > 0.0: _sheet.add_row("무게", "%.2f kg" % (grams * .001) if grams >= 1000.0 else "%d g" % int(grams))
	_sheet.add_row("크기", SizeClass.NAMES[SizeClass.of(id, cm)], Kit.GOLD if SizeClass.of(id, cm) == SizeClass.TROPHY else Kit.CREAM)
	_sheet.add_row("희귀도", RARITY.get(str(species.get("rarity", "common")), "일반"))
	if rec.has("freshness"):
		_sheet.add_row("신선도", "%d%%" % Purse.freshness_percent(float(rec.freshness)))
		_sheet.add_row("지금 값", Purse.won(int(rec.value)))
	# The log's best counts the fish let go as well, as its own page does.
	var name_id := str(species.get("species_id", ""))
	var best := cm
	for other: Dictionary in game.catch_view():
		if int(other.id) == id: best = maxf(best, float(other.cm))
	if game.f.catch_log != null: best = maxf(best, float(game.f.catch_log.best(name_id).get("cm", 0.0)))
	_sheet.add_row("최고 길이", "이 물고기가 가장 길어요" if best - cm < .05 else "%.1f cm" % best)
	var met: String = FishFacts._met(name_id, cm, game.f.catch_log)
	if not met.is_empty(): _sheet.add_row("잡은 곳", met)


func _card(rec: Dictionary, at: int) -> Control:
	var id := int(rec.id)
	var cm := float(rec.cm)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(5, 4)))
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.size_flags_vertical = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 1)
	card.add_child(column)
	var picture := TextureRect.new()
	picture.name = &"Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.custom_minimum_size.y=24
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	card.set_meta(&"key", _key_of(rec))
	card.set_meta(&"at", at)
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: pick(at))
	picture.texture = portraits.picture(_key_of(rec))
	portraits.want(_key_of(rec), rec)
	column.add_child(picture)
	var called := say(str(game.f.catalog[id].name), 14, Kit.CREAM, true)
	called.clip_text=true
	called.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	called.tooltip_text=called.text
	column.add_child(called)
	var size_text:="%.1f cm" % cm
	if rec.has("freshness"):
		size_text+=" · %d%%"%Purse.freshness_percent(float(rec.freshness))
	var figures:=say(size_text,12,Kit.CREAM_SOFT)
	figures.clip_text=true
	column.add_child(figures)
	card.accessibility_name="%s     %s"%[called.text,size_text]
	if rec.has("freshness"):
		var price:=Purse.won(int(rec.value))
		var label:=say(price,13,Kit.GOLD)
		label.clip_text=true
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text=price
		column.add_child(label)
		card.accessibility_name+="     신선도 %d%%     %s"%[Purse.freshness_percent(float(rec.freshness)),price]

	return card


func _portrait_ready(key: String) -> void:
	if not visible: return
	for card in _grid.get_children():
		if card.get_meta(&"key", "") == key:
			(card.find_child("Picture", true, false) as TextureRect).texture = portraits.picture(key)
	if not _kept.is_empty() and _key_of(_kept[picked]) == key: _sheet.picture.texture = portraits.picture(key)
