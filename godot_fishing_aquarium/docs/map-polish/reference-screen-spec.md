# 기준 화면 (Reference Screen) 스펙

> **이 문서는 `map polish 9 phases` 프로젝트의 절대 기준선입니다.**
> Phase 2~9의 모든 작업은 이 문서의 상수/규칙/원칙을 따라야 합니다.
> 회귀 방지를 위해 Phase 9 종료 시점에 lock 됩니다.

## 1. 기준 화면 좌표 (불변)

```
TILE_SIZE             = 32
SCREEN_WIDTH          = 1366
SCREEN_HEIGHT         = 768
REFERENCE_CAMERA_CENTER = Vector2(1120, 480)   # 카메라가 보는 월드 좌표
REFERENCE_PLAYER_SPAWN  = Vector2(1120, 536)   # 플레이어 위치 (56px 아래)
REFERENCE_VISIBLE_RECT  = Rect2(437, 96, 1366, 768)  # 한 화면에 보이는 월드 영역
FOCAL_CLEAR_RECT       = Rect2i(31, 14, 9, 6)  # 중앙 9×6타일은 비워둠
```

GDScript 상수 위치: `scripts/world/ReferenceScreen.gd`

### 1.1 디버그 키
- **F8**: 기준 화면으로 워프 (`warp_to_reference_screen()`)
- 낚시 중(`phase != NONE`)에는 워프 불가

## 2. 한 화면 필수 시각 요소

| 번호 | 요소 | 최소 개수 | 배치 원칙 |
|---:|---|---:|---|
| 1 | S자 물길 | 2개 수면 + 1개 연결 수로 | 좌하단 → 중앙 → 우상단 S자 흐름. 직선 금지. 폭 4~7타일. |
| 2 | 3단계 물 깊이 | 3단계 (얕은/중간/깊은) | 물가 1타일 = 밝은 얕은 물, 중앙 = 진한 깊은 물 |
| 3 | 3갈래 길 | 3갈래 이상 | 농장길, 다리길, 산책길 자연스럽게 연결. 폭 2~3타일. |
| 4 | 다리 + 데크 | 다리 1개 + 데크 1개 | 다리 = 화면 중앙보다 약간 위, 데크 = 하단 중앙 낚시 포인트 |
| 5 | 나무/관목 | 나무 8개+, 관목 12개+ | 화면 테두리/코너를 감싸되 중앙 시야는 막지 않음 |
| 6 | 꽃/작물 | 꽃 24송이+, 작물밭 2구역+ | 노랑/분홍/보라/흰색을 작게 분산. 반복 패턴 티 금지 |
| 7 | 생활감 소품 | 표지판 1개, 벤치/상자/항아리 중 3개+ | 캐릭터 주변 5~9타일 안에 배치 |

### 2.1 화면 분할 (8×5 격자, 192×160px / 셀)

| 위치 | 셀 좌표 (col, row) | 배치 |
|---|---|---|
| 좌상단 | (0,0)~(2,1) | 작물밭 + 길 |
| 상단중앙 | (3,0)~(4,1) | 물길 + 다리 + 표지판 |
| 우상단 | (5,0)~(7,1) | 나무/수풀 프레임 |
| 중앙좌측 | (0,2)~(2,3) | 잔디 + 꽃 + 관목 |
| 중앙 | (3,2)~(4,3) | 캐릭터 + 작은 모래광장 + 꽃 (가독성 우선) |
| 중앙우측 | (5,2)~(7,3) | 잔디 + 꽃 + 관목 |
| 좌하단 | (0,4)~(2,4) | 물가 + 갈대 + 수초 |
| 하단중앙 | (3,4)~(4,4) | 데크/낚시 포인트 |
| 우하단 | (5,4)~(7,4) | 잔디 언덕 + 꽃 + 관목 |

## 3. 팔레트 (Stardew Valley 톤, 불변)

```
# 잔디
GRASS_LIGHT  = #52C94A   # 밝은 잔디
GRASS_MID    = #2FA83A   # 기본 잔디
GRASS_DARK   = #1F7A32   # 진한 잔디 (그림자/하단)
GRASS_LIME   = #86E35C   # 라임 하이라이트

# 물
WATER_LIGHT  = #74D7C7   # 얕은 물 (물가)
WATER_MID    = #38AEB5   # 중간 깊이
WATER_DEEP   = #1B728D   # 깊은 물 (중앙)

# 길
PATH_LIGHT   = #EAD19A   # 모래-베이지 가장자리
PATH_MAIN    = #D8B77A   # 길 메인
PATH_EDGE    = #B98F58   # 진한 갈색 가장자리

# 나무
WOOD_LIGHT   = #B07642
WOOD_MID     = #8A5A2E
WOOD_DARK    = #5C3A1E

# 포인트 (꽃/장식)
ACCENT_YELLOW = #FFD85A
ACCENT_PINK   = #FF8FB3
ACCENT_PURPLE = #B58CFF
ACCENT_WHITE  = #F4FFF0
```

### 3.1 비율 가이드
- 지형 (잔디/길/물): 70%
- 식생 + 구조 (나무/관목/소품/시설): 20%
- 포인트 (꽃/작물): 10%

## 4. 라이팅 & 그림자 (불변)

```
LIGHT_DIR           = Vector2(-1, -1).normalized()  # 좌상단 광원
SHADOW_OFFSET_SMALL = Vector2(3, 3)                  # 소품 그림자
SHADOW_OFFSET_TILE  = Vector2(10, 8)                 # 큰 오브젝트 그림자
```

### 4.1 그림자 규칙
- 그림자 색 = 순수 검정 금지 (`#000000` X)
- 그림자 색 = 메인 색상의 명도 -30% 정도 (잔디 그림자 = `#1F7A32` 등)
- 모든 오브젝트는 우하단 그림자 1종 (다른 방향 없음)
- 작은 소품 (꽃, 돌): SHADOW_OFFSET_SMALL
- 큰 오브젝트 (나무, 다리): SHADOW_OFFSET_TILE

## 5. Z-INDEX 규칙 (Phase 7 적용 완료)

```
# Main.gd 상수 (Low → High)
Z_TILEMAP       = -250    # 지면 타일 (WorldTileMapRenderer)
Z_WATER_OVERLAY = -220    # 수면 반사/파문 타일 (WorldMapOverlayRenderer)
Z_WATER_SURFACE = -200    # CPU ripple (WaterSurfaceEffect, water area only)
Z_DEPTH_DEBUG   = -195    # Shift+D 수심 디버그 (WaterDepthLayer)
Z_PROPS_V07     = -185    # 레거시 v07 props (WorldPropRenderer)
Z_DECOR_SMALL   = -180    # Phase 4 소형 장식 (DecorV01 small)
Z_FACILITY      = -170    # Phase 5 시설 건물 (DecorV01 large, 64x64)
Z_PLAYER        = -150    # 플레이어
Z_REGION_MAP    = -300    # 지역맵 (RegionSceneHost, 가장 뒤)
Z_UI            = 100     # HUD/UI CanvasLayer
```

### 5.1 Y-sort
- `WorldPropRenderer`에서 `y_sort_enabled = true` (sprite position.y → z_index)
- Phase 4~5 장식은 개별 z_index 대신 WorldPropRenderer Y-sort 사용
- 타일맵/물 레이어는 Y-sort 비활성 (고정 z_index)

## 6. 배치 금지 규칙

- 화면 중앙 9×6타일에 큰 나무 금지 (가독성)
- 같은 색 꽃 3개 일렬 배치 금지
- 물 8타일 직선 지속 금지 (S자 강제)
- 큰 갈색/회색 오브젝트 중앙 단독 배치 금지
- 모든 소품 같은 간격 배치 금지 (자연스러운 군집)

## 7. Phase 2~9 의존성 매트릭스

| 기준 화면 조건 | P2 | P3 | P4 | P5 | P6 | P7 | P8 | P9 |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 카메라 중심 1120,480 | 필수 |  |  |  |  |  |  | 검증 |
| 플레이어 스폰 1120,536 | 필수 |  |  |  |  |  |  | 검증 |
| 1366×768 스크린샷 재현 | 필수 |  |  |  |  |  |  | 필수 |
| S자 물길 |  | 필수 | 보강 |  |  |  | 보강 | 검증 |
| 3갈래 길 |  | 필수 |  | 보강 |  |  | 보강 | 검증 |
| 3단계 물 깊이 |  | 기본 | 필수 |  |  | 보정 | 보강 | 검증 |
| 수면 하이라이트/웨이브 |  |  | 필수 |  |  | 보정 | 보강 | 검증 |
| 다리 1개 |  | 위치 |  | 필수 |  | 그림자 | 디테일 | 검증 |
| 데크 1개 |  | 위치 | 물 연동 | 필수 |  | 그림자 | 디테일 | 검증 |
| 소품 3+ (표지판/벤치/항아리) |  |  |  | 필수 | 보강 | 그림자 | 디테일 | 검증 |
| 나무 8+ |  | 위치 |  |  | 필수 | 그림자 | 디테일 | 검증 |
| 관목 12+ |  | 위치 |  |  | 필수 | 그림자 | 디테일 | 검증 |
| 꽃 24+ |  |  |  |  | 필수 | 색 보정 | 랜덤성 | 검증 |
| 작물밭 2+ |  | 필수 |  |  | 보강 | 색 보정 | 디테일 | 검증 |
| 좌상단 광원 일관성 |  |  |  |  |  | 필수 | 보강 | 검증 |
| 전경/중경/배경 구분 |  | 기본 | 물 레이어 | 소품 레이어 | 식생 레이어 | 그림자 레이어 | 보강 | 검증 |
| 반복 타일 티 제거 |  |  |  |  |  |  | 필수 | 검증 |
| 화면 중앙 가독성 | 필수 | 필수 |  | 필수 | 필수 | 보정 | 보강 | 검증 |
| 최종 락 |  |  |  |  |  |  |  | 필수 |

## 8. Phase 완료 기준 (요약)

### Phase 2 (타일셋 v1 재제작)
- [ ] 잔디 3단계 + 라임 하이라이트 새 아트
- [ ] 길 3갈래용 4~6타일 변형
- [ ] 물 3단계 (얕은/중간/깊은)
- [ ] 물가 1타일 (얕은 물 라인)
- [ ] 32×32 픽셀아트, 팔레트 §3 엄수

### Phase 3 (물 시스템)
- [ ] WaterDepthLayer 3단계 색 + 웨이브
- [ ] WaterSurfaceEffect 물가 하이라이트 + 흐름
- [ ] gl_compatibility에서 과하지 않은 alpha
- [ ] 60fps 유지 (144×58 = 8352셀)

### Phase 4 (장식 오브젝트 50개)
- [ ] 수변 15 (갈대 5, 수초 4, 돌 3, 부유 꽃잎 3)
- [ ] 잔디 10 (꽃 5, 잡초 3, 작은 돌 2)
- [ ] 시설 15 (벤치 3, 표지판 3, 상자 3, 항아리 3, 횃불 3)
- [ ] 수족관 10 (수조 4, 부화기 3, 사료통 3)
- [ ] 모두 우하단 그림자

### Phase 5 (시설 아트)
- [ ] 수조 4종 (소/중/대/대형)
- [ ] 미끼상점, 부화장, 사료통, 연구장비
- [ ] 선착장, 다리 (각 2~3 변형)

### Phase 6 (UI 스킨)
- [ ] 하단 핫바 (Stardew 톤, 7슬롯)
- [ ] 배치모드 그리드
- [ ] 상점 / 수족관 패널 / 낚시 게이지

### Phase 7 (Y-sort / z-index)
- [ ] Z_* 상수 일관 적용
- [ ] 캐릭터/소품/전경 Y-sort
- [ ] 타일 베이스 Y-sort OFF

### Phase 8 (밀도 패스)
- [ ] 빈 공간 없는 한 화면
- [ ] 타일 반복감 제거
- [ ] 길 가장자리/물가/잔디 가장자리 디테일

### Phase 9 (파티클 폴리시)
- [ ] 물결 (얕은 물에서만)
- [ ] 파문 (찌/캐릭터 입수)
- [ ] 거품 (다리 기둥 주변)
- [ ] 갈대 흔들림
- [ ] 꽃/물 표면 반짝임

## 9. 회귀 테스트 (Phase 9)

```gdscript
# Phase 9 완료 시점에 통과해야 하는 체크리스트
func test_reference_screen() -> bool:
    var ok := true
    # 1) 기준 화면 워프
    warp_to_reference_screen()
    if player_pos != ReferenceScreen.REFERENCE_PLAYER_SPAWN:
        ok = false
    # 2) 시각 요소 카운트
    var tree_count := count_props_of_type("tree")
    if tree_count < ReferenceScreen.REQUIRED_TREES:
        ok = false
    var flower_count := count_props_of_type("flower")
    if flower_count < ReferenceScreen.REQUIRED_FLOWERS:
        ok = false
    # 3) 화면 중앙 비어있음
    var center_busy := count_props_in_rect(ReferenceScreen.FOCAL_CLEAR_RECT)
    if center_busy > 0:
        ok = false
    return ok
```
