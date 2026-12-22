extends Control
## The fish book: a wall of portraits on the left, the picked fish's page on the
## right with where it lives and what it bites on. A fish not met yet keeps its
## name and shows only its shape, but its fishing notes are open to read.
signal closed
## The picked fish swims in the aquarium: go and see it.
signal tank_requested(row: int)

const Kit := preload("res://ui/Kit.gd")
const SizeScale := preload("res://ui/SizeScale.gd")
const Portraits := preload("res://ui/FishPortraits.gd")
const BookHints := preload("res://scripts/records/BookHints.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Profile := preload("res://scripts/data/SanbitCatchProfile.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")
const CatchLogView := preload("res://scripts/records/CatchLogView.gd")

const COLUMNS := 5
const PAGE := 15
const FILTERS := [[&"all", "전체"], [&"here", "이 낚시터"], [&"met", "만난 물고기"], [&"unmet", "아직 못 만난"]]
const UNMET := "미발견"
const WEATHER_ICONS := {"clear": "sun", "overcast": "overcast", "rain": "rain", "fog": "fog"}
const THUMBS := 3

## The game (Lake): catalog, catches, place, hour and weather.
var game
var portraits: Portraits
var page := 0
var picked := 0
var filter := &"all"

var _rows: Array[int] = [] # Catalog rows the filter lets through.
var _best := {} # Catalog row -> its longest catch.
var _counts := {}
var _trophies := 0
var _in_tank := {}
var _progress := Label.new()
var _filters := {}
var _grid := GridContainer.new()
var _empty := Label.new()
var _previous: Button
var _next: Button
var _page_text := Label.new()
var _name := Label.new()
var _number := Label.new()
var _picture := TextureRect.new()
var _record := Label.new()
var _scale := SizeScale.new()
var _now := Label.new()
var _places := HBoxContainer.new()
var _more := Label.new()
var _table := GridContainer.new()
var _depth := Label.new()
var _notice := Label.new()
var _visit: Button


func _init() -> void:
	name = &"FishBook"
	hide()


func setup(owner_game, pictures: Portraits) -> void:
	game = owner_game
	portraits = pictures
	portraits.ready_for.connect(_portrait_ready)
	_build()


## Read the catches afresh and open on a page: the given fish's, or the first.
func open(row := -1) -> void:
	_read()
	filter = &"all"
	page = 0
	_sift()
	show()
	_pick(row if row >= 0 and row < game.f.catalog.size() else _rows[0] if not _rows.is_empty() else 0, true)


func close() -> void:
	hide()
	if portraits != null:
		portraits.drop_pending()


func pages() -> int:
	return maxi(1, ceili(float(_rows.size()) / PAGE))


func turn(step: int) -> void:
	var target := clampi(page + step, 0, pages() - 1)
	if target != page:
		page = target
		_pick(_rows[page * PAGE], true)


func show_filter(id: StringName) -> void:
	filter = id
	page = 0
	_sift()
	if not _rows.is_empty():
		picked = _rows[0]
	_pick(picked, true)


## Keys only; the pointer goes to the buttons. True when the event is used up.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		return true
	if not event is InputEventKey or not event.pressed or event.is_canceled() \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	match code:
		KEY_LEFT, KEY_A: _step(-1)
		KEY_RIGHT, KEY_D: _step(1)
		KEY_UP, KEY_W: _step(-COLUMNS)
		KEY_DOWN, KEY_S: _step(COLUMNS)
		KEY_PAGEUP: turn(-1)
		KEY_PAGEDOWN: turn(1)
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_J:
			if not event.echo:
				closed.emit()
		_: return false
	return true


## The page as lines, one per fish, as a screen reader hears its cards.
func page_text() -> String:
	return "\n".join(PackedStringArray(_grid.get_children().map(func(card: Button) -> String: return card.accessibility_name)))


func summary() -> String:
	return _progress.text


# --- What the pages say ---------------------------------------------------------

func _read() -> void:
	_best.clear()
	_counts.clear()
	_in_tank.clear()
	_trophies = 0
	for rec: Dictionary in game.catch_view():
		var id := int(rec.id)
		_counts[id] = int(_counts.get(id, 0)) + 1
		if not _best.has(id) or float(rec.cm) > float(_best[id].cm):
			_best[id] = rec
		if rec.get("place", "tank") == "tank":
			_in_tank[id] = true
		if SizeClass.of(id, float(rec.cm)) == SizeClass.TROPHY:
			_trophies += 1
	var met := 0
	for id: int in _counts:
		if id < game.f.catalog.size():
			met += 1
	_progress.text = "%d종 중 %d종 발견     트로피 %d마리" % [game.f.catalog.size(), met, _trophies]


func _sift() -> void:
	_rows.clear()
	for i: int in game.f.catalog.size():
		var keep := true
		match filter:
			&"here": keep = lives_here(i)
			&"met": keep = _counts.has(i)
			&"unmet": keep = not _counts.has(i)
		if keep:
			_rows.append(i)
	for id: StringName in _filters:
		var button: Button = _filters[id]
		Kit.dress(button, "leather" if id == filter else "wood", Vector2(16, 5))


func lives_here(row: int) -> bool:
	return BookHints.chance_at(game.w.species_weights(), game.f.catalog[row], row, game.f.catalog) > 0.0


func row_text(row: int) -> String:
	var hint := BookHints.line(game.f.catalog, row, game.catchable_species_weights)
	var out := "%02d     " % (row + 1)
	if not _counts.has(row):
		return out + UNMET + ("" if hint.is_empty() else BookHints.SEP + hint)
	var species: Dictionary = game.f.catalog[row]
	var notice := _notice_of(row)
	var cm := float(_best[row].cm)
	out += "%s    %s    최고 %.1f cm %s" % [species.name,
		"수심 %s~%s m" % [str(species.depth_min), str(species.depth_max)] if notice.is_empty() else "현실: " + notice,
		cm, SizeClass.NAMES[SizeClass.of(row, cm)]]
	return out if hint.is_empty() else out + "    " + hint


func _notice_of(row: int) -> String:
	return str((game.f.catalog[row].get("conservation", {}) as Dictionary).get("notice", ""))


## The angler's own longest one, or a grown fish of the species.
func _model_of(row: int) -> Dictionary:
	if _best.has(row):
		return _best[row]
	return {"id": row, "cm": float(Profile.nominal_cm_for(row)), "appearance_seed": 0}


func _key_of(row: int) -> String:
	var rec := _model_of(row)
	return "book:%d:%.1f:%d" % [row, float(rec.cm), int(rec.get("appearance_seed", 0))]


# --- Picking --------------------------------------------------------------------

func _step(step: int) -> void:
	var at := _rows.find(picked)
	if at < 0:
		return
	var to := at + step
	if to < 0 or to >= _rows.size():
		if absi(step) == 1:
			return
		to = clampi(to, 0, _rows.size() - 1)
		if to / COLUMNS == at / COLUMNS:
			return
	_pick(_rows[to])


func _pick(row: int, fresh := false) -> void:
	picked = row
	var at := _rows.find(row)
	var to := maxi(at, 0) / PAGE
	if fresh or to != page:
		page = to
		_fill_grid()
	for card: Button in _grid.get_children():
		(card.get_node("Mark") as Control).visible = int(card.get_meta(&"row")) == row
	_fill_page(row)


func _fill_grid() -> void:
	portraits.drop_pending()
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	# The picked fish's own portrait comes first.
	portraits.want(_key_of(picked), _model_of(picked))
	for i in range(page * PAGE, mini((page + 1) * PAGE, _rows.size())):
		_grid.add_child(_card(_rows[i]))
	_empty.visible = _rows.is_empty()
	_empty.text = "아직 만난 물고기가 없어요.\n물가로 나가 첫 물고기를 만나 보세요." if filter == &"met" else \
		"모든 물고기를 만났어요!" if filter == &"unmet" else ""
	_page_text.text = "%d / %d" % [page + 1, pages()]
	_previous.disabled = page <= 0
	_next.disabled = page >= pages() - 1


func _card(row: int) -> Button:
	var met: bool = _counts.has(row)
	var card := Button.new()
	card.set_meta(&"row", row)
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(140, 146)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.accessibility_name = row_text(row)
	for state: StringName in [&"normal", &"disabled", &"focus"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	card.add_theme_stylebox_override(&"hover", Kit.skin("wood", Color(1.1, 1.05, 1.0, 0.45)))
	card.add_theme_stylebox_override(&"pressed", Kit.skin("wood", Color(0.8, 0.8, 0.8, 0.6)))
	card.add_theme_stylebox_override(&"hover_pressed", Kit.skin("wood", Color(0.8, 0.8, 0.8, 0.6)))
	card.pressed.connect(_pick.bind(row))
	var mark := Panel.new()
	mark.name = &"Mark"
	mark.add_theme_stylebox_override(&"panel", Kit.skin("leather"))
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", 0)
	card.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	var picture := TextureRect.new()
	picture.name = &"Picture"
	_frame(picture, met)
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.texture = portraits.picture(_key_of(row))
	body.add_child(picture)
	_light(picture)
	portraits.want(_key_of(row), _model_of(row))
	var called := _ink(Label.new(), 17, Kit.CREAM if met else Kit.CREAM_SOFT)
	called.text = str(game.f.catalog[row].name) if met else UNMET
	called.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(called)
	var under := _ink(Label.new(), 14, Kit.CREAM_SOFT if met else Color("a4967f"))
	var cm := float(_best[row].cm) if met else 0.0
	if met:
		under.text = "%.1f cm  %s" % [cm, SizeClass.NAMES[SizeClass.of(row, cm)]]
	else: # Where to go and look for it.
		var places := BookHints.places_for(game.f.catalog, row, game.catchable_species_weights)
		under.text = "No. %d" % (row + 1) if places.is_empty() else places[0]
	under.clip_text = true
	if met and SizeClass.of(row, cm) == SizeClass.TROPHY:
		under.add_theme_color_override(&"font_color", Kit.GOLD)
	under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(under)
	return card


func _light(picture: TextureRect) -> void:
	var pool := Kit.glow()
	picture.add_child(pool)
	pool.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _frame(picture: TextureRect, met: bool) -> void:
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Only the shape of a fish not met yet.
	picture.self_modulate = Color.WHITE if met else Color(0.03, 0.02, 0.015, 0.72)


func _portrait_ready(key: String) -> void:
	if not visible:
		return
	for card: Button in _grid.get_children():
		if _key_of(int(card.get_meta(&"row"))) == key:
			(card.find_child("Picture", true, false) as TextureRect).texture = portraits.picture(key)
	if key == _key_of(picked):
		_picture.texture = portraits.picture(key)


# --- One fish's page ------------------------------------------------------------

func _fill_page(row: int) -> void:
	var catalog: Array = game.f.catalog
	var species: Dictionary = catalog[row]
	var id := str(species.get("species_id", ""))
	var met: bool = _counts.has(row)
	_name.text = str(species.name) if met else UNMET
	_number.text = "No. %d" % (row + 1)
	_frame(_picture, met)
	_picture.texture = portraits.picture(_key_of(row))
	var cm := float(_best[row].cm) if met else 0.0
	_record.text = "내 기록  %.1f cm     %d마리" % [cm, int(_counts[row])] if met else "아직 만나지 못했어요"
	_scale.show_length(row, cm)
	_now.text = _now_line(row, id)

	for child: Node in _places.get_children():
		child.free()
	var places := BookHints.ranked_places(catalog, row, game.catchable_species_weights)
	for place: Dictionary in places.slice(0, THUMBS):
		_places.add_child(_place(place, 106.0 if places.size() >= THUMBS else 150.0))
	_more.text = "" if places.size() <= THUMBS else "이 밖에 " + ", ".join(PackedStringArray(
		places.slice(THUMBS).map(func(place: Dictionary) -> String: return str(place.title))))
	_more.visible = not _more.text.is_empty()

	for child: Node in _table.get_children():
		child.free()
	var baits: Array = species.get("baits", [])
	_line("미끼", ["worm", "shrimp", "minnow", "lure"].map(func(bait: String) -> Array:
		return [CatchLogView.BAIT_WORDS[bait], bait, bait in baits]))
	var times := BookHints.best_times(id)
	_line("시간", GameClock.PERIODS.map(func(period: String) -> Array:
		return [GameClock.WORDS[period], "", GameClock.WORDS[period] in times]))
	var skies := BookHints.best_weathers(id)
	_line("날씨", Weathers.IDS.map(func(sky: String) -> Array:
		return [Weathers.WORDS[sky], WEATHER_ICONS[sky], Weathers.WORDS[sky] in skies]))
	var rig := BookHints.rig_for(id)
	_depth.text = "수심 %.1f~%.1f m" % [float(species.depth_min), float(species.depth_max)]
	if not rig.is_empty():
		_depth.text += "     %s     %s" % [rig.layer, rig.title]
	_notice.text = _notice_of(row) if met else ""
	_notice.visible = not _notice.text.is_empty()
	_visit.visible = _in_tank.has(row)


func _now_line(row: int, id: String) -> String:
	if not lives_here(row):
		return "지금 있는 %s에는 살지 않아요" % game.place_title()
	var lift := BookHints.lift(id, game.clock.period(), game.weather.current)
	if lift < 0.0:
		return "여기서 언제든 만날 수 있어요"
	return "지금 여기서 아주 잘 물어요" if lift >= 1.5 else "지금 여기서 만날 수 있어요" if lift >= 1.0 else "여기 살지만 지금은 뜸해요"


func _place(place: Dictionary, wide: float) -> Control:
	var here: bool = place.id == game.map_id
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := TextureRect.new()
	view.texture = load("res://ui/art/place_%s.webp" % place.id)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.custom_minimum_size = Vector2(wide, 60)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(view)
	var title := _ink(Label.new(), 14, Kit.GOLD if here else Kit.CREAM)
	title.text = str(place.title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	box.add_child(title)
	return box


## A heading and four cells, each [word, icon, liked].
func _line(heading: String, cells: Array) -> void:
	_table.add_child(_text(heading, 16, Kit.CREAM_SOFT))
	if not cells.any(func(cell: Array) -> bool: return cell[2]):
		var any := _text("가리지 않아요", 16, Kit.CREAM)
		any.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		any.custom_minimum_size.y = 38
		any.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_table.add_child(any)
		return
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 4)
	for cell: Array in cells:
		var liked: bool = cell[2]
		var box := PanelContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size = Vector2(66, 38)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_stylebox_override(&"panel", Kit.roomy("leather", Vector2(4, 2)) if liked else StyleBoxEmpty.new())
		var inside := HBoxContainer.new()
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		inside.add_theme_constant_override(&"separation", 3)
		inside.modulate.a = 1.0 if liked else 0.42
		if not str(cell[1]).is_empty():
			var icon := TextureRect.new()
			icon.texture = Kit.icon(cell[1])
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(22, 22)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inside.add_child(icon)
		inside.add_child(_text(cell[0], 15, Kit.CREAM if liked else Kit.CREAM_SOFT))
		box.add_child(inside)
		row.add_child(box)
	_table.add_child(row)


# --- Furniture ------------------------------------------------------------------

static func _ink(label: Label, font_size: int, color: Color) -> Label:
	return Kit.words(label, font_size, color)


static func _text(words: String, font_size: int, color: Color) -> Label:
	var label := _ink(Label.new(), font_size, color)
	label.text = words
	return label


func _button(words: String, action: Callable, sheet := "wood", room := Vector2(16, 6)) -> Button:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 18)
	Kit.dress(button, sheet, room)
	button.pressed.connect(action)
	return button


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var look := Theme.new()
	look.default_font = Kit.FONT
	theme = look
	var dark := ColorRect.new()
	dark.color = Color("060d10c4")
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var board := PanelContainer.new()
	board.add_theme_stylebox_override(&"panel", Kit.roomy("board", Vector2(44, 36)))
	board.custom_minimum_size = Vector2(1232, 684)
	middle.add_child(board)
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override(&"separation", 18)
	board.add_child(spread)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 8)
	spread.add_child(left)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 16)
	head.add_child(_text("어류 도감", 34, Kit.CREAM))
	_ink(_progress, 18, Kit.GOLD)
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_progress.size_flags_vertical = Control.SIZE_FILL
	head.add_child(_progress)
	var back := _button("돌아가기 (Esc)", closed.emit)
	back.name = &"Back"
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(back)
	left.add_child(head)
	var sieve := HBoxContainer.new()
	sieve.add_theme_constant_override(&"separation", 8)
	for item: Array in FILTERS:
		var button := _button(item[1], show_filter.bind(item[0]), "wood", Vector2(16, 5))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_filters[item[0]] = button
		sieve.add_child(button)
	left.add_child(sieve)
	_grid.columns = COLUMNS
	_grid.custom_minimum_size.y = 146 * 3 + 16
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 8)
	_grid.add_theme_constant_override(&"v_separation", 8)
	_ink(_empty, 22, Kit.CREAM)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var wall := MarginContainer.new()
	wall.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wall.add_child(_grid)
	wall.add_child(_empty)
	left.add_child(wall)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override(&"separation", 18)
	_previous = _button("이전 쪽", turn.bind(-1))
	_next = _button("다음 쪽", turn.bind(1))
	_ink(_page_text, 19, Kit.GOLD)
	_page_text.custom_minimum_size.x = 90
	_page_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for part: Control in [_previous, _page_text, _next]:
		foot.add_child(part)
	left.add_child(foot)

	var mat := PanelContainer.new()
	mat.name = &"Page"
	mat.custom_minimum_size.x = 388
	mat.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(22, 16)))
	spread.add_child(mat)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override(&"separation", 5)
	mat.add_child(sheet)
	var top := HBoxContainer.new()
	_ink(_name, 27, Kit.CREAM)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name)
	_ink(_number, 16, Kit.CREAM_SOFT)
	top.add_child(_number)
	_visit = _button("수족관에서 보기", func() -> void: tank_requested.emit(picked), "leather", Vector2(12, 4))
	_visit.custom_minimum_size.y = 40
	_visit.add_theme_font_size_override(&"font_size", 16)
	sheet.add_child(top)
	_picture.custom_minimum_size.y = 112
	_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_child(_picture)
	_light(_picture)
	_ink(_record, 18, Kit.CREAM)
	_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(_record)
	sheet.add_child(_scale)
	_ink(_now, 18, Kit.GOLD)
	_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(_now)
	_places.alignment = BoxContainer.ALIGNMENT_CENTER
	_places.add_theme_constant_override(&"separation", 6)
	sheet.add_child(_places)
	_ink(_more, 14, Kit.CREAM_SOFT)
	_more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet.add_child(_more)
	_table.columns = 2
	_table.add_theme_constant_override(&"h_separation", 10)
	_table.add_theme_constant_override(&"v_separation", 1)
	sheet.add_child(_table)
	_ink(_depth, 16, Kit.CREAM)
	_depth.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(_depth)
	_ink(_notice, 15, Kit.GOLD)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet.add_child(_notice)
	_visit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sheet.add_child(_visit)
