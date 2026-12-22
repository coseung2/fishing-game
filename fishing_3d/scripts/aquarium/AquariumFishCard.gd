extends "res://ui/FishSheet.gd"
## One fish beside its tank, on the shared fish sheet: its portrait, size, mood, company and where it
## was met, with the other tanks underneath to move it to.
signal move_to(tank_id: int)
signal closed
signal book_requested

const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")
const NEW_TANK := -1
const WIDE := 396.0

var facts := {}
var places: GridContainer
var _heading := Label.new()


func _init() -> void:
	super()
	name = &"AquariumFishCard"
	custom_minimum_size.x = WIDE
	add_action("도감 보기", func() -> void: book_requested.emit())
	add_action("닫기", func() -> void: closed.emit())
	Kit.words(_heading, 17, Kit.CREAM_SOFT)
	_heading.text = "다른 수조로 옮기기"
	add_foot(_heading)
	places = GridContainer.new()
	places.name = &"Places"
	places.columns = 3
	places.add_theme_constant_override(&"h_separation", 8)
	places.add_theme_constant_override(&"v_separation", 8)
	add_foot(places)


func show_fish(known: Dictionary, texture: Texture2D) -> void:
	facts = known
	picture.texture = texture
	title.text = known.name
	size_scale.show_length(known.id, known.cm)
	clear_rows()
	var numbers := PackedStringArray([known.length])
	for part: String in [known.weight, known.build]:
		if not part.is_empty():
			numbers.append(part)
	add_row("몸", "    ".join(numbers))
	var mood := HBoxContainer.new()
	mood.add_theme_constant_override(&"separation", 6)
	var feel := Label.new()
	Kit.words(feel, 17, Kit.GOLD)
	feel.text = known.mood
	mood.add_child(feel)
	if not str(known.reason).is_empty():
		var why := Label.new()
		Kit.words(why, 14, Kit.CREAM_SOFT)
		why.text = known.reason
		why.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mood.add_child(why)
	add_control_row("기분", mood)
	for line: Array in [["함께", known.friends], ["미끼", known.baits], ["때", known.likes],
			["만난 곳", known.met if not known.met.is_empty() else "일지에 남아 있지 않아요"], ["보호종", known.notice]]:
		var said := str(line[1])
		if line[0] == "때" and said.is_empty():
			said = "가리지 않아요"
		if said.is_empty():
			continue
		add_row(line[0], said)


## `shown` is the layout; the fish's own tank is left out.
func show_places(shown: Dictionary, here: int, editable: bool) -> void:
	for child: Node in places.get_children():
		places.remove_child(child) # Perhaps the very button being pressed.
		child.queue_free()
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
	button.add_theme_font_size_override(&"font_size", 17)
	button.add_theme_constant_override(&"line_spacing", -2)
	Kit.dress(button, "wood", Vector2(6, 4))
	button.pressed.connect(func() -> void: move_to.emit(id))
	places.add_child(button)
