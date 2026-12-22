extends "res://ui/Page.gd"
## The bag (I): every fish kept in it, the newest first, each with its own
## portrait, length and weight.

const SizeClass := preload("res://scripts/data/SizeClass.gd")
const COLUMNS := 5
const PAGE := 15

var game
var portraits
var page := 0
var _kept: Array = []
var _grid := GridContainer.new()
var _empty: Label
var _previous: Button
var _next: Button
var _page_text: Label


func setup(owner_game, pictures) -> void:
	game = owner_game
	portraits = pictures
	portraits.ready_for.connect(_portrait_ready)
	name = &"BagPage"
	frame("가방")
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 16)
	body.add_child(column)
	_grid.columns = COLUMNS
	_grid.size_flags_vertical = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 14)
	_grid.add_theme_constant_override(&"v_separation", 14)
	column.add_child(_grid)
	_empty = say("보관한 물고기가 없어요", 20, Kit.CREAM_SOFT)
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
	_kept = game.catch_view().filter(func(rec: Dictionary) -> bool: return rec.get("place", "tank") == "bag" and int(rec.id) < game.f.catalog.size())
	_kept.reverse()
	page = 0
	note.text = "보관한 물고기 %d마리" % _kept.size()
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
	_fill()


## Keys and the wheel; the pointer goes to the buttons. True when used up.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		return true
	if not event is InputEventKey or not event.pressed or event.is_canceled() \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	match event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode:
		KEY_LEFT, KEY_A, KEY_PAGEUP: turn(-1)
		KEY_RIGHT, KEY_D, KEY_PAGEDOWN: turn(1)
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_I:
			if not event.echo: closed.emit()
		_: return false
	return true


## The page as lines, one per fish, as a screen reader hears its cards.
func page_text() -> String:
	return "\n".join(PackedStringArray(_grid.get_children().map(func(card: Control) -> String: return card.accessibility_name)))


static func _key_of(rec: Dictionary) -> String:
	return "book:%d:%.1f:%d" % [int(rec.id), float(rec.cm), int(rec.get("appearance_seed", 0))]


func _fill() -> void:
	portraits.drop_pending()
	for old in _grid.get_children():
		_grid.remove_child(old)
		old.queue_free()
	var shown := _kept.slice(page * PAGE, (page + 1) * PAGE)
	for rec: Dictionary in shown: _grid.add_child(_card(rec))
	# A short page keeps its cards the size of a full one's.
	for i in PAGE - shown.size() if not shown.is_empty() else 0:
		var gap := Control.new()
		gap.size_flags_horizontal = SIZE_EXPAND_FILL
		gap.size_flags_vertical = SIZE_EXPAND_FILL
		_grid.add_child(gap)
	_grid.visible = not shown.is_empty()
	_empty.visible = shown.is_empty()
	_page_text.text = "%d / %d" % [page + 1, pages()]
	_previous.disabled = page <= 0
	_next.disabled = page >= pages() - 1
	for one: Control in [_previous, _page_text, _next]: one.visible = pages() > 1


func _card(rec: Dictionary) -> Control:
	var id := int(rec.id)
	var cm := float(rec.cm)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(12, 10)))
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
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	card.set_meta(&"key", _key_of(rec))
	picture.texture = portraits.picture(_key_of(rec))
	portraits.want(_key_of(rec), rec)
	column.add_child(picture)
	var grade: String = SizeClass.NAMES[SizeClass.of(id, cm)]
	var called := say(str(game.f.catalog[id].name), 17, Kit.CREAM, true)
	column.add_child(called)
	var grams := float(rec.get("grams", 0))
	var size_text := "%.1f cm" % cm
	if grams > 0.0: size_text += "    %.2f kg" % (grams * .001) if grams >= 1000.0 else "    %d g" % int(grams)
	var row := HBoxContainer.new()
	column.add_child(row)
	var figures := say(size_text, 14, Kit.CREAM_SOFT)
	figures.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(figures)
	row.add_child(say(grade, 14, Kit.GOLD if SizeClass.of(id, cm) == SizeClass.TROPHY else Kit.CREAM_SOFT))
	card.accessibility_name = "%s     %s     %s" % [called.text, size_text, grade]
	return card


func _portrait_ready(key: String) -> void:
	if not visible: return
	for card in _grid.get_children():
		if card.get_meta(&"key", "") == key:
			(card.find_child("Picture", true, false) as TextureRect).texture = portraits.picture(key)
