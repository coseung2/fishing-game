# 맵 선택 + 자유 낚시 시스템 구현 계획

> 대상: Godot 4.6.2 / `godot_fishing_aquarium`  
> 범위: 계획 문서만 작성. 코드/에셋은 수정하지 않음.  
> 근거: `Main.gd`, `scripts/**/*.gd`, `assets/data/**/*.json`, `assets/maps/*.json`, `assets/tilesets/*.json`, `scenes/*.tscn` 직접 확인 기준.  
> 확인 필요: 사용자 요구의 “4개 지역”은 현재 코드 기준 `base + equatorial + mid_latitude + polar` 4개로 해석한다. 완전히 신규 4번째 지역이면 별도 리소스가 필요하다.

---

## 1. 아키텍처 변경 요약

### 1.1 현재 구조 요약

현재 프로젝트는 `scenes/Main.tscn` 하나가 `scripts/Main.gd`를 붙인 단일 루트 씬이다.

확인한 파일 구조:

```text
godot_fishing_aquarium/scenes/Main.tscn
- Main(Node2D)
  - script = res://scripts/Main.gd
```

현재 핵심 라인:

```text
Main.gd:196-201     base fishing_spots 4개 직접 선언
Main.gd:212         active_region_key = "base"
Main.gd:3155-3156   FISHERY + NONE 상태에서 _update_player(delta) 호출
Main.gd:3169-3233   _unhandled_input(), KEY_5 → cycle_region()
Main.gd:3797-3810   region_sequence(), cycle_region()
Main.gd:3812-3847   apply_region(region_key)
Main.gd:3883-3913   region_fishing_spots()가 테마 기반 가상 포인트 4개 생성
Main.gd:3929-3945   primary_action() → start_fishing()
Main.gd:3965-3970   start_fishing() → nearest_spot() 필요
Main.gd:4834-4862   _update_player(), is_walkable()
Main.gd:4869-4873   nearest_spot(): player_pos와 spot.pos 거리 66px 미만
DataDB.gd:44        REGION_KEYS = ["equatorial", "mid_latitude", "polar"]
WorldTileMapRenderer.gd:4 기본 맵 = fishery_overworld_tilemap_v26.json
```

현재 데이터/리소스 상태:

```text
사용자 지정 data/ 폴더: godot_fishing_aquarium/data/ 없음 (확인됨)
실제 데이터 폴더: godot_fishing_aquarium/assets/data/regions/
- equatorial_fish_catalog_v01.json
- mid_latitude_fish_catalog_v01.json
- polar_fish_catalog_v01.json

맵 데이터:
- assets/maps/fishery_overworld_tilemap_v26.json  기본 맵
- assets/maps/region_equatorial_map_v01.json      적도 지역, 144x58
- assets/maps/region_mid_latitude_map_v01.json    중위도 지역, 144x58
- assets/maps/region_polar_map_v01.json           극지방 지역, 144x58

타일 인덱스 공통:
- water_a=7, water_b=8, deep_water_a=9, deep_water_b=10
- shore_top=11, shore_left=12
- dock_planks=13, pier_end=22
- shallow_water_transition=29, deep_water_transition=30
- collision.water_tiles = ["water_a", "water_b", "deep_water_a", "deep_water_b"]
```

### 1.2 목표 구조

`Main.gd`가 현재 7486줄이라 더 추가하면 유지보수가 불가능하다. 목표 시스템은 `Main.gd`에 새 로직을 붙이지 말고, 아래처럼 분리한다.

```text
scenes/Main.tscn
Main(Node2D) - 기존 루트 유지
  ├─ MapSelectionLayer(CanvasLayer)       # 신규: 맵 선택 모달/메뉴
  ├─ RegionSceneHost(Node2D)              # 신규: 선택 지역 씬 인스턴스 위치
  ├─ 기존 UI/HUD 노드들                   # 최소 변경
  └─ 기존 낚시 미니게임 흐름              # start_fishing_with_cast() 재사용

신규 씬:
scenes/maps/BaseRegionMap.tscn
scenes/maps/EquatorialRegionMap.tscn
scenes/maps/MidLatitudeRegionMap.tscn
scenes/maps/PolarRegionMap.tscn

각 지역 씬 구조:
RegionMap(Node2D) script=res://scripts/world/RegionMap.gd
  ├─ TileRenderer(WorldTileMapRenderer)       # 기존 렌더러 재사용
  ├─ PropRenderer(WorldPropRenderer)          # 기존 렌더러 재사용
  ├─ WaterOverlay(WorldMapOverlayRenderer)    # 기존 렌더러 재사용
  ├─ PlayerSpawn(Marker2D)
  └─ FishingDetector(Node)                    # 타일 기반 낚시 가능 여부 계산
```

### 1.3 신규 스크립트 권장

```text
Create: scripts/ui/MapSelection.gd
- 지역 카드/버튼 UI 생성
- signal map_selected(region_key: String)
- signal closed()

Create: scripts/world/RegionMap.gd
- map_key, map_path, fish_catalog_path, spawn_position 관리
- WorldTileMapRenderer/WorldPropRenderer/WorldMapOverlayRenderer setup
- get_fishing_context(player_pos, facing_dir, time_context) 제공

Create: scripts/fishing/FishingDetector.gd
- 타일맵/JSON layer 기반 shore/water_edge 판정
- nearest_castable_edge(player_pos, facing_dir) 반환

Create: scripts/fishing/FishingEnvironment.gd
- depth_m, bottom_type, water_type, time_band, habitat_tags 계산

Modify: scripts/fishing/FishSpawner.gd
- 기존 roll() 보존
- 신규 roll_from_environment(region_key, env, bait_key, bait_depth, fish_catalog, hook_setup, rod_tier) 추가

Modify: scripts/data/DataDB.gd
- REGION_KEYS는 3개 유지
- MAP_SELECTION_KEYS = ["base", "equatorial", "mid_latitude", "polar"] 추가
- get_map_selection_entries(), get_map_path_for_key(), get_catalog_for_key() 추가
```

### 1.4 데이터 흐름도

```text
[MapSelection.gd]
  버튼 클릭(region_key)
    ↓ signal map_selected(region_key)
[Main.gd]
  enter_region(region_key)
    ↓ PackedScene 로드
[RegionSceneHost]
  기존 지역 씬 queue_free() 후 새 RegionMap.tscn add_child()
    ↓
[RegionMap.gd]
  DataDB.get_map_path_for_key(region_key)
  DataDB.get_catalog_for_key(region_key)
  WorldTileMapRenderer.setup_for_path(map_path)
  FishingDetector.setup(map_data)
    ↓
[자유 이동]
  Main._update_player(delta) 재사용
  RegionMap.is_walkable(pos) 또는 기존 WalkableMapScript 대체/확장
    ↓ F 입력
[Main.primary_action()]
  phase NONE → current_region_map.get_fishing_context(player_pos, player_move_dir, time_context)
    ↓
[FishingDetector]
  shore/water_edge 근처 + 방향 판정
    ↓ FishingEnvironment
[FishSpawner.roll_from_environment()]
  region fish_catalog + habitat_tags + depth + bottom + time_band + RNG
    ↓
[start_fishing_with_cast()]
  기존 미니게임/전투/포획/보상 흐름 재사용
```

### 1.5 입력 흐름

```text
ESC
- 낚시 중 아님: 맵 선택 모달 열기 또는 메인 메뉴 복귀
- 맵 선택 모달 열림: 닫기

M 또는 KEY_5
- 기존 cycle_region() 제거/비활성
- 맵 선택 모달 열기

WASD / 방향키
- 기존 _update_player(delta) 재사용
- 단, is_walkable(pos)는 RegionMap/FishingDetector의 물/충돌 정보 기반으로 교체

F / Enter
- 기존 primary_action() 유지
- phase NONE일 때 nearest_spot() 대신 current_region_map.get_fishing_context()
- 낚시 가능하면 begin_cast_charge_from_context(context)
- 불가하면 status_text = "물가를 바라보고 가까이 서세요"
```

---

## 2. 단계별 구현 계획

### P0-1. 현재 지역/맵 설정을 DataDB로 정리

- [ ] 산출물: `scripts/data/DataDB.gd`에 맵 선택용 엔트리 추가
- [ ] 수정 위치:
  - `DataDB.gd:44` 근처
  - `DataDB.gd:86-104`의 region map getter 재사용
- [ ] 구현 내용:

```gdscript
const MAP_SELECTION_KEYS := ["base", "equatorial", "mid_latitude", "polar"]

const MAP_SELECTION_ENTRIES := {
    "base": {
        "label": "기본 낚시터",
        "subtitle": "강·호수·바다 기본 연습 맵",
        "scene_path": "res://scenes/maps/BaseRegionMap.tscn",
        "map_path": "res://assets/maps/fishery_overworld_tilemap_v26.json",
        "catalog_path": "",
        "spawn": [260.0, 420.0],
    },
    "equatorial": {
        "label": "적도 지역",
        "subtitle": "정글 강·맹그로브·산호 라군",
        "scene_path": "res://scenes/maps/EquatorialRegionMap.tscn",
        "map_path": "res://assets/maps/region_equatorial_map_v01.json",
        "catalog_path": "res://assets/data/regions/equatorial_fish_catalog_v01.json",
        "spawn": [520.0, 420.0],
    },
    "mid_latitude": {
        "label": "중위도 지역",
        "subtitle": "계곡천·대형 호수·갈대 습지",
        "scene_path": "res://scenes/maps/MidLatitudeRegionMap.tscn",
        "map_path": "res://assets/maps/region_mid_latitude_map_v01.json",
        "catalog_path": "res://assets/data/regions/mid_latitude_fish_catalog_v01.json",
        "spawn": [520.0, 420.0],
    },
    "polar": {
        "label": "극지방 지역",
        "subtitle": "빙하 해안·얼음 호수·설원 강",
        "scene_path": "res://scenes/maps/PolarRegionMap.tscn",
        "map_path": "res://assets/maps/region_polar_map_v01.json",
        "catalog_path": "res://assets/data/regions/polar_fish_catalog_v01.json",
        "spawn": [520.0, 420.0],
    },
}
```

- [ ] 테스트 방법:
  - Godot headless로 DataDB getter smoke 추가 후 실행
  - 예상: 4개 엔트리 모두 scene_path/map_path 존재, region 3개 catalog 존재

### P0-2. `RegionMap.gd` 생성

- [ ] 산출물: `scripts/world/RegionMap.gd`
- [ ] 역할:
  - 선택 지역 하나를 표현하는 런타임 맵 컨테이너
  - 기존 `WorldTileMapRenderer`, `WorldPropRenderer`, `WorldMapOverlayRenderer` 재사용
  - `FishingDetector` 소유
- [ ] 최소 API:

```gdscript
class_name RegionMap
extends Node2D

signal ready_for_play(region_key: String)

@export var region_key: String = "base"
@export var map_path: String = "res://assets/maps/fishery_overworld_tilemap_v26.json"
@export var spawn_position: Vector2 = Vector2(260.0, 420.0)

var map_data: Dictionary = {}
var detector: FishingDetector

@onready var tile_renderer: WorldTileMapRenderer = $TileRenderer
@onready var prop_renderer: WorldPropRenderer = $PropRenderer
@onready var water_overlay: WorldMapOverlayRenderer = $WaterOverlay

func setup_from_entry(entry: Dictionary) -> bool:
    region_key = String(entry.get("key", region_key))
    map_path = String(entry.get("map_path", map_path))
    var spawn_array: Array = entry.get("spawn", [spawn_position.x, spawn_position.y])
    spawn_position = Vector2(float(spawn_array[0]), float(spawn_array[1]))

    if not tile_renderer.setup_for_path(map_path):
        return false
    map_data = tile_renderer.get_map_data()
    prop_renderer.setup(map_data)
    water_overlay.setup(map_data)

    detector = FishingDetector.new()
    detector.name = "FishingDetector"
    add_child(detector)
    detector.setup(map_data)
    ready_for_play.emit(region_key)
    return true

func set_camera(camera_pos: Vector2) -> void:
    tile_renderer.set_camera(camera_pos)
    prop_renderer.set_camera(camera_pos)
    water_overlay.set_camera(camera_pos)

func world_size_px() -> Vector2:
    return Vector2(float(map_data.get("width", 72)) * 32.0, float(map_data.get("height", 29)) * 32.0)

func get_fishing_context(player_pos: Vector2, facing_dir: Vector2, time_band: String) -> Dictionary:
    if detector == null:
        return {}
    return detector.get_fishing_context(player_pos, facing_dir, region_key, time_band)
```

- [ ] 테스트 방법:
  - `RegionMap.new()`을 headless smoke에서 생성
  - 4개 entry 모두 `setup_from_entry()` true
  - `world_size_px()` base는 2304x928 근처, 지역맵은 4608x1856 근처

### P0-3. 지역별 별도 `.tscn` 생성

- [ ] 산출물:
  - `scenes/maps/BaseRegionMap.tscn`
  - `scenes/maps/EquatorialRegionMap.tscn`
  - `scenes/maps/MidLatitudeRegionMap.tscn`
  - `scenes/maps/PolarRegionMap.tscn`
- [ ] 씬 구조:

```text
RegionMap(Node2D) script=res://scripts/world/RegionMap.gd
  TileRenderer(Node2D) script=res://scripts/world/WorldTileMapRenderer.gd
  PropRenderer(Node2D) script=res://scripts/world/WorldPropRenderer.gd
  WaterOverlay(Node2D) script=res://scripts/world/WorldMapOverlayRenderer.gd
  PlayerSpawn(Marker2D)
```

- [ ] 주의:
  - `.tscn` 구조 변경 최소화 원칙상 `Main.tscn`은 유지한다.
  - `Main.tscn`에 `RegionSceneHost`와 `MapSelectionLayer`를 코드로 동적 생성해도 된다.
- [ ] 테스트 방법:
  - `ResourceLoader.exists(scene_path)` true
  - `load(scene_path).instantiate()` 후 `RegionMap` 타입 확인

### P0-4. `FishingDetector.gd` 생성

- [ ] 산출물: `scripts/fishing/FishingDetector.gd`
- [ ] 역할:
  - 맵 JSON의 `tile_index`, `layers`, `collision.water_tiles`를 이용해 물/물가 판정
  - 플레이어 위치와 방향을 기준으로 낚시 가능 컨텍스트 반환
- [ ] 핵심 판정:
  - 플레이어는 땅/부두에 있어야 함
  - 반경 52px 안에 `water_a/water_b/deep_water_a/deep_water_b` 타일이 있어야 함
  - 플레이어가 바라보는 방향과 물 타일 방향의 내적(dot)이 0.25 이상이면 우선
  - `shore_top/shore_left/shallow_water_transition/deep_water_transition/dock_planks/pier_end` 인접이면 보너스
- [ ] 테스트 방법:
  - region map JSON에서 물 타일 근처 좌표를 몇 개 샘플링
  - 물 바로 옆은 context non-empty
  - 맵 중앙 육지는 context empty

### P0-5. `MapSelection.gd` 생성

- [ ] 산출물: `scripts/ui/MapSelection.gd`
- [ ] 역할:
  - 4개 카드/버튼 표시
  - `map_selected(region_key)` signal 발행
  - 메인 메뉴 또는 인게임 모달 둘 다 대응
- [ ] UI는 신규 에셋 없이 `PanelContainer`, `Button`, `Label`, `GridContainer`로 구성
- [ ] 기존 UI 에셋 재사용 가능:
  - `assets/ui/production/ui_menu_parts_v01.png`
  - 단, 첫 구현은 Control 노드 기본 테마로 충분
- [ ] 테스트 방법:
  - headless에서 버튼 4개 생성 확인
  - 각 버튼의 metadata/key가 `base/equatorial/mid_latitude/polar`

### P0-6. `Main.gd` 연결부 최소 수정

- [ ] 산출물: `Main.gd` 일부 수정. 단, 신규 로직은 최대한 별도 스크립트로 이동
- [ ] 변경 대상:
  - `Main.gd:212 active_region_key`
  - `Main.gd:3169-3233 _unhandled_input()`의 KEY_5 처리
  - `Main.gd:3797-3847 region_sequence/cycle_region/apply_region`
  - `Main.gd:3965-3979 start_fishing/begin_cast_charge`
  - `Main.gd:4834-4873 _update_player/is_walkable/nearest_spot`
- [ ] 권장 신규 변수:

```gdscript
const MapSelectionScript := preload("res://scripts/ui/MapSelection.gd")
const RegionMapScript := preload("res://scripts/world/RegionMap.gd")

var current_region_map: RegionMap
var region_scene_host: Node2D
var map_selection_layer: CanvasLayer
var map_selection_ui: MapSelection
var current_fishing_context: Dictionary = {}
```

- [ ] `cycle_region()` 처리 방침:
  - P0에서는 삭제하지 말고 deprecated wrapper로 유지
  - `cycle_region()`은 즉시 `open_map_selection()` 호출
  - 기존 smoke가 깨지므로 smoke 테스트도 업데이트

```gdscript
func cycle_region() -> void:
    open_map_selection()
```

- [ ] 테스트 방법:
  - KEY_5 입력 → 맵 선택 UI visible
  - 카드 클릭 → 해당 `RegionMap.tscn` 로드
  - 기존 Godot 프로세스는 재시작하지 말라는 현재 요청이 있으므로 이 계획 단계에서는 실행하지 않는다. 구현 단계에서는 사용자 승인 후 headless만 우선.

### P0-7. 자유 낚시 시작 흐름 교체

- [ ] 산출물: `start_fishing()`이 `nearest_spot()` 대신 `current_region_map.get_fishing_context()` 사용
- [ ] 기존 `start_fishing_with_cast(spot, target_screen, power)`를 최대한 유지하기 위해 context를 임시 spot-like Dictionary로 변환

```gdscript
func start_fishing() -> void:
    var context := current_region_map.get_fishing_context(player_pos, player_move_dir, current_time_band()) if current_region_map != null else {}
    if context.is_empty():
        status_text = "물가를 바라보고 가까이 서세요"
        return
    current_fishing_context = context
    begin_cast_charge(get_viewport_rect().size * 0.5)
```

- [ ] `begin_cast_charge()`도 같은 context 사용
- [ ] 테스트 방법:
  - 물가 타일 근처 + 물 방향 바라봄 → AIMING 진입
  - 물가 근처지만 반대 방향 바라봄 → 실패 메시지
  - 육지 중앙 → 실패 메시지

### P0-8. 물고기 결정 로직 확장

- [ ] 산출물: `FishSpawner.gd`에 환경 기반 roll 추가
- [ ] 기존 `roll()`은 회귀 방지용으로 유지
- [ ] 신규 로직 요소:
  - `region_key`
  - `habitat_tags`: 예) `jungle_river`, `large_lake`, `glacier_coast`
  - `depth_m`, `bottom_type`, `water_type`, `time_band`
  - bait/hook/rod 보정
- [ ] 테스트 방법:
  - equatorial map의 jungle_river context에서 `equatorial_*` species만 반환
  - bait 불일치 시 fallback 또는 낮은 가중치
  - depth 범위 밖이면 weight 감소

### P0-9. 세이브 v2 마이그레이션

- [ ] 산출물: save payload version 2
- [ ] 결정: 폐기하지 말고 마이그레이션 권장
- [ ] 이유:
  - 기존 save는 gold/bait/bag/aquarium/discovered/metrics를 포함한다.
  - 지역 시스템 변경 때문에 위치와 active_region만 변환하면 대부분 보존 가능하다.
- [ ] 테스트 방법:
  - version 1 save load → version 2 메모리 상태로 변환
  - invalid player_pos면 해당 맵 spawn으로 clamp

### P1-1. 기존 smoke 테스트 갱신

- [ ] 산출물: `Main.gd` 내 기존 region smoke 또는 별도 test script 갱신
- [ ] 기존 테스트가 요구하는 “fishing_spots 4개”는 자유낚시와 충돌하므로 제거/변경
- [ ] 새 기준:
  - 4개 map selection entry 존재
  - 각 map scene load 가능
  - 각 map_data에 water_tiles 존재
  - detector가 최소 10개 이상의 fishable edge 후보를 찾음

### P1-2. HUD 안내 문구 정리

- [ ] 산출물: `HudTextBuilder.gd` 또는 Main의 HUD 문자열 정리
- [ ] 기존 `5 지역 전환` 문구를 `M 맵 선택` 또는 `5 맵 선택`으로 변경
- [ ] `collection_header_subtitle()`도 `5 지역 전환` 제거
- [ ] 테스트 방법:
  - 문자열에 “cycle/전환” 대신 “맵 선택” 표시

### P2-1. 미니맵/물가 하이라이트

- [ ] 산출물: 선택 사항. 낚시 가능 물가 근처에 반투명 아이콘/링 표시
- [ ] 기존 `WorldMapOverlayRenderer` 물 오버레이와 충돌하지 않도록 별도 `CanvasItem` 사용
- [ ] 테스트 방법:
  - phase NONE일 때만 표시
  - 낚시 중에는 숨김

---

## 3. 데이터 모델 변경

### 3.1 새 씬/리소스 목록

```text
Create: godot_fishing_aquarium/scenes/maps/BaseRegionMap.tscn
Create: godot_fishing_aquarium/scenes/maps/EquatorialRegionMap.tscn
Create: godot_fishing_aquarium/scenes/maps/MidLatitudeRegionMap.tscn
Create: godot_fishing_aquarium/scenes/maps/PolarRegionMap.tscn

Create: godot_fishing_aquarium/scripts/ui/MapSelection.gd
Create: godot_fishing_aquarium/scripts/world/RegionMap.gd
Create: godot_fishing_aquarium/scripts/fishing/FishingDetector.gd
Create: godot_fishing_aquarium/scripts/fishing/FishingEnvironment.gd

Modify: godot_fishing_aquarium/scripts/data/DataDB.gd
Modify: godot_fishing_aquarium/scripts/fishing/FishSpawner.gd
Modify: godot_fishing_aquarium/scripts/Main.gd
```

### 3.2 기존 JSON 유지

현재 `godot_fishing_aquarium/data/`는 존재하지 않는다. 따라서 데이터 변경은 `assets/data/`와 `assets/maps/` 기준으로 한다.

기존 지역 fish catalog는 이미 목표와 잘 맞는다.

```json
{
  "schema_version": "...",
  "region_key": "equatorial",
  "display_name": "적도 지역",
  "status": "...",
  "species": [
    {
      "species_id": "equatorial_piranha",
      "habitats": ["jungle_river", "mangrove_channel", "coral_lagoon", "tropical_breakwater"],
      "baits": ["shrimp", "lure"],
      "rarity": "uncommon",
      "depth_min": 0.4,
      "depth_max": 4.0
    }
  ]
}
```

### 3.3 맵 JSON 스키마 diff

현재 맵 JSON에는 아래 필드가 있다.

```json
{
  "tile_size": 32,
  "width": 144,
  "height": 58,
  "tile_index": {
    "water_a": 7,
    "water_b": 8,
    "deep_water_a": 9,
    "deep_water_b": 10,
    "shore_top": 11,
    "shore_left": 12,
    "shallow_water_transition": 29,
    "deep_water_transition": 30
  },
  "layers": [
    { "name": "ground", "cells": [] },
    { "name": "shore_transition_tiles", "cells": [] },
    { "name": "transition_tiles", "cells": [] },
    { "name": "detail_tiles", "cells": [] }
  ],
  "collision": {
    "water_tiles": ["water_a", "water_b", "deep_water_a", "deep_water_b"]
  },
  "region_expansion": {
    "themes": ["jungle_river", "mangrove_channel", "coral_lagoon", "tropical_breakwater"],
    "depth_range_m": [0.4, 12.0]
  }
}
```

권장 diff:

```diff
 {
   "collision": {
     "water_tiles": ["water_a", "water_b", "deep_water_a", "deep_water_b"],
+    "shore_tiles": ["shore_top", "shore_left", "shallow_water_transition", "deep_water_transition", "dock_planks", "pier_end"],
+    "walkable_water_edge_tiles": ["dock_planks", "pier_end"]
   },
+  "fishing_rules": {
+    "fishable_radius_px": 52,
+    "facing_dot_min": 0.25,
+    "edge_tile_bonus_px": 18,
+    "default_bottom_type": "mud",
+    "tile_environment": {
+      "water_a": {"water_type": "shallow", "depth_m": 1.2, "bottom_type": "sand"},
+      "water_b": {"water_type": "shallow", "depth_m": 1.8, "bottom_type": "mud"},
+      "deep_water_a": {"water_type": "deep", "depth_m": 4.8, "bottom_type": "rock"},
+      "deep_water_b": {"water_type": "deep", "depth_m": 7.5, "bottom_type": "rock"}
+    }
+  }
 }
```

P0에서는 JSON을 바로 수정하지 않고 `FishingDetector.gd`의 default rule로 처리해도 된다. P1에서 위 스키마를 맵 JSON에 추가한다.

### 3.4 Save 스키마 diff

기존 save v1:

```json
{
  "version": 1,
  "active_region_key": "polar",
  "player_pos": [100.0, 200.0],
  "gold": 80.0,
  "bait": {},
  "bag": [],
  "aquarium": [],
  "discovered_by_region": {}
}
```

신규 save v2:

```diff
 {
-  "version": 1,
-  "active_region_key": "polar",
+  "version": 2,
+  "current_map_key": "polar",
+  "last_selected_map_key": "polar",
   "player_pos": [100.0, 200.0],
+  "map_positions": {
+    "base": [260.0, 420.0],
+    "polar": [100.0, 200.0]
+  },
   "gold": 80.0,
   "bait": {},
   "bag": [],
   "aquarium": [],
   "discovered_by_region": {},
+  "save_migrated_from": 1
 }
```

---

## 4. 타일 판정 알고리즘

### 4.1 판정 원칙

낚시는 “정해진 spot 좌표”가 아니라 “플레이어가 물가 근처에 있고 물을 향하는지”로 판정한다.

조건:

```text
1. 플레이어 현재 타일이 물 타일이면 실패 또는 보정
   - 플레이어가 물 위에 서는 것은 기본적으로 walkable 아님
2. 주변 반경 52px 이내에 물 타일 중심이 있어야 함
3. 물 타일 방향 벡터와 player_move_dir/facing_dir 내적이 0.25 이상이면 통과
4. shore/dock/transition 타일이 물과 플레이어 사이에 있으면 통과 보너스
5. 가장 가까운 물 타일을 cast_origin/target 후보로 사용
```

### 4.2 GDScript 4.x 의사코드

```gdscript
class_name FishingDetector
extends Node

const TILE_SIZE := 32
const DEFAULT_RADIUS_PX := 52.0
const DEFAULT_FACING_DOT_MIN := 0.25

var width: int = 0
var height: int = 0
var tile_index: Dictionary = {}
var index_to_name: Dictionary = {}
var ground_cells: Array = []
var transition_cells: Array = []
var shore_cells: Array = []
var water_names: Array[String] = []
var shore_names: Array[String] = []
var fishing_rules: Dictionary = {}

func setup(map_data: Dictionary) -> void:
    width = int(map_data.get("width", 0))
    height = int(map_data.get("height", 0))
    tile_index = map_data.get("tile_index", {})
    index_to_name.clear()
    for name in tile_index.keys():
        index_to_name[int(tile_index[name])] = String(name)

    var collision: Dictionary = map_data.get("collision", {})
    water_names = _to_string_array(collision.get("water_tiles", ["water_a", "water_b", "deep_water_a", "deep_water_b"]))
    shore_names = _to_string_array(collision.get("shore_tiles", ["shore_top", "shore_left", "shallow_water_transition", "deep_water_transition", "dock_planks", "pier_end"]))
    fishing_rules = map_data.get("fishing_rules", {})

    for layer in map_data.get("layers", []):
        if not layer is Dictionary:
            continue
        var layer_name := String(layer.get("name", ""))
        if layer_name == "ground":
            ground_cells = layer.get("cells", [])
        elif layer_name == "transition_tiles":
            transition_cells = layer.get("cells", [])
        elif layer_name == "shore_transition_tiles":
            shore_cells = layer.get("cells", [])

func get_fishing_context(player_pos: Vector2, facing_dir: Vector2, region_key: String, time_band: String) -> Dictionary:
    var radius := float(fishing_rules.get("fishable_radius_px", DEFAULT_RADIUS_PX))
    var facing_min := float(fishing_rules.get("facing_dot_min", DEFAULT_FACING_DOT_MIN))
    var player_tile := world_to_tile(player_pos)

    if is_water_tile(player_tile):
        return {}

    var best := {}
    var best_score := -999999.0
    var facing := facing_dir.normalized() if facing_dir.length() > 0.01 else Vector2.DOWN
    var search_tiles := int(ceil(radius / float(TILE_SIZE))) + 1

    for dy in range(-search_tiles, search_tiles + 1):
        for dx in range(-search_tiles, search_tiles + 1):
            var tile := player_tile + Vector2i(dx, dy)
            if not is_in_bounds(tile):
                continue
            if not is_water_tile(tile):
                continue

            var water_center := tile_to_world_center(tile)
            var to_water := water_center - player_pos
            var distance := to_water.length()
            if distance > radius:
                continue

            var dot := facing.dot(to_water.normalized())
            var shore_bonus := 0.0
            if has_shore_between_or_near(player_tile, tile):
                shore_bonus = 0.35

            if dot < facing_min and shore_bonus <= 0.0:
                continue

            var tile_name := tile_name_at(tile)
            var env := environment_for_tile(tile, tile_name, region_key, time_band)
            var score := (radius - distance) + dot * 32.0 + shore_bonus * 32.0 + float(env.get("depth_m", 1.0))
            if score > best_score:
                best_score = score
                best = {
                    "region_key": region_key,
                    "tile": tile,
                    "water_pos": water_center,
                    "distance_px": distance,
                    "facing_dot": dot,
                    "habitat": habitat_for_region_tile(region_key, tile, env),
                    "habitat_tags": habitat_tags_for_region(region_key, tile),
                    "depth_profile": depth_profile_for_env(env),
                    "environment": env,
                    "name": fishing_place_name(region_key, env),
                    "pos": player_pos,
                }

    return best
```

### 4.3 반경 판정과 타일맵 비트 판정 병행

반경만 쓰면 물가가 아닌 대각선 물 타일도 잡힐 수 있다. 타일맵 비트만 쓰면 캐릭터 위치가 타일 경계에 걸릴 때 UX가 딱딱하다. 그래서 둘 다 쓴다.

```text
반경 판정:
- player_pos와 water_tile_center 거리 <= 52px
- 장점: 자연스러운 UX
- 단점: 장애물/절벽을 모름

타일맵 비트 판정:
- water tile 여부: collision.water_tiles 이름 → tile_index → ground_cells 값
- shore tile 여부: shore_transition_tiles/transition_tiles/ground의 shore 계열 값
- 장점: 데이터 기반 정확도
- 단점: 타일 경계에서 빡빡함

최종:
- 물 타일 후보는 반경으로 찾음
- 물/shore 여부는 tile_index 이름으로 확인
- facing dot으로 의도성 확인
```

### 4.4 환경 변수 계산

```gdscript
func environment_for_tile(tile: Vector2i, tile_name: String, region_key: String, time_band: String) -> Dictionary:
    var default_depth := 1.4
    var water_type := "shallow"
    var bottom_type := "mud"

    match tile_name:
        "water_a", "water_b":
            default_depth = 1.2
            water_type = "shallow"
            bottom_type = "sand" if region_key == "equatorial" else "mud"
        "deep_water_a", "deep_water_b":
            default_depth = 5.5
            water_type = "deep"
            bottom_type = "rock"
        _:
            default_depth = 2.0

    return {
        "depth_m": default_depth,
        "water_type": water_type,
        "bottom_type": bottom_type,
        "time_band": time_band,
        "tile_name": tile_name,
    }
```

---

## 5. UI 와이어프레임

### 5.1 맵 선택 화면

메인 메뉴 또는 인게임 모달로 사용한다. 첫 구현은 `M` 또는 `5`로 열고, ESC로 닫는다.

```text
┌──────────────────────────────────────────────────────────────┐
│                     어디로 낚시하러 갈까요?                  │
│             지역마다 물고기·수심·바닥·시간 보정이 다릅니다    │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌──────┐ │
│  │ 기본 낚시터   │ │ 적도 지역     │ │ 중위도 지역   │ │ 극지 │ │
│  │ 강/호수/바다 │ │ 정글/산호     │ │ 계곡/호수     │ │ 빙하 │ │
│  │ 난이도 ★     │ │ 난이도 ★★    │ │ 난이도 ★★    │ │ ★★★ │ │
│  │ [입장]       │ │ [입장]       │ │ [입장]       │ │입장 │ │
│  └──────────────┘ └──────────────┘ └──────────────┘ └──────┘ │
│                                                              │
│  ESC 닫기 · 현재 장비/미끼 유지 · 위치는 맵별 마지막 위치 저장 │
└──────────────────────────────────────────────────────────────┘
```

버튼 데이터:

```text
base          기본 낚시터 / 초반 연습 / 기본 fish_catalog
equatorial    적도 지역 / 피라냐·아로와나·열대 메기
mid_latitude  중위도 지역 / 송사리·잉어·메기·농어
polar         극지방 지역 / 빙어·대구·광어
```

### 5.2 인게임 HUD

기존 하단 HUD(`Main.gd:6108-6120`)를 유지하되 문구를 바꾼다.

```text
┌──────────────────────────────────────────────────────────────┐
│ F 상호작용 │ M 맵 선택 · 지렁이 │ T1 낚싯대 · 찌 1.2m │ 물가를 바라보고 F │
└──────────────────────────────────────────────────────────────┘
```

물가 근처일 때:

```text
┌──────────────────────────────────────────────────────────────┐
│ F 낚시 시작 │ 적도 · 새우 │ 수심 1.2m · 모래바닥 │ 맹그로브 물가 가능 │
└──────────────────────────────────────────────────────────────┘
```

물가가 아니거나 방향이 틀릴 때:

```text
상태 문구: "물가를 바라보고 가까이 서세요"
```

### 5.3 낚시 미니게임 진입 트랜지션

기존 흐름을 유지한다.

```text
자유 이동 화면
  ↓ F
물가 판정 성공
  ↓
0.15초 페이드/줌 또는 status_text 변경
  ↓
기존 AIMING 상태
  ↓ F 또는 좌클릭 release
기존 WAITING → HOOK → FIGHT → LANDING
```

P0에서는 별도 애니메이션 없이 기존 `begin_cast_charge()` 진입만 사용한다. P1에서 `Tween`으로 카메라/오버레이 전환을 추가한다.

---

## 6. 마이그레이션 전략

### 6.1 기존 `cycle_region()` 처리

기존:

```text
KEY_5 → cycle_region()
cycle_region() → region_sequence()[base + REGION_KEYS] 순환
apply_region() → map/fish_catalog/fishing_spots 교체
```

변경:

```text
KEY_5 또는 M → open_map_selection()
맵 카드 클릭 → enter_region(region_key)
```

처리 방침:

```gdscript
func cycle_region() -> void:
    # Deprecated: 기존 KEY_5 smoke와 입력 호환을 위해 이름만 유지
    open_map_selection()
```

기존 `apply_region(region_key)`는 즉시 삭제하지 말고 `enter_region(region_key)` wrapper로 변환한다. 이유는 현재 smoke와 save load에서 호출이 많다.

```gdscript
func apply_region(region_key: String) -> bool:
    return enter_region(region_key)
```

### 6.2 기존 `fishing_spots` 처리

기존 `fishing_spots`는 아래 용도로 쓰인다.

```text
Main.gd:196-201    base spot 데이터
Main.gd:3820/3835  apply_region에서 교체
Main.gd:3863       props/overlay 갱신과 연동은 아님
Main.gd:3965       start_fishing()에서 nearest_spot()
Main.gd:4834-4862  is_walkable()이 WalkableMapScript에 spots 전달
Main.gd:4869-4873  nearest_spot() 거리 66px 판정
```

변경 방침:

```text
P0:
- 변수 자체는 남긴다. 기존 함수 회귀 방지용.
- 자유 낚시는 fishing_spots를 사용하지 않는다.
- WalkableMapScript.is_walkable(pos, current_world_size, fishing_spots)는 임시 유지.

P1:
- WalkableMapScript를 RegionMap collision 기반으로 대체.
- fishing_spots는 debug anchor 또는 legacy save migration에만 사용.

P2:
- nearest_spot(), region_fishing_spots() 제거 또는 legacy 섹션으로 이동.
```

### 6.3 기존 save 처리

권장: 마이그레이션. 폐기하지 않는다.

마이그레이션 규칙:

```gdscript
func migrate_save_payload(data: Dictionary) -> Dictionary:
    var version := int(data.get("version", 1))
    if version >= 2:
        return data

    var migrated := data.duplicate(true)
    var old_region := String(data.get("active_region_key", "base"))
    migrated["version"] = 2
    migrated["current_map_key"] = old_region
    migrated["last_selected_map_key"] = old_region
    migrated["map_positions"] = {
        old_region: data.get("player_pos", [])
    }
    migrated["save_migrated_from"] = version
    return migrated
```

로드 시:

```text
1. JSON parse
2. migrate_save_payload(data)
3. enter_region(current_map_key)
4. player_pos 복원
5. pos가 맵 밖/물 위/비walkable이면 RegionMap.spawn_position으로 보정
6. bag/aquarium/discovered_by_region/metrics 복원
```

### 6.4 기존 지역 도감 처리

`discovered_by_region`은 유지한다. `active_region_key`는 `current_map_key`로 이름만 바꾼다.

```text
base: 기본 도감
region key 3개: 지역 도감
```

확인 필요:
- base 도감을 별도 유지할지, mid_latitude와 통합할지 결정 필요.
- 계획상 base는 독립 맵/독립 기본 fish_catalog로 유지한다.

---

## 7. 리스크/엣지케이스

1. `Main.gd`가 이미 7486줄이라 직접 추가하면 더 악화됨
   - 대응: `MapSelection`, `RegionMap`, `FishingDetector`, `FishingEnvironment`로 분리

2. 현재 `godot_fishing_aquarium/data/` 폴더가 없음
   - 대응: 실제 데이터 위치인 `assets/data/regions/` 기준으로 구현
   - 문서/코드에서 `data/`로 하드코딩하지 말 것

3. “4개 지역” 해석 문제
   - 현재 지역 catalog는 3개뿐이고 base까지 합쳐야 4개
   - 대응: base를 4번째 카드로 사용
   - 신규 4번째 지역 요구 시 catalog/map/assets 추가 필요

4. 물가 판정이 너무 넓으면 육지에서도 낚시 가능해짐
   - 대응: 반경 + water tile + facing dot + shore adjacency 동시 사용

5. 물가 판정이 너무 좁으면 플레이어가 F를 눌러도 자주 실패
   - 대응: 반경 52px, shore bonus, dock/pier 타일 walkable edge 허용

6. 플레이어가 물 타일 위에 저장되어 로드될 수 있음
   - 대응: save v2 load 시 `is_walkable()` 검사 후 spawn으로 보정

7. 기존 `FishSpawner.roll()`은 habitat 문자열만 기준이라 환경 변수를 반영하지 못함
   - 대응: 기존 함수 유지 + `roll_from_environment()` 추가

8. 지역 맵 JSON은 `region_expansion.next_step`에 “runtime fishing points”가 남아 있음
   - 대응: 이 계획에서는 runtime point가 아니라 tile detector로 대체

9. 타일 레이어별 의미가 섞여 있음
   - `ground`에도 water/shore가 있고, `shore_transition_tiles`, `transition_tiles`, `detail_tiles`가 별도 존재
   - 대응: ground water를 기준으로 하고 transition/shore layer는 bonus로만 사용

10. 기존 smoke 테스트가 `fishing_spots.size() >= 4`를 요구함
    - 대응: smoke 기준을 “detector 후보 수”로 변경

11. 현재 Godot 프로세스가 실행 중이며 재시작 금지
    - 대응: 이번 작업은 계획만 작성. 구현 검증 시에도 먼저 headless만 수행하고, GUI 재시작은 사용자 승인 후 진행

12. `.tscn` 4개를 수동 작성하면 ext_resource id/uid 충돌 가능
    - 대응: Godot 에디터 대신 간단한 text scene 생성은 가능하지만, 구현 시 headless load로 즉시 검증

13. `WalkableMap.gd`는 현재 spots를 받아 walkable을 판단한다
    - 대응: P0에서는 유지, P1에서 tile collision 기반 `RegionMap.is_walkable()`로 교체

14. JSON에 GDScript `Color`는 저장되지 않음
    - 현재 region catalog color는 string이고 `regional_fish_catalog_for_runtime()`에서 Color로 변환함
    - 대응: 신규 spawner도 string color → Color 변환 경로 유지

15. 지역별 시간대 변수는 현재 명시적 day/night 시스템이 없음
    - 대응: P0에서는 `time_band = "day"` 고정, P1에서 실제 시간 시스템 추가

---

## 8. 우선순위 권고

### P0 필수

```text
1. DataDB 맵 선택 엔트리 추가
2. RegionMap.gd 생성
3. 4개 RegionMap .tscn 생성
4. FishingDetector.gd 생성
5. MapSelection.gd 생성
6. Main.gd 입력/맵 로드/낚시 시작 연결 최소 수정
7. start_fishing()을 타일 기반 context로 교체
8. FishSpawner 환경 기반 roll 추가
9. Save v1 → v2 마이그레이션
10. headless smoke 테스트
```

P0 목표:
- KEY_5/M → 맵 선택 UI
- 지역 선택 → 별도 씬 로드
- WASD 자유 이동 유지
- 물가 근처 + 방향 맞음 → F로 기존 미니게임 진입
- 지역 fish_catalog 기반 물고기 등장

### P1 권장

```text
1. HUD 문구 전체 정리: 지역 전환 → 맵 선택 / 물가 낚시
2. detector 후보 디버그 오버레이
3. 맵 JSON에 fishing_rules 스키마 추가
4. RegionMap collision 기반 is_walkable 도입
5. 기존 region smoke를 detector smoke로 교체
6. 시간대 day/evening/night 변수 연결
```

### P2 여유

```text
1. 낚시 가능 물가 하이라이트 VFX
2. 맵별 마지막 위치 저장 UI 안내
3. 지역 카드에 발견한 물고기 수/대표 물고기 표시
4. 미니맵 또는 빠른 이동 포인트
5. 맵별 배경음/환경음
6. 타일별 바닥 타입 세분화: sand/mud/rock/reef/ice
```

권고 순서:

```text
P0-1 DataDB
→ P0-2 RegionMap
→ P0-3 scene 4개
→ P0-4 FishingDetector
→ P0-5 MapSelection
→ P0-6 Main 연결
→ P0-7 자유 낚시 시작
→ P0-8 spawner 확장
→ P0-9 save migration
→ smoke/headless 검증
```

---

## 9. 테스트 시나리오

### 9.1 파일/리소스 로드 QA

- [ ] `scenes/maps/BaseRegionMap.tscn` 로드 가능
- [ ] `scenes/maps/EquatorialRegionMap.tscn` 로드 가능
- [ ] `scenes/maps/MidLatitudeRegionMap.tscn` 로드 가능
- [ ] `scenes/maps/PolarRegionMap.tscn` 로드 가능
- [ ] 각 씬 root가 `RegionMap` 스크립트를 가짐
- [ ] 각 씬에 `TileRenderer`, `PropRenderer`, `WaterOverlay`, `PlayerSpawn` 존재
- [ ] `DataDB.MAP_SELECTION_KEYS.size() == 4`
- [ ] 각 entry의 `map_path`가 존재
- [ ] region 3개의 `catalog_path`가 존재

### 9.2 맵 선택 UI QA

- [ ] 메인 메뉴에서 “맵 선택” 버튼 또는 시작 버튼 클릭 시 4개 카드 표시
- [ ] 인게임에서 KEY_5 또는 M 입력 시 맵 선택 모달 표시
- [ ] ESC 입력 시 모달 닫힘
- [ ] 각 카드 제목/설명 표시
- [ ] base 선택 시 기본 맵 로드
- [ ] equatorial 선택 시 적도 맵 로드
- [ ] mid_latitude 선택 시 중위도 맵 로드
- [ ] polar 선택 시 극지방 맵 로드
- [ ] 낚시 중 phase가 NONE이 아닐 때는 맵 선택 불가 또는 확인 메시지 표시

### 9.3 자유 이동 QA

- [ ] 맵 로드 후 player_pos가 spawn으로 이동
- [ ] WASD/방향키 이동 가능
- [ ] 대각선 이동 속도 정상(normalized)
- [ ] 맵 경계 밖으로 나가지 않음
- [ ] 물 타일 위로 들어가지 않음
- [ ] 부두/dock/pier는 walkable이면 이동 가능
- [ ] 카메라가 region map 크기에 맞게 clamp됨
- [ ] 캐릭터 스프라이트 `map_player_walk_v01.png + json` 기존 방향 행 재사용

### 9.4 물가 판정 QA

- [ ] 육지 중앙에서 F → “물가를 바라보고 가까이 서세요”
- [ ] 물가 근처지만 반대 방향을 보고 F → 실패
- [ ] 물가 근처 + 물 방향 바라보고 F → AIMING 진입
- [ ] 물 타일에 너무 가까워도 crash 없음
- [ ] 대각선 물가에서 F → 허용 범위 내면 성공
- [ ] shore_transition_tiles 근처에서 성공률이 자연스러움
- [ ] dock_planks/pier_end 근처에서 성공

### 9.5 낚시 미니게임 QA

- [ ] F로 AIMING 진입
- [ ] F 또는 좌클릭 release로 cast
- [ ] WAITING → HOOK → FIGHT → LANDING 기존 흐름 유지
- [ ] 미끼 부족 시 기존 메시지 유지
- [ ] 가방 가득 참 시 기존 메시지 유지
- [ ] 포획 성공 시 bag 추가
- [ ] 실패 시 metrics.failed 증가
- [ ] save_game 호출 후 crash 없음

### 9.6 물고기 결정 QA

- [ ] equatorial 맵에서 `equatorial_*` species 등장
- [ ] mid_latitude 맵에서 `mid_latitude_*` species 등장
- [ ] polar 맵에서 `polar_*` species 등장
- [ ] base 맵은 기존 기본 fish_catalog 사용
- [ ] bait가 species.baits에 포함될 때 weight 증가
- [ ] depth_min/depth_max 범위 안이면 weight 증가
- [ ] deep_water tile에서 deep 선호종이 유리
- [ ] shallow water tile에서 shallow 선호종이 유리
- [ ] time_band가 day 고정이어도 crash 없음

### 9.7 세이브/로드 QA

- [ ] 기존 v1 save가 있으면 load 성공
- [ ] v1 `active_region_key`가 v2 `current_map_key`로 변환
- [ ] v1 `player_pos`가 `map_positions[current_map_key]`로 변환
- [ ] invalid 위치면 spawn으로 보정
- [ ] gold/bait/bag/aquarium 보존
- [ ] discovered_by_region 보존
- [ ] 새로 저장하면 version 2
- [ ] 다시 load해도 같은 맵/위치로 복원

### 9.8 회귀 QA

- [ ] `ViewMode.AQUARIUM` 진입 가능
- [ ] `ViewMode.COLLECTION` 진입 가능
- [ ] `ViewMode.ASSET_REVIEW` 진입 가능
- [ ] Q/E 미끼 전환 유지
- [ ] Z 줄 전환 유지
- [ ] X 바늘 전환 유지
- [ ] C 찌 수심 조절 유지
- [ ] R 낚싯대 업그레이드 유지
- [ ] V 전시/G 판매 유지
- [ ] 기존 asset_db fish sprite 로딩 유지

### 9.9 권장 검증 명령

현재 요청에서는 Godot 프로세스 재시작 금지이므로 계획 작성 직후 실행하지 않는다. 구현 단계에서만 사용한다.

```bash
rtk powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '& "C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe" --headless --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" --quit-after 2'
```

문서 작성 검증:

```bash
rtk wc -l /mnt/c/Users/심보승/Desktop/Projects/fishing\ game/PLAN_FREE_FISHING.md
```
