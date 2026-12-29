extends CanvasLayer
## On the way to another place: above, the view that waits there; below, its
## name, something to read (TravelTips) and how far along the building of it is.
## The world is not drawn meanwhile, which also leaves the builder more frames.

const Kit := preload("res://ui/Kit.gd")
const Tips := preload("res://ui/TravelTips.gd")
const FADE := 0.45
## Frames the new place is drawn under the picture first: its materials are
## made ready then, and would hold up the first steps there.
const SETTLE := 6
## The line runs up to here while the place is built. The building gives no
## count of its own, so the line slows towards it instead of stopping.
const BUILT := 0.92
const USUAL := 3.0 # Seconds.
## On a longer way the next tip comes after this long, time enough to read one.
const READ := 6.0

var _whole := Control.new()
var _picture := TextureRect.new()
var _called: Label
var _heading: Label
var _tip: Label
var _place := ""
var _catalog := []
var _turned := 0.0
var _line: Control
var _going := -1.0
var _shown := 0.0
var _cap := 0
var _trip := 0
var _fade: Tween
var _vsync := DisplayServer.VSYNC_ENABLED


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
	_picture.anchor_bottom = .5
	var foot := ColorRect.new()
	foot.color = Kit.DARK
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whole.add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	foot.anchor_top = .5
	_called = _word(66, Kit.CREAM, 28, 113)
	_heading = _word(17, Kit.GOLD, 146, 172)
	_tip = _word(22, Kit.CREAM, 176, 250)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line = Kit.bar(3.0)
	_whole.add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_line.offset_left = 64
	_line.offset_right = -64
	_line.offset_top = -58
	_line.offset_bottom = -55
	set_process(false)


## A line of words in the lower half, from `top` to `bottom` under the picture.
func _word(size: int, color: Color, top: float, bottom: float) -> Label:
	var one := Kit.words(Label.new(), size, color)
	one.add_theme_font_override("font", Kit.FONT)
	_whole.add_child(one)
	one.anchor_top = .5
	one.anchor_bottom = .5
	one.anchor_right = 1.0
	one.offset_left = 64
	one.offset_right = -64
	one.offset_top = top
	one.offset_bottom = bottom
	return one


func _turn_tip() -> void:
	_turned = 0.0
	var said := Tips.next(_place, _catalog)
	_heading.text = said[0]
	_tip.text = said[1]


## Whether it still hides the world. While it fades the player is there already.
func covers() -> bool:
	return _going >= 0.0


func open(id: String, title: String, catalog: Array) -> void:
	_place = id
	_catalog = catalog
	_turn_tip()
	_picture.texture = picture_of(id)
	_called.text = title
	var fresh := not covers()
	_trip += 1
	if _fade != null: _fade.kill() # Off again before it had gone.
	_going = 0.0
	_shown = 0.0
	_whole.modulate.a = 1.0
	visible = true
	if fresh:
		_cap = Engine.max_fps
		_vsync = DisplayServer.window_get_vsync_mode()
	# The builder waits for a frame each time it asks the renderer for something:
	# let them come as quickly as they can, not at the screen's own pace.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().disable_3d = true
	set_process(true)
	_draw_line(0.0)


## The place stands: draw it a few times out of sight, then let it through.
func lift() -> void:
	_give_back()
	var trip := _trip
	for i in SETTLE:
		_shown = lerpf(_shown, 1.0, .5)
		_draw_line(_shown)
		await get_tree().process_frame
		if trip != _trip: return
	_draw_line(1.0)
	_going = -1.0
	set_process(false)
	_whole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade = create_tween()
	_fade.tween_property(_whole, "modulate:a", 0.0, FADE)
	_fade.tween_callback(_gone)


func _gone() -> void:
	visible = false
	_picture.texture = null


func _give_back() -> void:
	Engine.max_fps = _cap
	DisplayServer.window_set_vsync_mode(_vsync)
	get_viewport().disable_3d = false


func _process(delta: float) -> void:
	_going += delta
	_turned += delta
	if _turned > READ: _turn_tip()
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
