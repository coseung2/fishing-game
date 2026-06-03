class_name AquariumFish3D
extends Node3D
##
# AquariumFish3D — 3D 공간에서 billboard로 표시되는 물고기 노드.
# 카메라를 바라보는 2D 스프라이트(스프라이트시트 swim 프레임).
# AquariumSwimAI가 매 _process에서 position/flip_h를 갱신.
##

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")
const AquariumSwimAIScript := preload("res://scripts/aquarium/AquariumSwimAI.gd")
const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")

var individual_id: String = ""
var species_id: String = ""
var pos_offset: Vector2 = Vector2.ZERO
var swim_zone: int = 0

var _sprite: Sprite3D = null
var _ai: AquariumSwimAIScript = null
var _viewer: Node3D = null  # AquariumViewer3D reference
var _anim_time: float = 0.0
var _frame_count: int = 4
var _frame_time: float = 0.18
var _flip_h: bool = false
var _texture_path: String = ""
var _pattern: int = -1
var _school_index: int = -1  # -1이면 school 안 함, 0+면 무리


func setup(p_id: String, p_species: String, p_offset: Vector2,
		p_zone: int, p_viewer: Node3D) -> void:
	individual_id = p_id
	species_id = p_species
	pos_offset = p_offset
	swim_zone = p_zone
	_viewer = p_viewer
	_build_visual()
	_position_in_zone()
	_init_ai()


func _init_ai() -> void:
	_ai = AquariumSwimAIScript.new()
	var bounds: Dictionary = _get_water_bounds()
	_ai.set_bounds(bounds.get("min", Vector3.ZERO), bounds.get("max", Vector3.ZERO))
	# 종별 speed 가중 (rarity가 높을수록 조금 더 빠름)
	var spec: Dictionary = AquariumCatalogScript.SPECIES.get(species_id, {})
	var rarity: String = String(spec.get("rarity", "common"))
	match rarity:
		"legendary": _ai.speed = 0.6
		"rare": _ai.speed = 0.5
		"uncommon": _ai.speed = 0.45
		_: _ai.speed = 0.35
	# 패턴 결정
	if _school_index >= 0:
		_ai.pattern = AquariumSwimAIScript.Pattern.SCHOOL
		_ai.set_leader_provider(_find_school_leader)
	_ai._init_pattern()


func _find_school_leader() -> Node3D:
	if _viewer == null:
		return null
	var root: Node3D = _viewer.get_node_or_null("FishRoot")
	if root == null:
		return null
	var all: Array = root.get_children()
	if all.is_empty():
		return null
	# 자기보다 school_index가 작은 첫 마리
	for c in all:
		if c is AquariumFish3D and c._school_index >= 0 and c._school_index < _school_index:
			return c
	# 없으면 첫 마리
	for c in all:
		if c is AquariumFish3D:
			return c
	return null


func set_school_index(i: int) -> void:
	_school_index = i
	if _ai != null:
		_ai.pattern = AquariumSwimAIScript.Pattern.SCHOOL
		_ai.set_leader_provider(_find_school_leader)
		_ai._init_pattern()


func set_pattern(p: int) -> void:
	if _ai == null:
		_pattern = p
		return
	_ai.pattern = p
	_ai._init_pattern()


func _build_visual() -> void:
	for c in get_children():
		c.queue_free()

	_sprite = Sprite3D.new()
	_sprite.name = "Sprite"
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sprite.pixel_size = 0.012
	_sprite.centered = true
	_sprite.flip_h = _flip_h

	var tex: Texture2D = _load_species_texture()
	if tex != null:
		_sprite.texture = tex
		var frame_w: float = float(tex.get_width()) / float(_frame_count)
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(0, 0, frame_w, float(tex.get_height()))

	add_child(_sprite)


func _load_species_texture() -> Texture2D:
	var path: String = _texture_path
	if path == "":
		var catalog: Dictionary = AquariumCatalogScript.SPECIES
		var spec: Dictionary = catalog.get(species_id, {})
		if spec.has("sprite_path"):
			path = String(spec["sprite_path"])
		else:
			var prefix: String = "res://assets/sprites/fish/fish_"
			var species_path: String = prefix + species_id + "_swim_64x32_4f_v01.png"
			if ResourceLoader.exists(species_path):
				path = species_path
			else:
				path = "res://assets/sprites/fish/fish_mid_latitude_carp_swim_64x32_4f_v01.png"
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res
	return null


func _process(delta: float) -> void:
	_anim_time += delta

	# AI step
	if _ai != null:
		var bounds: Dictionary = _get_water_bounds()
		_ai.set_bounds(bounds.get("min", Vector3.ZERO), bounds.get("max", Vector3.ZERO))
		var out: Dictionary = _ai.step(global_position, delta)
		var new_pos: Vector3 = out.get("pos", global_position)
		# 경계 clamp
		var mn: Vector3 = bounds.get("min", Vector3.ZERO)
		var mx: Vector3 = bounds.get("max", Vector3.ZERO)
		if mn != mx:
			new_pos.x = clampf(new_pos.x, mn.x + 0.05, mx.x - 0.05)
			new_pos.y = clampf(new_pos.y, mn.y + 0.05, mx.y - 0.05)
			new_pos.z = clampf(new_pos.z, mn.z + 0.05, mx.z - 0.05)
		global_position = new_pos
		var flip: bool = out.get("flip_h", false)
		if flip != _flip_h:
			_flip_h = flip
			if _sprite:
				_sprite.flip_h = _flip_h

	# 스프라이트 프레임 진행
	if _sprite and _frame_count > 0:
		var tex: Texture2D = _sprite.texture
		if tex != null:
			var idx: int = int(floor(_anim_time / _frame_time)) % _frame_count
			var frame_w: float = float(tex.get_width()) / float(_frame_count)
			_sprite.region_rect = Rect2(idx * frame_w, 0, frame_w, float(tex.get_height()))


func set_flip(v: bool) -> void:
	_flip_h = v
	if _sprite:
		_sprite.flip_h = v


func set_position_3d(p: Vector3) -> void:
	global_position = p


func get_zone_height(zone: int) -> float:
	var t: float = 0.45
	match zone:
		0: t = 0.15
		1: t = 0.45
		2: t = 0.75
	return t


func _position_in_zone() -> void:
	var bounds: Dictionary = _get_water_bounds()
	var mn: Vector3 = bounds.get("min", Vector3.ZERO)
	var mx: Vector3 = bounds.get("max", Vector3.ZERO)
	if mn == mx:
		position = Vector3(pos_offset.x, get_zone_height(swim_zone) * 2.0, pos_offset.y)
		return
	var y: float = mn.y + (mx.y - mn.y) * get_zone_height(swim_zone)
	var x: float = clampf(pos_offset.x, mn.x + 0.1, mx.x - 0.1)
	var z: float = clampf(pos_offset.y, mn.z + 0.1, mx.z - 0.1)
	position = Vector3(x, y, z)


func _get_water_bounds() -> Dictionary:
	if _viewer == null:
		return {"min": Vector3.ZERO, "max": Vector3.ZERO}
	if _viewer.has_method("get_water_bounds"):
		return _viewer.get_water_bounds()
	return {"min": Vector3.ZERO, "max": Vector3.ZERO}
