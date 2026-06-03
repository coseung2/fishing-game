class_name AquariumFish3D
extends Node3D
##
# AquariumFish3D — 3D 공간에서 billboard로 표시되는 물고기 노드.
# 카메라를 바라보는 2D 스프라이트(스프라이트시트 swim 프레임).
#
# Phase 2: AquariumSwimAI가 이 노드의 position과 flip_h를 매 프레임 갱신.
##

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")
const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")

var individual_id: String = ""
var species_id: String = ""
var pos_offset: Vector2 = Vector2.ZERO
var swim_zone: int = 0

var _sprite: Sprite3D = null
var _anim: AnimationPlayer = null
var _viewer: Node3D = null  # AquariumViewer3D reference (지연 lookup)
var _anim_time: float = 0.0
var _frame_count: int = 4
var _frame_time: float = 0.18
var _flip_h: bool = false
var _texture_path: String = ""


func setup(p_id: String, p_species: String, p_offset: Vector2,
		p_zone: int, p_viewer: Node3D) -> void:
	individual_id = p_id
	species_id = p_species
	pos_offset = p_offset
	swim_zone = p_zone
	_viewer = p_viewer
	_build_visual()
	_position_in_zone()


func _build_visual() -> void:
	# 기존 자식 정리
	for c in get_children():
		c.queue_free()

	_sprite = Sprite3D.new()
	_sprite.name = "Sprite"
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sprite.pixel_size = 0.01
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
	# species_id → sprite 경로 추정. 카탈로그에 sprite_key가 있으면 우선 사용.
	var path: String = _texture_path
	if path == "":
		var catalog: Dictionary = AquariumCatalogScript.SPECIES
		var spec: Dictionary = catalog.get(species_id, {})
		if spec.has("sprite_path"):
			path = String(spec["sprite_path"])
		else:
			# 폴백: 첫 번째로 매칭되는 sprite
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
	# 카메라 향하도록 billboard 강제 (혹시 부모가 회전해도)
	if _sprite:
		_sprite.flip_h = _flip_h
		# 프레임 진행
		if _frame_count > 0:
			var idx: int = int(floor(_anim_time / _frame_time)) % _frame_count
			var tex: Texture2D = _sprite.texture
			if tex != null:
				var frame_w: float = float(tex.get_width()) / float(_frame_count)
				_sprite.region_rect = Rect2(idx * frame_w, 0, frame_w, float(tex.get_height()))


func set_flip(v: bool) -> void:
	_flip_h = v
	if _sprite:
		_sprite.flip_h = v


func set_position_3d(p: Vector3) -> void:
	global_position = p


func get_zone_height(zone: int) -> float:
	# 0=저층(0.15h), 1=중층(0.45h), 2=표층(0.75h)
	var t: float = 0.15
	match zone:
		0: t = 0.15
		1: t = 0.45
		2: t = 0.75
	return t


func _position_in_zone() -> void:
	# viewer의 수조 경계로 clamp
	var bounds: Dictionary = _get_water_bounds()
	var mn: Vector3 = bounds.get("min", Vector3.ZERO)
	var mx: Vector3 = bounds.get("max", Vector3.ZERO)
	if mn == mx:
		# viewer가 아직 _ready 안 됐으면 보수적 위치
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
