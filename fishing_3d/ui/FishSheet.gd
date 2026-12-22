extends PanelContainer
## One fish's page, shared by the book and the aquarium: a title row with its
## buttons on the right, the fish's picture, its size scale, a list of
## "item | value" lines and a place for the buttons below.

const Kit := preload("res://ui/Kit.gd")
const SizeScale := preload("res://ui/SizeScale.gd")

const ITEM_WIDTH := 72
const ROW_HEIGHT := 26

var title := Label.new()
var note := Label.new()
var actions := HBoxContainer.new()
var picture := TextureRect.new()
var size_scale := SizeScale.new()
var rows := GridContainer.new()
var foot := VBoxContainer.new()


func _init() -> void:
	add_theme_stylebox_override(&"panel", Kit.skin("hide"))
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 6)
	add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 8)
	body.add_child(head)
	title.add_theme_font_override(&"font", Kit.BOLD)
	Kit.words(title, 26, Kit.CREAM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	Kit.words(note, 14, Kit.CREAM_SOFT)
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(note)
	actions.add_theme_constant_override(&"separation", 8)
	head.add_child(actions)
	picture.custom_minimum_size.y = 88
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(picture)
	var pool := Kit.glow()
	picture.add_child(pool)
	pool.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(size_scale)
	rows.columns = 2
	rows.add_theme_constant_override(&"h_separation", 6)
	rows.add_theme_constant_override(&"v_separation", 4)
	body.add_child(rows)
	foot.add_theme_constant_override(&"separation", 8)
	body.add_child(foot)
	foot.hide()


## A button on the title row's right side.
func add_action(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(button, "leather", Vector2(8, 6))
	if action.is_valid():
		button.pressed.connect(action)
	actions.add_child(button)
	return button


## A line whose value is a single piece of text; returns its label.
func add_row(item: String, value: String, color := Kit.CREAM) -> Label:
	var said := Label.new()
	Kit.words(said, 17, color)
	said.text = value
	said.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_control_row(item, said)
	return said


## A line whose value is a control of its own, such as pictures or cells.
## Its name stands level with it, or at its top beside something tall.
func add_control_row(item: String, control: Control, tall := false) -> Control:
	var what := Label.new()
	Kit.words(what, 14, Kit.CREAM_SOFT)
	what.text = item
	what.custom_minimum_size.x = ITEM_WIDTH
	what.custom_minimum_size.y = ROW_HEIGHT
	what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	what.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if tall else Control.SIZE_SHRINK_CENTER
	rows.add_child(what)
	control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, ROW_HEIGHT)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	rows.add_child(control)
	return control


func clear_rows() -> void:
	for child: Node in rows.get_children():
		rows.remove_child(child)
		child.queue_free()


## A block under the lines, for the buttons that act on the fish.
func add_foot(control: Control) -> Control:
	foot.show()
	foot.add_child(control)
	return control


func clear_foot() -> void:
	for child: Node in foot.get_children():
		foot.remove_child(child)
		child.queue_free()
	foot.hide()
