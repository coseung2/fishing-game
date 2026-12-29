extends VBoxContainer
## The goods at the lodge (StationShop's shop tab): bags of bait on the left,
## hooks with their leaders and the wire leader on the right, and the angler's
## points above. What is had and what it costs are the purse's (Purse); this
## only shows and asks.

const Kit := preload("res://ui/Kit.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const Pictures := preload("res://ui/TacklePictures.gd")
const BAGS := ["paste", "maggot", "corn", "shrimp", "chum"]
const SIZES := [3, 7, 9, 12]
const WIRE := "wire"
## One line each: who takes it.
const ABOUT := {"paste": "붕어와 잉어. 물고기를 모아요", "maggot": "빙어와 몰개 같은 작은 물고기",
	"corn": "잉어와 초어. 입질은 더뎌요", "shrimp": "메기와 배스, 쏘가리", "chum": "제주 갯바위. 물살에 태워 흘려요"}
## How much of its picture a hook fills, so that a bigger one looks bigger.
const FILLS := {3: .46, 5: .56, 7: .66, 9: .80, 12: 1.0}

var purse: Purse
## The hook on the rod in the hand.
var _worn := 0
var _gear_available:=false
var _gear_list:VBoxContainer
var _gear_scroll:ScrollContainer
var _gear_order:Array=[]
var _last_recommendation:Variant=null
## The rows are put in order only when the shop opens or the goods tab comes
## back, never right after a purchase: a row that jumps up would take the next
## press meant for the goods that was already there.
var _order_due:=true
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


func open(of: Purse, hook := 0, gear_available:=false) -> void:
	purse = of
	_worn = hook
	_gear_available=gear_available
	_last_recommendation=null
	_order_due=true
	_gear_scroll.scroll_vertical=0
	_sync_pictures()
	if purse.locked: say("지갑 파일을 읽지 못해 지금은 살 수 없어요. 원본은 그대로 두었어요", true)
	elif not _gear_available: say("이 실행 모드에서는 새 장비 등급을 살 수 없어요")
	else: say("")


# set_purse runs before the shop appears, and its first tab is the desk.
# Coalesce intermediate visibility changes (e.g. reopening from Goods to Today).
func _sync_pictures() -> void:
	if not is_visible_in_tree() or purse == null:
		_pictures.set_capture_enabled(false)
		return
	# Coming back to the goods tab puts the rows in order for the new state.
	_order_due=true
	refresh()
	_show_pictures.call_deferred()


func _show_pictures() -> void:
	if not is_visible_in_tree() or purse == null: return
	_pictures.set_capture_enabled(true)
	for size: int in SIZES: _pictures.want(&"hook", _state(size), Callable())
	_pictures.want(&"leader", _leader_state(), Callable())
	for kind:StringName in Purse.GEAR_KINDS:
		_pictures.want(kind,_gear_state(),Callable())


func say(words: String, warn := false) -> void:
	_said.text = words
	_said.add_theme_color_override(&"font_color", Kit.INK_WARM if warn else Kit.CREAM)
	refresh()


static func _state(size: int) -> Dictionary:
	return {"rig": "float", "hook": size, "fill": FILLS[size]}


static func _leader_state() -> Dictionary:
	return {"rig": "float", "hook": 5, "worn": 0.0, "wire": true}


static func _gear_state()->Dictionary:
	return {"rig":"float","hook":5,"strong":false,"worn":0.0}

static func _gear_id(id:Variant)->Array:
	if not id is String or not id.begins_with("gear:"): return []
	var fields:PackedStringArray=id.split(":")
	if fields.size()!=3 or not fields[2].is_valid_int(): return []
	var kind:=StringName(fields[1])
	var grade:=int(fields[2])
	if kind not in Purse.GEAR_KINDS or grade<2 or grade>Purse.GEAR_PRICES[kind].size(): return []
	return [kind,grade]

static func _sku(kind:StringName,grade:int)->String:
	return "gear:%s:%d"%[kind,grade]

## A single next purchase, not a sequence gate. Older freely granted high
## grades do not get a recommendation to buy a weaker intermediate grade.
func _next_gear()->Variant:
	if purse==null or not purse.gear_enabled or not _gear_available: return null
	for route:Array in [[&"line",2],[&"rod",2],[&"hook",7],[&"line",3],[&"reel",2],[&"hook",9],[&"line",4],[&"rod",3],[&"hook",12]]:
		var kind:StringName=route[0]
		var grade:int=route[1]
		if kind==&"hook":
			if not purse.hooks.any(func(h:int)->bool:return h>=grade): return grade
		else:
			var owned_higher:=false
			for tier in range(grade,Purse.GEAR_PRICES[kind].size()+1):
				if purse.has_gear(kind,tier): owned_higher=true
			if not owned_higher: return _sku(kind,grade)
	return null

func buy(id: Variant) -> void:
	if purse == null: return
	var why: String
	var gear:=_gear_id(id)
	if not gear.is_empty():
		if not _gear_available: say("이 실행 모드에서는 새 장비 등급을 쓸 수 없어요",true);return
		why=purse.buy_gear(gear[0],gear[1])
	elif id is String and id == WIRE: why = purse.buy_wire()
	elif id is String: why = purse.buy_bag(id)
	else: why = purse.buy_hook(id)
	if why != "":
		say(why, true)
		return
	if not gear.is_empty():
		var called:String=Purse.GEAR_NAMES[gear[0]][gear[1]-1]
		if purse.equipped_gear(gear[0])==gear[1]: say("%s을 사고 장착했어요"%called)
		else: say("%s을 샀어요"%called)
	elif id is String and id == WIRE: say("와이어 목줄을 샀어요")
	elif id is String: say("%s %d번 쓸 만큼 담았어요" % [Baits.WORDS[id], Purse.BAG])
	else: say("%d호 바늘과 목줄을 샀어요" % id)


func _owned(id:Variant)->bool:
	var gear:=_gear_id(id)
	if not gear.is_empty(): return purse.has_gear(gear[0],gear[1])
	if id is String: return id==WIRE and purse.has_wire()
	return purse.has_hook(id)

## Keep the original category order within each group. Only one recommendation
## moves to the first row, already-owned goods sit below all unowned goods.
func _reorder_gear(next:Variant)->void:
	var first:Array=[]
	var open:Array=[]
	var owned:Array=[]
	for id:Variant in _gear_order:
		if next!=null and str(id)==str(next): first.append(id)
		elif _owned(id): owned.append(id)
		else: open.append(id)
	var order:Array=first+open+owned
	for index in order.size():
		_gear_list.move_child(_rows[order[index]].pane,index)
	if str(next)!=str(_last_recommendation):
		_gear_scroll.scroll_vertical=0
		_last_recommendation=next

func refresh() -> void:
	if purse == null: return
	_points.text = Purse.won(purse.points)
	var next:Variant=_next_gear()
	for id: Variant in _rows:
		var row: Dictionary = _rows[id]
		var cost: int
		var gear:=_gear_id(id)
		row.recommend.visible=next!=null and str(id)==str(next)
		if not gear.is_empty():
			cost=Purse.GEAR_PRICES[gear[0]][gear[1]-1]
			var owned:bool=purse.has_gear(gear[0],gear[1])
			row.had.text="쓰는 중" if purse.equipped_gear(gear[0])==gear[1] else "가지고 있음" if owned else ""
			row.buy.visible=not owned
			row.buy.disabled=purse.locked or not purse.gear_enabled or not _gear_available or purse.points<cost
		elif id is String and id == WIRE:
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
			row.buy.disabled = purse.locked or (purse.gear_migration_requested and not purse.gear_enabled) or purse.points < cost
		row.buy.text = Purse.won(cost)
		row.buy.accessibility_name = "%s%s %s에 사기" % [row.title.text," 추천" if row.recommend.visible else "",Purse.won(cost)]
	if _order_due:
		_order_due=false
		_reorder_gear(next)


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
	var right:=_column("장비 · 한 번 사면 계속")
	halves.add_child(right)
	_gear_scroll=ScrollContainer.new()
	_gear_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_gear_scroll.size_flags_vertical=SIZE_EXPAND_FILL
	right.add_child(_gear_scroll)
	_gear_list=VBoxContainer.new()
	_gear_list.size_flags_horizontal=SIZE_EXPAND_FILL
	_gear_list.add_theme_constant_override(&"separation",6)
	_gear_scroll.add_child(_gear_list)
	for kind:StringName in Purse.GEAR_KINDS:
		for grade in range(2,Purse.GEAR_PRICES[kind].size()+1):
			var about:=_gear_about(kind,grade)
			var id:=_sku(kind,grade)
			_gear_order.append(id)
			_gear_list.add_child(_row(id,Purse.GEAR_NAMES[kind][grade-1],about,null,Pictures.key_of(kind,_gear_state())))
	for size: int in SIZES:
		_gear_order.append(size)
		_gear_list.add_child(_row(size, "%d호 바늘" % size, _hook_about(size), null, Pictures.key_of(&"hook", _state(size))))
	_gear_order.append(WIRE)
	_gear_list.add_child(_row(WIRE, "와이어 목줄", "이빨에 강해요, 다른 고기는 덜 물어요", null, Pictures.key_of(&"leader", _leader_state())))


## Nominal fish weights from the shared progression ladder and the measured
## 5 kg carp / 9.8 kg gar routes. These are matching suggestions, not a
## guarantee from a single component: the leader, wear and drag still matter.
static func _gear_about(kind:StringName,grade:int)->String:
	var weights:Dictionary={&"line":["","1~2kg","3~5kg","10kg"],&"rod":["","1~5kg","10kg"],&"reel":["","3~10kg"]}
	return "%s급 물고기에 어울려요"%weights[kind][grade-1]

## The shop uses the same progression weight as each line stage. The detailed
## hook/leader limits on the tackle bench have their own unchanged wording.
static func _hook_about(size:int)->String:
	if size==3: return "입이 작은 물고기에 어울려요"
	return _gear_about(&"line",{7:2,9:3,12:4}[size])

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
	var recommend:=_words("추천",12,Kit.GOLD,true)
	recommend.hide()
	top.add_child(recommend)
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
	_rows[id] = {"pane":pane,"icon": icon, "key": key, "title": title, "recommend":recommend,"hint":hint,"had": had, "buy": buy_it}
	return pane
