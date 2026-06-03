extends Node3D
##
# AquariumViewer3D — 수족관 3D 뷰어 (Phase 1: 3D 백본 완성)
#
# 구성:
#   - AquariumTank: 수조 MeshInstance
#   - DecorationRoot: 장식 자식 노드 그룹
#   - FishRoot: 물고기 자식 노드 그룹
#   - OrbitCamera: 마우스 우클릭+드래그 회전, 휠 줌
#   - WorldEnvironment: 배경 그라데이션
#   - DirectionalLight3D: 키 라이트
#
# profile을 받아서 size/색을 갱신. 장식/물고기 spawn/remove API 제공.
##

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")
const AquariumTankScript := preload("res://scripts/aquarium/AquariumTank.gd")
const OrbitCameraScript := preload("res://scripts/aquarium/OrbitCamera.gd")
const AquariumFish3DScript := preload("res://scripts/aquarium/AquariumFish3D.gd")
const Decoration3DScript := preload("res://scripts/aquarium/Decoration3D.gd")

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")

var profile: AquariumDataRef.AquariumProfile = null

var _tank: AquariumTank = null
var _decoration_root: Node3D = null
var _fish_root: Node3D = null
var _orbit: OrbitCamera = null
var _light: DirectionalLight3D = null
var _env: WorldEnvironment = null


func _ready() -> void:
	# 배경 (수중 그라데이션)
	_env = WorldEnvironment.new()
	_env.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.05, 0.1, 0.15, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.4, 0.5, 0.65, 1.0)
	environment.ambient_light_energy = 0.4
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.15, 0.25, 0.35, 1.0)
	environment.fog_density = 0.02
	_env.environment = environment
	add_child(_env)

	# 키 라이트
	_light = DirectionalLight3D.new()
	_light.name = "KeyLight"
	_light.light_energy = 1.0
	_light.light_color = Color(1.0, 0.95, 0.9, 1.0)
	_light.rotation = Vector3(deg_to_rad(-45.0), deg_to_rad(30.0), 0.0)
	_light.shadow_enabled = false
	add_child(_light)

	# 수조
	_tank = AquariumTankScript.new()
	_tank.name = "Tank"
	add_child(_tank)

	# 장식 컨테이너
	_decoration_root = Node3D.new()
	_decoration_root.name = "DecorationRoot"
	add_child(_decoration_root)

	# 물고기 컨테이너
	_fish_root = Node3D.new()
	_fish_root.name = "FishRoot"
	add_child(_fish_root)

	# 카메라 컨트롤러
	_orbit = OrbitCameraScript.new()
	_orbit.name = "OrbitCamera"
	add_child(_orbit)

	# 기본 프로필이 있으면 적용
	if profile != null:
		_apply_profile()


func set_profile(p: AquariumDataRef.AquariumProfile) -> void:
	profile = p
	if is_inside_tree():
		_rebuild_3d_world()


func _rebuild_3d_world() -> void:
	clear_decorations()
	clear_fish()
	_apply_profile()
	if profile != null:
		for d in profile.decorations:
			add_decoration(d.item_id, d.pos, d.rot, d.scale_mult, d.surface)
		for f in profile.fish_slots:
			add_fish(f.individual_id, f.species_id, f.pos_offset, f.swim_zone)


func _apply_profile() -> void:
	if profile == null:
		return
	var tank_size: Vector3 = profile.tank_size()
	if _tank:
		_tank.setup(tank_size, profile.water_tint)
	if _orbit:
		_orbit.set_target(Vector3(0, tank_size.y * 0.5, 0))
		_orbit.set_enabled(true)
	if _light:
		var b: float = float(profile.lighting.get("brightness", 1.0))
		_light.light_energy = 1.0 * b


# ---- 장식 ----

func add_decoration(item_id: String, pos: Vector3,
		rot := Vector3.ZERO, scale_mult := 1.0,
		surface := AquariumDataRef.Surface.FLOOR) -> Decoration3DScript:
	var decor := Decoration3DScript.new()
	decor.name = "Decor_" + item_id + "_" + str(_decoration_root.get_child_count())
	_decoration_root.add_child(decor)
	decor.setup(item_id, pos, rot, scale_mult, surface)
	return decor


func clear_decorations() -> void:
	for c in _decoration_root.get_children():
		c.queue_free()


# ---- 물고기 ----

func add_fish(individual_id: String, species_id: String,
		pos_offset := Vector2.ZERO, swim_zone := 0) -> AquariumFish3DScript:
	var f := AquariumFish3DScript.new()
	f.name = "Fish_" + individual_id
	_fish_root.add_child(f)
	f.setup(individual_id, species_id, pos_offset, swim_zone, self)
	return f


func remove_fish(individual_id: String) -> void:
	for c in _fish_root.get_children():
		if c is AquariumFish3DScript and c.individual_id == individual_id:
			c.queue_free()
			return


func get_fish(individual_id: String) -> AquariumFish3DScript:
	for c in _fish_root.get_children():
		if c is AquariumFish3DScript and c.individual_id == individual_id:
			return c
	return null


func clear_fish() -> void:
	for c in _fish_root.get_children():
		c.queue_free()


# ---- API: 프로필에서 일괄 재구성 ----

func rebuild_from_profile() -> void:
	if profile == null:
		return
	clear_decorations()
	clear_fish()
	_apply_profile()
	for d in profile.decorations:
		add_decoration(d.item_id, d.pos, d.rot, d.scale_mult, d.surface)
	for f in profile.fish_slots:
		add_fish(f.individual_id, f.species_id, f.pos_offset, f.swim_zone)


# ---- 카메라 액션 ----

func set_camera_enabled(v: bool) -> void:
	if _orbit:
		_orbit.set_enabled(v)


func focus_on_position(world_pos: Vector3) -> void:
	if _orbit:
		_orbit.set_target(world_pos)


# ---- 수조 경계 조회 ----

func get_water_bounds() -> Dictionary:
	if _tank == null:
		return {"min": Vector3.ZERO, "max": Vector3.ZERO, "size": Vector3.ZERO}
	var mn: Vector3 = _tank.get_water_min()
	var mx: Vector3 = _tank.get_water_max()
	return {"min": mn, "max": mx, "size": mx - mn}
