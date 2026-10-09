class_name ReferenceScreen
extends RefCounted

## 기준 화면 (Reference Screen) — Phase 1~9 모든 작업의 비주얼 기준선.
## 이 상수들은 절대 변하지 않으며, 다른 모든 visual 작업이 이걸 기준으로 한다.
## 1366×768 화면, 32×32 픽셀아트 기준.

# --- 화면/카메라 상수 ---
const SCREEN_WIDTH := 1366
const SCREEN_HEIGHT := 768
const TILE_SIZE := 32

# 화면 중심: 플레이어가 살짝 아래쪽 (56px down from camera center)
const REFERENCE_CAMERA_CENTER := Vector2(1120, 480)
const REFERENCE_PLAYER_SPAWN := Vector2(1120, 536)
const REFERENCE_VISIBLE_RECT := Rect2(437, 96, 1366, 768)

# 화면 중앙 7×5타일은 비워둠 (캐릭터 가독성)
const FOCAL_CLEAR_RECT := Rect2i(31, 14, 9, 6)

# --- 라이팅 ---
# 좌상단 광원 → 우하단 그림자
const LIGHT_DIR := Vector2(-0.70710678118, -0.70710678118)
const SHADOW_OFFSET_SMALL := Vector2(3.0, 3.0)
const SHADOW_OFFSET_TILE := Vector2(10.0, 8.0)

# --- 팔레트 (Stardew Valley 톤) ---
const COLOR_GRASS_LIGHT := Color("#52C94A")
const COLOR_GRASS_MID := Color("#2FA83A")
const COLOR_GRASS_DARK := Color("#1F7A32")
const COLOR_GRASS_LIME := Color("#86E35C")

const COLOR_WATER_LIGHT := Color("#74D7C7")
const COLOR_WATER_MID := Color("#38AEB5")
const COLOR_WATER_DEEP := Color("#1B728D")

const COLOR_PATH_LIGHT := Color("#EAD19A")
const COLOR_PATH_MAIN := Color("#D8B77A")
const COLOR_PATH_EDGE := Color("#B98F58")

const COLOR_WOOD_LIGHT := Color("#B07642")
const COLOR_WOOD_MID := Color("#8A5A2E")
const COLOR_WOOD_DARK := Color("#5C3A1E")

const COLOR_ACCENT_YELLOW := Color("#FFD85A")
const COLOR_ACCENT_PINK := Color("#FF8FB3")
const COLOR_ACCENT_PURPLE := Color("#B58CFF")
const COLOR_ACCENT_WHITE := Color("#F4FFF0")

# --- Z-INDEX 규칙 (Phase 7) ---
const Z_GROUND := 0
const Z_PATH := 1
const Z_WATER_SURFACE := 2
const Z_BRIDGE := 5
const Z_PROPS := 8
const Z_PLAYER := 10
const Z_FOREGROUND_DECOR := 20
const Z_FOREGROUND_LEAF := 30

# --- 한 화면 필수 시각 요소 (Phase 1 통과 조건) ---
const REQUIRED_S_WATER_BODIES := 2          # S자 물길 2개 수면 + 1개 연결 수로
const REQUIRED_WATER_DEPTH_STAGES := 3      # 3단계 깊이
const REQUIRED_PATH_FORKS := 3              # 3갈래 길
const REQUIRED_BRIDGES := 1                 # 다리 1개
const REQUIRED_DECKS := 1                   # 데크 1개
const REQUIRED_TREES := 8                   # 나무 8개+
const REQUIRED_BUSHES := 12                 # 관목 12개+
const REQUIRED_FLOWERS := 24                # 꽃 24송이+
const REQUIRED_CROP_FIELDS := 2             # 작물밭 2구역+
const REQUIRED_PROPS := 3                   # 표지판/벤치/상자/항아리 3개+

# --- 배치 금지 규칙 ---
const PROHIBIT_CENTER_TREE_RECT := Rect2i(31, 14, 9, 6)  # 중앙 9×6타일에 큰 나무 금지
const PROHIBIT_FLOWERS_ALIGNED := 3                       # 같은 색 꽃 3개 일렬 금지
const PROHIBIT_STRAIGHT_WATER_TILES := 8                 # 물 8타일 직선 금지
const PROHIBIT_FG_NEAR_PLAYER_PX := 96.0                 # 플레이어 96px 이내 전경 오브젝트 금지


## 기준 화면 통과 검증
static func validate() -> Dictionary:
	var result := {"passed": true, "checks": []}
	# 가벼운 상수 검증. 실제 화면 검증은 Phase 9 회귀 테스트에서.
	if REFERENCE_CAMERA_CENTER == Vector2.ZERO:
		result.passed = false
		result.checks.append("REFERENCE_CAMERA_CENTER not set")
	if REQUIRED_FLOWERS < 24:
		result.passed = false
		result.checks.append("REQUIRED_FLOWERS must be >= 24")
	return result


## 기준 화면 좌표로 플레이어 + 카메라 워프
static func warp_to_reference_screen(player: Node2D, camera: Camera2D = null) -> void:
	if player == null:
		push_error("ReferenceScreen.warp_to_reference_screen: player is null")
		return
	player.global_position = REFERENCE_PLAYER_SPAWN
	if camera != null:
		camera.global_position = REFERENCE_CAMERA_CENTER
