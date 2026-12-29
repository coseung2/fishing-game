extends VBoxContainer
## The goods at the lodge (StationShop's shop tab): bags of bait on the left,
## hooks with their leaders and the wire leader on the right, and the angler's
## points above. What is had and what it costs are the purse's (Purse); this
## only shows and asks.

const Kit := preload("res://ui/Kit.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const Pictures := preload("res://ui/TacklePictures.gd")
const BAGS := ["paste", "maggot", "corn", "shrimp", "chum"]
const SIZES := [3, 7, 9, 12]
const WIRE := "wire"
## One line each: who takes it.
const ABOUT := {"paste": "붕어와 잉어. 물고기를 모아요", "maggot": "빙어와 몰개 같은 작은 물고기",
	"corn": "잉어와 초어. 입질은 더뎌요", "shrimp": "메기와 배스, 쏘가리", "chum": "제주 갯바위. 물살에 태워 흘려요",
	3: "도감용 작은 물고기", 7: "한 뼘 넘는 물고기", 9: "팔뚝만 한 물고기", 12: "아주 큰 물고기"}
## How much of its picture a hook fills, so that a bigger one looks bigger.
const FILLS := {3: .46, 5: .56, 7: .66, 9: .80, 12: 1.0}

var purse: Purse
## The hook on the rod in the hand.
var _worn := 0
var _points: Label
var _said: Label
var _rows := {}
var _pictures := Pictures.new()


func _init() -> void:
	name = &"ShopShelf"
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 10)
	_pictures.set_capture_enabled(false)
	visibility_changed.connect(_sync_pictures)
	add_child(_pictures)
	_pictures.ready_for.connect(func(key: String) -> void:
		for id: Variant in _rows:
			if _rows[id].key == key: _rows[id].icon.texture = _pictures.picture(key))
	_build()


func open(of: Purse, hook := 0) -> void:
	purse = of
	_worn = hook
	_sync_pictures()
	if purse.locked: say("지갑 파일을 읽지 못해 지금은 살 수 없어요. 원본은 그대로 두었어요", true)
	else: say("")


# set_purse runs before the shop appears, and its first tab is the desk.
# Coalesce intermediate visibility changes (e.g. reopening from Goods to Today).
func _sync_pictures() -> void:
	if not is_visible_in_tree() or purse == null:
		_pictures.set_capture_enabled(false)
		return
	_show_pictures.call_deferred()


func _show_pictures() -> void:
	if not is_visible_in_tree() or purse == null: return
	_pictures.set_capture_enabled(true)
	for size: int in SIZES: _pictures.want(&"hook", _state(size), Callable())
	_pictures.want(&"leader", _leader_state(), Callable())


func say(words: String, warn := false) -> void:
	_said.text = words
	_said.add_theme_color_override(&"font_color", Kit.INK_WARM if warn else Kit.CREAM)
	refresh()


static func _state(size: int) -> Dictionary:
	return {"rig": "float", "hook": size, "fill": FILLS[size]}


static func _leader_state() -> Dictionary:
	return {"rig": "float", "hook": 5, "worn": 0.0, "wire": true}


func buy(id: Variant) -> void:
	if purse == null: return
	var why: String
	if id is String and id == WIRE: why = purse.buy_wire()
	elif id is String: why = purse.buy_bag(id)
	else: why = purse.buy_hook(id)
	if why != "":
		say(why, true)
		return
	if id is String and id == WIRE: say("와이어 목줄을 샀어요")
	elif id is String: say("%s %d번 쓸 만큼 담았어요" % [Baits.WORDS[id], Purse.BAG])
	else: say("%d호 바늘과 목줄을 샀어요" % id)


func refresh() -> void:
	if purse == null: return
	_points.text = Purse.won(purse.points)
	for id: Variant in _rows:
		var row: Dictionary = _rows[id]
		var cost: int
		if id is String and id == WIRE:
			cost = Purse.WIRE_PRICE
			var has_wire: bool = purse.has_wire()
			row.had.text = "" if not has_wire else "쓰는 중" if purse.wire_fitted() else "가지고 있음"
			row.buy.visible = not has_wire
			row.buy.disabled = purse.locked or purse.points < cost
		elif id is String:
			cost = Purse.BAG_PRICES[id]
			row.had.text = "%d번 남음" % purse.left(id) if purse.left(id) > 0 else ""
			row.buy.visible = true
			row.buy.disabled = purse.locked or purse.points < cost or purse.left(id) + Purse.BAG > Purse.MOST
		else:
			cost = Purse.HOOK_PRICES[id]
			var has: bool = purse.has_hook(id)
			row.had.text = "" if not has else "쓰는 중" if id == _worn else "가지고 있음"
			row.buy.visible = not has
			row.buy.disabled = purse.locked or purse.points < cost
		row.buy.text = Purse.won(cost)
		row.buy.accessibility_name = "%s %s에 사기" % [row.title.text, Purse.won(cost)]


# --- Building -------------------------------------------------------------------

func _words(text: String, size: int, color := Kit.CREAM, bold := false) -> Label:
	var one := Kit.words(Label.new(), size, color)
	one.text = text
	one.add_theme_font_override(&"font", Kit.BOLD if bold else Kit.FONT)
	return one


func _build() -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	add_child(head)
	head.add_child(_picture(Kit.icon("coin"), 30))
	_points = _words("", 26, Kit.CREAM, true)
	_points.name = &"Points"
	head.add_child(_points)
	_said = _words("", 17)
	_said.name = &"Said"
	_said.size_flags_horizontal = SIZE_EXPAND_FILL
	_said.size_flags_vertical = SIZE_SHRINK_CENTER
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_said.clip_text = true
	head.add_child(_said)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override(&"separation", 20)
	halves.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(halves)
	var bags := _column("미끼 한 봉지, %d번" % Purse.BAG)
	halves.add_child(bags)
	for id: String in BAGS: bags.add_child(_row(id, Baits.WORDS[id], ABOUT[id], Kit.icon(id), ""))
	var box := _column("바늘과 목줄, 한 번 사면 계속")
	halves.add_child(box)
	for size: int in SIZES:
		box.add_child(_row(size, "%d호 바늘" % size, "%s, %s까지 버텨요" % [ABOUT[size], Hooks.made_for(size)], null, Pictures.key_of(&"hook", _state(size))))
	box.add_child(_row(WIRE, "와이어 목줄", "이빨에 강해요, 다른 고기는 덜 물어요", null, Pictures.key_of(&"leader", _leader_state())))


func _column(title: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 8)
	column.add_child(_words(title, 14, Kit.CREAM_SOFT))
	return column


func _picture(texture: Texture2D, wide: float) -> TextureRect:
	var one := TextureRect.new()
	one.texture = texture
	one.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	one.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	one.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	one.custom_minimum_size = Vector2(wide, wide)
	one.mouse_filter = MOUSE_FILTER_IGNORE
	return one


func _row(id: Variant, called: String, about: String, texture: Texture2D, key: String) -> Control:
	var pane := PanelContainer.new()
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	pane.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(14, 5)))
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 14)
	pane.add_child(line)
	var icon := _picture(texture, 60)
	line.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 2)
	line.add_child(words)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 10)
	words.add_child(top)
	var title := _words(called, 17, Kit.CREAM, true)
	top.add_child(title)
	var had := _words("", 14)
	had.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(had)
	var hint := _words(about, 14, Kit.CREAM_SOFT)
	hint.clip_text = true
	words.add_child(hint)
	var buy_it := Button.new()
	buy_it.name = StringName("Buy_%s" % id)
	buy_it.custom_minimum_size = Vector2(84, 40)
	buy_it.size_flags_vertical = SIZE_SHRINK_CENTER
	buy_it.add_theme_font_override(&"font", Kit.FONT)
	buy_it.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(buy_it, "wood", Vector2(12, 6))
	# What cannot be had yet has no box to press, but its price can be read.
	buy_it.add_theme_stylebox_override(&"disabled", Kit.roomy("slip", Vector2(12, 6), Color(1, 1, 1, .3)))
	buy_it.add_theme_color_override(&"font_disabled_color", Color(Kit.CREAM_SOFT, .72))
	buy_it.pressed.connect(buy.bind(id))
	line.add_child(buy_it)
	_rows[id] = {"icon": icon, "key": key, "title": title, "had": had, "buy": buy_it}
	return pane
