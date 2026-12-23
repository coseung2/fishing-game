extends SubViewportContainer
## The tackle on its own in a clear space, lit as in a studio: the rod whole
## and at a slant, or the one piece being looked at, close to. All of it the
## game's own models at true size (TackleItems), turning a little.

const Items := preload("res://assets/TackleItems.gd")

var _view: SubViewport
var _eye: Camera3D
var _part := &"all"
## Only for making the bait fish.
var _maker: Node3D
var _item: Node3D
var _made := []
var _state := {}
var _clock := 0.0
var _near := 0.0
var _size := 1.0
## The catalogue's row for the fish used as bait.
var _minnow := 0


func _init() -> void:
	stretch = true
	mouse_filter = MOUSE_FILTER_IGNORE


## Built when first looked at; nothing is drawn while the page is shut.
func wake(catalog: Array = []) -> void:
	_minnow = maxi(0, catalog.find_custom(func(row: Dictionary) -> bool: return row.species_id == "mid_latitude_minnow"))
	if _view == null: _build()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func sleep() -> void:
	if _view != null: _view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func look(part: StringName) -> void:
	if part == _part: return
	_part = part
	_show()


## What is on the rod now (TackleItems.build's state).
func show_rig(state: Dictionary) -> void:
	_state = state
	_show()


func _show() -> void:
	if _view == null or _state.is_empty(): return
	var said := [_state, _part]
	if said == _made: return
	_made = said
	if _item != null: _item.free()
	_item = Items.build(_part, _state, _fish)
	_view.add_child(_item)
	_near = 0.0
	_aim()


func _fish(parent: Node3D) -> Node3D:
	return _maker.fish(parent, _minnow, 5.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _item != null: _aim()


func _process(dt: float) -> void:
	if _item == null or not is_visible_in_tree(): return
	_clock += dt
	_near = move_toward(_near, 1.0, dt * 2.8)
	# A little to and fro, so the light runs over it.
	var flat: bool = _part in [&"leader", &"hook", &"bait"]
	var sway := sin(_clock * .5) * (.04 if _part in [&"all", &"rod"] else .10 if flat else .16 if _part == &"line" else .38)
	_item.rotation.y = sway
	_eye.size = _size * lerpf(1.16, 1.0, smoothstep(0.0, 1.0, _near))


func _aim() -> void:
	Items.frame(_eye, _item, _part, size.x / maxf(size.y, 1.0), Vector2(.80, .64) if _part in [&"all", &"rod"] else Vector2(.68, .58), -.10)
	_size = _eye.size


func _build() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_8X
	_view.handle_input_locally = false
	add_child(_view)
	Items.studio(_view)
	_eye = Camera3D.new()
	_view.add_child(_eye)
	_eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	_eye.current = true
	_maker = load("res://Tackle.gd").new()


func _exit_tree() -> void:
	if _maker != null: _maker.free()
	_maker = null
