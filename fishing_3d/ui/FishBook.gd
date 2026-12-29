extends "res://ui/Page.gd"
## The fish book: a wall of portraits on the left, the picked fish's page on the
## right with where it lives and what it bites on. A fish not met yet keeps its
## name and shows only its shape, but its fishing notes are open to read.
## The picked fish swims in the aquarium: go and see it.
signal tank_requested(row: int)

const Sheet := preload("res://ui/FishSheet.gd")
const Portraits := preload("res://ui/FishPortraits.gd")
const FishStamp := preload("res://ui/FishStamp.gd")
const MarketStamps := preload("res://scripts/shop/MarketStamps.gd")
const BookHints := preload("res://scripts/records/BookHints.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Profile := preload("res://scripts/data/SanbitCatchProfile.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")
const CatchLogView := preload("res://scripts/records/CatchLogView.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")

const COLUMNS := 5
const PAGE := 15
const FILTERS := [[&"all", "전체"], [&"here", "이 낚시터"], [&"met", "만난 물고기"], [&"unmet", "아직 못 만난"], [&"tank", "수족관"]]
const UNMET := "미발견"
const WEATHER_ICONS := {"clear": "sun", "overcast": "overcast", "rain": "rain", "fog": "fog"}
const THUMBS := 3
const CARD_HEIGHT := 138
const ROW_HEIGHT := 38

## The game (Lake): catalog, catches, place, hour and weather.
var game
var portraits: Portraits
var stamps
var page := 0
var picked := 0
var filter := &"all"

var _rows: Array[int] = [] # Catalog rows the filter lets through.
var _best := {} # Catalog row -> its longest catch.
var _counts := {}
var _trophies := 0
var _in_tank := {}
var _progress: Label
var _stamps_mark: Label
var _stamp
var _filters := {}
var _grid := GridContainer.new()
var _empty := Label.new()
var _left := VBoxContainer.new()
var _previous: Button
var _next: Button
var _page_text := Label.new()
var _sheet: Sheet
var _name: Label
var _number: Label
var _picture: TextureRect
var _record: Label
var _scale
var _now: Label
var _places: HBoxContainer
var _more: Label
var _table: GridContainer
var _depth: Label
var _notice: Label
var _visit: Button


func _init() -> void:
	name = &"FishBook"
	hide()


func setup(owner_game, pictures: Portraits, earned_stamps = null) -> void:
	game = owner_game
	portraits = pictures
	stamps = earned_stamps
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
	# Shut already: the pictures still waiting are another page's.
	var was := visible
	hide()
	if was and portraits != null:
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
	if _stamps_mark != null:
		var stamped: int = stamps.count(game.f.catalog) if stamps != null else 0
		_stamps_mark.text = "위판장 %d/%d" % [stamped, MarketStamps.known_in(game.f.catalog).size()]


func _sift() -> void:
	_rows.clear()
	for i: int in game.f.catalog.size():
		var keep := true
		match filter:
			&"here": keep = lives_here(i)
			&"met": keep = _counts.has(i)
			&"unmet": keep = not _counts.has(i)
			&"tank": keep = _in_tank.has(i)
		if keep:
			_rows.append(i)
	for id: StringName in _filters:
		var button: Button = _filters[id]
		Kit.dress(button, "leather" if id == filter else "wood", Vector2(12, 6))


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
		"모든 물고기를 만났어요!" if filter == &"unmet" else \
		"수족관에 사는 물고기가 없어요." if filter == &"tank" else ""
	_page_text.text = "%d / %d" % [page + 1, pages()]
	_previous.disabled = page <= 0
	_next.disabled = page >= pages() - 1


func _card(row: int) -> Button:
	var met: bool = _counts.has(row)
	var card := Button.new()
	card.set_meta(&"row", row)
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(0, CARD_HEIGHT)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.accessibility_name = row_text(row)
	for state: StringName in [&"normal", &"disabled", &"focus"]:
		card.add_theme_stylebox_override(state, Kit.faint())
	card.add_theme_stylebox_override(&"hover", Kit.skin("leather", Color(1.16, 1.12, 1.06, 0.5)))
	card.add_theme_stylebox_override(&"pressed", Kit.skin("leather", Color(0.8, 0.8, 0.8, 0.6)))
	card.add_theme_stylebox_override(&"hover_pressed", Kit.skin("leather", Color(0.8, 0.8, 0.8, 0.6)))
	card.pressed.connect(_pick.bind(row))
	var mark := Panel.new()
	mark.name = &"Mark"
	mark.add_theme_stylebox_override(&"panel", Kit.skin("leather"))
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override(&"separation", 0)
	card.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	var picture := TextureRect.new()
	picture.name = &"Picture"
	_frame(picture, met)
	picture.custom_minimum_size.y = 76
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.texture = portraits.picture(_key_of(row))
	body.add_child(picture)
	_light(picture)
	portraits.want(_key_of(row), _model_of(row))
	var gap := Control.new()
	gap.custom_minimum_size.y = 2
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(gap)
	var called := _ink(Label.new(), 17, Kit.CREAM if met else Kit.CREAM_SOFT)
	called.add_theme_font_override(&"font", Kit.BOLD)
	called.text = str(game.f.catalog[row].name) if met else UNMET
	called.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(called)
	var under := _ink(Label.new(), 14, Kit.CREAM_SOFT)
	var cm := float(_best[row].cm) if met else 0.0
	if met:
		under.text = "%.1f cm  %s" % [cm, SizeClass.NAMES[SizeClass.of(row, cm)]]
	else: # Where to go and look for it.
		var places := BookHints.places_for(game.f.catalog, row, game.catchable_species_weights)
		under.text = "No. %d" % (row + 1) if places.is_empty() else places[0]
	under.clip_text = true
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
	_stamp.set_stamp(stamps.stamp(id) if stamps != null else {})
	_sheet.clear_rows()
	_record = _sheet.add_row("기록", "내 기록  %.1f cm     %d마리" % [cm, int(_counts[row])] if met else "아직 만나지 못했어요")
	_scale.show_length(row, cm)
	_now = _sheet.add_row("지금", _now_line(row, id), Kit.GOLD)
	_places_row(catalog, row)
	# Only what it likes: all seven would be too small to read.
	_line("미끼", Baits.liked(species, not game.f.schools.stations.is_empty() or game.map_id in Baits.TOLD_AT).map(func(bait: String) -> Array:
		return [CatchLogView.BAIT_WORDS[bait], bait, true]))
	var times := BookHints.best_times(id)
	_line("시간", GameClock.PERIODS.map(func(period: String) -> Array:
		return [GameClock.WORDS[period], "", GameClock.WORDS[period] in times]))
	var skies := BookHints.best_weathers(id)
	_line("날씨", Weathers.IDS.map(func(sky: String) -> Array:
		return [Weathers.WORDS[sky], WEATHER_ICONS[sky], Weathers.WORDS[sky] in skies]))
	var rig := BookHints.rig_for(id)
	var rig_text := "%.1f~%.1f m" % [float(species.depth_min), float(species.depth_max)]
	if not rig.is_empty():
		rig_text += " · %s · %s" % [rig.layer, rig.title]
	_depth = _sheet.add_row("채비", rig_text)
	var notice := _notice_of(row) if met else ""
	_notice = _sheet.add_row("보호종", notice, Kit.GOLD) if not notice.is_empty() else null
	_visit.visible = _in_tank.has(row)


func _places_row(catalog: Array, row: int) -> void:
	var places := BookHints.ranked_places(catalog, row, game.catchable_species_weights)
	_places = HBoxContainer.new()
	_places.add_theme_constant_override(&"separation", 8)
	var wide := 150.0 if places.size() <= 1 else 120.0 if places.size() == 2 else 80.0
	for place: Dictionary in places.slice(0, THUMBS):
		_places.add_child(_place(place, wide))
	_more = _ink(Label.new(), 14, Kit.CREAM_SOFT)
	_more.text = "" if places.size() <= THUMBS else "이 밖에 " + ", ".join(PackedStringArray(
		places.slice(THUMBS).map(func(place: Dictionary) -> String: return str(place.title))))
	_more.visible = not _more.text.is_empty()
	_more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 2)
	box.add_child(_places)
	box.add_child(_more)
	_sheet.add_control_row("사는 곳", box, true)


func _now_line(row: int, id: String) -> String:
	if not lives_here(row):
		return "지금 있는 %s에는 살지 않아요" % game.place_title()
	if not game.f.schools.about(row):
		return "여기 살지만 오늘은 거의 보이지 않아요"
	if not game.f.schools.about(row, game.clock.period()):
		return "새벽과 저녁에만 나타나요"
	var lift := BookHints.lift(id, game.clock.period(), game.weather.current)
	if lift < 0.0:
		return "여기서 언제든 만날 수 있어요"
	return "지금 여기서 아주 잘 물어요" if lift >= 1.5 else "지금 여기서 만날 수 있어요" if lift >= 1.0 else "여기 살지만 지금은 뜸해요"


func _place(place: Dictionary, wide: float) -> Control:
	var here: bool = place.id == game.map_id
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = wide
	box.add_theme_constant_override(&"separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := TextureRect.new()
	view.texture = load("res://ui/art/place_%s.webp" % place.id)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.custom_minimum_size = Vector2(wide, 56)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(view)
	var title := _ink(Label.new(), 14, Kit.CREAM if here else Kit.CREAM_SOFT)
	title.text = _place_title(str(place.title), wide)
	# A long place name takes the cell's width and wraps at its words; it never
	# runs into the next place or stops halfway through a name.
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	title.custom_minimum_size.x = wide
	title.size_flags_horizontal = Control.SIZE_FILL
	box.add_child(title)
	return box


## Keeps place words together when a cell is narrow, splitting at a space.
static func _place_title(text: String, wide: float) -> String:
	if wide <= 0.0 or Kit.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x <= wide: return text
	var lines := PackedStringArray()
	var line := ""
	for word: String in text.split(" ", false):
		var next_line := word if line.is_empty() else line + " " + word
		if not line.is_empty() and Kit.FONT.get_string_size(next_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > wide:
			lines.append(line)
			line = word
		else:
			line = next_line
	if not line.is_empty(): lines.append(line)
	return "\n".join(lines)


## A heading and four cells, each [word, icon, liked].
func _line(heading: String, cells: Array) -> void:
	if not cells.any(func(cell: Array) -> bool: return cell[2]):
		var any := _text("가리지 않아요", 17, Kit.CREAM)
		any.custom_minimum_size.y = ROW_HEIGHT
		any.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_sheet.add_control_row(heading, any)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	row.custom_minimum_size.y = ROW_HEIGHT
	for cell: Array in cells:
		var liked: bool = cell[2]
		var box := PanelContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size.y = ROW_HEIGHT
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_stylebox_override(&"panel", Kit.roomy("leather", Vector2(2, 2)) if liked else Kit.faint("leather", Vector2(2, 2)))
		var inside := HBoxContainer.new()
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		inside.add_theme_constant_override(&"separation", 2)
		inside.modulate.a = 1.0 if liked else 0.58
		if not str(cell[1]).is_empty():
			var icon := TextureRect.new()
			icon.texture = Kit.icon(cell[1])
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(18, 18)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inside.add_child(icon)
		inside.add_child(_text(cell[0], 14, Kit.CREAM if liked else Kit.CREAM_SOFT))
		box.add_child(inside)
		row.add_child(box)
	_sheet.add_control_row(heading, row)


# --- Furniture ------------------------------------------------------------------

static func _ink(label: Label, font_size: int, color: Color) -> Label:
	return Kit.words(label, font_size, color)


static func _text(words: String, font_size: int, color: Color) -> Label:
	var label := _ink(Label.new(), font_size, color)
	label.text = words
	return label


func _button(words: String, action: Callable, sheet := "wood", room := Vector2(8, 6)) -> Button:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = ROW_HEIGHT
	button.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(button, sheet, room)
	button.pressed.connect(action)
	return button


func _build() -> void:
	frame("어류 도감")
	_progress = note
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override(&"separation", 24)
	body.add_child(spread)

	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.add_theme_constant_override(&"separation", 8)
	spread.add_child(_left)
	_stamps_mark = _text("", 14, Kit.CREAM_SOFT)
	_stamps_mark.name = &"Stamps"
	_left.add_child(_stamps_mark)
	var sieve := GridContainer.new()
	sieve.columns = COLUMNS
	sieve.add_theme_constant_override(&"h_separation", 8)
	sieve.add_theme_constant_override(&"v_separation", 8)
	for item: Array in FILTERS:
		var button := _button(item[1], show_filter.bind(item[0]), "wood", Vector2(12, 6))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_filters[item[0]] = button
		sieve.add_child(button)
	_left.add_child(sieve)
	_grid.columns = COLUMNS
	_grid.custom_minimum_size.y = CARD_HEIGHT * 3 + 16
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 8)
	_grid.add_theme_constant_override(&"v_separation", 8)
	_ink(_empty, 17, Kit.CREAM)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var wall := MarginContainer.new()
	wall.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wall.add_child(_grid)
	wall.add_child(_empty)
	_left.add_child(wall)
	var foot := GridContainer.new()
	foot.columns = COLUMNS
	foot.add_theme_constant_override(&"h_separation", 8)
	foot.add_theme_constant_override(&"v_separation", 8)
	_previous = _button("이전 쪽", turn.bind(-1), "wood", Vector2(8, 6))
	_next = _button("다음 쪽", turn.bind(1), "wood", Vector2(8, 6))
	_ink(_page_text, 17, Kit.CREAM)
	_page_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for slot: int in COLUMNS:
		if slot == 1:
			_previous.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			foot.add_child(_previous)
		elif slot == 2:
			_page_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			foot.add_child(_page_text)
		elif slot == 3:
			_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			foot.add_child(_next)
		else:
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			foot.add_child(gap)
	_left.add_child(foot)

	_sheet = Sheet.new()
	_sheet.name = &"Page"
	_sheet.custom_minimum_size.x = 404
	spread.add_child(_sheet)
	_name = _sheet.title
	_number = _sheet.note
	_picture = _sheet.picture
	var space := Control.new()
	space.name = &"StampSpace"
	space.custom_minimum_size = Vector2(0, FishStamp.top_band(true))
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: Node = _picture.get_parent()
	box.add_child(space)
	box.move_child(space, _picture.get_index())
	_stamp = FishStamp.new(true)
	_stamp.name = &"Stamp"
	_picture.add_child(_stamp)
	_stamp.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_stamp.offset_left = FishStamp.PAD
	_stamp.offset_right = FishStamp.PAD + FishStamp.BIG.x
	_stamp.offset_top = FishStamp.PAD - FishStamp.top_band(true)
	_stamp.offset_bottom = FishStamp.PAD - FishStamp.top_band(true) + FishStamp.BIG.y
	_scale = _sheet.size_scale
	_table = _sheet.rows
	_visit = _sheet.add_action("수족관에서 보기", func() -> void: tank_requested.emit(picked))
	_visit.visible = false
