extends PanelContainer
## The keys that matter at this moment, small and half clear at the right of
## the water, and the whole list for the settings board (F1). It says which
## key does what, never that a fish is biting.
const Kit := preload("res://ui/Kit.gd")

## Every key, by what it is for. A name starting with "icon:" is a picture.
const GROUPS := [
	["낚시", [
		[["V"], "릴 풀기 / 잠그기"],
		[["icon:mouse_left"], "누르고 있다 떼서 던지기"],
		[["Shift", "icon:mouse_left"], "더 세게 던지기"],
		[["icon:mouse_left"], "줄이 나간 열린 릴: 잠그고 떼기"],
		[["icon:mouse_left"], "잠긴 릴: 챔질 / 누르고 감기"],
		[["icon:mouse_right"], "찌 가까이 보기, 대 당기기"],
		[["icon:mouse_right"], "다 끌어온 물고기 들어 올리기"],
		[["Space"], "대 세우기, 큰 물고기는 뜰채"],
		[["Shift", "icon:mouse_left"], "빨리 감기"],
		[["[", "]"], "감기 속도"],
		[["휠"], "드래그 조이기 / 풀기"],
		[["Q"], "대기 중 채비 끝까지 거두기"],
	]],
	["채비와 자리", [
		[["1", "2", "3"], "낚싯대 들기 / 내려놓기"],
		[["4"], "의자에 앉기"],
		[["5"], "손전등"],
		[["B"], "미끼 고르기"],
		[["Z"], "채비 고르기"],
		[["U"], "장비 살펴보기 / 정비"],
		[["X"], "방울 / 경보기 고르기"],
		[["H"], "장력 보조 켜기 / 끄기"],
	]],
	["걷기", [
		[["W", "A", "S", "D"], "걷기"],
		[["Shift"], "달리기"],
		[["Space"], "뛰기"],
		[["E"], "관리소, 표지판"],
		[["R"], "물가로 돌아가기"],
	]],
	["조타와 트롤링", [
		[["E"], "사다리 발치에서 조타석 오르내리기"],
		[["W", "S"], "스로틀 앞으로 / 뒤로"],
		[["A", "D"], "키 좌 / 우"],
		[["1", "2", "3"], "루어 대를 선미 거치대에 꽂기 / 들기"],
		[["Q"], "채비 거두기"],
	]],
	["화면", [
		[["I"], "가방"],
		[["J"], "어류 도감"],
		[["O"], "조과 일지"],
		[["Tab"], "지도"],
		[["T"], "수족관"],
		[["M"], "소리 켜기 / 끄기"],
		[["F1"], "전체 키"],
		[["Esc"], "메뉴 / 뒤로"],
	]],
]

## What to list at each moment of a cast.
const ALWAYS := [[["F1"], "전체 키"], [["Esc"], "메뉴"]]
const MOMENTS := {
	"empty": [[["1", "2", "3"], "낚싯대 들기"], [["4"], "의자"], [["E"], "관리소, 표지판"]],
	"locked": [[["V"], "릴 풀기"], [["Z"], "채비 고르기"], [["U"], "장비"], [["B"], "미끼 고르기"], [["1", "2", "3"], "낚싯대"]],
	"ready": [[["icon:mouse_left"], "누르고 있다 떼서 던지기"], [["Shift", "icon:mouse_left"], "더 세게"], [["V"], "릴 잠그기"]],
	"charge": [[["icon:mouse_left"], "떼면 던지기"]],
	# V cannot change an accepted flight. Its first click queues a latch
	# at splash; Q still cancels the flight rather than winding it.
	"flight_open": [[["icon:mouse_left"], "착수 때 잠김"], [["Q"], "투척 취소"]],
	"flight": [[["Q"], "투척 취소"]],
	"loose": [[["V"], "릴 잠그기"], [["Q"], "채비 거두기"]],
	"wait": [[["icon:mouse_left"], "누르고 감기 / 입질 땐 챔질"], [["icon:mouse_right"], "찌 가까이 보기"], [["Q"], "끝까지 거두기"], [["1", "2", "3"], "내려놓기"]],
	"lure": [[["icon:mouse_left"], "누르고 감기"], [["icon:mouse_right"], "대 당기기"], [["Q"], "채비 거두기"]],
	"retrieve": [[["icon:mouse_left"], "누르고 감기"], [["Q"], "끝까지 거두기"]],
	"auto_retrieve": [],
	"land": [[["icon:mouse_right"], "들어 올리기"], [["Space"], "뜰채로 뜨기"], [["icon:mouse_left"], "누르고 당겨 오기"]],
	"land_big": [[["Space"], "뜰채로 뜨기"], [["icon:mouse_left"], "누르고 당겨 오기"]],
	"tug": [[["icon:mouse_left"], "누르고 감기"], [["icon:mouse_right"], "대 당기기"], [["Shift", "icon:mouse_left"], "빨리 감기"], [["휠"], "드래그 조이기 / 풀기"]],
	"fight": [[["icon:mouse_left"], "누르고 감기"], [["icon:mouse_right"], "대 당기기"], [["Shift", "icon:mouse_left"], "빨리 감기"]],
	"helm": [[["W", "S"], "스로틀"], [["A", "D"], "키"], [["E"], "조타석 내려가기"]],
}

## Listed too while it is dark and the torch is out.
const TORCH := [["5"], "손전등"]
## This contextual row has a different action from waiting Q recall.
const CUT_LINE := [["Q 길게"], "줄 끊기"]

var game
var _said := []
var _lines := VBoxContainer.new()


func setup(owner_game) -> void:
	game = owner_game
	name = "KeyGuide"
	mouse_filter = MOUSE_FILTER_IGNORE
	# Enamel half seen through: enough to read white words over a bright wood.
	add_theme_stylebox_override(&"panel", Kit.roomy("tin", Vector2(22, 14), Color(1, 1, 1, .5)))
	_lines.add_theme_constant_override(&"separation", 7)
	_lines.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_lines)
	hide()


## Which list fits now.
func moment() -> String:
	var f = game.f
	if game.get("_helm_up") == true: return "helm"
	if game.camp.hand < 0: return "empty"
	match f.phase:
		"idle": return "ready" if f.bail_open else "locked"
		"charge": return "charge"
		"flight": return "flight_open" if f.bail_open else "flight"
		"land": return "land_big" if f.needs_net() else "land"
		"retrieve": return "retrieve" if f._manual_wind else "auto_retrieve"
		"fight": return "tug" if f.native_fight() else "fight"
	if f.bail_open: return "loose"
	return "lure" if f.spin != null else "wait"


## The lines that fit now. What the first lesson's cue says already is not
## said twice.
func now_lines() -> Array:
	var where:=moment()
	var lines: Array = MOMENTS[where].duplicate()
	var f=game.f
	# Only this fresh press latches an open bail. Winding or striking waits
	# for release and a new press; the other moment controls stay the same.
	if f.bail_open and where in ["loose","retrieve","fight","tug","land","land_big"]:
		var latch:="잠그고 떼기"
		if f.phase=="bite": latch="잠그고 뗐다 챔질"
		elif f.spin!=null or f.phase in ["retrieve","fight","land"]: latch="잠그고 뗐다 다시 감기"
		var replaced:=false
		for i in lines.size():
			if lines[i][0]==["icon:mouse_left"]:
				lines[i]=[["icon:mouse_left"],latch]
				replaced=true
			elif lines[i][0]==["Shift","icon:mouse_left"]:
				lines[i]=[["Shift","icon:mouse_left"],"잠근 뒤 빨리 감기"]
			elif lines[i][0]==["Q"] and f.spin==null and f.phase in ["wait","bite","retrieve"]:
				lines[i]=[["Q"],"끝까지 거두기"]
		if not replaced: lines.push_front([["icon:mouse_left"],latch])
	# Exactly the same action gate as Lake; no guide on secured, idle,
	# parked, Gyeonji or otherwise ineligible rods.
	if where in ["fight","tug","land","land_big"] and game.has_method("_line_cut_eligible") and game._line_cut_eligible():
		lines.append(CUT_LINE)
	if game.clock.period() == "night" and not game.p.torch.on: lines.append(TORCH)
	var cue: Array = game.lesson.line
	return lines.filter(func(line: Array) -> bool: return cue.is_empty() or line[0] != cue[0]) + ALWAYS


func follow(shown: bool) -> void:
	visible = shown
	if not shown: return
	var now := now_lines()
	if now == _said: return
	_said = now
	for old in _lines.get_children():
		_lines.remove_child(old)
		old.queue_free()
	for line: Array in now:
		_lines.add_child(row(line, 17, 26))
	set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE, 36)


## The caps and pictures of one line, then what they do.
static func row(line: Array, size: int, side: float) -> HBoxContainer:
	var made := caps(line[0], size, side)
	var said := Kit.words(Label.new(), size)
	said.add_theme_font_override(&"font", Kit.FONT)
	said.text = line[1]
	said.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.add_child(said)
	return made


## The keys alone: a cap for each name, a picture for each "icon:".
static func caps(keys: Array, size: int, side: float) -> HBoxContainer:
	var made := HBoxContainer.new()
	made.mouse_filter = MOUSE_FILTER_IGNORE
	made.add_theme_constant_override(&"separation", 5)
	for key: String in keys:
		if key.begins_with("icon:"):
			var pic := TextureRect.new()
			pic.texture = Kit.icon(key.trim_prefix("icon:"))
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2(side, side)
			pic.mouse_filter = MOUSE_FILTER_IGNORE
			made.add_child(pic)
			continue
		var cap := PanelContainer.new()
		cap.add_theme_stylebox_override(&"panel", Kit.skin("key"))
		cap.size_flags_vertical = SIZE_SHRINK_CENTER
		cap.mouse_filter = MOUSE_FILTER_IGNORE
		var word := Label.new()
		word.text = key
		word.add_theme_font_override(&"font", Kit.FONT)
		word.add_theme_font_size_override(&"font_size", size - 2)
		word.add_theme_color_override(&"font_color", Kit.CREAM)
		cap.add_child(word)
		made.add_child(cap)
	return made


## The whole list, a column to each group.
static func sheet() -> HBoxContainer:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 34)
	for group: Array in GROUPS:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.add_theme_constant_override(&"separation", 6)
		var heading := Kit.words(Label.new(), 18, Kit.GOLD)
		heading.add_theme_font_override(&"font", Kit.FONT)
		heading.text = group[0]
		column.add_child(heading)
		for line: Array in group[1]: column.add_child(row(line, 16, 26))
		columns.add_child(column)
	return columns
