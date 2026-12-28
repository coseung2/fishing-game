extends Node
## The aquarium screen: a row of tanks the player slides through, names, adds,
## clears away and moves fish between. Enter or a tap looks closer (with the
## examining camera), E decorates the tank on screen, Esc goes back a step.

signal exit_requested
## The card's "도감 보기": this fish's catalog row and its key.
signal book_requested(row: int, key: String)

const Kit := preload("res://ui/Kit.gd")
const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")
const Room := preload("res://scripts/aquarium/AquariumRoom.gd")
const Presentation := preload("res://assets/AquariumPresentation.gd")
const DecorJournal := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const Meshes := preload("res://assets/AquariumMeshes.gd")
const Portraits := preload("res://ui/FishPortraits.gd")
const Facts := preload("res://scripts/aquarium/AquariumFishFacts.gd")
const FishCard := preload("res://scripts/aquarium/AquariumFishCard.gd")

const NAME_LINE := 26
const PLATE_BUTTON := 112.0
const ROW_GAP := 8
const ROW := &"row"
const CLOSE := &"close"
const EDIT := &"edit"
const FISH := &"fish"
const NAME := &"name"
const REMOVE := &"remove"
const TAP_SLOP := 14.0
const SWIPE := 90.0
const WHEEL_GAP_MS := 140

var mode := ROW
var room := Room.new()

var _showcase: Node3D
var _camera: Camera3D
var _decor: Node3D
var _nav: Node
var _canvas: CanvasLayer
var _catalog: Array = []
var _gear: Node
# A SceneTree group contains live directional lights, not the place or its props.
# It never retains a freed map; lights removed from the tree leave it automatically.
const DAYLIGHT_GROUP := &"_aquarium_place_directionals"
var _indexed_place: WeakRef
var _world: Callable
var _records: Callable # () -> [v1 rows, v2 rows, newest ten in order]
var _sidecar_path := ""
var _decor_path := ""
var _sidecar: Tanks
var _shown := {}
var _current_id := Tanks.FIRST_ID
var _index := 0
var _active := false
var _edit_from := ROW

var _press := Vector2.INF
var _press_id := -2 # -1 mouse, >=0 touch index
var _dragging := false
var _wheel_at := 0

var _ui: Control
var _header: PanelContainer
var _leave: Button
var _previous: Button
var _next: Button
var _bottom: VBoxContainer
var _plate: PanelContainer
var _name_line: Label
var _count_line: Label
var _toast: Label
var _toast_until := 0
var _tools: HFlowContainer
var _closer: Button
var _decorate: Button
var _move_button: Button
var _rename_button: Button
var _add_button: Button
var _remove_button: Button
var _panel_holder: CenterContainer
var _panel: PanelContainer
## The fish whose card is open, over the row or the close view.
var _picked := ""
var _card: FishCard
var _tray: HFlowContainer
var _undo: Button
var _undo_move := []
var _close_press := Vector2.INF
## () -> {"period": hour of the day, "log": the catch log}, for a fish's card.
var about := Callable()
## Shared with the fish book; set before setup.
var portraits: Portraits


func setup(showcase: Node3D, camera: Camera3D, backdrop: MeshInstance3D, decor: Node3D,
		navigator: Node, canvas: CanvasLayer, catalog: Array, gear: Node, world: Callable,
		records: Callable, sidecar_path: String, decor_path: String) -> void:
	_showcase = showcase
	_camera = camera
	_decor = decor
	_nav = navigator
	_canvas = canvas
	_catalog = catalog
	_gear = gear
	_world = world
	_records = records
	_sidecar_path = sidecar_path
	_decor_path = decor_path
	name = &"AquariumCarousel"
	_sidecar = Tanks.new(sidecar_path)
	add_child(room)
	room.setup(showcase, camera, backdrop, decor, _spawn, _neighbour_ornaments)
	room.arrived.connect(_arrived)
	_nav.exit_requested.connect(_back)
	_decor.editing_changed.connect(_editing_changed)
	_build_ui()
	portraits.ready_for.connect(_portrait_ready)
	sync()


# --- Layout -------------------------------------------------------------------

## Rebuild the tanks from the journals. `fresh` is a fish just put in: its tank
## comes to the front.
func sync(fresh: Variant = null) -> void:
	var rows: Array = _records.call()
	var fish := Tanks.keyed(rows[0], rows[1], _catalog)
	_shown = _sidecar.layout(Tanks.order(fish, rows[2]))
	if _sidecar.curated():
		_sidecar.keep(_shown)
	var index := Tanks.index_of(_shown, _current_id)
	if fresh != null:
		for i: int in _shown.tanks.size():
			if _shown.tanks[i].fish.any(func(entry: Dictionary) -> bool: return is_same(entry.rec, fresh)):
				index = i
	if index < 0:
		index = clampi(_index, 0, _shown.tanks.size() - 1)
	_show(index, false)


func _show(index: int, glide: bool) -> void:
	_index = clampi(index, 0, _shown.tanks.size() - 1)
	_current_id = _shown.tanks[_index].id
	if glide:
		room.go_to(_index)
	else:
		room.show_tanks(_shown.tanks, _index)
	_decor.set_journal_path(Tanks.decor_path_for(_decor_path, _current_id))
	room.place_decor()
	if not _picked.is_empty():
		_pick(_picked if _entry(_picked) != {} else _first_key())
	_refresh_ui()


func shown() -> Dictionary:
	return _shown


func current_index() -> int:
	return _index


func current_tank_id() -> int:
	return _current_id


func sidecar() -> Tanks:
	return _sidecar


func _neighbour_ornaments(tank_id: int) -> Array:
	return DecorJournal.new(Tanks.decor_path_for(_decor_path, tank_id)).snapshot()


func _spawn(parent: Node, rec: Dictionary) -> Node3D:
	var node: Node3D = _gear.fish(parent, int(rec.id), float(rec.cm), int(rec.get("appearance_seed", 0)))
	dress(node, float(rec.cm))
	return node


## Size by length, and keep the fish on the aquarium's own layer.
func dress(node: Node3D, cm: float) -> void:
	node.scale = Vector3.ONE * clampf(cm / 50.0, 0.51, 1.26)
	for part: GeometryInstance3D in [node] + node.find_children("*", "GeometryInstance3D", true, false):
		part.layers = Presentation.MASK
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func go(step: int) -> void:
	if mode != ROW:
		return
	var index := clampi(_index + step, 0, _shown.tanks.size() - 1)
	if index == _index:
		room.release_drag()
		return
	_show(index, true)


# --- Screen -------------------------------------------------------------------

## Seed the index once per place. Directional lights added later (including
## nested or reparented ones) join through node_added. Reapply the mask on each
## entry because a light may have changed its cull mask since the previous visit.
func _shut_out_daylight(place: Node) -> void:
	var tree := get_tree()
	if _indexed_place == null or _indexed_place.get_ref() != place:
		_indexed_place = weakref(place)
		if not tree.node_added.is_connected(_index_light):
			tree.node_added.connect(_index_light)
		for light in place.find_children("*", "DirectionalLight3D", true, false):
			_index_light(light)
	for light: DirectionalLight3D in tree.get_nodes_in_group(DAYLIGHT_GROUP):
		if place.is_ancestor_of(light):
			light.light_cull_mask &= ~Presentation.MASK


func _index_light(node: Node) -> void:
	if node is DirectionalLight3D and not node.is_in_group(DAYLIGHT_GROUP):
		var place := _indexed_place.get_ref() as Node
		if place != null and place.is_ancestor_of(node):
			node.add_to_group(DAYLIGHT_GROUP)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_index_light):
		get_tree().node_added.disconnect(_index_light)
	_indexed_place = null


## Builds the room and draws it for a few frames while something covers the
## screen, so the first visit opens at once. The caller puts its camera back.
func rehearse() -> void:
	if _active:
		return
	_shut_out_daylight(_world.call())
	room.set_active(true)
	_show(_index, false)
	room.look(ROW, true)
	_ui.visible = true
	_camera.current = true
	for i in 4:
		await get_tree().process_frame
	if not _active:
		_camera.current = false
		_ui.visible = false
		room.set_active(false)


func set_active(active: bool) -> void:
	if active == _active:
		if active:
			sync()
		return
	_active = active
	clear_input()
	if active:
		_sidecar = Tanks.new(_sidecar_path) # A later launch may have written it.
		_shut_out_daylight(_world.call())
		_close_panel()
		mode = ROW
		room.set_active(true)
		sync()
		room.look(ROW, true)
		_decor.set_active(true)
		if not _sidecar.notice.is_empty():
			_say(_sidecar.notice, 6000)
	else:
		_close_panel()
		_nav.set_opened(false)
		_decor.set_active(false)
		mode = ROW
		room.set_active(false)
	_ui.visible = active
	_refresh_ui()


func clear_input() -> void:
	if _dragging:
		room.release_drag()
	_press = Vector2.INF
	_press_id = -2
	_dragging = false


func settle() -> void:
	room.settle()


func _process(_delta: float) -> void:
	if not _active:
		return
	if _toast_until > 0 and Time.get_ticks_msec() > _toast_until:
		_toast_until = 0
		_toast.hide()
		_undo_move = []
		_undo.hide()
	_place_arrows()
	_place_card()


func look_closer() -> void:
	if mode != ROW:
		return
	clear_input()
	mode = CLOSE
	room.look(CLOSE)
	_refresh_ui()


## Esc, the return button, T or Enter in the close view.
func _back() -> void:
	_unpick()
	if _decor.is_editing():
		_decor.toggle_editing()
		if mode != CLOSE:
			return
	_close_examiner()
	mode = ROW
	room.look(ROW)
	_refresh_ui()


## Close the examining camera where it stands, without it snapping home.
func _close_examiner() -> void:
	var at := _camera.transform
	var fov := _camera.fov
	_nav.set_opened(false)
	_camera.transform = at
	_camera.fov = fov


func _editing_changed(on: bool) -> void:
	if on:
		_unpick()
		_edit_from = CLOSE if mode == CLOSE else ROW
		mode = EDIT
		clear_input()
		_close_examiner()
		room.look(EDIT)
	else:
		_nav.set_editing(false)
		if not _active:
			return
		_close_examiner()
		mode = _edit_from
		room.look(CLOSE if mode == CLOSE else ROW)
	_refresh_ui()


func _arrived(view: StringName) -> void:
	if not _active or view == ROW:
		return
	_nav.set_home(room.target_view(view), room.target_fov(view))
	_nav.set_opened(true)
	_nav.set_editing(_decor.is_editing())


# --- Input --------------------------------------------------------------------

## Returns true when the event is used up; false leaves it to the buttons.
func route_input(event: InputEvent) -> bool:
	if not _active:
		return false
	if mode == CLOSE or mode == EDIT:
		return _route_examine(event)
	if mode == FISH:
		return _fish_input(event)
	if mode != ROW:
		if _is_press(event) and event is InputEventKey and _code(event) == KEY_ESCAPE:
			_close_panel()
			return true
		return false
	if event is InputEventKey:
		return _row_key(event)
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return _row_touch(event)
	if event is InputEventMouse:
		return _row_mouse(event)
	return false


static func _is_press(event: InputEvent) -> bool:
	return event.is_pressed() and not event.is_echo() and not event.is_canceled()


static func _code(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode


func _route_examine(event: InputEvent) -> bool:
	if room.flying() and _is_press(event) and not (event is InputEventScreenDrag):
		room.settle()
	if mode == CLOSE:
		if not _picked.is_empty() and event is InputEventKey and _is_press(event) and _code(event) == KEY_ESCAPE:
			_unpick()
			return true
		_close_tap(event)
	# An already-owned gesture gets its move/up even across another control.
	if _nav.owns_pointer(event):
		_nav.handle_input(event)
		return true
	if _decor.owns_pointer(event):
		_decor.route_input(event)
		return true
	if _nav.wants_gui(event) or _decor.wants_gui(event):
		return false # Godot's real Controls receive their own gesture.
	if event is InputEventMouse or event is InputEventScreenTouch:
		if _over_buttons(event.position):
			return false
	return _decor.route_input(event) or _nav.handle_input(event)


func _row_key(event: InputEventKey) -> bool:
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed or not _is_press(event):
		return false
	var code := _code(event)
	var focus := get_viewport().gui_get_focus_owner()
	if code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and focus is BaseButton and _ui.is_ancestor_of(focus):
		return false
	match code:
		KEY_LEFT, KEY_A: go(-1)
		KEY_RIGHT, KEY_D: go(1)
		KEY_ENTER, KEY_KP_ENTER: look_closer()
		KEY_E: _decor.toggle_editing()
		KEY_ESCAPE, KEY_T: exit_requested.emit()
		_: return false
	return true


func _row_mouse(event: InputEventMouse) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		# Touch arrives on its own; its mouse copy only serves the buttons.
		return not (_over_buttons(event.position))
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			if button.pressed and Time.get_ticks_msec() - _wheel_at >= WHEEL_GAP_MS:
				_wheel_at = Time.get_ticks_msec()
				go(-1 if button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 1)
			return true
		if button.button_index != MOUSE_BUTTON_LEFT:
			return false
		if button.pressed and not button.is_canceled():
			if _over_buttons(button.position):
				return false
			_begin(-1, button.position)
			return true
		if _press_id == -1:
			_finish(button.position, button.is_canceled())
			return true
		return false
	if event is InputEventMouseMotion and _press_id == -1:
		_pull(event.position)
		return true
	return false


func _row_touch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed and not event.is_canceled():
			if _press_id != -2 or _over_buttons(event.position):
				return false
			_begin(event.index, event.position)
			return true
		if event.index == _press_id:
			_finish(event.position, event.is_canceled())
			return true
		return false
	if event.index == _press_id:
		_pull(event.position)
		return true
	return false


func _begin(id: int, at: Vector2) -> void:
	_press_id = id
	_press = at
	_dragging = false


## Width on screen of the gap between two tanks.
func _gap_pixels() -> float:
	var front := Vector3(0, 0, 1.3) + room.global_position
	var a := _camera.unproject_position(front)
	var b := _camera.unproject_position(front + Vector3(room.spacing, 0, 0))
	return maxf(120.0, absf(b.x - a.x))


func _pull(at: Vector2) -> void:
	var moved := at.x - _press.x
	if not _dragging and absf(moved) < TAP_SLOP:
		return
	_dragging = true
	room.drag(-moved / _gap_pixels())


func _finish(at: Vector2, canceled: bool) -> void:
	var moved := at - _press
	var was_drag := _dragging
	clear_input()
	if canceled:
		return
	if was_drag or absf(moved.x) >= TAP_SLOP:
		if absf(moved.x) >= SWIPE:
			go(1 if moved.x < 0.0 else -1)
		return
	if moved.length() < TAP_SLOP:
		_tap(at)


## In the close view a press that does not turn into a look picks the fish.
func _close_tap(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) and not event is InputEventScreenTouch:
		return
	if event.is_pressed():
		_close_press = Vector2.INF if _over_buttons(event.position) else event.position
	elif _close_press.distance_to(event.position) < TAP_SLOP:
		_close_press = Vector2.INF
		var key := fish_at(event.position)
		if not key.is_empty():
			_pick(key)
		elif not _picked.is_empty():
			_unpick()


func _fish_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		if not _is_press(event) or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
			return false
		match _code(event):
			KEY_ESCAPE: _unpick()
			KEY_LEFT, KEY_A: _step_pick(-1)
			KEY_RIGHT, KEY_D: _step_pick(1)
			_: return false
		return true
	var press: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
		and event.device != InputEvent.DEVICE_ID_EMULATION or event is InputEventScreenTouch
	if not press or _over_buttons(event.position):
		return false
	if _is_press(event):
		var key := fish_at(event.position)
		if key.is_empty(): _unpick()
		else: _pick(key)
	return true


## The fish of the tank on screen under this point, or "".
func fish_at(at: Vector2) -> String:
	var found := ""
	var nearest := 1.0
	for entry: Dictionary in _shown.tanks[_index].fish:
		var node := room.fish_node(entry.key)
		if node == null or _camera.is_position_behind(node.global_position):
			continue
		var middle := _camera.unproject_position(node.global_position)
		var nose := _camera.unproject_position(node.global_position + node.global_basis.x * 0.5)
		var half := maxf(30.0, absf(nose.x - middle.x) + 8.0)
		var off := (at - middle) / Vector2(half, maxf(24.0, half * 0.5))
		if off.length() < nearest:
			nearest = off.length()
			found = entry.key
	return found


## A tap on a fish opens its card, on the tank looks closer, on a neighbour
## goes to it.
func _tap(at: Vector2) -> void:
	var key := fish_at(at)
	if not key.is_empty():
		_open_fish(key)
		return
	for step: int in [0, -1, 1]:
		var index := _index + step
		if index < 0 or index >= _shown.tanks.size():
			continue
		if tank_screen_rect(step).has_point(at):
			if step == 0:
				look_closer()
			else:
				go(step)
			return


## Screen bounds of the tank `step` places from the current one.
func tank_screen_rect(step: int) -> Rect2:
	var rect := Rect2()
	var first := true
	for x: float in [-Meshes.IN_X - 0.1, Meshes.IN_X + 0.1]:
		for y: float in [-2.05, 1.95]:
			var point := _camera.unproject_position(room.global_position + Vector3(x + step * room.spacing, y, 1.3))
			rect = Rect2(point, Vector2.ZERO) if first else rect.expand(point)
			first = false
	return rect


func _over_buttons(at: Vector2) -> bool:
	for control: Control in [_header, _leave, _previous, _next, _plate, _panel, _card, _undo]:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(at):
			return true
	for button: Node in _tools.get_children() + _tray.get_children():
		if button.is_visible_in_tree() and button.get_global_rect().has_point(at):
			return true
	return false


# --- Management ---------------------------------------------------------------

func _problem() -> String:
	if _sidecar.load_error != OK:
		return _sidecar.notice
	return "저장하지 못했어요. 수족관은 그대로예요."


func add_tank() -> void:
	if mode != ROW:
		return
	if _sidecar.add_tank(_shown) != OK:
		_say(_problem())
		return
	sync()
	_show(_shown.tanks.size() - 1, true)
	_say("새 수조를 들였어요.")


func remove_tank() -> void:
	_close_panel()
	if _sidecar.remove(_shown, _current_id) != OK:
		_say(_problem())
		return
	_current_id = -1
	sync()
	_say("빈 수조를 치웠어요.")


func rename_tank(text: String) -> void:
	_close_panel()
	if _sidecar.rename(_shown, _current_id, text) != OK:
		_say(_problem())
		return
	sync()
	_say("이름을 바꿨어요.")


## Move one fish of the current tank; -1 takes a new tank for it.
func move_fish(key: String, tank_id: int) -> void:
	var from := _current_id
	var at := _keys().find(key)
	if tank_id < 0:
		if _sidecar.add_tank(_shown) != OK:
			_say(_problem())
			return
		sync()
		tank_id = _shown.tanks.back().id
	var target := Tanks.index_of(_shown, tank_id)
	if _sidecar.move(_shown, key, tank_id) != OK:
		_say(_problem())
		return
	var label := Tanks.label_of(_shown, target)
	# The next fish in the tank takes its place on the card.
	if _picked == key:
		var left := _keys()
		left.erase(key)
		_picked = "" if left.is_empty() else left[clampi(at, 0, left.size() - 1)]
		if left.is_empty():
			_unpick()
	sync()
	_undo_move = [key, from]
	_say("%s에 옮겼어요." % label, 7000)
	_refresh_ui()


## Put the last moved fish back.
func undo_move() -> void:
	if _undo_move.is_empty():
		return
	var back: Array = _undo_move
	_undo_move = []
	if _sidecar.move(_shown, back[0], back[1]) != OK:
		_say(_problem())
		return
	sync()
	_say("되돌렸어요.")


# --- One fish -------------------------------------------------------------------

func _keys() -> Array:
	return _shown.tanks[_index].fish.map(func(entry: Dictionary) -> String: return entry.key)


func _first_key() -> String:
	return "" if _keys().is_empty() else _keys()[0]


func _entry(key: String) -> Dictionary:
	for entry: Dictionary in _shown.tanks[_index].fish:
		if entry.key == key:
			return entry
	return {}


## Show this fish's card again, when the player comes back from the book.
func open_fish_of(key: String) -> void:
	for i: int in _shown.tanks.size():
		if _shown.tanks[i].fish.any(func(entry: Dictionary) -> bool: return entry.key == key):
			_show(i, false)
			_open_fish(key)
			return


## Go to the longest fish of this catalog row and open its card.
func visit(row: int) -> void:
	var best := ""
	var longest := -1.0
	for tank: Dictionary in _shown.tanks:
		for entry: Dictionary in tank.fish:
			if int(entry.rec.id) == row and float(entry.rec.cm) > longest:
				longest = float(entry.rec.cm)
				best = entry.key
	open_fish_of(best)


func open_fish() -> void:
	_open_fish(_first_key())


func _open_fish(key: String) -> void:
	if mode != ROW or key.is_empty():
		return
	clear_input()
	mode = FISH
	room.make_way(true)
	_pick(key)
	_refresh_ui()


func _step_pick(step: int) -> void:
	var keys := _keys()
	_pick(keys[posmod(keys.find(_picked) + step, keys.size())])


func _pick(key: String) -> void:
	var entry := _entry(key)
	if entry.is_empty():
		_unpick()
		return
	_picked = key
	room.mark(key)
	var now: Dictionary = about.call() if about.is_valid() else {}
	var mates: Array = _shown.tanks[_index].fish.map(func(other: Dictionary) -> Dictionary: return other.rec)
	portraits.want(key, entry.rec)
	_card.show_fish(Facts.of(entry.rec, _catalog, mates, str(now.get("period", "day")), now.get("log")), portraits.picture(key))
	_card.show_places(_shown, _index, _sidecar.load_error == OK)
	_fill_tray()
	_refresh_ui()


func _unpick() -> void:
	_picked = ""
	room.mark("")
	if mode == FISH:
		mode = ROW
		room.make_way(false)
	_refresh_ui()


## A row of the tank's fish, each by its own portrait.
func _fill_tray() -> void:
	var keys := _keys()
	if _tray.get_children().map(func(b: Node) -> String: return b.get_meta(&"key")) != keys:
		for child: Node in _tray.get_children():
			_tray.remove_child(child)
			child.queue_free()
		for entry: Dictionary in _shown.tanks[_index].fish:
			var button := Button.new()
			button.set_meta(&"key", entry.key)
			button.focus_mode = Control.FOCUS_NONE
			button.custom_minimum_size = Vector2(106, 70)
			button.tooltip_text = _fish_label(entry.rec)
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.pressed.connect(_pick.bind(entry.key))
			portraits.want(entry.key, entry.rec)
			_tray.add_child(button)
	for button: Button in _tray.get_children():
		var key: String = button.get_meta(&"key")
		button.icon = portraits.picture(key)
		Kit.dress(button, "leather" if key == _picked else "wood", Vector2(6, 6))
		button.modulate = Color.WHITE if key == _picked else Color(0.82, 0.80, 0.78)


func _portrait_ready(key: String) -> void:
	for button: Button in _tray.get_children():
		if button.get_meta(&"key") == key:
			button.icon = portraits.picture(key)
	if key == _picked:
		_card.picture.texture = portraits.picture(key)


func _fish_label(rec: Dictionary) -> String:
	var id := int(rec.id)
	var species: String = _catalog[id].name if id >= 0 and id < _catalog.size() else "물고기"
	return "%s  %.1fcm" % [species, float(rec.cm)]


# --- Panels -------------------------------------------------------------------

func _open_panel(kind: StringName, title: String) -> VBoxContainer:
	_close_panel()
	clear_input()
	mode = kind
	_panel = PanelContainer.new()
	_panel.name = &"AquariumPanel"
	_panel.add_theme_stylebox_override(&"panel", Kit.skin("board"))
	# Beside the tank in a wide window, under it in a tall one.
	var wide := room.wide()
	_panel_holder.anchor_left = 0.56 if wide else 0.0
	_panel_holder.anchor_top = 0.0 if wide else 0.52
	room.make_way(true)
	_panel_holder.add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 10)
	_panel.add_child(body)
	var heading := _line(title, NAME_LINE, Kit.CREAM, HORIZONTAL_ALIGNMENT_LEFT)
	heading.add_theme_font_override(&"font", Kit.BOLD)
	body.add_child(heading)
	_refresh_ui()
	return body


func _close_panel() -> void:
	if is_instance_valid(_panel):
		# The button that asked for this may still be sending its signal.
		_panel_holder.remove_child(_panel)
		_panel.queue_free()
	_panel = null
	room.make_way(false)
	if mode in [NAME, REMOVE]:
		mode = ROW
	_refresh_ui()


func open_rename() -> void:
	if mode != ROW:
		return
	var body := _open_panel(NAME, "수조 이름")
	var field := LineEdit.new()
	field.name = &"NameField"
	field.max_length = Tanks.MAX_NAME
	field.text = Tanks.label_of(_shown, _index)
	field.custom_minimum_size = Vector2(360, 52)
	field.context_menu_enabled = false
	field.add_theme_font_override(&"font", Kit.FONT)
	field.add_theme_font_size_override(&"font_size", 17)
	field.add_theme_stylebox_override(&"normal", Kit.roomy("slip", Vector2(24, 10)))
	field.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	field.add_theme_color_override(&"font_selected_color", Kit.INK)
	field.add_theme_color_override(&"selection_color", Color("e0b25c88"))
	field.add_theme_color_override(&"font_color", Kit.INK)
	field.add_theme_color_override(&"caret_color", Kit.INK)
	field.text_submitted.connect(rename_tank)
	body.add_child(field)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	row.add_child(_button("저장", func() -> void: rename_tank(field.text), 176))
	row.add_child(_button("취소", _close_panel, 176))
	body.add_child(row)
	field.grab_focus()
	field.select_all()


func open_remove() -> void:
	if mode != ROW or not _sidecar.can_remove(_shown, _current_id):
		return
	var body := _open_panel(REMOVE, "%s를 치울까요?" % Tanks.label_of(_shown, _index))
	body.add_child(_line("물고기 기록은 그대로 남아요.", 17, Kit.CREAM, HORIZONTAL_ALIGNMENT_LEFT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	row.add_child(_button("치우기", remove_tank, 176))
	row.add_child(_button("그대로 두기", _close_panel, 176))
	body.add_child(row)


# --- Screen furniture ---------------------------------------------------------

func _line(text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	Kit.words(label, size, color)
	return label


func _button(text: String, action: Callable, width := 0.0, sheet := "wood") -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 50)
	button.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(button, sheet)
	if action.is_valid():
		button.pressed.connect(action)
	button.gui_input.connect(_release_after_point.bind(button))
	return button


## A pointer press should not leave the next Enter pressing the same button.
func _release_after_point(event: InputEvent, button: Button) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		(func() -> void:
			# Its press may have taken it off the screen.
			if is_instance_valid(button) and button.is_inside_tree(): button.release_focus()).call_deferred()


func _build_ui() -> void:
	_ui = Control.new()
	_ui.name = &"AquariumCarouselUI"
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var theme := Theme.new()
	theme.default_font = Kit.FONT
	theme.default_font_size = 17
	_ui.theme = theme

	_header = PanelContainer.new()
	_header.add_theme_stylebox_override(&"panel", Kit.roomy("plank", Vector2(26, 8)))
	_header.position = Vector2(22, 18)
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	var picture := TextureRect.new()
	picture.texture = Kit.icon("aquarium")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(44, 44)
	head.add_child(picture)
	var name_plate := _line("나의 수족관", 32, Kit.CREAM)
	name_plate.add_theme_font_override(&"font", Kit.BOLD)
	head.add_child(name_plate)
	_header.add_child(head)
	_ui.add_child(_header)

	_leave = _button("닫기  Esc", func() -> void: exit_requested.emit(), 208)
	_leave.name = &"AquariumLeave"
	_ui.add_child(_leave)
	_leave.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_leave.offset_left = -232.0
	_leave.offset_right = -24.0
	_leave.offset_top = 20.0
	_leave.offset_bottom = 72.0

	_previous = _button("←", go.bind(-1), 76, "disc")
	_previous.name = &"AquariumPrevious"
	_previous.tooltip_text = "이전 수조"
	_next = _button("→", go.bind(1), 76, "disc")
	_next.name = &"AquariumNext"
	_next.tooltip_text = "다음 수조"
	for arrow: Button in [_previous, _next]:
		arrow.custom_minimum_size = Vector2(76, 76)
		arrow.size = Vector2(76, 76)
		arrow.add_theme_font_size_override(&"font_size", 30) # A sign, not a word.
		arrow.focus_mode = Control.FOCUS_ALL
		_ui.add_child(arrow)

	_bottom = VBoxContainer.new()
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_theme_constant_override(&"separation", ROW_GAP)
	_bottom.alignment = BoxContainer.ALIGNMENT_END
	_ui.add_child(_bottom)
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.offset_left = 20.0
	_bottom.offset_right = -20.0
	_bottom.offset_bottom = -14.0

	_toast = _line("", 17, Kit.GOLD)
	_toast.name = &"AquariumToast"
	_toast.hide()
	_bottom.add_child(_toast)
	_undo = _button("되돌리기", undo_move, 128, "leather")
	_undo.name = &"AquariumUndo"
	_undo.focus_mode = Control.FOCUS_NONE
	_undo.custom_minimum_size.y = 42
	_undo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_undo.hide()
	_bottom.add_child(_undo)
	_tray = HFlowContainer.new()
	_tray.name = &"AquariumTray"
	_tray.alignment = FlowContainer.ALIGNMENT_CENTER
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tray.add_theme_constant_override(&"h_separation", ROW_GAP)
	_tray.add_theme_constant_override(&"v_separation", ROW_GAP)
	_tray.hide()
	_bottom.add_child(_tray)
	_plate = PanelContainer.new()
	_plate.name = &"AquariumPlate"
	_plate.add_theme_stylebox_override(&"panel", Kit.skin("plank"))
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_plate.custom_minimum_size.x = 480
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 0)
	_name_line = _line("", NAME_LINE, Kit.CREAM)
	_name_line.add_theme_font_override(&"font", Kit.BOLD)
	_count_line = _line("", 14, Kit.CREAM_SOFT)
	lines.add_child(_name_line)
	lines.add_child(_count_line)
	var plate_row := HBoxContainer.new()
	plate_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_row.add_theme_constant_override(&"separation", ROW_GAP)
	var balance := Control.new() # Keeps the name in the middle of the plate.
	balance.custom_minimum_size.x = PLATE_BUTTON
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_row.add_child(balance)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate_row.add_child(lines)
	_rename_button = _button("이름 바꾸기", open_rename, PLATE_BUTTON, "leather")
	_rename_button.custom_minimum_size.y = 38
	_rename_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plate_row.add_child(_rename_button)
	_plate.add_child(plate_row)
	_bottom.add_child(_plate)

	_tools = HFlowContainer.new()
	_tools.alignment = FlowContainer.ALIGNMENT_CENTER
	_tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tools.add_theme_constant_override(&"h_separation", ROW_GAP)
	_tools.add_theme_constant_override(&"v_separation", ROW_GAP)
	_bottom.add_child(_tools)
	_closer = _button("가까이 보기", look_closer, 158)
	_tools.add_child(_closer)
	_decorate = _decor.dock_toggle(_tools)
	_decorate.custom_minimum_size = Vector2(158, 50)
	_decorate.size_flags_horizontal = Control.SIZE_FILL
	_decorate.add_theme_font_size_override(&"font_size", 17)
	Kit.dress(_decorate)
	_move_button = _button("물고기 살펴보기", open_fish, 178)
	_tools.add_child(_move_button)
	_add_button = _button("새 수조 들이기", add_tank, 170)
	_tools.add_child(_add_button)
	_remove_button = _button("수조 치우기", open_remove, 158)
	_tools.add_child(_remove_button)

	_card = FishCard.new()
	_card.closed.connect(_unpick)
	_card.book_requested.connect(func() -> void: book_requested.emit(int(_entry(_picked).rec.id), _picked))
	_card.move_to.connect(func(tank_id: int) -> void: move_fish(_picked, tank_id))
	_card.hide()
	_ui.add_child(_card)
	_panel_holder = CenterContainer.new()
	_panel_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_panel_holder)
	_panel_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.hide()


func _place_arrows() -> void:
	var size := _ui.size
	var y := size.y * 0.40 - 38.0
	_previous.position = Vector2(20, y)
	_next.position = Vector2(size.x - 96, y)


## Beside the tank in a wide window; under it, above the tray, in a tall one.
func _place_card() -> void:
	if not _card.visible:
		return
	_card.reset_size()
	var room_for := _ui.size
	if room.wide():
		_card.position = Vector2(room_for.x - _card.size.x - 26.0, 106.0 if mode == CLOSE else maxf(20.0, (room_for.y - 100.0 - _card.size.y) * 0.5))
	else:
		_card.position = Vector2((room_for.x - _card.size.x) * 0.5, maxf(90.0, _bottom.position.y + _bottom.size.y - _tray.size.y - _card.size.y - 20.0))


func _say(text: String, wait := 3200) -> void:
	_toast.text = text
	_toast.show()
	_toast_until = Time.get_ticks_msec() + wait


func _refresh_ui() -> void:
	if _ui == null or _shown.is_empty():
		return
	var row := mode == ROW
	var examining := mode == CLOSE or mode == EDIT
	var tank: Dictionary = _shown.tanks[_index]
	var total: int = _shown.tanks.size()
	_header.visible = not examining
	_leave.visible = row
	_previous.visible = row and _index > 0
	_next.visible = row and _index < total - 1
	_plate.visible = row
	_toast.visible = _toast_until > 0 and mode != EDIT
	_undo.visible = _toast.visible and not _undo_move.is_empty()
	_card.visible = not _picked.is_empty() and mode in [FISH, CLOSE]
	_tray.visible = mode == FISH
	_place_card()
	_name_line.text = Tanks.label_of(_shown, _index)
	var count: int = tank.fish.size()
	var detail := "물고기 %d마리" % count if count > 0 else "아직 비어 있어요"
	_count_line.text = "%s     수조 %d / %d" % [detail, _index + 1, total]
	if _shown.waiting > 0:
		_count_line.text += "\n수조가 가득해 %d마리는 쉬고 있어요" % _shown.waiting
	var editable := _sidecar.load_error == OK
	_tools.visible = row or mode == CLOSE
	_closer.visible = row
	_move_button.visible = row and count > 0
	_move_button.disabled = not editable
	_rename_button.visible = row
	_rename_button.disabled = not editable
	_add_button.visible = row
	_add_button.disabled = not editable or total >= Tanks.MAX_TANKS
	_add_button.text = "수조 %d개까지" % Tanks.MAX_TANKS if total >= Tanks.MAX_TANKS else "새 수조 들이기"
	_remove_button.visible = row and _sidecar.can_remove(_shown, _current_id)
	_remove_button.disabled = not editable
	_place_arrows()
