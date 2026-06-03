class_name DecorationEditor
extends Node3D
##
# DecorationEditor — 수조 안에서 장식 배치/삭제.
#
# 모드:
#   - INACTIVE: 입력 통과 (카메라/UI 활성)
#   - PLACE: 좌클릭 시 _pending_item_id를 _pending_surface에 배치
#   - DELETE: 좌클릭 시 가장 가까운 장식 제거 (인벤토리로 복귀)
#
# 트리거:
#   - InventoryUI.set_place_item_id() 후 set_mode_place()
#   - D키 press/release → DELETE 모드 토글
#   - ESC → INACTIVE
##

enum Mode { INACTIVE, PLACE, DELETE }

signal mode_changed(new_mode: int, old_mode: int)

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")

const DELETE_RADIUS: float = 0.6  # 화면 픽셀이 아닌 월드 거리로 비교

var _viewer: Node3D = null
var _pending_item_id: String = ""
var _pending_surface: int = AquariumDataRef.Surface.FLOOR
var _mode: int = Mode.INACTIVE
var _on_placed_cb: Callable = Callable()
var _on_removed_cb: Callable = Callable()
var _on_escape_cb: Callable = Callable()


func setup(p_viewer: Node3D) -> void:
	_viewer = p_viewer


# ---- 모드 ----

func set_mode_place(item_id: String, surface: int = -1) -> void:
	_pending_item_id = item_id
	if surface >= 0:
		_pending_surface = surface
		var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
		var surfaces: Array = info.get("surfaces", [AquariumDataRef.Surface.FLOOR])
		if not surfaces.has(surface):
			_pending_surface = int(surfaces[0])
	_set_mode(Mode.PLACE)


func set_mode_delete() -> void:
	_pending_item_id = ""
	_set_mode(Mode.DELETE)


func set_mode_inactive() -> void:
	_pending_item_id = ""
	_set_mode(Mode.INACTIVE)


func _set_mode(new_mode: int) -> void:
	if new_mode == _mode:
		return
	var old_mode: int = _mode
	_mode = new_mode
	_apply_camera_lock()
	mode_changed.emit(_mode, old_mode)


func get_mode() -> int:
	return _mode


# ---- 콜백 ----

func set_placed_callback(cb: Callable) -> void:
	_on_placed_cb = cb


func set_removed_callback(cb: Callable) -> void:
	_on_removed_cb = cb


func set_editor_escape_callback(cb: Callable) -> void:
	_on_escape_cb = cb


# ---- 카메라 잠금 (모드 변경 시 호출) ----

func _apply_camera_lock() -> void:
	if _viewer == null:
		return
	# PLACE/DELETE 모드일 때만 카메라 잠금
	_viewer.set_camera_enabled(_mode == Mode.INACTIVE)


# ---- 입력 ----

func _unhandled_input(event: InputEvent) -> void:
	# D키: DELETE 모드 토글 (press 시)
	if event is InputEventKey:
		var k: InputEventKey = event
		if k.keycode == KEY_D and k.pressed and not k.echo:
			if _mode == Mode.DELETE:
				set_mode_inactive()
			else:
				set_mode_delete()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_ESCAPE and k.pressed and not k.echo:
			if _mode != Mode.INACTIVE:
				set_mode_inactive()
				if _on_escape_cb.is_valid():
					_on_escape_cb.call()
				get_viewport().set_input_as_handled()
			# INACTIVE면 소비 안 함 → Viewer로 bubble
			return

	if _mode == Mode.INACTIVE:
		return
	if _viewer == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			match _mode:
				Mode.PLACE:
					var hit: Dictionary = _raycast_to_floor(mb.position)
					if not hit.is_empty():
						_place_at(hit["pos"])
				Mode.DELETE:
					var removed: Dictionary = _try_remove_at(mb.position)
					if not removed.is_empty():
						_on_removed(removed["item_id"], removed["pos"])
			get_viewport().set_input_as_handled()


# ---- 배치 ----

func _raycast_to_floor(screen_pos: Vector2) -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var from: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return {}
	var plane_y: float = 0.1
	var t: float = (plane_y - from.y) / dir.y
	if t <= 0.0:
		return {}
	var hit: Vector3 = from + dir * t
	var bounds: Dictionary = _viewer.get_water_bounds()
	var mn: Vector3 = bounds.get("min", Vector3.ZERO)
	var mx: Vector3 = bounds.get("max", Vector3.ZERO)
	if mn != mx:
		if hit.x < mn.x - 0.5 or hit.x > mx.x + 0.5:
			return {}
		if hit.z < mn.z - 0.5 or hit.z > mx.z + 0.5:
			return {}
	return {"pos": hit}


func _place_at(world_pos: Vector3) -> void:
	if _pending_item_id == "":
		return
	var profile = _viewer.profile
	if profile == null:
		return
	var slot := AquariumDataRef.DecorationSlot.new(
		_pending_item_id, world_pos, Vector3.ZERO, 1.0, _pending_surface
	)
	profile.decorations.append(slot)
	if _viewer.has_method("_rebuild_3d_world"):
		_viewer._rebuild_3d_world()
	if _on_placed_cb.is_valid():
		_on_placed_cb.call(_pending_item_id, world_pos)
	# 배치 후 모드 유지 (여러 개 배치 가능) — 인벤토리/Shop에서 다시 진입


# ---- 제거 ----

func _try_remove_at(screen_pos: Vector2) -> Dictionary:
	var profile = _viewer.profile
	if profile == null or _viewer == null:
		return {}
	# 화면 → world ray를 쏘고, profile.decorations 중 가장 가까운 (ray, point) 거리로 선택
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var from: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	var best_idx: int = -1
	var best_dist: float = INF
	for i in profile.decorations.size():
		var d = profile.decorations[i]
		var p: Vector3 = d.pos
		# ray와 점 사이의 최근접 거리 (perp distance)
		var to_p: Vector3 = p - from
		var t_along: float = to_p.dot(dir)
		if t_along <= 0.0:
			continue
		var closest: Vector3 = from + dir * t_along
		var dist: float = (p - closest).length()
		if dist < best_dist and dist <= DELETE_RADIUS:
			best_dist = dist
			best_idx = i
	if best_idx < 0:
		return {}
	var removed = profile.decorations[best_idx]
	profile.decorations.remove_at(best_idx)
	if _viewer.has_method("_rebuild_3d_world"):
		_viewer._rebuild_3d_world()
	return {"item_id": removed.item_id, "pos": removed.pos}


func _on_removed(item_id: String, world_pos: Vector3) -> void:
	if _on_removed_cb.is_valid():
		_on_removed_cb.call(item_id, world_pos)


# ---- 호환 (기존 API) ----

func set_enabled(v: bool) -> void:
	# 구버전 호환: true = PLACE, false = INACTIVE
	if v:
		if _pending_item_id != "":
			set_mode_place(_pending_item_id, _pending_surface)
	else:
		set_mode_inactive()


func set_place_item_id(item_id: String, surface: int = -1) -> void:
	# 이전 API: set_place_item_id만 호출하고 enabled 토글은 외부에서
	_pending_item_id = item_id
	if surface >= 0:
		_pending_surface = surface


func clear_pending() -> void:
	_pending_item_id = ""
	if _mode == Mode.PLACE:
		set_mode_inactive()
