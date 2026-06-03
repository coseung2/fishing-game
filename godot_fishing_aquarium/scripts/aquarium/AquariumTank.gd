class_name AquariumTank
extends Node3D
##
# AquariumTank — 수조의 3D 표현. 바닥(모래), 물, 유리 벽, 천장.
# AquariumData.TankType에 따라 크기 자동 조정.
##

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")

var _size: Vector3 = Vector3(3.0, 2.0, 2.0)
var _water_tint: Color = Color(0.7, 0.85, 0.95, 0.92)
var _glass_color: Color = Color(0.85, 0.95, 1.0, 0.18)
var _sand_color: Color = Color(0.85, 0.72, 0.5, 1.0)

var _floor: MeshInstance3D = null
var _water: MeshInstance3D = null
var _walls: Array[MeshInstance3D] = []
var _ceiling: MeshInstance3D = null


func setup(tank_size: Vector3, water_tint: Color) -> void:
	_size = tank_size
	_water_tint = water_tint
	_rebuild()


func _ready() -> void:
	if _size == Vector3.ZERO:
		_size = Vector3(3.0, 2.0, 2.0)
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_walls.clear()
	_water = null
	_floor = null
	_ceiling = null

	var w := _size.x
	var h := _size.y
	var d := _size.z

	# 바닥 (모래)
	_floor = MeshInstance3D.new()
	_floor.name = "Floor"
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(w, 0.1, d)
	_floor.mesh = floor_mesh
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = _sand_color
	floor_mat.roughness = 0.95
	_floor.material_override = floor_mat
	_floor.position = Vector3(0, 0.05, 0)
	add_child(_floor)

	# 물 (반투명 큐브)
	_water = MeshInstance3D.new()
	_water.name = "WaterVolume"
	var water_mesh := BoxMesh.new()
	water_mesh.size = Vector3(w * 0.98, h * 0.9, d * 0.98)
	_water.mesh = water_mesh
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = _water_tint
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water.material_override = water_mat
	_water.position = Vector3(0, h * 0.5, 0)
	add_child(_water)

	# 유리 벽 (4장: front/back/left/right)
	_add_wall(Vector3(0, h * 0.5, d * 0.5), Vector3(w, h, 0.04), "WallFront")
	_add_wall(Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, 0.04), "WallBack")
	_add_wall(Vector3(-w * 0.5, h * 0.5, 0), Vector3(0.04, h, d), "WallLeft")
	_add_wall(Vector3(w * 0.5, h * 0.5, 0), Vector3(0.04, h, d), "WallRight")

	# 천장
	_ceiling = MeshInstance3D.new()
	_ceiling.name = "Ceiling"
	var ceiling_mesh := BoxMesh.new()
	ceiling_mesh.size = Vector3(w, 0.04, d)
	_ceiling.mesh = ceiling_mesh
	var ceiling_mat := StandardMaterial3D.new()
	ceiling_mat.albedo_color = Color(0.3, 0.25, 0.2, 1.0)
	ceiling_mat.roughness = 0.9
	_ceiling.material_override = ceiling_mat
	_ceiling.position = Vector3(0, h + 0.02, 0)
	add_child(_ceiling)


func _add_wall(p: Vector3, s: Vector3, n: String) -> void:
	var wall := MeshInstance3D.new()
	wall.name = n
	var m := BoxMesh.new()
	m.size = s
	wall.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _glass_color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wall.material_override = mat
	wall.position = p
	add_child(wall)
	_walls.append(wall)


func get_water_size() -> Vector3:
	return Vector3(_size.x * 0.95, _size.y * 0.85, _size.z * 0.95)


func get_water_min() -> Vector3:
	var ws := get_water_size()
	return Vector3(-ws.x * 0.5, 0.2, -ws.z * 0.5)


func get_water_max() -> Vector3:
	var ws := get_water_size()
	return Vector3(ws.x * 0.5, ws.y, ws.z * 0.5)
