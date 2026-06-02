class_name AquariumData
extends RefCounted
##
# AquariumData — 수족관 데이터 구조 정의
#
# Phase 0: 데이터 레이어. 렌더링/노드/입력 전혀 없음.
# AquariumProfile 하나가 수족관 하나를 통째로 표현.
# DecorationSlot/FishSlot은 배치 정보만 가짐.
##


# ---- 수조 타입 ----
enum TankType {
	BASIC_60,      # 3×2×2 — 기본, 최대 6마리
	PREMIUM_90,    # 4.5×2.5×2.5 — 최대 12마리
	CUBE,          # 2.5×2.5×2.5 — 최대 8마리
	LARGE_120,     # 6×3×3 — 최대 20마리
	PALUDARIUM,    # 4×2×3 — 수중+수상, 최대 10마리
	CUSTOM,        # 자유지정
}

# 각 타입별 물리적 크기 (전면(x) × 폭(z) × 높이(y))
const TANK_DIMENSIONS := {
	TankType.BASIC_60: Vector3(3.0, 2.0, 2.0),
	TankType.PREMIUM_90: Vector3(4.5, 2.5, 2.5),
	TankType.CUBE: Vector3(2.5, 2.5, 2.5),
	TankType.LARGE_120: Vector3(6.0, 3.0, 3.0),
	TankType.PALUDARIUM: Vector3(4.0, 3.0, 2.0),
	TankType.CUSTOM: Vector3(4.0, 2.5, 2.0),
}

# 각 타입별 최대 물고기 수
const TANK_CAPACITY := {
	TankType.BASIC_60: 6,
	TankType.PREMIUM_90: 12,
	TankType.CUBE: 8,
	TankType.LARGE_120: 20,
	TankType.PALUDARIUM: 10,
	TankType.CUSTOM: 15,
}


# ---- 장식 배치 면 ----
enum Surface { FLOOR, WALL, CEILING, WATER_SURFACE }


# ---- Set Bonus Types ----
enum SetBonusType { FRESHWATER_NATURE, MARINE_CORAL, RARE_EXHIBIT }


# ---- Set Bonus Definition (조건 + 효과) ----
class SetBonusDefinition:
	var id: String
	var label: String
	var decor_tag_reqs: Dictionary   # {tag: min_count} 예: {"natural": 3, "plant": 2}
	var decor_theme_reqs: Dictionary # {theme: min_count} 예: {"freshwater": 2}
	var fish_habitat_reqs: Dictionary # {habitat: min_count} 예: {"river": 1, "lake": 1}
	var fish_rarity_reqs: Dictionary  # {rarity: min_count} 예: {"rare": 2}
	var fish_min_count: int = 0       # 조건에 해당하는 물고기 최소 수
	var income_multiplier: float = 1.0
	var comfort_bonus: int = 0
	var appeal_bonus_pct: float = 0.0 # 특정 조건 추가 매력도 %
	var effect_desc: String = ""

	func _init(p_id: String, p_label: String) -> void:
		id = p_id
		label = p_label

	func to_dict() -> Dictionary:
		return {
			"id": id, "label": label,
			"dtr": decor_tag_reqs.duplicate(),
			"dth": decor_theme_reqs.duplicate(),
			"fhr": fish_habitat_reqs.duplicate(),
			"frr": fish_rarity_reqs.duplicate(),
			"fmc": fish_min_count,
			"im": income_multiplier,
			"cb": comfort_bonus,
			"ab": appeal_bonus_pct,
			"ed": effect_desc,
		}


# ---- AquariumScoreResult: 점수 계산 결과 ----
class AquariumScoreResult:
	var fish_appeal: int = 0
	var decor_appeal: int = 0
	var comfort_bonus: int = 0
	var set_bonus: int = 0
	var total_appeal: int = 0
	var income_multiplier: float = 1.0
	var active_sets: Array[String] = []
	var set_details: Dictionary = {} # set_id -> bool (활성/비활성)

	func _init() -> void:
		pass


# ---- DecorationSlot: 장식물 하나의 배치 정보 ----
class DecorationSlot:
	var item_id: String          # AquariumCatalog 키
	var pos: Vector3             # 수조 기준 로컬 좌표
	var rot: Vector3             # 오일러 각 (도)
	var scale_mult: float = 1.0  # 크기 배율
	var surface: Surface = Surface.FLOOR

	func _init(p_item_id: String, p_pos: Vector3, p_rot := Vector3.ZERO,
			p_scale := 1.0, p_surface := Surface.FLOOR) -> void:
		item_id = p_item_id
		pos = p_pos
		rot = p_rot
		scale_mult = p_scale
		surface = p_surface

	# 직렬화
	func to_dict() -> Dictionary:
		return {
			"i": item_id,
			"p": [pos.x, pos.y, pos.z],
			"r": [rot.x, rot.y, rot.z],
			"s": scale_mult,
			"f": surface,
		}

	static func from_dict(d: Dictionary) -> DecorationSlot:
		var p: Array = d.get("p", [0, 0, 0])
		var r: Array = d.get("r", [0, 0, 0])
		var slot := new(
			String(d.get("i", "")),
			Vector3(float(p[0]), float(p[1]), float(p[2])),
			Vector3(float(r[0]), float(r[1]), float(r[2])),
			float(d.get("s", 1.0)),
			int(d.get("f", Surface.FLOOR))
		)
		return slot


# ---- FishSlot: 물고기 배치 정보 ----
class FishSlot:
	var individual_id: String    # 물고기 개체 ID (FishSpecies 개별 식별자)
	var species_id: String = ""  # 종 ID (점수 계산용 조회 키)
	var pos_offset: Vector2      # 수조 내 XZ 오프셋 (수영 중심점 기준)
	var swim_zone: int = 0       # 수영 레이어 (0=중층, 1=저층, 2=표층)

	func _init(p_id: String, p_species: String = "", p_offset := Vector2.ZERO, p_zone := 0) -> void:
		individual_id = p_id
		species_id = p_species
		pos_offset = p_offset
		swim_zone = p_zone

	func to_dict() -> Dictionary:
		return {
			"id": individual_id,
			"sp": species_id,
			"ox": pos_offset.x,
			"oz": pos_offset.y,
			"z": swim_zone,
		}

	static func from_dict(d: Dictionary) -> FishSlot:
		return new(
			String(d.get("id", "")),
			String(d.get("sp", "")),
			Vector2(float(d.get("ox", 0.0)), float(d.get("oz", 0.0))),
			int(d.get("z", 0))
		)


# ---- AquariumProfile: 수족관 하나 ----
class AquariumProfile:
	var tank_type: int = TankType.BASIC_60
	var decorations: Array[DecorationSlot] = []
	var fish_slots: Array[FishSlot] = []
	var bg_preset: String = "default"
	var water_tint: Color = Color(0.7, 0.85, 0.95, 0.92)
	var lighting: Dictionary = {
		"brightness": 1.0,
		"color_temp": 6500,
	}

	func _init(p_type := TankType.BASIC_60) -> void:
		tank_type = p_type

	func to_dict() -> Dictionary:
		var deco_list: Array[Dictionary] = []
		for d in decorations:
			deco_list.append(d.to_dict())
		var fish_list: Array[Dictionary] = []
		for f in fish_slots:
			fish_list.append(f.to_dict())
		return {
			"type": tank_type,
			"bg": bg_preset,
			"wt": [water_tint.r, water_tint.g, water_tint.b, water_tint.a],
			"li": lighting,
			"deco": deco_list,
			"fish": fish_list,
		}

	static func from_dict(d: Dictionary) -> AquariumProfile:
		var prof := new(int(d.get("type", TankType.BASIC_60)))
		prof.bg_preset = String(d.get("bg", "default"))
		var wt: Array = d.get("wt", [0.7, 0.85, 0.95, 0.92])
		prof.water_tint = Color(float(wt[0]), float(wt[1]), float(wt[2]), float(wt[3]))
		prof.lighting = d.get("li", {"brightness": 1.0, "color_temp": 6500})
		for dd in d.get("deco", []):
			prof.decorations.append(DecorationSlot.from_dict(dd))
		for fd in d.get("fish", []):
			prof.fish_slots.append(FishSlot.from_dict(fd))
		return prof

	func tank_size() -> Vector3:
		return TANK_DIMENSIONS.get(tank_type, TANK_DIMENSIONS[TankType.BASIC_60])

	func capacity() -> int:
		return TANK_CAPACITY.get(tank_type, TANK_CAPACITY[TankType.BASIC_60])
