extends "res://ui/Page.gd"
## The tackle page (U). On the left the rod in the hand, or the piece that is
## picked (RodStage); on the right the rod's own line and under it a row for
## each piece on it: its picture, name and figures, how much of it is left,
## and what changes it. Rods 1 to 3 are taken up here as on the water.

const Stage := preload("res://ui/RodStage.gd")
const Pictures := preload("res://ui/TacklePictures.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const RigGuide := preload("res://scripts/fishing/RigGuide.gd")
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
const CHOICES := [&"hook", &"rig", &"bait", &"alarm", &"leader", &"line", &"rod", &"reel"]
const WIRE := "wire"
## The cell each quick key opens.
const CELL_OF := {&"hook": 4, &"rig": 5, &"bait": 6, &"alarm": 7}
## How much of its picture a hook fills, so that a bigger one looks bigger.
const HOOK_FILLS := {3: .42, 5: .50, 7: .59, 9: .71, 12: .86, 16: 1.0}
const Baits := preload("res://scripts/fishing/Baits.gd")
const BUY_WHERE := "산빛 저수지 관리소에서 사요"
const ALARMS := {BiteAlarm.NONE: "초릿대만 보고 입질을 읽어요", BiteAlarm.BELL: "내려놓은 낚싯대 끝에서 울려요",
	BiteAlarm.ALARM: "줄이 움직이면 소리와 불빛으로 알려요", BiteAlarm.WIRELESS: "멀리 걸어가도 수신기가 울려요"}

var game
## The picked row, or -1 for the whole rod.
var picked := -1
## Where the keyboard stands in the open list of options.
var cursor := 0
var stage := Stage.new()
var pictures := Pictures.new()
var _tabs := []
var _cells := []
var _kind: Label
var _name: Label
var _about: Label
var _said: Label
var _renew: Button
var _picker: VBoxContainer
var _grid: GridContainer
var _cards := []
var _entries := []
var _picker_kind: StringName = &""
var _opened := false


func _init() -> void:
	name = &"TackleBench"
	pictures.set_capture_enabled(false)
	visibility_changed.connect(_sync_visibility)
	hide()


func setup(owner_game) -> void:
	game = owner_game
	frame("장비")
	add_child(pictures)
	pictures.ready_for.connect(func(key: String) -> void:
		for cell: Dictionary in _cells:
			if cell.key == key: cell.icon.texture = pictures.picture(key)
		for card: Dictionary in _cards:
			if card.key == key: card.icon.texture = pictures.picture(key))
	_build()


func open(part: StringName = &"") -> void:
	picked = CELL_OF[part] if CELL_OF.has(part) else -1
	_picker_kind = &""
	_entries = []
	_say("")
	show()
	_opened = true
	_resume_visible()


func close() -> void:
	_opened = false
	pictures.set_capture_enabled(false)
	stage.sleep()
	hide()


# Hiding the page (including through an ancestor) stops both studios now,
# not on the next frame. Reopening resumes only after the rod stage is ready.
func _sync_visibility() -> void:
	if not _opened or not is_visible_in_tree():
		pictures.set_capture_enabled(false)
		stage.sleep()
		return
	_resume_visible.call_deferred()


func _resume_visible() -> void:
	if not _opened or not is_visible_in_tree(): return
	if DisplayServer.get_name() != "headless":
		stage.wake(game.f.catalog)
		stage.look(&"all" if picked < 0 else CELLS[picked][0])
	pictures.set_capture_enabled(true)
	refresh()


## Nothing is changed while the line is out.
func _ashore() -> bool:
	return game.f.phase == "idle"


func pick(i: int) -> void:
	picked = -1 if i == picked else clampi(i, -1, CELLS.size() - 1)
	_say("")
	if _opened and is_visible_in_tree(): stage.look(&"all" if picked < 0 else CELLS[picked][0])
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
		KEY_LEFT, KEY_A:
			if not event.echo: _move_cursor(-1)
		KEY_RIGHT, KEY_D:
			if not event.echo: _move_cursor(1)
		KEY_P: service(picked, false)
		KEY_Y: service(picked, true)
		KEY_1, KEY_2, KEY_3:
			if not event.echo: take(code - KEY_1)
		KEY_B, KEY_N:
			if not event.echo: _cell_key(&"bait")
		KEY_Z:
			if not event.echo: _cell_key(&"rig")
		KEY_X:
			if not event.echo: _cell_key(&"alarm")
		KEY_M:
			if not event.echo: game.toggle_sound()
		KEY_ESCAPE, KEY_U:
			if not event.echo: closed.emit()
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				if _picker.visible: choose_index(cursor)
				else: closed.emit()
		_: return false
	return true


func _move(step: int) -> void:
	var to := 0 if picked < 0 else picked + step
	if to < 0 or to >= CELLS.size() or to == picked: return
	pick(to)


## Another cell's key opens it; the same one again goes back to the water.
func _cell_key(kind: StringName) -> void:
	var at: int = CELL_OF[kind]
	if picked == at: closed.emit()
	else: pick(at)


func _move_cursor(step: int) -> void:
	if not _picker.visible or _entries.size() < 2: return
	cursor = posmod(cursor + step, _entries.size())
	_say("")
	refresh()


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
		&"rig":
			var rigs: Array = _rigs_here()
			_fit_rig(rigs[posmod(rigs.find(f.rig) + step, rigs.size())])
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


## Another rig on the line. What was waiting to be said of the lure on the water
## (Angling.set_rig) goes with the lure.
## 지금 고를 수 있는 채비들. 견지대는 여울 자리에서만 차례에 들어온다.
func _rigs_here() -> Array:
	var out: Array = Rigs.ORDER.duplicate()
	if game._rig_allowed("gyeonji") or game.f.rig == "gyeonji": out.append("gyeonji")
	return out


func _fit_rig(id: String) -> bool:
	if not game.f.set_rig(id): return false
	# 견지대에서 다른 채비로 바꿨으면 흘리던 줄을 거둔다. 새 채비는 그대로 남는다.
	var view = game.get("gv")
	if id != "gyeonji" and view != null and view.session != null:
		view.reel_up()
	if id != "lure" and game.message.text == game.f.SHOP_BAIT_ON_LURE: game.expire = 0.0
	return true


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


func _gear_profile()->bool:
	return game.f.purse!=null and game.f.purse.gear_enabled

func _gear_usable()->bool:
	return _gear_profile() and game.f.rust_enabled and game.f.RustTug.rated_available() and not game.f.purse.locked

func _choose_gear(kind:StringName,grade:int)->bool:
	if not _ashore() or not _gear_usable(): return false
	var selected:Vector3i=game.f.effective_gear_stages()
	selected[Purse.GEAR_KINDS.find(kind)]=grade
	return game.f.set_gear_stages(selected.x,selected.y,selected.z)

## What a row's piece is called.
func spec(id: StringName) -> String:
	var f = game.f
	if _gear_profile() and id in Purse.GEAR_KINDS:
		var grade:int=f.purse.equipped_gear(id)
		return Purse.GEAR_NAMES[id][grade-1]
	match id:
		&"rod": return "%d번 낚싯대" % (maxi(game.camp.hand, 0) + 1)
		&"reel": return "소형 스피닝 릴"
		&"line": return "강화 원줄" if _strong() else "기본 원줄"
		&"leader":
			if f.wire_fitted(): return "와이어 목줄"
			if f.rig == "lure": return "루어 직결"
			return "%d호 바늘 목줄" % _hook()
		&"hook": return "루어 바늘" if f.rig == "lure" else "%d호 가지바늘" % _hook() if _strings() else "%d호 바늘" % f.hook_size
		&"rig": return str(Rigs.info(f.rig).title)
		&"bait": return "루어" if f.rig == "lure" else Baits.WORDS[f.chosen_bait()]
		&"alarm": return BiteAlarm.TITLES[f.alarm]
	return ""


## Whether the branched rig is on in its own lake, with hooks of its own.
func _strings() -> bool:
	return Rigs.strings(game.f.rig, game.map_id)


func _hook() -> int:
	return Rigs.STRING.hook if _strings() else game.f.hook_size


func _strong() -> bool:
	return float(game.f._cast_loadout.line_strength) > 102.0


## Its figures, as [name, value, colour] in order.
func figures(row: Array) -> Array:
	var f = game.f
	var out := []
	match row[0]:
		&"rod": out = [["길이", "2.1 m"], ["세기",spec(&"rod").trim_suffix(" 낚싯대") if _gear_profile() else "경질"]]
		&"reel": out = [["최대 드래그", "%.1f kgf" % (6.1*Purse.GearStages.brake_scale(f.effective_gear_stages())) if _gear_profile() else "6.1 kgf"]]
		&"line": out = [["강도", "%.1f kgf" % (Purse.GearStages.line_kgf(f.effective_gear_stages()) if _gear_profile() else float(f._cast_loadout.line_strength) * .03)]]
		&"leader":
			if f.rig != "lure": out = [["거뜬한 무게", "%s" % Hooks.made_for(_hook())]]
	for part: int in row[2]:
		var left := _left(part)
		var called: String = "내구도" if row[2].size() == 1 else TackleWear.PARTS[part]
		out.append([called, _percent(left), Kit.CREAM if left >= .6 else Kit.worn(left)])
	if row[0] in [&"rig", &"bait", &"alarm"]: out = [["", _hint(row[0])]]
	if row[0] == &"bait" and f.rig != "lure" and f.counted(f.chosen_bait()):
		out.push_front(["남음", "%d번" % f.purse.left(f.chosen_bait())])
	return out


func _hint(id: StringName) -> String:
	var f = game.f
	match id:
		&"rod": return "큰 물고기를 억지로 세우면 대와 가이드가 상해요"
		&"reel": return "줄이 빨리 풀릴수록 드래그 패드가 닳아요"
		&"line": return "감고 풀 때마다 조금씩 쓸려요"
		&"leader":
			if f.wire_fitted(): return "이빨에 강하고, 다른 고기는 덜 물어요"
			return "바늘 크기에 맞춰 굵기가 정해져요. 버거운 물고기를 만나면 상해요"
		&"hook": return "" if f.rig == "lure" else Hooks.HINTS[_hook()]
		&"rig": return Rigs.STRING.here if _strings() else str(Rigs.info(f.rig).hint)
		&"bait":
			if f.rig == "lure": return "루어에는 미끼를 달지 않아요"
			return Baits.HINTS[f.chosen_bait()] if _bait_is_free() else "관리소에서 고른 미끼를 써요"
		&"alarm": return ALARMS[f.alarm]
	return ""


static func _percent(left: float) -> String:
	return "교체 필요" if left <= 0.0 else "%d%%" % maxi(1, floori(left * 100.0 + .0001))


## What the picked cell can hold, one entry per card.
func _options(kind: StringName) -> Array:
	var f = game.f
	var base := {"rig": f.rig, "hook": f.hook_size, "alarm": f.alarm, "worn": snappedf(f.equipment.rows[maxi(game.camp.hand, 0)][2], .05), "bait": f.chosen_bait(), "strong": _strong(), "wire": f.wire_fitted()}
	var out := []
	match kind:
		&"line", &"rod", &"reel":
			if not _gear_profile(): return out
			for grade in range(1,Purse.GEAR_PRICES[kind].size()+1):
				var owned:bool=f.purse.has_gear(kind,grade)
				var st:Dictionary=base.duplicate()
				out.append({"id":grade,"title":Purse.GEAR_NAMES[kind][grade-1],
					"about":"보유 장비" if owned else BUY_WHERE,
					"extra":"" if owned else Purse.won(Purse.GEAR_PRICES[kind][grade-1]),
					"state":st,"owned":owned,"selectable":owned and _ashore() and _gear_usable(),"chosen":f.purse.equipped_gear(kind)==grade})
		&"leader":
			var owned_wire: bool = f.has_wire()
			var fitted: bool = f.wire_fitted()
			var plain: Dictionary = base.duplicate()
			plain["wire"] = false
			out.append({"id": "leader", "title": "루어 직결" if f.rig == "lure" else "일반 목줄", "about": "바늘에 맞춘 목줄", "extra": "이빨에 약해요",
				"state": plain, "owned": true, "selectable": _ashore(), "chosen": not fitted})
			var wire_state: Dictionary = base.duplicate()
			wire_state["wire"] = true
			out.append({"id": WIRE, "title": "와이어 목줄", "about": "이빨에 끊기지 않아요" if owned_wire else BUY_WHERE,
				"extra": "다른 고기는 덜 물어요" if owned_wire else "관리소 " + Purse.won(Purse.WIRE_PRICE), "state": wire_state,
				"owned": owned_wire, "selectable": owned_wire and _ashore(), "chosen": fitted})
		&"hook":
			for size: int in Hooks.ORDER:
				var owned: bool = f.has_hook(size)
				var st: Dictionary = base.duplicate()
				st["hook"] = size
				st["fill"] = HOOK_FILLS[size]
				out.append({"id": size, "title": "%d호 바늘" % size, "about": Hooks.HINTS[size] if owned else BUY_WHERE,
					"extra": "버티는 무게 %s" % Hooks.made_for(size), "state": st,
					"owned": owned, "selectable": owned and f.rig != "lure" and _ashore(), "chosen": f.hook_size == size})
		&"rig":
			for id: String in _rigs_here():
				var st: Dictionary = base.duplicate()
				st["rig"] = id
				var can: bool = _ashore() and (id != "gyeonji" or game._rig_allowed(id))
				out.append({"id": id, "title": str(Rigs.info(id).title), "about": _rig_about(id), "extra": "",
					"state": st, "owned": true, "selectable": can, "chosen": f.rig == id})
		&"bait":
			if f.rig == "lure":
				var st: Dictionary = base.duplicate()
				st["rig"] = "lure"
				st["bait"] = "lure"
				out.append({"id": "lure", "title": Baits.WORDS["lure"], "about": "루어에는 미끼를 달지 않아요",
					"extra": "", "state": st, "owned": true, "selectable": false, "chosen": true})
			else:
				var free: bool = _bait_is_free()
				var ids: Array = f.baits.slice(0, f.bait_count()) + [Baits.LIVE]
				for id: String in ids:
					var owned: bool = f.has_bait(id)
					var about: String = Baits.HINTS[id]
					if not free: about = "관리소에서 고른 미끼를 써요"
					elif not owned: about = "작은 물고기를 보관하면 담겨요" if id == Baits.LIVE else BUY_WHERE
					var extra := ""
					if owned and free and f.counted(id):
						extra = "남음 %d번" % f.purse.left(id)
					var st: Dictionary = base.duplicate()
					st["bait"] = id
					out.append({"id": id, "title": Baits.WORDS[id], "about": about, "extra": extra,
						"state": st, "owned": owned, "selectable": owned and free and _ashore(), "chosen": f.chosen_bait() == id})
		&"alarm":
			for id: String in BiteAlarm.ORDER:
				var st: Dictionary = base.duplicate()
				st["alarm"] = id
				out.append({"id": id, "title": BiteAlarm.TITLES[id], "about": ALARMS[id], "extra": "",
					"state": st, "owned": true, "selectable": _ashore(), "chosen": f.alarm == id})
	return out


## The rig guide that Z used to speak on the water, for the rig's own card.
func _rig_about(id: String) -> String:
	if id == "gyeonji":
		return "물안개 계곡의 여울 자리에서만 쓰는 68 cm 견지대예요" if game._rig_allowed(id) else "물안개 계곡의 여울 자리에서만 쓸 수 있어요"
	var f = game.f
	var about: Dictionary = Rigs.info(id)
	# The branched rig is for one lake: its card says what it does there, and
	# elsewhere where to take it, for it fishes there as the deep float does.
	if id == Rigs.STRING.rig: return Rigs.STRING.here if Rigs.strings(id, game.map_id) else str(about.hint)
	var cast_rig: String = f._guide_rig(id, str(about.bait))
	var here := RigGuide.line(f.catalog, f.species_weights, cast_rig, f._bite_traits, f._guide_bait()) if f.catalog is Array else ""
	if cast_rig != id: here = f.SHOP_BAIT_ON_LURE + ("" if here.is_empty() else "  " + here)
	return str(about.hint) if here.is_empty() else here


## The entries of the open picker, in card order.
func options() -> Array:
	return _entries


func _show_picker(kind: StringName) -> void:
	var entries := _options(kind)
	if kind != _picker_kind or _cards.size() != entries.size():
		_picker_kind = kind
		for old in _grid.get_children():
			_grid.remove_child(old)
			old.queue_free()
		_cards.clear()
		for i in entries.size():
			var card := _make_card(i)
			_grid.add_child(card.box)
			_cards.append(card)
		cursor = 0
		for i in entries.size():
			if entries[i].chosen: cursor = i
	_entries = entries
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var card: Dictionary = _cards[i]
		card.box.add_theme_stylebox_override(&"panel", Kit.roomy("leather" if entry.chosen else "hide", Vector2(8, 6), Color(1.22, 1.22, 1.22) if i == cursor else Color.WHITE))
		card.title.text = entry.title
		card.title.add_theme_color_override(&"font_color", Kit.CREAM if entry.owned else Kit.CREAM_SOFT)
		card.about.text = entry.about
		card.extra.text = entry.extra
		card.icon.modulate = Color(1, 1, 1, 1.0 if entry.owned else .35)
		card.press.disabled = not entry.selectable
		card.mark.visible = i == cursor and not entry.chosen
		var key: String = Pictures.key_of(kind, entry.state)
		card.key = key
		card.icon.texture = pictures.picture(key)
		pictures.want(kind, entry.state, stage._fish)


## Takes the option on the cursor, if this is a moment it may be changed.
func choose_index(i: int) -> bool:
	if not _picker.visible or i < 0 or i >= _entries.size(): return false
	var entry: Dictionary = _entries[i]
	if not entry.selectable:
		if not entry.owned: _say(entry.about)
		return false
	var f = game.f
	match _picker_kind:
		&"line", &"rod", &"reel":
			if not _choose_gear(_picker_kind,int(entry.id)):
				_say(Purse.UNSAVED)
				return false
		&"hook":
			if not f.set_hook(entry.id): return false
		&"rig":
			if not _fit_rig(str(entry.id)): return false
		&"bait":
			var id: String = str(entry.id)
			if id == Baits.LIVE:
				f.minnow_equipped = true
			else:
				var at: int = f.baits.find(id)
				if at < 0: return false
				f.minnow_equipped = false
				f.bait = at
		&"alarm":
			f.alarm = str(entry.id)
		&"leader":
			if not f.set_wire(str(entry.id) == WIRE): return false
		_: return false
	cursor = i
	_say("")
	refresh()
	return true


func _on_card(i: int) -> void:
	cursor = i
	choose_index(i)


func _make_card(i: int) -> Dictionary:
	var box := PanelContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(0, 126)
	var press := Button.new()
	press.focus_mode = FOCUS_NONE
	for state: StringName in [&"normal", &"pressed", &"hover_pressed", &"disabled", &"focus"]: press.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	press.add_theme_stylebox_override(&"hover", Kit.skin("slip"))
	press.pressed.connect(_on_card.bind(i))
	box.add_child(press)
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.add_theme_constant_override(&"separation", 2)
	box.add_child(words)
	var top := HBoxContainer.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_theme_constant_override(&"separation", 6)
	words.add_child(top)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(42, 42)
	top.add_child(icon)
	var title := say("", 17, Kit.CREAM, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.size_flags_vertical = SIZE_SHRINK_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(title)
	var about := say("", 14, Kit.CREAM_SOFT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.size_flags_vertical = SIZE_EXPAND_FILL
	words.add_child(about)
	var extra := say("", 14, Kit.CREAM_SOFT)
	extra.custom_minimum_size.y = 18
	words.add_child(extra)
	var mark := Panel.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.add_theme_stylebox_override(&"panel", Kit.focus("hide"))
	mark.visible = false
	box.add_child(mark)
	return {"box": box, "press": press, "icon": icon, "title": title, "about": about, "extra": extra, "mark": mark, "key": ""}


func refresh() -> void:
	if game == null or not _opened or not is_visible_in_tree(): return
	var f = game.f
	var hand: int = game.camp.hand
	var state := {"rig": f.rig, "hook": f.hook_size, "alarm": f.alarm, "worn": snappedf(f.equipment.rows[maxi(hand, 0)][2], .05), "bait": f.chosen_bait(), "strong": _strong(), "wire": f.wire_fitted()}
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
		cell.button.accessibility_name = "%s %s %s" % [row[1], cell.title.text, " ".join(PackedStringArray(figures(row).map(func(one: Array) -> String: return "%s %s" % [one[0], one[1]])))]
	var kind: StringName = CELLS[picked][0] if picked >= 0 else &""
	var choice: bool = kind in CHOICES and (kind not in Purse.GEAR_KINDS or _gear_profile())
	_picker.visible = choice
	if choice:
		_show_picker(kind)
	else:
		_picker_kind = &""
		_entries = []
	_renew.visible = _ashore() and all < 1.0
	note.text = ("이 실행 모드에서는 장비 등급을 바꿀 수 없어요" if kind in Purse.GEAR_KINDS and _gear_profile() and not _gear_usable() else "") if _ashore() else "줄이 물에 있어 지금은 볼 수만 있어요"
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
	for one: Button in [mend, fresh]:
		one.size_flags_vertical = SIZE_SHRINK_CENTER
		inside.add_child(one)
	var bar := Kit.bar()
	column.add_child(bar)
	_cells.append({"button": press, "pane": pane, "icon": icon, "key": "", "title": title, "figures": figures_, "bar": bar, "least": 1.0, "mend": mend, "fresh": fresh})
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
	_picker = VBoxContainer.new()
	_picker.name = &"Picker"
	_picker.visible = false
	_picker.add_theme_constant_override(&"separation", 8)
	left.add_child(_picker)
	_grid = GridContainer.new()
	_grid.name = &"Choices"
	_grid.columns = 3
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 8)
	_grid.add_theme_constant_override(&"v_separation", 8)
	_picker.add_child(_grid)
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
