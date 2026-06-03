class_name AquariumDecorSystem
extends Node
##
# AquariumManager — 수족관 시스템 생명주기 관리
#
# Phase 0: Manager 레이어. Main.gd가 직접 참조하는 유일한 수족관 노드.
#   - profile 읽기/쓰기 (데이터 계층)
#   - 3D Viewer 진입/종료 (Scene 전환)
#   - Main.gd와의 인터페이스 최소화
##
signal profile_loaded(profile)

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")
const AquariumScoreCalculatorScript := preload("res://scripts/aquarium/AquariumScoreCalculator.gd")
const SaveManagerScript := preload("res://scripts/data/SaveManager.gd")

var profile: AquariumDataScript.AquariumProfile = null
var viewer_node: Node = null     # 3D Viewer Scene 인스턴스 (붙으면 보는 중)
var active: bool = false         # 현재 수족관 보기 중인지

# 세이브/로드 키
const SAVE_KEY := "aquarium_profile"


func _ready() -> void:
	# 기본 프로필 생성 — Main.gd init_save 이후 load_profile 호출
	profile = AquariumDataScript.AquariumProfile.new()


# 저장된 프로필 불러오기 (Main.gd에서 save 로드 후 호출)
func load_from_save(data: Dictionary) -> void:
	var raw: Variant = data.get(SAVE_KEY, {})
	if raw.is_empty():
		# 첫 실행 — 기본 프로필
		profile = AquariumDataScript.AquariumProfile.new()
	else:
		profile = AquariumDataScript.AquariumProfile.from_dict(raw)
	profile_loaded.emit(profile)


# 현재 프로필을 세이브 딕셔너리에 쓰기 (Main.gd의 save_game에서 호출)
func write_to_save(data: Dictionary) -> void:
	if profile != null:
		data[SAVE_KEY] = profile.to_dict()


# 3D Viewer 진입 (Scene 전환)
func enter_viewer() -> void:
	if viewer_node != null:
		return  # 이미 보고 있음
	if profile == null:
		push_warning("AquariumManager: no profile to view")
		return
	# AquariumViewer3D Scene을 동적으로 로드
	var ViewerScene := load("res://scenes/aquarium/aquarium_viewer.tscn")
	if ViewerScene == null:
		push_error("AquariumManager: aquarium_viewer.tscn not found")
		return
	viewer_node = ViewerScene.instantiate()
	viewer_node.set_profile(profile)  # Viewer에 데이터 전달
	get_tree().current_scene.add_child(viewer_node)
	active = true


# 3D Viewer 종료
func exit_viewer() -> void:
	if viewer_node == null:
		return
	viewer_node.queue_free()
	viewer_node = null
	active = false


# ---- 점수 계산 (Phase 0 Codex Merge) ----
# species_catalog는 Main.gd의 fish_catalog를 외부에서 주입
var _last_score: AquariumDataScript.AquariumScoreResult = null
var _cached_species_catalog: Dictionary = {}


func calculate_score(species_catalog: Dictionary) -> AquariumDataScript.AquariumScoreResult:
	if profile == null:
		return AquariumDataScript.AquariumScoreResult.new()
	
	_cached_species_catalog = species_catalog
	
	_last_score = AquariumScoreCalculatorScript.calculate(
		profile.fish_slots,
		profile.decorations,
		species_catalog,
		AquariumCatalogScript.ITEMS,
		AquariumCatalogScript.SET_BONUSES
	)
	return _last_score


func get_last_score() -> AquariumDataScript.AquariumScoreResult:
	if _last_score == null:
		return AquariumDataScript.AquariumScoreResult.new()
	return _last_score


func get_income_multiplier() -> float:
	if _last_score == null:
		return 1.0
	return _last_score.income_multiplier


func get_active_sets() -> Array[String]:
	if _last_score == null:
		return []
	return _last_score.active_sets


# 장식 추가/제거/이동 시 점수 캐시 무효화
func add_decoration(item_id: String, pos: Vector3, rot := Vector3.ZERO) -> bool:
	if profile == null or not AquariumCatalogScript.item_exists(item_id):
		return false
	var slot := AquariumDataScript.DecorationSlot.new(item_id, pos, rot)
	profile.decorations.append(slot)
	_last_score = null  # 캐시 무효화
	return true


func remove_decoration(index: int) -> bool:
	if profile == null or index < 0 or index >= profile.decorations.size():
		return false
	profile.decorations.remove_at(index)
	_last_score = null
	return true


func move_decoration(index: int, new_pos: Vector3) -> bool:
	if profile == null or index < 0 or index >= profile.decorations.size():
		return false
	profile.decorations[index].pos = new_pos
	return true


func rotate_decoration(index: int, new_rot: Vector3) -> bool:
	if profile == null or index < 0 or index >= profile.decorations.size():
		return false
	profile.decorations[index].rot = new_rot
	return true
