extends Control
## The tackle page (U). On the left the rod in the hand, whole, on the
## workbench (RodStage); on the right a cell for each piece of tackle, and
## under them what is picked: how worn it is, what mends or replaces it, and
## the choices it has. Rods 1 to 3 are taken up here as on the water.
signal closed

const Kit := preload("res://ui/Kit.gd")
const Stage := preload("res://ui/RodStage.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const TackleWear := preload("res://scripts/fishing/TackleWear.gd")
const BiteAlarm := preload("res://assets/BiteAlarm.gd")
const COLUMNS := 2
## Lighter than the kit's soft cream, for small words on dark hide.
const SOFT := Color("e6dac4")
const WORN := Color("f0a060")
const GONE := Color("ff6a4d")
## The cells: id, name, icon and the wearing parts in it (TackleWear.PARTS).
const CELLS := [
	[&"rod", "낚싯대", "rod", [0, 6]],
	[&"reel", "릴", "spinning", [4, 5]],
	[&"line", "원줄", "line", [1]],
	[&"leader", "목줄", "leader", [2]],
	[&"hook", "바늘", "hook", [3]],
	[&"rig", "찌 채비", "float", []],
	[&"bait", "미끼", "worm", []],
	[&"alarm", "입질 알림", "bell", []],
]
const BAITS := [["worm", "지렁이", "무엇이든 무난하게 물어요"], ["shrimp", "새우", "메기와 가물치가 좋아해요"],
	["minnow", "작은 물고기", "농어와 송어/연어, 쏘가리를 노려요"]]
const ALARMS := {BiteAlarm.NONE: "초릿대만 보고 입질을 읽어요", BiteAlarm.BELL: "내려놓은 낚싯대 끝에서 울려요",
	BiteAlarm.ALARM: "줄이 움직이면 소리와 불빛으로 알려요", BiteAlarm.WIRELESS: "멀리 걸어가도 수신기가 울려요"}

var game
## The picked cell, or -1 for the whole rod.
var picked := -1
var stage := Stage.new()
var _tabs := []
var _cells := []
var _detail := VBoxContainer.new()
var _name := Label.new()
var _about := Label.new()
var _said := Label.new()
var _worn := false
var _weakest := ""


func _init() -> void:
	name = &"TackleBench"
	hide()


func setup(owner_game) -> void:
	game = owner_game
	_build()


func open() -> void:
	picked = -1
	_said.text = ""
	show()
	if DisplayServer.get_name() != "headless":
		stage.wake(game.f.catalog)
		stage.look(&"all", true)
	refresh()


func close() -> void:
	if visible and stage != null: stage.sleep()
	hide()


## Nothing is changed while the line is out.
func _ashore() -> bool:
	return game.f.phase == "idle"


func pick(i: int) -> void:
	picked = -1 if i == picked else clampi(i, -1, CELLS.size() - 1)
	_said.text = ""
	stage.look(&"all" if picked < 0 else CELLS[picked][0])
	refresh()


## Keys only; the pointer goes to the buttons. True when the event is used up.
func handle_input(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.is_canceled() \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	match code:
		KEY_LEFT, KEY_A: _move(-1)
		KEY_RIGHT, KEY_D: _move(1)
		KEY_UP, KEY_W: _move(-COLUMNS)
		KEY_DOWN, KEY_S: _move(COLUMNS)
		KEY_BRACKETLEFT, KEY_Q: turn(-1)
		KEY_BRACKETRIGHT, KEY_E: turn(1)
		KEY_P: _serve_worst(false)
		KEY_Y: _serve_worst(true)
		KEY_1, KEY_2, KEY_3:
			if not event.echo: take(code - KEY_1)
		KEY_M:
			if not event.echo: game.toggle_sound()
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_U:
			if not event.echo: closed.emit()
		_: return false
	return true


func _move(step: int) -> void:
	var to := 0 if picked < 0 else picked + step
	if to < 0 or to >= CELLS.size() or to == picked: return
	pick(to)


## Takes up another rod; one lying out on its stand stays there.
func take(slot: int) -> void:
	if slot == game.camp.hand: return
	if not _ashore() or game.camp.laid(slot):
		_say("물에 드리운 낚싯대는 거둔 뒤에 바꿀 수 있어요")
		return
	game.camp.press(slot)
	_say("")
	refresh()


func service(part: int, replace: bool) -> void:
	if not _ashore(): return
	_say(game.f.equipment.service(game.camp.hand, part, replace))
	refresh()


## P and Y work on the most worn part of the picked cell.
func _serve_worst(replace: bool) -> void:
	if picked < 0 or CELLS[picked][3].is_empty(): return
	var worst: int = CELLS[picked][3][0]
	for part: int in CELLS[picked][3]:
		if _left(part) < _left(worst): worst = part
	service(worst, replace)


## The next choice of the picked cell: hook size, rig, bait or alarm.
func turn(step: int) -> void:
	if picked < 0 or not _ashore(): return
	var f = game.f
	match CELLS[picked][0]:
		&"hook":
			if f.rig != "lure": f.set_hook(Hooks.ORDER[posmod(Hooks.ORDER.find(f.hook_size) + step, Hooks.ORDER.size())])
		&"rig": f.rig = Rigs.ORDER[posmod(Rigs.ORDER.find(f.rig) + step, Rigs.ORDER.size())]
		&"bait":
			if _bait_is_free():
				var to := posmod(_bait_at() + step, BAITS.size())
				f.minnow_equipped = to == 2
				if to < 2: f.bait = maxi(0, f.baits.find(BAITS[to][0]))
		&"alarm":
			for i in (1 if step > 0 else BiteAlarm.TITLES.size() - 1): f.alarm = BiteAlarm.next(f.alarm)
		_: return
	_say("")
	refresh()


func _bait_at() -> int:
	var f = game.f
	if f.minnow_equipped: return 2
	return 1 if f.bait >= 0 and f.bait < f.baits.size() and str(f.baits[f.bait]) == "shrimp" else 0


## A working shop hands out the bait (Lake's B and N).
func _bait_is_free() -> bool:
	return game.f.rig != "lure" and not (game._shop_ready() or game._protected_tackle_requested or game._shop_owner.is_valid())


func _say(words: String) -> void:
	_said.text = words


func _left(part: int) -> float:
	return game.f.equipment.left(game.camp.hand, part)


## What a cell says under its name.
func spec(id: StringName) -> String:
	var f = game.f
	match id:
		&"rod": return "경질 2.1 m"
		&"reel": return "소형 스피닝"
		&"line": return "강화 원줄" if float(f._cast_loadout.line_strength) > 102.0 else "기본 원줄"
		&"leader": return "루어 직결" if f.rig == "lure" else "%s kg까지 거뜬" % Hooks.made_for(f.hook_size)
		&"hook": return "루어 바늘" if f.rig == "lure" else "%d호" % f.hook_size
		&"rig": return str(Rigs.info(f.rig).title)
		&"bait": return "루어" if f.rig == "lure" else BAITS[_bait_at()][1]
		&"alarm": return BiteAlarm.TITLES[f.alarm]
	return ""


func _hint(id: StringName) -> String:
	var f = game.f
	match id:
		&"rod": return "큰 물고기를 억지로 세우면 대와 가이드가 상해요"
		&"reel": return "줄이 빨리 풀릴수록 드래그 패드가 닳아요"
		&"line": return "감고 풀 때마다 조금씩 쓸려요"
		&"leader": return "바늘 크기에 맞춰 굵기가 정해져요. 버거운 물고기를 만나면 상해요"
		&"hook": return "" if f.rig == "lure" else Hooks.HINTS[f.hook_size]
		&"rig": return str(Rigs.info(f.rig).hint)
		&"bait":
			if f.rig == "lure": return "루어에는 미끼를 달지 않아요"
			return BAITS[_bait_at()][2] if _bait_is_free() else "관리소에서 고른 미끼를 써요"
		&"alarm": return ALARMS[f.alarm]
	return ""


func refresh() -> void:
	if game == null or not visible: return
	var f = game.f
	var hand: int = game.camp.hand
	stage.show_rig(f.rig, f.hook_size, f.alarm, f.equipment.rows[maxi(hand, 0)], BAITS[_bait_at()][0])
	for i in _tabs.size():
		Kit.dress(_tabs[i], "leather" if i == hand else "wood", Vector2(14, 6))
		_tabs[i].text = "%d번 낚싯대" % (i + 1) + (" · 드리움" if game.camp.laid(i) else "")
	var worn := false
	var lowest := 1.0
	_weakest = "모든 부품이 새것이에요"
	for i in CELLS.size():
		var cell: Dictionary = _cells[i]
		var row: Array = CELLS[i]
		cell.mark.visible = i == picked
		cell.spec.text = spec(row[0])
		var least := 1.0
		var weak := -1
		for part: int in row[3]:
			if weak < 0 or _left(part) < least: weak = part
			least = _left(weak)
		worn = worn or least < 1.0
		cell.bar.visible = not row[3].is_empty()
		_fill(cell.bar, least)
		cell.left.text = "" if weak < 0 else (TackleWear.PARTS[weak] + "  " if row[3].size() > 1 and least < 1.0 else "") + _percent(least)
		if least < lowest:
			lowest = least
			_weakest = "가장 닳은 부품: %s, 내구도 %s" % [TackleWear.PARTS[weak], _percent(least)] if least > 0.0 else "새것으로 바꿔야 던질 수 있어요: %s" % TackleWear.PARTS[weak]
		# On the picked cell's warm leather the worn orange would drown.
		cell.left.add_theme_color_override(&"font_color", Kit.CREAM if i == picked else _shade(least))
		match row[0]:
			&"bait": cell.icon.texture = Kit.icon("lure" if f.rig == "lure" else BAITS[_bait_at()][0])
			&"rig": cell.icon.texture = Kit.icon("lure" if f.rig == "lure" else "float")
			&"alarm":
				cell.icon.texture = Kit.icon("bell" if f.alarm == BiteAlarm.NONE else f.alarm)
				cell.icon.modulate.a = .35 if f.alarm == BiteAlarm.NONE else 1.0
			&"line": cell.icon.texture = Kit.icon("line_strong" if float(f._cast_loadout.line_strength) > 102.0 else "line")
		cell.button.accessibility_name = "%s %s %s" % [row[1], cell.spec.text, cell.left.text]
	_worn = worn
	_show_detail()


static func _percent(left: float) -> String:
	return "교체 필요" if left <= 0.0 else "%d%%" % maxi(1, floori(left * 100.0 + .0001))


static func _shade(left: float) -> Color:
	return GONE if left <= .25 else WORN if left < .6 else SOFT


func _fill(bar: Control, left: float) -> void:
	var full: TextureRect = bar.get_child(1)
	full.anchor_right = clampf(left, 0.0, 1.0)
	full.modulate = Color("f0dcae") if left >= .6 else _shade(left)


func _show_detail() -> void:
	for old in _detail.get_children():
		_detail.remove_child(old)
		old.queue_free()
	if picked < 0:
		_name.text = "%d번 낚싯대" % (game.camp.hand + 1)
		_about.text = _weakest if _ashore() else "줄이 물에 있어 지금은 볼 수만 있어요"
		var renew := _button("닳은 부품 모두 교체", func() -> void:
			_say(game.f.equipment.renew(game.camp.hand))
			refresh())
		renew.disabled = not _worn or not _ashore()
		renew.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_detail.add_child(renew)
		return
	var row: Array = CELLS[picked]
	_name.text = row[1]
	_about.text = _hint(row[0]) if _ashore() else "줄이 물에 있어 지금은 볼 수만 있어요"
	if row[0] in [&"hook", &"rig", &"bait", &"alarm"]:
		var fixed: bool = not _ashore() or (row[0] == &"hook" and game.f.rig == "lure") or (row[0] == &"bait" and not _bait_is_free())
		var choice := HBoxContainer.new()
		choice.add_theme_constant_override(&"separation", 10)
		var back := _button("◀", turn.bind(-1), Vector2(14, 5))
		var on := _button("▶", turn.bind(1), Vector2(14, 5))
		var now := _text(spec(row[0]), 20)
		now.add_theme_font_override(&"font", Kit.BOLD)
		now.custom_minimum_size.x = 190
		now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		now.size_flags_vertical = SIZE_SHRINK_CENTER
		back.disabled = fixed
		on.disabled = fixed
		for part: Control in [back, now, on]: choice.add_child(part)
		_detail.add_child(choice)
	for part: int in row[3]:
		var one := HBoxContainer.new()
		one.add_theme_constant_override(&"separation", 10)
		var called := _text(TackleWear.PARTS[part], 16)
		called.custom_minimum_size.x = 96
		one.add_child(called)
		var bar := _bar()
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		_fill(bar, _left(part))
		one.add_child(bar)
		var said := _text(("내구도 " if _left(part) > 0.0 else "") + _percent(_left(part)), 16, _shade(_left(part)))
		said.custom_minimum_size.x = 104
		said.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		one.add_child(said)
		if part not in [1, 2, 3]:
			var mend := _button("수리", service.bind(part, false), Vector2(12, 4))
			mend.disabled = not _ashore() or not game.f.equipment.mends(game.camp.hand, part)
			one.add_child(mend)
		var fresh := _button("교체", service.bind(part, true), Vector2(12, 4))
		fresh.disabled = not _ashore() or _left(part) >= 1.0
		one.add_child(fresh)
		_detail.add_child(one)


# --- Building -------------------------------------------------------------------

func _text(words: String, size: int, color := Kit.CREAM) -> Label:
	var label := Kit.words(Label.new(), size, color)
	label.text = words
	return label


func _button(words: String, action: Callable, room := Vector2(14, 6)) -> Button:
	var b := Button.new()
	b.text = words
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 16)
	Kit.dress(b, "wood", room)
	b.pressed.connect(action)
	return b


## How much is left: a strip of paper that shortens over its dark place.
func _bar() -> Control:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(60, 7)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	for tone: Color in [Color("1a110bcc"), Color("f0dcae")]:
		var strip := TextureRect.new()
		var grain := AtlasTexture.new()
		grain.atlas = load("res://ui/kit/slip.webp")
		grain.region = Rect2(grain.atlas.get_size() * Vector2(.2, .35), grain.atlas.get_size() * Vector2(.6, .3))
		strip.texture = grain
		strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		strip.stretch_mode = TextureRect.STRETCH_SCALE
		strip.modulate = tone
		strip.mouse_filter = MOUSE_FILTER_IGNORE
		bar.add_child(strip)
		strip.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return bar


func _cell(i: int) -> Button:
	var row: Array = CELLS[i]
	var cell := Button.new()
	cell.focus_mode = FOCUS_NONE
	cell.custom_minimum_size = Vector2(0, 84)
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.size_flags_vertical = SIZE_EXPAND_FILL
	for state: StringName in [&"normal", &"disabled", &"focus"]: cell.add_theme_stylebox_override(state, Kit.faint())
	cell.add_theme_stylebox_override(&"hover", Kit.skin("leather", Color(1.16, 1.12, 1.06, .5)))
	for state: StringName in [&"pressed", &"hover_pressed"]: cell.add_theme_stylebox_override(state, Kit.skin("leather", Color(.8, .8, .8, .6)))
	cell.pressed.connect(pick.bind(i))
	var mark := Panel.new()
	mark.add_theme_stylebox_override(&"panel", Kit.skin("leather"))
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	cell.add_child(mark)
	mark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var body := HBoxContainer.new()
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", 12)
	cell.add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 12)
	var icon := TextureRect.new()
	icon.texture = Kit.icon(row[2])
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.custom_minimum_size = Vector2(58, 0)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(icon)
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 2)
	body.add_child(words)
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	words.add_child(head)
	var called := _text(row[1], 18)
	called.add_theme_font_override(&"font", Kit.BOLD)
	called.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(called)
	var left := _text("", 15, SOFT)
	left.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(left)
	var spec_ := _text("", 16, SOFT)
	words.add_child(spec_)
	var bar := _bar()
	words.add_child(bar)
	_cells.append({"button": cell, "mark": mark, "icon": icon, "spec": spec_, "left": left, "bar": bar})
	return cell


func _build() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var look := Theme.new()
	look.default_font = Kit.FONT
	theme = look
	# The left half is the bench itself, edge to edge.
	var dark := ColorRect.new()
	dark.color = Color("0b0907")
	dark.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dark)
	dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(stage)
	stage.anchor_right = .5
	stage.anchor_bottom = 1.0
	stage.gui_input.connect(func(_e: InputEvent) -> void: pass)
	var side := PanelContainer.new()
	side.name = &"Side"
	side.add_theme_stylebox_override(&"panel", Kit.roomy("board", Vector2(56, 40)))
	add_child(side)
	side.anchor_left = .5
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 10)
	side.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var heading := _text("장비", 32)
	heading.add_theme_font_override(&"font", Kit.BOLD)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(heading)
	var back := _button("돌아가기 (Esc)", closed.emit)
	back.name = &"Back"
	back.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(back)
	var grid := GridContainer.new()
	grid.name = &"Cells"
	grid.columns = COLUMNS
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	column.add_child(grid)
	for i in CELLS.size(): grid.add_child(_cell(i))
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(32, 22)))
	sheet.custom_minimum_size.y = 186
	column.add_child(sheet)
	var words := VBoxContainer.new()
	words.add_theme_constant_override(&"separation", 6)
	sheet.add_child(words)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 12)
	words.add_child(top)
	Kit.words(_name, 22, Kit.GOLD)
	_name.add_theme_font_override(&"font", Kit.BOLD)
	top.add_child(_name)
	Kit.words(_said, 15, Kit.CREAM)
	_said.size_flags_horizontal = SIZE_EXPAND_FILL
	_said.size_flags_vertical = SIZE_SHRINK_CENTER
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_said)
	Kit.words(_about, 17, SOFT)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_about)
	_detail.add_theme_constant_override(&"separation", 8)
	words.add_child(_detail)
	var foot := HBoxContainer.new()
	foot.name = &"Rods"
	foot.add_theme_constant_override(&"separation", 10)
	add_child(foot)
	foot.anchor_right = .5
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_left = 26
	foot.offset_right = -26
	foot.offset_top = -62
	foot.offset_bottom = -20
	for i in TackleWear.SLOTS:
		var tab := _button("", take.bind(i))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		_tabs.append(tab)
		foot.add_child(tab)
