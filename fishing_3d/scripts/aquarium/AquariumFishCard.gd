extends PanelContainer
## One fish on a sheet of paper: its portrait, size, mood, company and where it
## was met, with the other tanks underneath to move it to.
signal move_to(tank_id: int)
signal closed

const Kit := preload("res://ui/Kit.gd")
const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")
const NEW_TANK := -1
const WIDE := 396.0

var picture := TextureRect.new()
var facts := {}
var places: GridContainer
var _title := Label.new()
var _numbers := Label.new()
var _scale := Control.new()
var _mood := Label.new()
var _reason := Label.new()
var _rows: GridContainer
var _heading := Label.new()


func _init() -> void:
	name = &"AquariumFishCard"
	add_theme_stylebox_override(&"panel", Kit.roomy("paper", Vector2(24, 18)))
	custom_minimum_size.x = WIDE
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 7)
	add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	_ink(_title, 27, Kit.INK)
	head.add_child(_title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	var shut := Button.new()
	shut.name = &"Close"
	shut.text = "닫기"
	shut.focus_mode = Control.FOCUS_NONE
	shut.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(shut, "leather", Vector2(14, 5))
	shut.pressed.connect(closed.emit)
	head.add_child(shut)
	body.add_child(head)
	picture.custom_minimum_size = Vector2(0, 116)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	body.add_child(picture)
	_ink(_numbers, 20, Kit.INK)
	_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_numbers)
	_scale.custom_minimum_size = Vector2(0, 34)
	_scale.draw.connect(_draw_scale)
	body.add_child(_scale)
	var mood := HBoxContainer.new()
	mood.add_theme_constant_override(&"separation", 10)
	_ink(_mood, 22, Kit.INK_WARM)
	_ink(_reason, 18, Kit.INK_SOFT)
	_reason.size_flags_vertical = Control.SIZE_SHRINK_END
	mood.add_child(_mood)
	mood.add_child(_reason)
	body.add_child(mood)
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.add_theme_constant_override(&"h_separation", 14)
	_rows.add_theme_constant_override(&"v_separation", 2)
	body.add_child(_rows)
	var space := Control.new()
	space.custom_minimum_size.y = 4
	body.add_child(space)
	_ink(_heading, 18, Kit.INK_SOFT)
	_heading.text = "다른 수조로 옮기기"
	body.add_child(_heading)
	places = GridContainer.new()
	places.name = &"Places"
	places.columns = 2
	places.add_theme_constant_override(&"h_separation", 8)
	places.add_theme_constant_override(&"v_separation", 6)
	body.add_child(places)


static func _ink(label: Label, size: int, color: Color) -> void:
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_fish(known: Dictionary, texture: Texture2D) -> void:
	facts = known
	picture.texture = texture
	_title.text = known.name
	var numbers := PackedStringArray([known.length])
	for part: String in [known.weight, known.build]:
		if not part.is_empty():
			numbers.append(part)
	_numbers.text = "    ".join(numbers)
	_mood.text = known.mood
	_reason.text = known.reason
	for child: Node in _rows.get_children():
		child.free()
	for line: Array in [["함께", known.friends], ["좋아하는 때", known.likes],
			["만난 곳", known.met if not known.met.is_empty() else "일지에 남아 있지 않아요"], ["보호종", known.notice]]:
		if str(line[1]).is_empty():
			continue
		var what := Label.new()
		_ink(what, 17, Kit.INK_SOFT)
		what.text = line[0]
		what.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_rows.add_child(what)
		var said := Label.new()
		_ink(said, 17, Kit.INK)
		said.text = line[1]
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_child(said)
	_scale.queue_redraw()


## `shown` is the layout; the fish's own tank is left out.
func show_places(shown: Dictionary, here: int, editable: bool) -> void:
	for child: Node in places.get_children():
		child.free()
	for i: int in shown.tanks.size():
		if i == here:
			continue
		var count: int = shown.tanks[i].fish.size()
		var full := count >= Tanks.CAPACITY
		_place("%s\n%s" % [Tanks.label_of(shown, i), "가득 찼어요" if full else "%d / %d" % [count, Tanks.CAPACITY]],
			int(shown.tanks[i].id), full or not editable)
	if shown.tanks.size() < Tanks.MAX_TANKS:
		_place("새 수조\n들여서 옮기기", NEW_TANK, not editable)


func _place(text: String, id: int, off: bool) -> void:
	var button := Button.new()
	button.text = text
	button.disabled = off
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 54
	button.add_theme_font_size_override(&"font_size", 17)
	button.add_theme_constant_override(&"line_spacing", -2)
	Kit.dress(button, "wood", Vector2(10, 4))
	button.pressed.connect(func() -> void: move_to.emit(id))
	places.add_child(button)


## Young to trophy, with a mark where this fish stands.
func _draw_scale() -> void:
	const NAMES := ["치어", "성어", "대물", "트로피"]
	var wide := _scale.size.x
	var y := 8.0
	_scale.draw_line(Vector2(0, y), Vector2(wide, y), Color(Kit.INK_SOFT, .45), 3.0, true)
	for i in 5:
		var x := wide * i / 4.0
		_scale.draw_line(Vector2(x, y - 4), Vector2(x, y + 4), Color(Kit.INK_SOFT, .7), 2.0, true)
		if i < 4:
			var own: bool = facts.get("size", "") == NAMES[i]
			_scale.draw_string(Kit.FONT, Vector2(x, y + 22), NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, wide / 4.0, 15,
				Kit.INK_WARM if own else Color(Kit.INK_SOFT, .8))
	var at := Vector2(wide * float(facts.get("share", .5)), y)
	_scale.draw_circle(at, 7.0, Kit.INK_WARM, true, -1.0, true)
	_scale.draw_circle(at, 3.0, Color("f3e6c8"), true, -1.0, true)
