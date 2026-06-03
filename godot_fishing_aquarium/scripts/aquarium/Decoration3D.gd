class_name Decoration3D
extends Node3D
##
# Decoration3D — 카탈로그 ID로 3D 메쉬를 만들어 배치.
# 기본은 프리셋 박스 메쉬(테마별 색), 추후 GLB/glb 로딩으로 확장.
##

const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")
const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")

var item_id: String = ""
var surface: int = AquariumDataRef.Surface.FLOOR
var scale_mult: float = 1.0

var _mesh_instance: MeshInstance3D = null


func setup(p_item_id: String, p_pos: Vector3, p_rot: Vector3,
		p_scale := 1.0, p_surface := AquariumDataRef.Surface.FLOOR) -> void:
	item_id = p_item_id
	scale_mult = p_scale
	surface = p_surface
	position = p_pos
	rotation_degrees = p_rot
	_build_visual()


func _build_visual() -> void:
	if _mesh_instance != null:
		_mesh_instance.queue_free()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "Mesh"

	var catalog: Dictionary = AquariumCatalogScript.ITEMS
	var data: Dictionary = catalog.get(item_id, {})
	var color: Color = _resolve_color(data)
	var size: Vector3 = _resolve_size(data)

	var mesh: Mesh = _resolve_mesh(data, size)
	_mesh_instance.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	mat.metallic = 0.0
	_mesh_instance.material_override = mat

	scale = Vector3.ONE * scale_mult
	add_child(_mesh_instance)


func _resolve_color(data: Dictionary) -> Color:
	if data.has("color"):
		var c = data["color"]
		if c is Color:
			return c
		if c is Array and c.size() >= 3:
			return Color(float(c[0]), float(c[1]), float(c[2]), 1.0)
	# 테마별 폴백
	var theme: String = String(data.get("theme", "natural"))
	match theme:
		"natural": return Color(0.35, 0.45, 0.25, 1.0)  # 식물/나뭇잎
		"freshwater": return Color(0.4, 0.5, 0.55, 1.0)
		"marine": return Color(0.3, 0.55, 0.7, 1.0)    # 산호 청록
		"rocky": return Color(0.5, 0.5, 0.5, 1.0)      # 바위 회색
		"tropical": return Color(0.85, 0.5, 0.2, 1.0)  # 산호 주황
		"rare": return Color(0.7, 0.45, 0.85, 1.0)     # 보라 보석
		_: return Color(0.6, 0.6, 0.6, 1.0)


func _resolve_size(data: Dictionary) -> Vector3:
	if data.has("size") and data["size"] is Vector3:
		return data["size"]
	return Vector3(0.5, 0.5, 0.5)


func _resolve_mesh(data: Dictionary, s: Vector3) -> Mesh:
	var shape: String = String(data.get("shape", "box"))
	match shape:
		"cylinder":
			var cm := CylinderMesh.new()
			cm.top_radius = s.x * 0.5
			cm.bottom_radius = s.x * 0.5
			cm.height = s.y
			return cm
		"sphere":
			var sm := SphereMesh.new()
			sm.radius = s.x * 0.5
			sm.height = s.y
			return sm
		"rock", "irregular":
			# 비대칭 박스
			var bm := BoxMesh.new()
			bm.size = Vector3(s.x, s.y * 0.6, s.z * 0.7)
			return bm
		"plant", "grass":
			# 가늘고 긴 박스
			var pm := BoxMesh.new()
			pm.size = Vector3(s.x * 0.6, s.y * 1.5, s.z * 0.6)
			return pm
		_:
			var fb := BoxMesh.new()
			fb.size = s
			return fb


func set_highlighted(v: bool) -> void:
	if _mesh_instance == null:
		return
	var mat: Material = _mesh_instance.material_override
	if mat is StandardMaterial3D:
		var sm: StandardMaterial3D = mat
		if v:
			sm.albedo_color = sm.albedo_color * 1.4
			sm.emission_enabled = true
			sm.emission = Color(0.4, 0.4, 0.0, 1.0)
			sm.emission_energy_multiplier = 0.5
		else:
			sm.emission_enabled = false
