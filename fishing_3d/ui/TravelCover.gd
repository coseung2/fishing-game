extends CanvasLayer
## On the way to another place: the view that waits there, its name and how far
## along the building of it is, while the place is built behind the picture.
## The world is not drawn meanwhile, which also leaves the builder more frames.

const Kit := preload("res://ui/Kit.gd")
const FADE := 0.45
## Frames the new place is drawn under the picture first: its materials are
## made ready then, and would hold up the first steps there.
const SETTLE := 6
## The line runs up to here while the place is built. The building gives no
## count of its own, so the line slows towards it instead of stopping.
const BUILT := 0.92
const USUAL := 3.0 # Seconds.

var _whole := Control.new()
var _picture := TextureRect.new()
var _called: Label
var _line: Control
var _going := -1.0
var _shown := 0.0
var _cap := 0


static func picture_of(id: String) -> Texture2D:
	for path: String in ["res://ui/art/arrival_%s.webp" % id, "res://ui/art/place_%s.webp" % id]:
		if ResourceLoader.exists(path): return load(path)
	return null


func _init() -> void:
	name = "TravelCover"
	layer = 90
	visible = false
	add_child(_whole)
	_whole.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_whole.mouse_filter = Control.MOUSE_FILTER_STOP
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whole.add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Darker at the foot, where the words stand, as on the loading screen.
	var fall := Gradient.new()
	fall.set_color(0, Color(Kit.DARK, .0))
	fall.set_color(1, Color(Kit.DARK, .88))
	var sheet := GradientTexture2D.new()
	sheet.gradient = fall
	sheet.fill_from = Vector2.ZERO
	sheet.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = sheet
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whole.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.anchor_top = .40
	_called = Kit.words(Label.new(), 66, Kit.CREAM)
	_called.add_theme_font_override("font", Kit.FONT)
	_whole.add_child(_called)
	_called.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_called.offset_left = 64
	_called.offset_right = -64
	_called.offset_top = -165
	_called.offset_bottom = -80
	_line = Kit.bar(3.0)
	_whole.add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_line.offset_left = 64
	_line.offset_right = -64
	_line.offset_top = -58
	_line.offset_bottom = -55
	set_process(false)


## Whether it still hides the world. While it fades the player is there already.
func covers() -> bool:
	return _going >= 0.0


func open(id: String, title: String) -> void:
	_picture.texture = picture_of(id)
	_called.text = title
	_going = 0.0
	_shown = 0.0
	_whole.modulate.a = 1.0
	visible = true
	_cap = Engine.max_fps
	# The builder hands its meshes over between frames: let them come quickly.
	Engine.max_fps = 0
	get_viewport().disable_3d = true
	set_process(true)
	_draw_line(0.0)


## The place stands: draw it a few times out of sight, then let it through.
func lift() -> void:
	_give_back()
	for i in SETTLE:
		_shown = lerpf(_shown, 1.0, .5)
		_draw_line(_shown)
		await get_tree().process_frame
	_draw_line(1.0)
	_going = -1.0
	set_process(false)
	_whole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := create_tween()
	fade.tween_property(_whole, "modulate:a", 0.0, FADE)
	await fade.finished
	if covers(): return # Off again before it had gone.
	visible = false
	_picture.texture = null


func _give_back() -> void:
	Engine.max_fps = _cap
	get_viewport().disable_3d = false


func _process(delta: float) -> void:
	_going += delta
	_whole.mouse_filter = Control.MOUSE_FILTER_STOP
	_shown = maxf(_shown, BUILT * (1.0 - exp(-_going / USUAL)))
	_draw_line(_shown)


func _draw_line(share: float) -> void:
	(_line.get_child(1) as Control).anchor_right = share


## Nothing pressed on the way reaches the menu under the picture.
func _input(event: InputEvent) -> void:
	if covers() and not event is InputEventMouseMotion: get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if covers(): _give_back()
