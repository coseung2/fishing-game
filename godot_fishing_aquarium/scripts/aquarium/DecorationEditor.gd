class_name DecorationEditor
extends Node3D
##
# DecorationEditor — 마우스 좌클릭으로 수조 안에 장식 배치.
# 우클릭은 OrbitCamera가 사용하므로 좌클릭만 사용.
# _pending_item_id를 set_place_item_id()로 설정하면 그 아이템을 배치,
# 비어있으면 인벤토리 첫 마리를 배치.
##

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")

var _viewer: Node3D = null
var _pending_item_id: String = ""
var _pending_surface: int = AquariumDataRef.Surface.FLOOR
var _enabled: bool = false
var _on_placed_cb: Callable = Callable()


func setup(p_viewer: Node3D) -> void:
	_viewer = p_viewer


func set_enabled(v: bool) -> void:
	_enabled = v
	if _viewer != null:
		_viewer.set_camera_enabled(not v)


func set_place_item_id(item_id: String, surface: int = -1) -> void:
	_pending_item_id = item_id
	if surface >= 0:
		_pending_surface = surface
		# 카탈로그의 surfaces 제한 확인
		var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
		var surfaces: Array = info.get("surfaces", [AquariumDataRef.Surface.FLOOR])
		if not surfaces.has(surface):
			_pending_surface = int(surfaces[0])


func set_placed_callback(cb: Callable) -> void:
	_on_placed_cb = cb


func clear_pending() -> void:
	_pending_item_id = ""


func _unhandled_input(event: InputEvent) -> void:
	if not _enabled:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit: Dictionary = _raycast_to_floor(mb.position)
			if hit.is_empty():
				return
			_place_at(hit["pos"])
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			# 클릭 종료
			pass


func _raycast_to_floor(screen_pos: Vector2) -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {}
	# 카메라의 near 평면에서 ray를 쏘고, y=0 평면(또는 y=tank_floor)과 교차
	var from: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return {}
	# 수조 바닥 평면: y=0.1 (수조 모래 위)
	var plane_y: float = 0.1
	var t: float = (plane_y - from.y) / dir.y
	if t <= 0.0:
		return {}
	var hit: Vector3 = from + dir * t
	# 수조 경계 안인지 확인
	if _viewer == null:
		return {"pos": hit}
	var bounds: Dictionary = _viewer.get_water_bounds()
	var mn: Vector3 = bounds.get("min", Vector3.ZERO)
	var mx: Vector3 = bounds.get("max", Vector3.ZERO)
	if mn == mx:
		return {"pos": hit}
	if hit.x < mn.x - 0.5 or hit.x > mx.x + 0.5:
		return {}
	if hit.z < mn.z - 0.5 or hit.z > mx.z + 0.5:
		return {}
	return {"pos": hit}


func _place_at(world_pos: Vector3) -> void:
	if _viewer == null:
		return
	var item_id: String = _pending_item_id
	if item_id == "":
		return
	# AquariumDecorSystem.add_decoration API가 있고 viewer가 profile을 들고 있다면 직접 추가
	var profile = _viewer.profile
	if profile == null:
		return
	var slot := AquariumDataRef.DecorationSlot.new(item_id, world_pos, Vector3.ZERO, 1.0, _pending_surface)
	profile.decorations.append(slot)
	# viewer 새로고침
	if _viewer.has_method("_rebuild_3d_world"):
		_viewer._rebuild_3d_world()
	if _on_placed_cb.is_valid():
		_on_placed_cb.call(item_id, world_pos)
