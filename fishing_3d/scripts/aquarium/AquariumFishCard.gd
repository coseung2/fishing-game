extends PanelContainer
## One fish beside its tank, on a dark leather mat: its portrait, size, mood, company and where it
## was met, with the other tanks underneath to move it to.
signal move_to(tank_id: int)
signal closed
signal book_requested

const Kit := preload("res://ui/Kit.gd")
const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")
const SizeScale := preload("res://ui/SizeScale.gd")
const NEW_TANK := -1
const WIDE := 396.0

var picture := TextureRect.new()
var facts := {}
var places: GridContainer
var _title := Label.new()
var _numbers := Label.new()
var _scale := SizeScale.new()
var _mood := Label.new()
var _reason := Label.new()
var _rows: GridContainer
var _heading := Label.new()


func _init() -> void:
	name = &"AquariumFishCard"
	add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(24, 18)))
	custom_minimum_size.x = WIDE
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 7)
	add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	_ink(_title, 27, Kit.CREAM)
	head.add_child(_title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	for item: Array in [["도감 보기", book_requested], ["닫기", closed]]:
		var button := Button.new()
		button.text = item[0]
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override(&"font_size", 16)
		Kit.dress(button, "leather", Vector2(11, 5))
		button.pressed.connect((item[1] as Signal).emit)
		head.add_child(button)
	body.add_child(head)
	picture.custom_minimum_size = Vector2(0, 108)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	body.add_child(picture)
	var pool := Kit.glow()
	picture.add_child(pool)
	pool.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ink(_numbers, 20, Kit.CREAM)
	_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_numbers)
	body.add_child(_scale)
	var mood := HBoxContainer.new()
	mood.add_theme_constant_override(&"separation", 10)
	_ink(_mood, 22, Kit.GOLD)
	_ink(_reason, 18, Kit.CREAM_SOFT)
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
	_ink(_heading, 18, Kit.CREAM_SOFT)
	_heading.text = "다른 수조로 옮기기"
	body.add_child(_heading)
	places = GridContainer.new()
	places.name = &"Places"
	places.columns = 3
	places.add_theme_constant_override(&"h_separation", 6)
	places.add_theme_constant_override(&"v_separation", 6)
	body.add_child(places)


static func _ink(label: Label, size: int, color: Color) -> void:
	Kit.words(label, size, color)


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
	for line: Array in [["함께", known.friends], ["좋아하는 미끼", known.baits], ["좋아하는 때", known.likes],
			["만난 곳", known.met if not known.met.is_empty() else "일지에 남아 있지 않아요"], ["보호종", known.notice]]:
		if str(line[1]).is_empty():
			continue
		var what := Label.new()
		_ink(what, 17, Kit.CREAM_SOFT)
		what.text = line[0]
		what.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_rows.add_child(what)
		var said := Label.new()
		_ink(said, 17, Kit.CREAM)
		said.text = line[1]
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_child(said)
	_scale.show_length(known.id, known.cm)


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
		_place("새 수조\n들이기", NEW_TANK, not editable)


func _place(text: String, id: int, off: bool) -> void:
	var button := Button.new()
	button.text = text
	button.disabled = off
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 52
	button.clip_text = true
	button.tooltip_text = text.replace("\n", "  ")
	button.add_theme_font_size_override(&"font_size", 16)
	button.add_theme_constant_override(&"line_spacing", -2)
	Kit.dress(button, "wood", Vector2(6, 4))
	button.pressed.connect(func() -> void: move_to.emit(id))
	places.add_child(button)
