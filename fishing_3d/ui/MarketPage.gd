extends "res://ui/Page.gd"
## The auction hall's page at Solbaram harbour (E before its board): the three
## fish that are scarce today, a line each, with what of today's catch can go
## on the desk's scale and what that adds, and those that came in plenty. The
## board and the book are FishMarket's; this shows them and asks. It speaks of
## points and of weighing, never of selling (FishMarket says why). The page
## also minds the key shown before the board.

const KeepnetSalePanel := preload("res://ui/KeepnetSalePanel.gd")
const FishMarket := preload("res://scripts/shop/FishMarket.gd")
const BookHints := preload("res://scripts/records/BookHints.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const MarketBell := preload("res://scripts/audio/MarketBell.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
const FishStamp := preload("res://ui/FishStamp.gd")
const MarketStall := preload("res://maps/photoreal/MarketStall.gd")
## The columns after the fish itself: title, width.
const COLUMNS := [["오늘 시세", 104], ["받는 수", 104], ["크기", 128], ["할증 대상", 132], ["할증 판매값", 104]]
const PICTURE := 236
## How near the board, before it and facing it, the key is offered.
const REACH := 2.6
const BESIDE := 1.7
const FACING := .72

var game
var portraits
var market: FishMarket
var stamps
## The day the page was opened on: a page left open past midnight weighs nothing
## by yesterday's board.
var day := 0
var _rows: Array = []
var _row_stamps := {}
var _list := VBoxContainer.new()
var _headings: Control
var _sales: KeepnetSalePanel
var _show_board:=false
var _sale_tab:Button
var _board_tab:Button
var _said: Label
var _sum: Label
var _plenty: Label
var _premium_hint:Label
var _weigh: Button
## The day the breakwater's odds were last taken for.
var _odds_day := FishMarket.today()
## The day whose three portraits were asked for ahead of opening the page.
var _warm_day := -1
var _key: Control
var _bell := AudioStreamPlayer.new()
var _stamp_sound := AudioStreamPlayer.new()


func setup(owner_game, pictures, hall: FishMarket, earned_stamps = null) -> void:
	game = owner_game
	portraits = pictures
	market = hall
	stamps = earned_stamps
	portraits.ready_for.connect(_portrait_ready)
	name = &"MarketPage"
	frame("위판장")
	_key = game.chrome.keycap("E", 17)
	_key.name = &"MarketKey"
	_key.hide()
	game.ui.add_child(_key)
	_key.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	_bell.volume_db = -10
	add_child(_bell)
	_stamp_sound.volume_db = -7
	add_child(_stamp_sound)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 14)
	body.add_child(column)
	var tabs:=HBoxContainer.new()
	tabs.add_theme_constant_override("separation",8)
	column.add_child(tabs)
	_sale_tab=button("어망 판매",_show_sales)
	_board_tab=button("오늘 시세",_show_prices)
	for tab:Button in [_sale_tab,_board_tab]:
		tab.custom_minimum_size.x=144
		tab.size_flags_horizontal=SIZE_SHRINK_BEGIN
		tab.toggle_mode=true
		tabs.add_child(tab)
	_headings=_heads()
	column.add_child(_headings)
	_list.add_theme_constant_override(&"separation", 14)
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_list)
	_sales=KeepnetSalePanel.new()
	column.add_child(_sales)
	_plenty = say("", 14, Kit.CREAM_SOFT)
	_plenty.name = &"Plenty"
	column.add_child(_plenty)
	_premium_hint=say("신선도 80% 이상만 오늘 시세로 사요",14,Kit.CREAM_SOFT)
	column.add_child(_premium_hint)
	column.add_child(_foot())
	# Its three portraits take a while to draw, so ask before the page opens.
	_warm()


func open() -> void:
	_warm()
	day = FishMarket.today()
	_show_board=false
	_sales.configure(_sale_rows,_sale_total,_sell_one,func():return _sell_keys([]),false,portraits)
	_set_board_visibility()
	tell("")
	show()

func _toggle_sale_board() -> void:
	_show_board=not _show_board
	_set_board_visibility()
	refresh()

func _show_sales() -> void:
	if _show_board: _toggle_sale_board()
	else: _set_board_visibility()

func _show_prices() -> void:
	if not _show_board: _toggle_sale_board()
	else: _set_board_visibility()

func _set_board_visibility() -> void:
	_sale_tab.set_pressed_no_signal(not _show_board)
	_board_tab.set_pressed_no_signal(_show_board)
	Kit.dress(_sale_tab,"wood" if _show_board else "leather")
	Kit.dress(_board_tab,"leather" if _show_board else "wood")
	_headings.visible=_show_board
	_list.visible=_show_board
	_plenty.visible=_show_board
	_premium_hint.visible=_show_board
	_sales.visible=not _show_board

func _sale_rows() -> Array:
	var rows:=market.sale_rows(day,game.f.catalog,game.f.purse)
	var offers:=FishMarket.offers(day,game.f.catalog)
	for rec in rows:
		var species:Dictionary=game.f.catalog[int(rec.id)]
		rec.name=str(species.name)
		rec.multiple=float(offers.get(str(species.species_id),{}).get("times",1.0)) if rec.premium else 1.0
	return rows

func _sale_total() -> int:
	return game.f.purse.sale_total(game.f.catalog,FishMarket.offers(day,game.f.catalog),day) if not market.locked else 0

func _sell_one(key:String) -> Dictionary:
	return _sell_keys([key])


func close() -> void:
	if visible and portraits != null:
		portraits.drop_pending()
		# What was dropped is asked for again while the harbour is still on screen.
		_warm_day = -1
	hide()


## True when E here opens the page: on foot before the board, facing it, with
## the rod at rest.
func offered() -> bool:
	if market == null or game.f.purse == null or game.screen != "play" or game.f.phase != "idle" or game.f.held: return false
	var board: Variant = game.w.get("market_board")
	if not board is Transform3D or not game.p.is_on_floor(): return false
	var at: Vector3 = (board as Transform3D).affine_inverse() * game.p.global_position
	if at.z < .2 or at.z > REACH or absf(at.x) > BESIDE or absf(at.y) > 2.6: return false
	var to: Vector3 = board.origin - game.p.eye.global_position
	var ahead: Vector3 = -game.p.eye.global_basis.z
	return Vector2(ahead.x, ahead.z).normalized().dot(Vector2(to.x, to.z).normalized()) >= FACING


## Keys; the pointer goes to the buttons. True when used up.
func handle_input(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo or event.is_canceled() \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	match event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode:
		KEY_ENTER, KEY_KP_ENTER: weigh()
		KEY_ESCAPE, KEY_E: closed.emit()
		_: return false
	return true


func weigh() -> void:
	_sell_keys([])

func _sell_keys(keys:Array) -> Dictionary:
	if FishMarket.today()!=day:
		day=FishMarket.today()
		tell("날이 바뀌어 시세판을 새로 썼어요")
		return {"count":0,"points":0,"why":"날이 바뀌어 시세판을 새로 썼어요"}
	if _ready_count()==0: return {"count":0,"points":0,"why":""}
	var before := {}
	if stamps != null:
		for row: Dictionary in _rows: before[str(row.species)] = stamps.stamp(str(row.species)).duplicate()
	var done:Dictionary
	if keys.is_empty():
		done=market.weigh(day,game._kept_fish(),game.f.catalog,game.f.purse,stamps)
	else:
		done=market.sell(day,keys,game.f.catalog,game.f.purse,stamps)
	if done.why!="":
		tell(done.why,true)
		return done
	if done.count==0: return done
	_bell.stream=_bell.stream if _bell.stream!=null else MarketBell.clip()
	if game.audible: _bell.play()
	var stamped_now:=[]
	for species:String in before:
		if not _same_stamp(before[species],stamps.stamp(species)): stamped_now.append(species)
	tell("%d마리를 팔았어요  +%s"%[done.count,Purse.won(done.points)])
	if not stamped_now.is_empty():
		if game.audible:
			if _stamp_sound.stream==null: _stamp_sound.stream=TackleSounds.clip(TackleSounds.TAP)
			_stamp_sound.play()
		for species:String in stamped_now:
			var mark=_row_stamps.get(species)
			if mark!=null: mark.reveal(.3)
	return done


func tell(words: String, warn := false) -> void:
	if words == "" and market.locked:
		words = FishMarket.UNREAD
		warn = true
	_said.text = words if words != "" else "어망의 물고기를 사요"
	_said.add_theme_color_override(&"font_color", Kit.INK_WARM if warn else Kit.CREAM_SOFT if words == "" else Kit.CREAM)
	refresh()


func refresh() -> void:
	note.text = "가진 돈 " + Purse.won(game.f.purse.points)
	_rows = market.lines(day, game._kept_fish(), game.f.catalog, game.f.purse)
	_row_stamps.clear()
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	var sum := _sale_total()
	for row: Dictionary in _rows:
		_list.add_child(_line(row))
	_sales.refresh()
	_sum.text = "+" + Purse.won(sum) if sum > 0 else Purse.won(0)
	_sum.add_theme_color_override(&"font_color", Kit.GOLD if sum > 0 else Kit.CREAM_SOFT)
	_weigh.disabled = _ready_count() == 0
	var names := PackedStringArray(FishMarket.board(day, game.f.catalog).plenty.map(func(row: int) -> String: return str(game.f.catalog[row].name)))
	_plenty.text = "오늘 많이 들어온 물고기: %s. 앞바다에서도 잘 물어요" % ", ".join(names)


## The page as lines, one per fish, as a screen reader hears its rows.
func page_text() -> String:
	return "\n".join(PackedStringArray(_list.get_children().map(func(one: Control) -> String: return one.accessibility_name)))


func _process(_dt: float) -> void:
	_warm()
	if _key == null: return
	_key.visible = offered()
	if not _key.visible: return
	_place_key()
	if _odds_day != FishMarket.today():
		_odds_day = FishMarket.today()
		game.f.species_weights = game._species_weights_here()


## Today's three fish on the board, asked for as soon as the harbour is; the
## page's pictures then come from the ready set when it opens.
func _warm() -> void:
	if market == null or portraits == null or game == null: return
	if game.map_id != FishMarket.PLACE: return
	var f = game.get("f")
	if f == null or not (f.get("catalog") is Array): return
	var today := FishMarket.today()
	if today == _warm_day: return
	_warm_day = today
	for one: Dictionary in FishMarket.board(today, f.catalog).scarce:
		var row: int = int(one.row)
		if row < 0 or row >= f.catalog.size(): continue
		var rec := {"id": row, "cm": float(f.catalog[row].nominal_cm), "appearance_seed": 0}
		portraits.want(_key_of(rec), rec)


## The E key sits on the board's lower wooden rail, clear of its chalk lines.
func _place_key() -> void:
	var board: Variant = game.w.get("market_board")
	if not board is Transform3D: return
	var at: Vector3 = (board as Transform3D) * Vector3(0.0, -MarketStall.SIZE.y * .5 - .03, .06)
	var eye: Camera3D = game.p.eye
	if eye.is_position_behind(at): return
	_key.position = eye.unproject_position(at) - _key.size * .5


func _ready_count() -> int:
	return market.sale_rows(day,game.f.catalog,game.f.purse).size()


## Where the fish bites, for one that has to be brought from somewhere.
func _from(row: Dictionary) -> String:
	if row.here: return "이 앞바다에서 물어요"
	return "\n".join(BookHints.places_for(game.f.catalog, row.row, game.catchable_species_weights).slice(0, 2))


# --- Building -------------------------------------------------------------------

func _cell(words: String, wide: float, size := 17, color := Kit.CREAM) -> Label:
	var one := say(words, size, color)
	one.custom_minimum_size.x = wide
	one.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return one


func _heads() -> Control:
	var pad := MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right"]: pad.add_theme_constant_override(side, 18)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 18)
	pad.add_child(line)
	var first := _cell("오늘 귀한 물고기", 0, 14, Kit.CREAM_SOFT)
	first.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(first)
	for one: Array in COLUMNS: line.add_child(_cell(one[0], one[1], 14, Kit.CREAM_SOFT))
	return pad


static func _key_of(rec: Dictionary) -> String:
	return "book:%d:%.1f:0" % [int(rec.id), float(rec.cm)]


func _line(row: Dictionary) -> Control:
	var species: Dictionary = game.f.catalog[row.row]
	var pane := PanelContainer.new()
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	pane.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(18, 10)))
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 18)
	pane.add_child(line)
	var rec := {"id": row.row, "cm": float(species.nominal_cm), "appearance_seed": 0}
	var key := _key_of(rec)
	var frame_of := Control.new()
	frame_of.custom_minimum_size = Vector2(PICTURE, 0)
	line.add_child(frame_of)
	var pool := Kit.glow()
	pool.name = &"Glow"
	frame_of.add_child(pool)
	pool.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.name = &"Picture"
	picture.set_meta(&"key", key)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	frame_of.add_child(picture)
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	picture.offset_top = FishStamp.top_band(false)
	_show_picture(picture, key)
	portraits.want(key, rec)
	var stamp := FishStamp.new(false)
	stamp.name = &"Stamp"
	stamp.set_meta(&"species", str(row.species))
	frame_of.add_child(stamp)
	stamp.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	stamp.offset_left = FishStamp.PAD
	stamp.offset_right = FishStamp.PAD + FishStamp.SMALL.x
	stamp.offset_top = FishStamp.PAD
	stamp.offset_bottom = FishStamp.PAD + FishStamp.SMALL.y
	stamp.set_stamp(stamps.stamp(str(row.species)) if stamps != null else {})
	_row_stamps[str(row.species)] = stamp
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 2)
	line.add_child(words)
	words.add_child(say(str(species.name), 26, Kit.CREAM, true))
	# A place to a line: a label that wraps holds the whole page too tall.
	words.add_child(say(_from(row), 14, Kit.CREAM_SOFT))
	var full: bool = row.done >= row.most
	var cells := ["%s배" % String.num(row.times, 1).trim_suffix(".0"), "%d마리" % row.most if row.done == 0 else "%d / %d마리" % [row.done, row.most],
		"%dcm 이상" % row.min_cm if row.min_cm > 0 else "가리지 않아요",
		"한도 완료" if full else "%d마리" % row.ready.size() if not row.ready.is_empty() else "작아서 안 사요" if row.small > 0 else "없어요", "+" + Purse.won(row.points) if row.points > 0 else ""]
	for i in COLUMNS.size():
		line.add_child(_cell(cells[i], COLUMNS[i][1], 17, Kit.CREAM_SOFT if i == 3 and row.ready.is_empty() else Kit.CREAM))
	pane.accessibility_name = "%s     %s" % [species.name, "     ".join(PackedStringArray(cells))]
	return pane


func _foot() -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 18)
	_said = say("", 17)
	_said.name = &"Said"
	_said.size_flags_horizontal = SIZE_EXPAND_FILL
	_said.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(_said)
	line.add_child(say("합계", 14, Kit.CREAM_SOFT))
	_sum = say("", 26, Kit.GOLD, true)
	_sum.name = &"Sum"
	line.add_child(_sum)
	_weigh = button("[ Enter ]  모두 팔기", weigh, Vector2(22, 9), "leather")
	_weigh.name = &"Weigh"
	_weigh.add_theme_font_size_override(&"font_size", 17)
	line.add_child(_weigh)
	return line


static func _same_stamp(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty(): return a.is_empty() and b.is_empty()
	return int(a.get("day", -1)) == int(b.get("day", -2)) and is_equal_approx(float(a.get("cm", 0.0)), float(b.get("cm", 0.0)))


## An unready portrait stays an empty slot: the glow behind it waits for it too.
func _show_picture(picture: TextureRect, key: String) -> void:
	picture.texture = portraits.picture(key)
	var pool := picture.get_parent().get_node_or_null("Glow") as CanvasItem
	if pool != null: pool.visible = picture.texture != null


func _portrait_ready(key: String) -> void:
	if not visible: return
	for picture: TextureRect in _list.find_children("Picture", "TextureRect", true, false):
		if picture.get_meta(&"key", "") == key: _show_picture(picture, key)
