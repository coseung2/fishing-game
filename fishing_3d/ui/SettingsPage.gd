extends "res://ui/Page.gd"
## The settings page: screen, graphics, sound and controls in tabs on the left,
## one item per line on the right, the picked line's words below. Screen and
## graphics choices are only written on the page until "적용" puts them on
## together: each one makes the renderer build things anew, and that is felt.
## Sound and controls change at once. A screen change asks to be kept for ten seconds.
## The last tab only reads: the makers and the licences, in one long scroll.

const Graphics := preload("res://scripts/save/Graphics.gd")
const KeyGuide := preload("res://ui/KeyGuide.gd")
const ShaderStock := preload("res://scripts/save/ShaderStock.gd")
const TABS := [["display", "화면"], ["graphics", "그래픽"], ["sound", "소리"], ["controls", "조작"], ["licenses", "라이선스"]]
const LICENSE_FILES := ["res://Credits.txt", "res://THIRD_PARTY_LICENSES.txt", "res://RUST_LIBRARY_NOTICES.txt"]
const CONFIRM_SECONDS := 10.0
const NOTE := "화면과 그래픽은 적용을 눌러야 바뀌어요"
const NOTE_WAITING := "아직 적용하지 않은 변경이 있어요"
const DESC := {
	"preset": "그래픽 항목을 한 번에 정해요. 높을수록 그래픽 카드 부담이 커요. 화면 탭의 설정은 바뀌지 않아요.",
	"window": "창, 테두리 없는 전체 화면, 전체 화면(독점) 중에서 골라요. 적용한 뒤 10초 안에 유지를 눌러야 해요.",
	"size": "창 모드의 창 크기예요. 적용한 뒤 10초 안에 유지를 눌러야 해요.",
	"monitor": "게임 창을 열 모니터예요.",
	"vsync": "화면이 찢어져 보이는 것을 막아요. 끄면 반응이 조금 빨라져요.",
	"fps": "1초에 그리는 화면 수의 상한이에요. 낮추면 발열과 소음이 줄어요.",
	"brightness": "화면 전체의 밝기예요.",
	"scale": "풍경을 그리는 해상도예요. 낮추면 빨라지고, 100%를 넘기면 나뭇잎이 덜 자글거리지만 부담이 크게 늘어요.",
	"driver": "게임을 다시 켜면 바뀌어요.",
	"upscale": "낮은 해상도로 그린 풍경을 또렷하게 키워 속도를 높여요. FSR 2.2를 쓰면 MSAA와 TAA는 꺼져요.",
	"sharp": "FSR로 키운 화면의 느낌이에요. 왼쪽일수록 또렷하고 오른쪽일수록 부드러워요.",
	"aa": "계단처럼 보이는 테두리와 자글거림을 줄여요. MSAA는 배수가 높을수록 부담이 커요.",
	"shadows": "그림자의 또렷함과 부드러움이에요. 높을수록 부담이 커요.",
	"ao": "물건 틈과 구석에 지는 옅은 그늘이에요. 끄면 빨라지지만 화면이 밋밋해져요.",
	"gi": "주변에 부딪혀 돌아오는 빛이에요. 끄면 빨라져요.",
	"fog": "빛줄기와 물안개예요. 안개가 있는 낚시터에서만 차이가 나요. 끄면 빨라져요.",
	"reflections": "물에 비친 풍경의 또렷함이에요. 높을수록 부담이 커요.",
	"textures": "비스듬히 보이는 바닥과 나무판의 또렷함이에요. 부담은 작아요.",
	"mips": "먼 풍경의 질감이에요. 왼쪽일수록 또렷하지만 자글거리고, 오른쪽일수록 부드러워요.",
	"sound": "게임 소리예요. M 키로도 켜고 꺼요.",
	"key_guide": "낚시 중 지금 쓸 수 있는 키를 오른쪽에 작게 보여 줘요.",
	"licenses": "마우스 휠, ↑ ↓, Page Up, Page Down으로 읽어요.",
}
const PRESET_WORDS := {"low": "낮음", "medium": "보통", "high": "높음", "ultra": "최고", "custom": "사용자 지정"}
const WINDOW_WORDS := {"windowed": "창", "fullscreen": "테두리 없는 전체 화면", "exclusive": "전체 화면(독점)"}
const VSYNC_WORDS := {"disabled": "끔", "enabled": "켬", "adaptive": "느릴 때만 끔", "mailbox": "켬 (반응 빠르게)"}
const UPSCALE_WORDS := {"off": "끔", "fsr": "AMD FSR 1.0", "fsr2": "AMD FSR 2.2"}
const DRIVER_WORDS := {"vulkan": "Vulkan", "d3d12": "DirectX 12"}
const AA_WORDS := {"off": "끔", "fxaa": "FXAA", "smaa": "SMAA", "msaa2x": "MSAA 2배", "msaa4x": "MSAA 4배",
	"msaa8x": "MSAA 8배", "msaa4x_smaa": "MSAA 4배 + SMAA", "taa": "TAA"}
const SHADOW_WORDS := {"low": "낮음", "medium": "보통", "high": "높음", "ultra": "최고"}
const MIRROR_WORDS := {"low": "낮음", "medium": "보통", "high": "높음"}
const TEXTURE_WORDS := {2: "2배", 4: "4배", 8: "8배", 16: "16배"}
const FSR2_WORDS := {50: "성능 50%", 59: "균형 59%", 67: "품질 67%", 100: "네이티브 AA 100%"}


class BarInput extends Control:
	signal dragged(ratio: float)
	var strip: Control
	var _down := false

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_STOP
		strip = Kit.bar(4.0)
		add_child(strip)

	func _ready() -> void:
		strip.anchor_left = 0.0
		strip.anchor_right = 1.0
		strip.anchor_top = 0.5
		strip.anchor_bottom = 0.5
		strip.offset_left = 0.0
		strip.offset_right = 0.0
		strip.offset_top = -5.0
		strip.offset_bottom = 5.0

	func show_ratio(ratio: float) -> void:
		var fill: ColorRect = strip.get_child(1)
		fill.anchor_right = clampf(ratio, 0.0, 1.0)
		fill.color = Kit.GOLD

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_down = event.pressed
			if event.pressed:
				dragged.emit(clampf(event.position.x / maxf(1.0, size.x), 0.0, 1.0))
			accept_event()
		elif event is InputEventMouseMotion:
			if _down and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				dragged.emit(clampf(event.position.x / maxf(1.0, size.x), 0.0, 1.0))
				accept_event()
			elif _down:
				_down = false


var game
## What the page shows and changes; `live` is what the game runs on.
var g: Graphics
var live: Graphics
var tab := "display"
var picked := 0
var _rows: Array = []
var _tabs := {}
var _list: VBoxContainer
var _desc: Label
var _stats: Label
var _reset: Button
var _apply: Button
var _sheet: Control = null
var _pages: RichTextLabel = null
var _confirm_layer: Control
var _confirm_text: Label
var _confirm_left := 0.0
var _confirm_prev := {}
var _confirm_active := false
var _stat_at := 0.0
var _preparing := false
var _stat_text := ""


func setup(owner_game) -> void:
	game = owner_game
	live = game.graphics
	g = live.draft()
	name = &"SettingsPage"
	frame("설정")
	note.text = NOTE
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override(&"separation", 22)
	body.add_child(spread)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 124
	side.add_theme_constant_override(&"separation", 8)
	spread.add_child(side)
	for pair: Array in TABS:
		var b := button(pair[1], _switch_to.bind(pair[0]), Vector2(10, 6))
		b.custom_minimum_size = Vector2(124, 44)
		b.add_theme_font_size_override(&"font_size", 17)
		side.add_child(b)
		_tabs[pair[0]] = b
	spread.add_child(Kit.rule(true))
	var pane := VBoxContainer.new()
	pane.size_flags_horizontal = SIZE_EXPAND_FILL
	pane.add_theme_constant_override(&"separation", 8)
	spread.add_child(pane)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 12)
	pane.add_child(head)
	_stats = say("", 14, Kit.CREAM_SOFT)
	_stats.size_flags_horizontal = SIZE_EXPAND_FILL
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_stats)
	_reset = button("기본값으로", _reset_all, Vector2(12, 5))
	_reset.add_theme_font_size_override(&"font_size", 17)
	head.add_child(_reset)
	_apply = button("적용", apply_choices, Vector2(18, 5))
	_apply.add_theme_font_size_override(&"font_size", 17)
	head.add_child(_apply)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 6)
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	pane.add_child(_list)
	_desc = say("", 14, Kit.CREAM_SOFT)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size.y = 42
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	pane.add_child(_desc)
	_build_confirm()


func open(tab_id := "display", focus_id := "") -> void:
	g = live.draft()
	_show_tab(tab_id, focus_id)
	_stat_at = 0.0
	show()
	_update_stats()


## Chrome calls this when the page is hidden; an unkept screen change rolls back.
func close_page() -> void:
	if _preparing: return # The choice is being put on: it ends by itself.
	if _confirm_active:
		_revert_confirm()
	hide()


func _process(delta: float) -> void:
	if not visible: return
	if _confirm_active:
		_confirm_left -= delta
		_confirm_clock()
		if _confirm_left <= 0.0:
			_revert_confirm()
			return
	_stat_at -= delta
	if _stat_at <= 0.0:
		_stat_at = .25
		_update_stats()


func _update_stats() -> void:
	var vp: Viewport = game.get_viewport()
	if vp == null: return
	var base := Vector2i(vp.size)
	if base.x <= 0 or base.y <= 0: base = DisplayServer.window_get_size()
	var ratio: float = live.effective().scaling_scale
	var shot := Vector2i(maxi(1, roundi(base.x * ratio)), maxi(1, roundi(base.y * ratio)))
	var text := "FPS %d  ·  렌더 %d×%d" % [int(roundi(Engine.get_frames_per_second())), shot.x, shot.y]
	if not is_equal_approx(ratio, 1.0):
		text += " (%d%%)" % roundi(ratio * 100.0)
	if text != _stat_text:
		_stat_text = text
		_stats.text = text


# --- Tabs -----------------------------------------------------------------------

func _switch_to(tab_id: String) -> void:
	if _confirm_active: return
	_show_tab(tab_id)


func _switch_tab(step: int) -> void:
	var ids := []
	for pair: Array in TABS: ids.append(pair[0])
	var at := ids.find(tab)
	_show_tab(ids[posmod(at + step, ids.size())])


func _show_tab(tab_id: String, focus_id := "") -> void:
	var keep := focus_id
	if keep == "": keep = str(_rows[picked].get("id", "")) if picked >= 0 and picked < _rows.size() else ""
	tab = tab_id if TABS.any(func(pair: Array) -> bool: return pair[0] == tab_id) else "display"
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	_rows.clear()
	_sheet = null
	_pages = null
	_reset.visible = tab != "licenses"
	match tab:
		"display": _build_display()
		"graphics": _build_graphics()
		"sound": _build_sound()
		"controls": _build_controls()
		"licenses": _build_licenses()
	picked = 0
	if keep != "":
		for i in _rows.size():
			if _rows[i].id == keep:
				picked = i
				break
	for pair: Array in TABS:
		var b: Button = _tabs[pair[0]]
		var on: bool = pair[0] == tab
		Kit.dress(b, "leather" if on else "wood", Vector2(10, 6))
		b.add_theme_color_override(&"font_color", Kit.GOLD if on else Kit.CREAM)
		b.add_theme_color_override(&"font_hover_color", Kit.GOLD if on else Kit.CREAM)
	_fill_values()
	_update_visuals()


# --- Rows -----------------------------------------------------------------------

func _add_choice(id: String, title: String, options: Array, get_value: Callable, set_value: Callable) -> void:
	var panel := PanelContainer.new()
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(line)
	var label := say(title, 17, Kit.CREAM_SOFT)
	label.custom_minimum_size.x = 176
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(label)
	var row := {"id": id, "kind": "choice", "panel": panel, "options": options, "get": get_value, "set": set_value,
		"value": null, "desc": str(DESC.get(id, "")), "title": title}
	var left := _arrow("◀")
	line.add_child(left)
	var value := say("", 17, Kit.CREAM)
	value.custom_minimum_size.x = 244
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(value)
	var right := _arrow("▶")
	line.add_child(right)
	row.value = value
	row["at"] = _rows.size()
	left.pressed.connect(func() -> void:
		_pick(int(row.at))
		_step_row(int(row.at), -1))
	right.pressed.connect(func() -> void:
		_pick(int(row.at))
		_step_row(int(row.at), 1))
	panel.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_pick(int(row.at)))
	_rows.append(row)
	_list.add_child(panel)


func _add_bar(id: String, title: String, whole: bool, low: float, high: float, step: float, fmt: String,
		get_value: Callable, set_value: Callable) -> void:
	var panel := PanelContainer.new()
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(line)
	var label := say(title, 17, Kit.CREAM_SOFT)
	label.custom_minimum_size.x = 176
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(label)
	var bar := BarInput.new()
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(180, 26)
	line.add_child(bar)
	var value := say("", 17, Kit.CREAM)
	value.custom_minimum_size.x = 78
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(value)
	var row := {"id": id, "kind": "bar", "panel": panel, "get": get_value, "set": set_value,
		"whole": whole, "low": low, "high": high, "step": step, "fmt": fmt,
		"value": value, "bar": bar, "desc": str(DESC.get(id, "")), "title": title}
	row["at"] = _rows.size()
	bar.dragged.connect(func(ratio: float) -> void:
		_pick(int(row.at))
		_drag_bar(row, ratio))
	panel.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_pick(int(row.at)))
	_rows.append(row)
	_list.add_child(panel)


func _arrow(word: String) -> Button:
	var b := Button.new()
	b.text = word
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = Vector2(32, 28)
	b.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(b, "wood", Vector2(6, 2))
	return b


func _build_display() -> void:
	_add_choice("window", "화면 모드", _labelled(Graphics.WINDOWS, WINDOW_WORDS),
		func() -> Variant: return g.window_mode, _set_graphics.bind("window"))
	if g.window_mode == "windowed":
		var sizes := []
		for s: Vector2i in g.size_options(): sizes.append(s)
		_add_choice("size", "창 크기", _labelled(sizes, {}),
			func() -> Variant: return g.window_size, _set_graphics.bind("size"))
	if g.screen_count() > 1:
		var screens := []
		for i in g.screen_count(): screens.append(i)
		var labels := {}
		for i in screens:
			var area := DisplayServer.screen_get_size(i)
			labels[i] = "%d번 모니터 (%d×%d)" % [i + 1, area.x, area.y]
		_add_choice("monitor", "모니터", _labelled(screens, labels),
			func() -> Variant: return g.monitor, _set_graphics.bind("monitor"))
	_add_choice("vsync", "수직 동기", _labelled(Graphics.VSYNCS, VSYNC_WORDS),
		func() -> Variant: return g.vsync, _set_graphics.bind("vsync"))
	_add_choice("fps", "프레임 제한", [[0, "제한 없음"], [30, "30"], [60, "60"], [90, "90"], [120, "120"], [144, "144"], [165, "165"], [240, "240"]],
		func() -> Variant: return g.fps, _set_graphics.bind("fps"))
	_add_bar("brightness", "밝기", false, 0.8, 1.2, 0.01, "%.2f",
		func() -> Variant: return g.brightness, _set_graphics.bind("brightness"))


func _build_graphics() -> void:
	if OS.get_name() == "Windows":
		_add_choice("driver", "그래픽 드라이버", _labelled(Graphics.DRIVERS, DRIVER_WORDS),
			func() -> Variant: return g.driver, _set_graphics.bind("driver"))
	var presets := ["low", "medium", "high", "ultra", "custom"]
	_add_choice("preset", "프리셋", _labelled(presets, PRESET_WORDS),
		func() -> Variant: return g.preset, _set_graphics.bind("preset"))
	if g.upscale == "fsr2":
		_add_choice("scale", "품질 단계", _labelled(Graphics.FSR2_SCALES, FSR2_WORDS),
			func() -> Variant: return g.scale, _set_graphics.bind("scale"))
	elif g.upscale == "fsr":
		_add_bar("scale", "해상도 배율", true, 50.0, 100.0, 5.0, "%.0f%%",
			func() -> Variant: return g.scale, _set_graphics.bind("scale"))
	else:
		_add_bar("scale", "해상도 배율", true, 50.0, 200.0, 5.0, "%.0f%%",
			func() -> Variant: return g.scale, _set_graphics.bind("scale"))
	_add_choice("upscale", "업스케일", _labelled(Graphics.UPSCALES, UPSCALE_WORDS),
		func() -> Variant: return g.upscale, _set_graphics.bind("upscale"))
	if g.upscale != "off":
		_add_bar("sharp", "부드러움", false, 0.0, 2.0, 0.05, "%.2f",
			func() -> Variant: return g.sharp, _set_graphics.bind("sharp"))
	_add_choice("aa", "안티에일리어싱", _labelled(Graphics.AA, AA_WORDS),
		func() -> Variant: return g.aa, _set_graphics.bind("aa"))
	_add_choice("shadows", "그림자", _labelled(Graphics.SHADOWS, SHADOW_WORDS),
		func() -> Variant: return g.shadows, _set_graphics.bind("shadows"))
	_add_choice("ao", "틈새 그늘 (AO)", [[true, "켬"], [false, "끔"]],
		func() -> Variant: return g.ao, _set_graphics.bind("ao"))
	if bool(g.want.get("sdfgi", false)):
		_add_choice("gi", "전역 조명 (SDFGI)", [[true, "켬"], [false, "끔"]],
			func() -> Variant: return g.gi, _set_graphics.bind("gi"))
	_add_choice("fog", "입체 안개", [[true, "켬"], [false, "끔"]],
		func() -> Variant: return g.fog, _set_graphics.bind("fog"))
	_add_choice("reflections", "수면 반사", _labelled(Graphics.REFLECTIONS, MIRROR_WORDS),
		func() -> Variant: return g.reflections, _set_graphics.bind("reflections"))
	_add_choice("textures", "바닥 질감 (이방성)", _labelled(Graphics.TEXTURES, TEXTURE_WORDS),
		func() -> Variant: return g.textures, _set_graphics.bind("textures"))
	_add_bar("mips", "먼 질감 부드러움", false, -1.0, 0.5, 0.05, "%+.2f",
		func() -> Variant: return g.mips, _set_graphics.bind("mips"))


func _build_sound() -> void:
	_add_choice("sound", "소리", [[true, "켬"], [false, "끔"]],
		func() -> Variant: return game.audible, _set_sound)


func _build_controls() -> void:
	_add_choice("key_guide", "키 안내", [[true, "켬"], [false, "끔"]],
		func() -> Variant: return game.prefs.key_guide, _set_key_guide)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	_list.add_child(gap)
	_sheet = KeyGuide.sheet()
	_sheet.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_child(_sheet)


func _build_licenses() -> void:
	_list.add_child(say("만든 사람들과 라이선스", 17, Kit.CREAM, true))
	_pages = RichTextLabel.new()
	_pages.bbcode_enabled = false
	_pages.threaded = true
	_pages.focus_mode = FOCUS_NONE
	_pages.size_flags_horizontal = SIZE_EXPAND_FILL
	_pages.size_flags_vertical = SIZE_EXPAND_FILL
	_pages.add_theme_font_size_override(&"normal_font_size", 14)
	_pages.add_theme_color_override(&"default_color", Kit.CREAM_SOFT)
	var parts := PackedStringArray()
	for path: String in LICENSE_FILES:
		var words := FileAccess.get_file_as_string(path)
		parts.append(words if words != "" else "%s 파일을 읽지 못했어요." % path.get_file())
	_pages.add_text("\n\n".join(parts))
	_list.add_child(_pages)


func _scroll_pages(amount: float) -> void:
	_pages.get_v_scroll_bar().value += amount


func _labelled(values: Array, words: Dictionary) -> Array:
	var out := []
	for v: Variant in values:
		var text: String
		if v is Vector2i:
			text = "%d×%d" % [v.x, v.y]
		elif words.has(v):
			text = str(words[v])
		else:
			text = str(v)
		out.append([v, text])
	return out


func _pick(step_to: int) -> void:
	if _rows.is_empty(): return
	picked = clampi(step_to, 0, _rows.size() - 1)
	_update_visuals()


func _fill_values() -> void:
	var waiting := not g.same_as(live)
	_apply.disabled = not waiting
	note.text = NOTE_WAITING if waiting else NOTE
	for row: Dictionary in _rows:
		var current: Variant = row.get.call()
		if row.kind == "choice":
			var shown := str(current)
			for pair: Array in row.options:
				if pair[0] == current:
					shown = str(pair[1])
					break
			row.value.text = shown
		else:
			row.value.text = row.fmt % float(current)
			var ratio: float = (float(current) - row.low) / maxf(0.0001, row.high - row.low)
			row.bar.show_ratio(clampf(ratio, 0.0, 1.0))
		row.panel.accessibility_name = "%s: %s" % [str(row.title), str(row.value.text)]


func _update_visuals() -> void:
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		row.panel.add_theme_stylebox_override(&"panel", Kit.roomy("leather" if i == picked else "hide", Vector2(12, 4)))
	if picked >= 0 and picked < _rows.size():
		_desc.text = str(_rows[picked].get("desc", ""))
	else:
		_desc.text = str(DESC.get(tab, ""))


func _step_row(at: int, dir: int) -> void:
	if at < 0 or at >= _rows.size() or _confirm_active: return
	var row: Dictionary = _rows[at]
	var current: Variant = row.get.call()
	if row.kind == "choice":
		var options: Array = row.options
		var now := -1
		for i in options.size():
			if options[i][0] == current:
				now = i
				break
		var nxt: Variant = options[posmod(now + dir, options.size())][0]
		_change_row(row, nxt, dir)
	else:
		var raw: float = float(current) + float(dir) * float(row.step)
		_change_row(row, _round_bar(row, raw), dir)


func _drag_bar(row: Dictionary, ratio: float) -> void:
	if _confirm_active: return
	var raw: float = float(row.low) + ratio * (float(row.high) - float(row.low))
	_change_row(row, _round_bar(row, raw), 0)


func _round_bar(row: Dictionary, raw: float) -> Variant:
	var low := float(row.low)
	var high := float(row.high)
	var step := float(row.step)
	var clamped: float = clampf(raw, low, high)
	var steps: float = round((clamped - low) / step)
	var v: float = clampf(low + steps * step, low, high)
	return int(round(v)) if row.whole else snappedf(v, 0.001)


func _change_row(row: Dictionary, value: Variant, dir := 0) -> void:
	if _confirm_active: return
	if not row.set.call(value): return
	match str(row.id):
		"upscale", "window", "monitor", "preset":
			_show_tab(tab, str(row.id))
		_:
			_fill_values()


func _set_graphics(value: Variant, id: String) -> bool:
	return g.set_option(id, value, false)


func _display_of(one: Graphics) -> Dictionary:
	return {"window": one.window_mode, "size": one.window_size, "monitor": one.monitor}


## Puts everything chosen on the page on the game, once. Screen mode, size and
## monitor then wait ten seconds for "유지"; until then the old ones stay written down.
func apply_choices() -> void:
	if _confirm_active or _preparing or g.same_as(live): return
	var old := _display_of(live)
	live.take(g)
	var fresh := _display_of(live)
	_put_display(old)
	_write_down()
	_put_display(fresh)
	if ShaderStock.due(live): await _prepare(_put_on)
	else: _put_on()
	if old != fresh: _start_confirm(old)
	_show_tab(tab)


func _put_on() -> void:
	live.apply(game.get_viewport(), game.w)
	live.apply_display()


## The page waits under a line of its own while the new choice's shaders are
## made. The words are on the screen first: putting it on is itself felt.
func _prepare(put_on: Callable) -> void:
	_preparing = true
	var sheet := Control.new()
	sheet.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sheet.mouse_filter = MOUSE_FILTER_STOP
	add_child(sheet)
	var dim := Kit.backdrop(.6)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sheet.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sheet.add_child(center)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 420
	stack.add_theme_constant_override(&"separation", 14)
	center.add_child(stack)
	var words := say("새 설정에 맞게 준비하는 중", 19, Kit.CREAM)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(words)
	var strip := Kit.bar(4.0)
	strip.custom_minimum_size.y = 4
	stack.add_child(strip)
	var fill: ColorRect = strip.get_child(1)
	fill.anchor_right = 0.0
	for i in 3: await get_tree().process_frame
	put_on.call()
	await ShaderStock.prepare(get_tree(), func(part: float) -> void: fill.anchor_right = part)
	sheet.queue_free()
	_preparing = false


## Says so when the choice could not be kept for the next time.
func _write_down() -> void:
	if not live.store() and live.path != "": game.notify("설정을 저장하지 못했어요. 이번에만 적용돼요")


func _set_sound(value: Variant) -> bool:
	if game.audible == bool(value): return false
	game.toggle_sound()
	return true


func _set_key_guide(value: Variant) -> bool:
	if game.prefs.key_guide == bool(value): return false
	game.prefs.key_guide = bool(value)
	game.prefs.store()
	return true


## The defaults are written on the page like any other choice.
func _reset_all() -> void:
	if _confirm_active: return
	g.reset_defaults(false)
	if not game.audible: game.toggle_sound()
	if not game.prefs.key_guide:
		game.prefs.key_guide = true
		game.prefs.store()
	_show_tab(tab)


# --- The ten-second keep ------------------------------------------------------------

func _build_confirm() -> void:
	_confirm_layer = Control.new()
	_confirm_layer.name = &"Confirm"
	_confirm_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_confirm_layer.mouse_filter = MOUSE_FILTER_STOP
	_confirm_layer.hide()
	add_child(_confirm_layer)
	var dim := Kit.backdrop(.45)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_confirm_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_IGNORE
	_confirm_layer.add_child(center)
	var board := PanelContainer.new()
	board.add_theme_stylebox_override(&"panel", Kit.roomy("board", Vector2(34, 26)))
	center.add_child(board)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 14)
	board.add_child(stack)
	var title := say("화면 설정을 바꿀까요?", 26, Kit.CREAM, true)
	stack.add_child(title)
	var words := say("10초 안에 유지를 누르지 않으면 이전 설정으로 되돌려요.", 17, Kit.CREAM_SOFT)
	stack.add_child(words)
	_confirm_text = say("", 17, Kit.GOLD)
	stack.add_child(_confirm_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", 12)
	stack.add_child(row)
	var back := button("되돌리기", _revert_confirm, Vector2(16, 8))
	back.add_theme_font_size_override(&"font_size", 17)
	row.add_child(back)
	var keep := button("유지", _keep_confirm, Vector2(18, 8))
	keep.add_theme_font_size_override(&"font_size", 17)
	row.add_child(keep)


func _start_confirm(prev: Dictionary) -> void:
	_confirm_prev = prev
	_confirm_left = CONFIRM_SECONDS
	_confirm_active = true
	_confirm_layer.show()
	_confirm_clock()


func _confirm_clock() -> void:
	_confirm_text.text = "남은 시간 %d초" % clampi(ceili(_confirm_left), 0, int(CONFIRM_SECONDS))


func _keep_confirm() -> void:
	if not _confirm_active: return
	_confirm_active = false
	_confirm_prev = {}
	_confirm_layer.hide()
	_write_down()


func _put_display(to: Dictionary) -> void:
	live.window_mode = to.window
	live.window_size = to.size
	live.monitor = to.monitor


func _revert_confirm() -> void:
	if not _confirm_active: return
	var prev := _confirm_prev
	_confirm_active = false
	_confirm_prev = {}
	_confirm_layer.hide()
	_put_display(prev)
	_write_down()
	live.apply_display()
	for id: String in ["window_mode", "window_size", "monitor"]: g.set(id, live.get(id))
	_show_tab(tab)


# --- Keys ---------------------------------------------------------------------------

func handle_input(event: InputEvent) -> bool:
	if not visible: return false
	if _preparing: return true
	if event is InputEventKey and event.pressed and not event.is_canceled() \
			and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if _confirm_active:
			if event.echo: return true
			match code:
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Y:
					_keep_confirm()
				KEY_ESCAPE, KEY_N:
					_revert_confirm()
			return true
		match code:
			KEY_ESCAPE:
				if not event.echo: closed.emit()
				return true
			KEY_TAB:
				if not event.echo: _switch_tab(-1 if event.shift_pressed else 1)
				return true
			KEY_UP, KEY_W:
				if _pages != null: _scroll_pages(-48.0)
				else: _pick(picked - 1)
				return true
			KEY_DOWN, KEY_S:
				if _pages != null: _scroll_pages(48.0)
				else: _pick(picked + 1)
				return true
			KEY_PAGEUP, KEY_PAGEDOWN:
				if _pages == null: return false
				_scroll_pages(_pages.size.y * (-0.9 if code == KEY_PAGEUP else 0.9))
				return true
			KEY_ENTER, KEY_KP_ENTER:
				if not event.echo: apply_choices()
				return true
			KEY_LEFT, KEY_A:
				_step_row(picked, -1)
				return true
			KEY_RIGHT, KEY_D:
				_step_row(picked, 1)
				return true
	return false
