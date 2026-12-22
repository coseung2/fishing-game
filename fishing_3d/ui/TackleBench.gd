extends "res://ui/Page.gd"
## The tackle page (U). On the left the rod in the hand, or the piece that is
## picked (RodStage); on the right the rod's own line and under it a row for
## each piece on it: its picture, name and figures, how much of it is left,
## and what changes it. Rods 1 to 3 are taken up here as on the water.

const Stage := preload("res://ui/RodStage.gd")
const Pictures := preload("res://ui/TacklePictures.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const TackleWear := preload("res://scripts/fishing/TackleWear.gd")
const BiteAlarm := preload("res://assets/BiteAlarm.gd")
## The rows: id, name and the wearing parts in it (TackleWear.PARTS).
const CELLS := [
	[&"rod", "낚싯대", [0, 6]],
	[&"reel", "릴", [4, 5]],
	[&"line", "원줄", [1]],
	[&"leader", "목줄", [2]],
	[&"hook", "바늘", [3]],
	[&"rig", "찌 채비", []],
	[&"bait", "미끼", []],
	[&"alarm", "입질 알림", []],
]
const CHOICES := [&"hook", &"rig", &"bait", &"alarm"]
const Baits := preload("res://scripts/fishing/Baits.gd")
const ALARMS := {BiteAlarm.NONE: "초릿대만 보고 입질을 읽어요", BiteAlarm.BELL: "내려놓은 낚싯대 끝에서 울려요",
	BiteAlarm.ALARM: "줄이 움직이면 소리와 불빛으로 알려요", BiteAlarm.WIRELESS: "멀리 걸어가도 수신기가 울려요"}

var game
## The picked row, or -1 for the whole rod.
var picked := -1
var stage := Stage.new()
var pictures := Pictures.new()
var _tabs := []
var _cells := []
var _kind: Label
var _name: Label
var _about: Label
var _said: Label
var _renew: Button


func _init() -> void:
	name = &"TackleBench"
	hide()


func setup(owner_game) -> void:
	game = owner_game
	frame("장비")
	add_child(pictures)
	pictures.ready_for.connect(func(key: String) -> void:
		for cell: Dictionary in _cells:
			if cell.key == key: cell.icon.texture = pictures.picture(key))
	_build()


func open() -> void:
	picked = -1
	_say("")
	show()
	if DisplayServer.get_name() != "headless":
		stage.wake(game.f.catalog)
		stage.look(&"all")
	refresh()


func close() -> void:
	if visible: stage.sleep()
	hide()


## Nothing is changed while the line is out.
func _ashore() -> bool:
	return game.f.phase == "idle"


func pick(i: int) -> void:
	picked = -1 if i == picked else clampi(i, -1, CELLS.size() - 1)
	_say("")
	stage.look(&"all" if picked < 0 else CELLS[picked][0])
	refresh()


## Keys only; the pointer goes to the buttons. True when the event is used up.
func handle_input(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.is_canceled() \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	match code:
		KEY_UP, KEY_W: _move(-1)
		KEY_DOWN, KEY_S: _move(1)
		KEY_LEFT, KEY_A: turn(-1)
		KEY_RIGHT, KEY_D: turn(1)
		KEY_P: service(picked, false)
		KEY_Y: service(picked, true)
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


## Mends or renews every part of a row.
func service(row: int, replace: bool) -> void:
	if row < 0 or not _ashore(): return
	var said := ""
	var wear = game.f.equipment
	for part: int in CELLS[row][2]:
		if _left(part) < 1.0 and (replace or wear.mends(game.camp.hand, part)):
			said = wear.service(game.camp.hand, part, replace)
	_say(said)
	refresh()


## The next choice of the picked row: hook size, rig, bait or alarm.
func turn(step: int) -> void:
	if picked < 0 or not _ashore(): return
	var f = game.f
	match CELLS[picked][0]:
		&"hook":
			var had := _hooks()
			if f.rig != "lure": f.set_hook(had[posmod(had.find(f.hook_size) + step, had.size())])
		&"rig": f.rig = Rigs.ORDER[posmod(Rigs.ORDER.find(f.rig) + step, Rigs.ORDER.size())]
		&"bait":
			if _bait_is_free():
				var had := _baits()
				var to: String = had[posmod(had.find(f.chosen_bait()) + step, had.size())]
				f.minnow_equipped = to == Baits.LIVE
				if to != Baits.LIVE: f.bait = f.baits.find(to)
		&"alarm":
			for i in (1 if step > 0 else BiteAlarm.TITLES.size() - 1): f.alarm = BiteAlarm.next(f.alarm)
		_: return
	_say("")
	refresh()


## The hooks in the box, and the baits there are here, the live fish last.
func _hooks() -> Array:
	return Hooks.ORDER.filter(func(size: int) -> bool: return game.f.has_hook(size))


func _baits() -> Array:
	return (game.f.baits.slice(0, game.f.bait_count()) + [Baits.LIVE]).filter(func(id: String) -> bool: return game.f.has_bait(id))


## A working shop hands out the bait (Lake's B and N).
func _bait_is_free() -> bool:
	return game.f.rig != "lure" and not (game._shop_ready() or game._protected_tackle_requested or game._shop_owner.is_valid())


func _say(words: String) -> void:
	_said.text = words


func _left(part: int) -> float:
	return game.f.equipment.left(game.camp.hand, part)


## What a row's piece is called.
func spec(id: StringName) -> String:
	var f = game.f
	match id:
		&"rod": return "%d번 낚싯대" % (maxi(game.camp.hand, 0) + 1)
		&"reel": return "소형 스피닝 릴"
		&"line": return "강화 원줄" if _strong() else "기본 원줄"
		&"leader": return "루어 직결" if f.rig == "lure" else "%d호 바늘 목줄" % f.hook_size
		&"hook": return "루어 바늘" if f.rig == "lure" else "%d호 바늘" % f.hook_size
		&"rig": return str(Rigs.info(f.rig).title)
		&"bait": return "루어" if f.rig == "lure" else Baits.WORDS[f.chosen_bait()]
		&"alarm": return BiteAlarm.TITLES[f.alarm]
	return ""


func _strong() -> bool:
	return float(game.f._cast_loadout.line_strength) > 102.0


## Its figures, as [name, value, colour] in order.
func figures(row: Array) -> Array:
	var f = game.f
	var out := []
	match row[0]:
		&"rod": out = [["길이", "2.1 m"], ["세기", "경질"]]
		&"reel": out = [["최대 드래그", "6.1 kgf"]]
		&"line": out = [["강도", "%.1f kgf" % (float(f._cast_loadout.line_strength) * .03)]]
		&"leader":
			if f.rig != "lure": out = [["거뜬한 무게", "%s" % Hooks.made_for(f.hook_size)]]
	for part: int in row[2]:
		var left := _left(part)
		var called: String = "내구도" if row[2].size() == 1 else TackleWear.PARTS[part]
		out.append([called, _percent(left), Kit.CREAM if left >= .6 else Kit.worn(left)])
	if row[0] in [&"rig", &"bait", &"alarm"]: out = [["", _hint(row[0])]]
	if row[0] == &"bait" and f.rig != "lure" and f.counts_bait() and f.chosen_bait() != f.purse.FREE:
		out.push_front(["남음", "%d번" % f.purse.left(f.chosen_bait())])
	return out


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
			return Baits.HINTS[f.chosen_bait()] if _bait_is_free() else "관리소에서 고른 미끼를 써요"
		&"alarm": return ALARMS[f.alarm]
	return ""


static func _percent(left: float) -> String:
	return "교체 필요" if left <= 0.0 else "%d%%" % maxi(1, floori(left * 100.0 + .0001))


func refresh() -> void:
	if game == null or not visible: return
	var f = game.f
	var hand: int = game.camp.hand
	var state := {"rig": f.rig, "hook": f.hook_size, "alarm": f.alarm, "worn": snappedf(f.equipment.rows[maxi(hand, 0)][2], .05), "bait": f.chosen_bait(), "strong": _strong()}
	stage.show_rig(state)
	for i in _tabs.size():
		Kit.dress(_tabs[i], "leather" if i == hand else "wood", Vector2(12, 5))
		_tabs[i].text = "%d번" % (i + 1) + (" · 드리움" if game.camp.laid(i) else "")
	var all := 1.0
	for i in CELLS.size():
		var cell: Dictionary = _cells[i]
		var row: Array = CELLS[i]
		var least := 1.0
		for part: int in row[2]: least = minf(least, _left(part))
		all = minf(all, least)
		var skin := Kit.roomy("leather" if i == picked else "hide", Vector2(14, 6))
		if i == picked: skin.set_border_width_all(0)
		cell.pane.add_theme_stylebox_override(&"panel", skin)
		cell.title.text = spec(row[0])
		for old in cell.figures.get_children():
			cell.figures.remove_child(old)
			old.queue_free()
		for figure: Array in figures(row):
			if figure[0] != "": cell.figures.add_child(say(figure[0], 14, Kit.CREAM_SOFT))
			cell.figures.add_child(say(figure[1], 14, figure[2] if figure.size() > 2 else Kit.CREAM_SOFT if figure[0] == "" else Kit.CREAM))
			var gap := Control.new()
			gap.custom_minimum_size.x = 8
			cell.figures.add_child(gap)
		cell.least = least
		Kit.level(cell.bar, least)
		cell.bar.modulate.a = 1.0 if not row[2].is_empty() else 0.0
		# Its own model, pictured on its own.
		cell.key = Pictures.key_of(row[0], state)
		cell.icon.texture = pictures.picture(cell.key)
		cell.icon.modulate.a = .3 if row[0] == &"alarm" and f.alarm == BiteAlarm.NONE else 1.0
		pictures.want(row[0], state, stage._fish)
		var may: bool = _ashore()
		cell.mend.visible = may and row[2].any(func(part: int) -> bool: return f.equipment.mends(hand, part))
		cell.fresh.visible = may and least < 1.0
		var fixed: bool = not may or (row[0] == &"hook" and f.rig == "lure") or (row[0] == &"bait" and (not _bait_is_free() or _baits().size() < 2)) \
				or (row[0] == &"hook" and _hooks().size() < 2)
		for arrow: Button in cell.arrows: arrow.visible = row[0] in CHOICES and not fixed
		cell.button.accessibility_name = "%s %s %s" % [row[1], cell.title.text, " ".join(PackedStringArray(figures(row).map(func(one: Array) -> String: return "%s %s" % [one[0], one[1]])))]
	_renew.visible = _ashore() and all < 1.0
	note.text = "" if _ashore() else "줄이 물에 있어 지금은 볼 수만 있어요"
	_kind.text = CELLS[maxi(picked, 0)][1]
	_name.text = spec(CELLS[maxi(picked, 0)][0])
	_about.text = "" if picked < 0 or CELLS[picked][0] in [&"rig", &"bait", &"alarm"] else _hint(CELLS[picked][0])


# --- Building -------------------------------------------------------------------

func _row(i: int) -> Control:
	var row: Array = CELLS[i]
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 3)
	column.size_flags_vertical = SIZE_EXPAND_FILL
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 5)
	line.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(line)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(4, 3), Color(1.22, 1.22, 1.22)))
	box.custom_minimum_size = Vector2(62, 56)
	line.add_child(box)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(icon)
	var pane := PanelContainer.new()
	pane.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(pane)
	# The whole row takes the click; the words and buttons lie on it.
	var press := Button.new()
	press.focus_mode = FOCUS_NONE
	for state: StringName in [&"normal", &"pressed", &"hover_pressed", &"disabled", &"focus"]: press.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	press.add_theme_stylebox_override(&"hover", Kit.skin("slip"))
	press.pressed.connect(pick.bind(i))
	pane.add_child(press)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", 8)
	pane.add_child(inside)
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 1)
	inside.add_child(words)
	var title := say("", 18, Kit.CREAM, true)
	words.add_child(title)
	var figures_ := HBoxContainer.new()
	figures_.mouse_filter = MOUSE_FILTER_IGNORE
	figures_.add_theme_constant_override(&"separation", 5)
	words.add_child(figures_)
	var mend := button("수리", service.bind(i, false), Vector2(12, 4))
	var fresh := button("교체", service.bind(i, true), Vector2(12, 4))
	var arrows := []
	for step: int in [-1, 1]:
		arrows.append(button("◀" if step < 0 else "▶", func() -> void:
			if picked != i: pick(i)
			turn(step), Vector2(12, 4)))
	for one: Button in [mend, fresh] + arrows:
		one.size_flags_vertical = SIZE_SHRINK_CENTER
		inside.add_child(one)
	var bar := Kit.bar()
	column.add_child(bar)
	_cells.append({"button": press, "pane": pane, "icon": icon, "key": "", "title": title, "figures": figures_, "bar": bar, "least": 1.0, "mend": mend, "fresh": fresh, "arrows": arrows})
	return column


func _build() -> void:
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override(&"separation", 28)
	body.add_child(halves)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = .80
	left.add_theme_constant_override(&"separation", 12)
	halves.add_child(left)
	var pane := Panel.new()
	pane.add_theme_stylebox_override(&"panel", Kit.skin("hide"))
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	pane.clip_contents = true
	left.add_child(pane)
	# A soft pool of light behind the piece, so that dark tackle stands out.
	var pool := GradientTexture2D.new()
	pool.fill = GradientTexture2D.FILL_RADIAL
	pool.fill_from = Vector2(.5, .42)
	pool.fill_to = Vector2(1.02, .80)
	pool.gradient = Gradient.new()
	pool.gradient.set_color(0, Color(.62, .70, .72, .34))
	pool.gradient.set_color(1, Color(.62, .70, .72, 0))
	var glow := TextureRect.new()
	glow.texture = pool
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = MOUSE_FILTER_IGNORE
	pane.add_child(glow)
	glow.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pane.add_child(stage)
	stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var foot := VBoxContainer.new()
	foot.mouse_filter = MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override(&"separation", 0)
	foot.alignment = BoxContainer.ALIGNMENT_END
	pane.add_child(foot)
	foot.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 20)
	_kind = say("", 15, Kit.CREAM_SOFT)
	_name = say("", 26, Kit.CREAM, true)
	_about = say("", 15, Kit.CREAM_SOFT)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for one: Label in [_kind, _name, _about]: foot.add_child(one)
	var under := HBoxContainer.new()
	under.name = &"Rods"
	under.add_theme_constant_override(&"separation", 10)
	under.custom_minimum_size.y = 36
	left.add_child(under)
	for i in TackleWear.SLOTS:
		var tab := button("", take.bind(i))
		tab.custom_minimum_size.x = 64
		_tabs.append(tab)
		under.add_child(tab)
	_said = say("", 15, Kit.GOLD)
	_said.size_flags_horizontal = SIZE_EXPAND_FILL
	_said.size_flags_vertical = SIZE_SHRINK_CENTER
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_said.clip_text = true
	under.add_child(_said)
	_renew = button("모두 교체", func() -> void:
		_say(game.f.equipment.renew(game.camp.hand))
		refresh())
	under.add_child(_renew)
	halves.add_child(Kit.rule(true))
	var list := VBoxContainer.new()
	list.name = &"Cells"
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 8)
	halves.add_child(list)
	for i in CELLS.size(): list.add_child(_row(i))
