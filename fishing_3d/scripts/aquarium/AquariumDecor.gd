extends Node3D
## Attach only below the tank's existing backdrop; the camera/light/fish list
## stays untouched. The tank carousel routes this before the browse camera and
## points it at the current tank's decor file.

signal editing_changed(on: bool)

const Kit := preload("res://ui/Kit.gd")
const Journal := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const Meshes := preload("res://assets/AquariumDecorMeshes.gd")
const Presentation := preload("res://assets/AquariumPresentation.gd")
const DEFAULT_PATH := Journal.DEFAULT_PATH
const FONT := preload("res://Gowun.ttf")
const LAYER := 1 << (Presentation.AQUARIUM_LAYER - 1)
const HAND_NAMES := {"plant": "수초", "stone": "조약돌", "wood": "유목"}
const TOUCH_SLOP := 18.0

enum Tool { PLACE, PICK_MOVE, MOVE, PICK_REMOVE, REMOVE }

var _camera: Camera3D
var _floor: Callable
var _path: String
var _journal: Journal
var _visible_rows: Array = []
var _loaded_once := false
var _active := false
var _editing := false
var _kind := "plant"
var _tool := Tool.PLACE
var _selection := 0
var _cursor := Vector2i.ZERO
var _turn := 0
var _over_bed := true
var _toast := ""
var _mouse_world_down := false
var _emulated_world_down := false
var _touch := -1
var _gesture_start := Vector2.ZERO
var _v_shape := {}
var _ornaments := {}
var _sketch: MeshInstance3D
var _guide: MeshInstance3D
var _mark: MeshInstance3D
var _surfaces := {}
var _green: StandardMaterial3D
var _red: StandardMaterial3D
var _ui: Control
var _toggle: Button
var _panel: PanelContainer
var _browse_notice: PanelContainer
var _header: Label
var _message: Label
var _place_button: Button
var _kind_buttons: Array[Button] = []
var _option_buttons: Array[Button] = []


func configure(camera: Camera3D, path: String = DEFAULT_PATH, ground: Callable = Callable(),
		existing_ui: CanvasLayer = null) -> void:
	assert(_ui == null and get_parent() is Node3D)
	_camera = camera
	_path = path
	_floor = ground if ground.is_valid() else Callable(Presentation, &"_sand_y")
	# The backdrop itself is at (0,0,-2); match the floor mesh's tank-local frame.
	position = -(get_parent() as Node3D).position
	name = &"AquariumDecor"
	for kind: String in Journal.KINDS:
		_v_shape[kind] = Meshes.build(kind)
		_surfaces[kind] = Meshes.material(kind)
	_green = _tint(Color("#7cf3d3a2"))
	_red = _tint(Color("#fd8580b4"))
	_sketch = _mesh(&"PlacementPreview", _v_shape[_kind], _green)
	_guide = _mesh(&"FloorPlacementGuide", _floor_guide(), _tint(Color("#86c3b647")))
	var tile := PlaneMesh.new()
	tile.size = Vector2(.30, .30)
	_mark = _mesh(&"PlacementMarker", tile, _green)
	_sketch.hide()
	_guide.hide()
	_mark.hide()
	_build_ui(existing_ui)


func set_active(active: bool) -> void:
	if _ui == null or active == _active:
		return
	_active = active
	if active:
		_refresh_storage()
	else:
		_set_editing(false)
		clear_input()
	_ui.visible = active
	_update_browse_notice()


## Show and edit another tank's file. Nothing is written by switching.
func set_journal_path(path: String) -> void:
	if path == _path:
		return
	_set_editing(false)
	_path = path
	_journal = null
	_loaded_once = false
	_visible_rows = []
	for id: Variant in _ornaments.keys():
		_ornaments[id].free()
	_ornaments.clear()
	if _active: # Otherwise set_active reads the new file.
		_refresh_storage()
		_update_browse_notice()


## The editor, preview and neighbour tanks draw the same authored three
## shapes. Only these immutable resources are shared; transforms, placements
## and save journals stay independent for each tank.
func ornament_resources() -> Dictionary:
	return {"ornament": _v_shape, "ornament_look": _surfaces}


func ornaments() -> Array:
	return _ornaments.values()


## Move the decorate button into another bar (the carousel's).
func dock_toggle(parent: Control) -> Button:
	_toggle.get_parent().remove_child(_toggle)
	parent.add_child(_toggle)
	return _toggle


func toggle_editing() -> void:
	_set_editing(not _editing)


func _refresh_storage() -> void:
	var incoming := Journal.new(_path)
	# On subsequent failed reads preserve the last confirmed display. The new
	# journal still refuses edits until the storage problem is resolved.
	var retain_confirmed := _loaded_once and incoming.load_error != OK
	_journal = incoming
	if not retain_confirmed:
		_sync_visible()
	_loaded_once = true
	_toast = _journal.notice


func is_editing() -> bool:
	return _editing


func clear_input() -> void:
	_mouse_world_down = false
	_emulated_world_down = false
	_touch = -1


func snapshot() -> Array:
	return _visible_rows.duplicate(true)


func status_text() -> String:
	return _message.text if _message != null and _editing else _toast


func owns_pointer(event: InputEvent) -> bool:
	if not _active or not _editing:
		return false
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return event.index == _touch
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return (_emulated_world_down or _touch >= 0) if event.device == InputEvent.DEVICE_ID_EMULATION else _mouse_world_down
	if event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		return _mouse_world_down or _emulated_world_down or _touch >= 0
	return false


func wants_gui(event: InputEvent) -> bool:
	if not _active or _toggle == null:
		return false
	if event is InputEventKey and (event.alt_pressed or event.ctrl_pressed or event.meta_pressed):
		return false
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		# Keep an assigned world gesture paired even if released over a button.
		return not owns_pointer(event) and _over_gui(event.position)
	if event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var focus := get_viewport().gui_get_focus_owner()
		return focus != null and focus.is_visible_in_tree() and _ui.is_ancestor_of(focus)
	return false


func _over_gui(point: Vector2) -> bool:
	return (_toggle.is_visible_in_tree() and _toggle.get_global_rect().has_point(point)) \
		or (_panel.is_visible_in_tree() and _panel.get_global_rect().has_point(point))


func route_input(event: InputEvent) -> bool:
	if not _active:
		return false
	if event is InputEventKey and (event.alt_pressed or event.ctrl_pressed or event.meta_pressed):
		return false # Do not claim system/browser shortcuts while editing.
	if wants_gui(event):
		return true # Return from Lake, but allow Godot Control to receive it.
	if event is InputEventKey and event.pressed and not event.echo and not event.is_canceled():
		var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key == KEY_E or (_editing and key == KEY_ESCAPE):
			_set_editing(not _editing)
			return _handled()
		if not _editing:
			return false
		match key:
			KEY_1: _choose_kind("plant")
			KEY_2: _choose_kind("stone")
			KEY_3: _choose_kind("wood")
			KEY_G: _request_tool(Tool.PICK_MOVE)
			KEY_X, KEY_DELETE: _request_tool(Tool.PICK_REMOVE)
			KEY_R: _rotate_preview()
			KEY_UP: _nudge(Vector2i(0,-1))
			KEY_DOWN: _nudge(Vector2i(0,1))
			KEY_LEFT: _nudge(Vector2i(-1,0))
			KEY_RIGHT: _nudge(Vector2i(1,0))
			KEY_ENTER, KEY_KP_ENTER: _confirm()
			_: return false # Browse camera can still use RMB, WASD and wheel.
		return _handled()
	if not _editing:
		return false
	if event is InputEventScreenTouch:
		if event.pressed and _touch < 0 and not event.is_canceled():
			_touch = event.index
			_gesture_start = event.position
			_point_preview(event.position, false)
		elif event.index == _touch and (not event.pressed or event.is_canceled()):
			var tap := not event.is_canceled() and _gesture_start.distance_to(event.position) < TOUCH_SLOP
			_touch = -1
			if not _over_gui(event.position):
				_point_preview(event.position, tap)
		return _handled()
	if event is InputEventScreenDrag:
		if event.index == _touch and not _over_gui(event.position):
			_point_preview(event.position, false)
		return _handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			_emulated_world_down = event.pressed and not event.is_canceled()
			return _handled()
		if event.pressed and not event.is_canceled():
			_mouse_world_down = true
			_gesture_start = event.position
			_point_preview(event.position, false)
		elif _mouse_world_down:
			_mouse_world_down = false
			if not event.is_canceled() and not _over_gui(event.position):
				_point_preview(event.position, _gesture_start.distance_to(event.position) < TOUCH_SLOP)
		return _handled()
	if event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		if event.device != InputEvent.DEVICE_ID_EMULATION and not _over_gui(event.position):
			_point_preview(event.position, false)
		return _handled()
	return false


func _handled() -> bool:
	get_viewport().set_input_as_handled()
	return true


func _set_editing(on: bool) -> void:
	if _editing == on or (on and not _active):
		return
	_editing = on
	clear_input()
	_tool = Tool.PLACE
	_selection = 0
	_cursor = Vector2i.ZERO
	_turn = 0
	_over_bed = true
	_toast = _journal.notice if _journal != null else ""
	if not on:
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and _ui.is_ancestor_of(focus):
			focus.release_focus()
	_update_preview()
	_update_browse_notice()
	editing_changed.emit(on)


func _choose_kind(kind: String) -> void:
	_kind = kind
	_tool = Tool.PLACE
	_selection = 0
	_turn = 0
	_over_bed = true
	_toast = ""
	_update_preview()


func _request_tool(tool: int) -> void:
	_tool = tool
	_selection = 0
	_over_bed = true
	_toast = ""
	_update_preview()


func _nudge(delta: Vector2i) -> void:
	if _tool == Tool.REMOVE:
		return
	_cursor = Vector2i(clampi(_cursor.x+delta.x, Journal.MIN_CELL.x, Journal.MAX_CELL.x),
		clampi(_cursor.y+delta.y, Journal.MIN_CELL.y, Journal.MAX_CELL.y))
	_over_bed = true
	_toast = ""
	_update_preview()


func _rotate_preview() -> void:
	if _tool in [Tool.PLACE, Tool.MOVE]:
		_turn = (_turn+1)%4
		_toast = ""
		_update_preview()


func _point_preview(pixel: Vector2, pick: bool) -> void:
	if _camera == null or _tool == Tool.REMOVE:
		return
	var ray := _camera.project_ray_origin(pixel)
	var origin := to_local(ray)
	var direction := (to_local(ray+_camera.project_ray_normal(pixel))-origin).normalized()
	var possible := direction.y < -.035
	var next := _cursor
	if possible:
		var travel := (-1.58-origin.y)/direction.y
		var hit := origin
		for i in range(5):
			hit = origin+direction*travel
			travel = (_ground(hit.x,hit.z)-origin.y)/direction.y
		possible = travel > .06 and travel < 20.0 and hit.is_finite() \
			and absf(hit.y-_ground(hit.x,hit.z)) <= .045
		if possible:
			next = Vector2i(roundi(hit.x/Journal.GRID),roundi(hit.z/Journal.GRID))
			possible = Journal.in_bounds(next)
	if next != _cursor or _over_bed != possible:
		_over_bed = possible
		if possible:
			_cursor = next
		_toast = ""
		_update_preview()
	if possible and pick and _tool in [Tool.PICK_MOVE, Tool.PICK_REMOVE]:
		_select_at_cursor()


func _select_at_cursor() -> void:
	if not _over_bed:
		return
	var selected: Dictionary = _journal.item_at(_cursor)
	if selected.is_empty():
		_toast = "장식이 있는 칸을 골라 주세요."
	else:
		_selection = selected.id
		_kind = selected.kind
		_cursor = Vector2i(selected.x,selected.z)
		_turn = selected.turn
		_tool = Tool.MOVE if _tool == Tool.PICK_MOVE else Tool.REMOVE
		_toast = ""
	_update_preview()


func _confirm() -> void:
	if _journal == null or not _editing:
		return
	if _journal.load_error != OK:
		_toast = _journal.notice
		_update_preview()
		return
	if _tool in [Tool.PICK_MOVE, Tool.PICK_REMOVE]:
		_select_at_cursor()
		return
	var invalid := _invalid()
	if not invalid.is_empty():
		_toast = invalid
		_update_preview()
		return
	var error: Error = ERR_INVALID_DATA
	var label: String = HAND_NAMES[_kind]
	match _tool:
		Tool.PLACE: error = _journal.place(_kind,_cursor,_turn)
		Tool.MOVE: error = _journal.move(_selection,_cursor,_turn)
		Tool.REMOVE: error = _journal.remove(_selection)
	if error != OK:
		if error == ERR_BUSY:
			_toast = "저장 상태가 바뀌었어요. 수족관을 나갔다 다시 들어와 주세요."
		elif error == ERR_FILE_CORRUPT or error == ERR_FILE_CANT_READ:
			_toast = "저장 파일을 읽지 못했어요. 화면의 배치는 그대로예요."
		else:
			_toast = "저장하지 못했어요. 확인한 배치는 그대로예요."
		_update_preview()
		return
	var action := "놓았어요." if _tool == Tool.PLACE else ("옮겼어요." if _tool == Tool.MOVE else "뺐어요.")
	_toast = "%s: %s" % [label, action]
	_tool = Tool.PICK_REMOVE if _tool == Tool.REMOVE else (Tool.PICK_MOVE if _tool == Tool.MOVE else Tool.PLACE)
	_selection = 0
	_sync_visible()
	_update_preview()


func _invalid() -> String:
	if _journal == null:
		return ""
	if _journal.load_error != OK:
		return _journal.notice
	if not _over_bed:
		return "모래 바닥의 표시된 칸을 골라 주세요."
	if _tool in [Tool.PLACE, Tool.MOVE]:
		return _journal.placement_error(_kind,_cursor,_turn,_selection)
	if _tool in [Tool.PICK_MOVE, Tool.PICK_REMOVE] and _journal.item_at(_cursor).is_empty():
		return "장식이 있는 칸을 골라 주세요."
	return ""


func _sync_visible() -> void:
	var keep := {}
	_visible_rows = _journal.snapshot()
	for item: Dictionary in _visible_rows:
		var id: int = item.id
		keep[id] = true
		if not _ornaments.has(id):
			_ornaments[id] = _mesh(StringName("Ornament_%d" % id),_v_shape[item.kind],_surfaces[item.kind])
		var prop: MeshInstance3D = _ornaments[id]
		prop.mesh = _v_shape[item.kind]
		prop.material_override = _surfaces[item.kind]
		prop.position = _place_origin(Vector2i(item.x,item.z))
		prop.rotation.y = float(item.turn)*PI*.5
	for id: Variant in _ornaments.keys():
		if not keep.has(id):
			_ornaments[id].free()
			_ornaments.erase(id)


func _place_origin(cell: Vector2i) -> Vector3:
	var x := float(cell.x)*Journal.GRID
	var z := float(cell.y)*Journal.GRID
	return Vector3(x,_ground(x,z)-.025,z)


func _ground(x: float, z: float) -> float:
	return float(_floor.call(x,z))


func _update_preview() -> void:
	_toggle.text = "보기 모드  [E]" if _editing else "꾸미기  [E]"
	_panel.visible = _editing
	_guide.visible = _editing
	_mark.visible = _editing and _over_bed
	_sketch.visible = _editing and _over_bed and _tool in [Tool.PLACE,Tool.MOVE,Tool.REMOVE]
	if not _editing:
		return
	var invalid := _invalid()
	var tint := _red if not invalid.is_empty() or _tool == Tool.REMOVE else _green
	var origin := _place_origin(_cursor)
	_mark.position = origin+Vector3.UP*.043
	_mark.material_override = tint
	_sketch.mesh = _v_shape[_kind]
	_sketch.position = origin
	_sketch.rotation.y = float(_turn)*PI*.5
	_sketch.material_override = tint
	var title := "새 장식" if _tool == Tool.PLACE else ("장식 옮기기" if _tool in [Tool.PICK_MOVE,Tool.MOVE] else "장식 빼기")
	_header.text = "%s   %d / %d" % [title,_visible_rows.size(),Journal.MAX_ITEMS]
	_place_button.text = ("빼기 확정" if _tool == Tool.REMOVE else ("선택" if _tool in [Tool.PICK_MOVE,Tool.PICK_REMOVE] else "배치 확정"))+"  [Enter]"
	_place_button.disabled = not invalid.is_empty()
	var prompt := "바닥이나 화살표로 자리를 고르세요."
	if _tool in [Tool.PICK_MOVE,Tool.PICK_REMOVE]:
		prompt = "바꿀 장식이 있는 칸을 선택해 주세요."
	elif _tool == Tool.REMOVE:
		prompt = "이 장식을 빼려면 확정해 주세요."
	var display := _toast if not _toast.is_empty() else (invalid if not invalid.is_empty() else prompt)
	_message.text = invalid if _journal.is_read_only_due_to_corrupt_backup() else display
	_message.modulate = Color("#efd8b7") if not invalid.is_empty() else Color("#d2f0e6")
	for i in range(_kind_buttons.size()):
		_kind_buttons[i].set_pressed_no_signal(_tool == Tool.PLACE and Journal.KINDS[i] == _kind)
	for b in _option_buttons:
		b.disabled = _journal.load_error != OK


func _update_browse_notice() -> void:
	_browse_notice.visible = _active and not _editing and _journal != null \
		and _journal.is_read_only_due_to_corrupt_backup()


func _mesh(label: StringName, model: Mesh, surface: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = model
	node.material_override = surface
	node.layers = LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _floor_guide() -> ArrayMesh:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: int in range(Journal.MIN_CELL.y,Journal.MAX_CELL.y+1):
		for x: int in range(Journal.MIN_CELL.x,Journal.MAX_CELL.x+1):
			var pos := _place_origin(Vector2i(x,z))+Vector3.UP*.040
			for offset: Vector3 in [Vector3(-.028,0,0),Vector3(0,0,.028),Vector3(.028,0,0),
					Vector3(-.028,0,0),Vector3(.028,0,0),Vector3(0,0,-.028)]:
				t.add_vertex(pos+offset)
	return t.commit()


func _tint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = 1 # Drawn after the tank's water.
	return material


func _button(parent: Control, text: String, action: Callable, width: float = 0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width,44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	button.gui_input.connect(_release_point_focus.bind(button))
	parent.add_child(button)
	return button


func _release_point_focus(event: InputEvent, button: Button) -> void:
	# Keep keyboard-Tab focus actionable; a pointer press should not make the
	# next Enter re-select a palette button instead of confirming the preview.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		button.release_focus.call_deferred()


func _row(parent: Control) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override(&"separation",6)
	parent.add_child(result)
	return result


func _build_ui(existing: CanvasLayer) -> void:
	var layer := existing
	if layer == null:
		layer = CanvasLayer.new()
		layer.layer = 2
		add_child(layer)
	_ui = Control.new()
	_ui.name = &"AquariumDecorControls"
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	var theme := Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 20
	theme.set_color(&"font_color",&"Button",Color("#e1f6ee"))
	theme.set_color(&"font_disabled_color",&"Button",Color("#8ba7a3"))
	theme.set_stylebox(&"normal",&"Button",Kit.roomy("wood",Vector2(12,7),Color.WHITE))
	theme.set_stylebox(&"hover",&"Button",Kit.roomy("wood",Vector2(12,7),Color(1.22,1.20,1.14)))
	theme.set_stylebox(&"pressed",&"Button",Kit.roomy("wood",Vector2(12,7),Color(.72,.70,.68)))
	theme.set_stylebox(&"focus",&"Button",Kit.focus("wood"))
	theme.set_stylebox(&"disabled",&"Button",Kit.roomy("wood",Vector2(12,7),Color(.62,.62,.64,.62)))
	_ui.theme = theme
	_toggle = _button(_ui,"꾸미기  [E]",_toggle_editing,166)
	_toggle.position = Vector2(20,148)
	_panel = PanelContainer.new()
	_panel.position = Vector2(20,202)
	_panel.custom_minimum_size.x = 360
	_panel.add_theme_stylebox_override(&"panel",Kit.skin("hide"))
	_ui.add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation",7)
	_panel.add_child(body)
	_header = Label.new()
	_header.add_theme_font_size_override(&"font_size",24)
	_header.modulate = Color("#e3f7e4")
	body.add_child(_header)
	var palette := _row(body)
	for i in range(Journal.KINDS.size()):
		var kind: String = Journal.KINDS[i]
		var button := _button(palette,"%s  [%d]" % [HAND_NAMES[kind],i+1],_choose_kind.bind(kind),104)
		button.toggle_mode = true
		_kind_buttons.append(button)
		_option_buttons.append(button)
	var actions := _row(body)
	_option_buttons.append(_button(actions,"옮기기 [G]",_request_tool.bind(Tool.PICK_MOVE),108))
	_option_buttons.append(_button(actions,"회전 [R]",_rotate_preview,103))
	_option_buttons.append(_button(actions,"빼기 [X]",_request_tool.bind(Tool.PICK_REMOVE),101))
	var directions := _row(body)
	for key: Array in [["←",Vector2i(-1,0)],["↑",Vector2i(0,-1)],["↓",Vector2i(0,1)],["→",Vector2i(1,0)]]:
		_option_buttons.append(_button(directions,key[0],_nudge.bind(key[1]),72))
	var choices := _row(body)
	_place_button = _button(choices,"배치 확정  [Enter]",_confirm,173)
	_button(choices,"닫기 [Esc]",_toggle_editing,128)
	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(336,55)
	_message.add_theme_font_size_override(&"font_size",19)
	body.add_child(_message)
	_panel.hide()
	_browse_notice = PanelContainer.new()
	_browse_notice.name = &"AquariumDecorReadOnlyNotice"
	_browse_notice.position = _panel.position
	_browse_notice.custom_minimum_size.x = _panel.custom_minimum_size.x
	_browse_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_browse_notice.add_theme_stylebox_override(&"panel",Kit.roomy("leather",Vector2(16,8)))
	var notice := Label.new()
	notice.text = Journal.CORRUPT_BACKUP_NOTICE
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size = Vector2(336,55)
	notice.add_theme_font_size_override(&"font_size",19)
	notice.modulate = Color("#efd8b7")
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_browse_notice.add_child(notice)
	_ui.add_child(_browse_notice)
	_browse_notice.hide()
	_ui.hide()


func _toggle_editing() -> void:
	_set_editing(not _editing)


func _exit_tree() -> void:
	# The optional UI is a sibling under Lake's existing CanvasLayer.
	if is_instance_valid(_ui) and _ui.is_inside_tree() and not is_ancestor_of(_ui):
		_ui.queue_free()
