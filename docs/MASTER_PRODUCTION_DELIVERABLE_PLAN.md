# 전체 프로덕션 산출물 계획

작성일: 2026-05-31

이 문서는 첫 번째 이미지나 첫 번째 스프라이트를 목표로 두지 않는다. 목표는 픽셀 스타일 1인칭 낚시 + 수족관 성장 게임을 구성하는 모든 산출물을 화면, 플레이 상태, 파이프라인, 검수 기준까지 연결해서 완성하는 것이다.

전체 산출물의 WBS와 실행 웨이브는 `docs/ALL_DELIVERABLES_ROADMAP.md`를 함께 source of truth로 사용한다. 이 문서가 "무엇을 만들 것인가"를 정의하고, 로드맵 문서가 "모든 산출물을 어떤 묶음과 순서로 닫을 것인가"를 정의한다.

## 원칙

- 최종 비주얼 산출물은 SVG/절차적 도형이 아니라 생성된 raster 이미지, sprite sheet, tilemap asset을 기본으로 한다.
- 스크립트는 창작물을 그리지 않고 후처리, 슬라이스, 정렬, 메타데이터 생성, 검증, Godot 연결에만 사용한다.
- 플레이 가능한 화면은 단일 배경 이미지로 끝내지 않는다. 맵은 tilemap/layer/object metadata를 갖고, 낚시 화면은 배경/찌/로드/줄/물고기/VFX/HUD가 역할별 레이어로 분리된다.
- LTX/RunPod 산출물은 MP4 preview가 아니라 raw PNG frames에서 sprite sheet를 만든다.
- 기존 `_draw()` 도형은 production source가 아니라 fallback/debug 표현이다.
- 각 산출물은 실제 게임 맥락에서 자연스럽게 보여야 완료다. 파일 존재와 smoke test 통과만으로 완료 처리하지 않는다.

## 전체 산출물 구조

이번 작업의 목표는 첫 번째 산출물 납품이 아니라, 아래 7개 산출물 축을 모두 닫는 것이다. 각 축은 이미지 생성, 후처리, Godot 연결, 화면 검수, 플레이 검수를 모두 통과해야 완료다.

1. 화면 배경 산출물
   - 메인 메뉴, 월드맵, 1인칭 낚시 포인트 3종, 수족관, 도감/컬렉션, 상점/장비 화면.
   - 배경은 단독 이미지로 끝내지 않고, UI와 플레이 오브젝트가 올라갈 안전 영역을 확보한다.

2. 맵/환경 산출물
   - tile set, prop atlas, object layer, collision, trigger zone, spawn, QA preview.
   - playable map은 flat image가 아니라 Godot에서 편집 가능한 tile/object data를 가진다.

3. 캐릭터/장비 산출물
   - 맵 이동 캐릭터, 캐스팅 액션, 로드/릴/손/줄 파츠, 낚싯대 티어 1~10 아이콘.
   - `char_player_cast`는 맵 플레이어가 아니라 캐스팅 phase 전용 연출로만 사용한다.

4. 낚시 인터랙션 산출물
   - 찌 idle/bite, 훅셋 링, 물결, splash, line tension/slack, rod bend, reel handle.
   - 이 축은 조작 피드백을 담당하므로 파일 생성보다 phase 연결과 읽힘이 중요하다.

5. 물고기 산출물
   - swim, turn, fight-visible, silhouette, thumbnail, collection icon.
   - 각 물고기는 habitat, preferred depth, bait affinity, fight pattern metadata까지 포함한다.

6. 수족관/보상 산출물
   - tank frame, water overlay, prop pack, fish display sprites, reward/result UI, set bonus UI.
   - 수족관은 낚시 화면의 부속 패널이 아니라 별도 관리/전시 화면으로 완성한다.

7. UI/UX 산출물
   - HUD, gauge, cue badge, result panel, compact rows, tabs, focus state, tooltip/popup frame.
   - 기능량에 맞는 compact density를 유지하고, 낚시 중 화면은 물/찌/줄/로드를 가리지 않는다.

## 산출물 의존성

```text
Master plan
-> production asset plan JSON
-> image_gen source PNG + prompt
-> postprocessed PNG/sprite sheet + metadata
-> Godot asset manifest
-> screen/context integration
-> visual snapshot
-> gameplay smoke
-> play review and polish
```

작업 순서는 항상 위 흐름을 따른다. 중간에 생성된 이미지는 원본으로 보존하고, 게임에 들어가는 파일은 후처리/메타데이터/manifest 등록까지 끝난 산출물만 사용한다.

## 마일스톤

### M0: 계획 고정

완료 조건:
- 이 문서가 전체 산출물 source of truth로 유지된다.
- `art_sources/PRODUCTION_ASSET_PLAN.json`이 화면/맥락/우선순위별 asset key를 가진다.
- 각 asset key는 prompt, source path, Godot output path, intended context를 추적한다.

### M1: 모든 주요 화면의 production raster pass

목표:
- 메인 메뉴, 월드맵, 낚시 화면, 수족관, 도감, 상점/장비 화면이 SVG/도형 첫인상에서 벗어난다.

완료 조건:
- 각 화면에 최소 1개 이상의 생성 raster 배경 또는 UI sheet가 적용된다.
- core loop 화면에서 fallback 도형이 주 시각 요소로 보이지 않는다.
- visual snapshot에서 UI 겹침, 과도한 여백, 용도 불일치가 없다.

### M2: 낚시 조작 피드백 완성

목표:
- 캐스팅, 입질, 훅셋, 파이팅, 랜딩이 각각 다른 화면 반응을 가진다.

완료 조건:
- bobber bite, hookset VFX, line tension/slack, rod/reel feedback이 phase에 연결된다.
- 실패 원인이 `line_break`, `slack_lost`, `missed_hookset`, `overdrag`로 구분되어 보인다.
- 실제 플레이 5회에서 입질 타이밍과 장력 변화가 읽힌다.

### M3: 물고기와 수심/미끼/포인트 차별화

목표:
- 포인트, 수심, 미끼, fight pattern에 따라 잡히는 물고기와 전투 감각이 달라진다.

완료 조건:
- P0 물고기 5종에 swim/thumbnail/fight metadata가 있다.
- 최소 3종은 다른 fight pattern을 가진다.
- 깊이/거리/투명도 규칙 때문에 물고기가 물자마자 선명하게 보이지 않는다.

### M4: 수족관 성장 루프

목표:
- 잡은 물고기가 전시/판매/수익/도감 진행으로 이어진다.

완료 조건:
- 수족관에 fish sprite와 prop이 자연스럽게 배치된다.
- 전시 목록은 compact row로 관리되고, 수조와 목록 사이 여백이 맞는다.
- 수익, 매력도, 세트 보너스가 낚시 동기와 연결된다.

### M5: 티어 10 진행과 폴리싱

목표:
- 낚싯대 티어 10까지 반복 플레이 가능한 성장 흐름을 만든다.

완료 조건:
- rod tier icon/UI가 1~10까지 준비된다.
- 퀘스트/보상/장비 업그레이드가 낚시 준비 맥락에서 접근 가능하다.
- 콘텐츠가 늘어도 HUD는 compact하게 유지된다.

### M6: 4배 대형 지역 확장

목표:
- 현재 core production process를 완료한 뒤, 같은 asset pipeline과 검수 게이트로 4배 큰 지역 맵과 어종을 확장한다.
- 확장 지역은 적도, 중위도, 극지방 3기후권으로 나눈다.

완료 조건:
- 각 지역은 현재 낚시터보다 약 4배 큰 playable map data를 가진다.
- 각 지역은 별도 tileset/prop atlas/object layer/collision/trigger/fishing point metadata를 가진다.
- 각 지역은 고유 1인칭 낚시 배경, 수심 프로필, 포인트별 어종, 미끼/수심/시간대 차이를 가진다.
- 각 지역 어종은 swim/turn/fight-visible/thumbnail/silhouette/metadata를 갖는다.
- 지역 이동, 해금, 도감, 수족관 전시, 경제 보상이 기존 core loop와 연결된다.
- 맵이 커져도 HUD와 관리 UI가 다시 과밀해지지 않는다.

## 대형 지역 확장 계획

현재 맵을 시제품으로 버리고 새로 크게 만드는 방식이 아니다. 현재 P0~P5에서 만든 production pipeline을 완료한 뒤, 같은 구조를 반복 적용한다.

### 공통 확장 산출물

각 지역은 아래 산출물을 반드시 가진다.

- `region_<climate>_tileset_v01`: 8x4 또는 8x8 tile atlas. terrain, water, shore, path, dock, hazard, regional detail.
- `region_<climate>_props_v01`: y-sorted prop atlas. compact prop과 collision prop을 분리.
- `region_<climate>_map_v01.json`: tile layers, object layers, collision, trigger zones, camera bounds, spawn, exits.
- `region_<climate>_preview_v01.png`: QA용 합성 preview.
- `bg_fishing_<climate>_<point>_v01`: 1인칭 포인트 배경.
- `fish_<species>_swim`, `fish_<species>_turn`, `fish_<species>_fight_visible`, `fish_<species>_thumbnail`.
- `region_<climate>_fish_catalog.json`: habitat, depth range, bait affinity, fight pattern, rarity, unlock tier, aquarium appeal.
- `region_<climate>_questline.json`: 지역 해금, 낚싯대 티어 요구, 대표 어종 목표, 보상.

### 적도 지역

목표 감각:
- 밀림 강, 맹그로브, 산호초, 열대 석호.
- 색은 선명하지만 UI와 fish visibility를 해치지 않게 배경 대비를 관리한다.

맵 구성:
- 열대 강 상류/하류, 맹그로브 수로, 얕은 산호 해변, 깊은 라군.
- 수심: 0.4m 얕은 수초 지대부터 12m 이상 라군까지.

대표 어종:
- 피라냐류: 얕은/중층, 빠른 erratic 패턴.
- 아로와나류: 수면 근처, 훅셋 타이밍 민감.
- 열대 메기류: 바닥, dive 패턴.
- 바라쿠다류: 해안/원거리, dash 패턴.
- 산호초 희귀어: 미끼/시간대 조건형.

### 중위도 지역

목표 감각:
- 강, 계곡, 큰 호수, 항구가 섞인 기본 확장 지역.
- 현재 낚시터의 production-ready 확대판 역할을 한다.

맵 구성:
- 계곡천, 큰 담수호, 갈대 습지, 항구 방파제, 야간 낚시 포인트.
- 수심: 0.5m 여울부터 10m 항구 깊은 곳까지.

대표 어종:
- 송사리/피라미류: 얕은 물, 초반 성장.
- 붕어/잉어류: 호수/강, steady 패턴.
- 메기류: 바닥, dive 패턴.
- 농어/배스류: 중상층, dash 패턴.
- 연어류 또는 송어류: 계곡/냉수, 패턴 전환형.

### 극지방 지역

목표 감각:
- 얼음 호수, 빙하 해안, 깊은 차가운 바다.
- 시야, 날씨, 얼음 구멍, 깊은 수심이 플레이 변수로 작동한다.

맵 구성:
- 얼음 낚시 구멍, 빙하 호수, 눈 덮인 강, 극지 항구, 깊은 해안.
- 수심: 1m 얼음 호수 가장자리부터 20m 이상 해안 심해까지.

대표 어종:
- 빙어류: 얕은/중층, 작은 입질.
- 송어/연어 냉수종: 중층, stamina 높음.
- 대구류: 깊은 바닥, dive/steady 혼합.
- 넙치류: 바닥, slack 유도.
- 극지 희귀 대형어: 깊은 원거리, 장기전.

### 확장 구현 순서

1. 현재 core map/screen/asset polish를 M5까지 완료한다.
2. 중위도 4배 맵을 먼저 만든다. 현재 맵과 가장 가까워 pipeline 검증 비용이 낮다.
3. 중위도 지역에서 4배 맵 로딩, camera bounds, trigger density, performance를 검증한다.
4. 적도 지역을 만든다. 색/배경 복잡도를 fish readability와 충돌하지 않게 조정한다.
5. 극지방 지역을 만든다. visibility/weather/deep water 규칙을 추가한다.
6. 각 지역별 P0 어종 5종씩 추가하고 도감/수족관/퀘스트에 연결한다.
7. 지역별 real-input play review를 최소 5회씩 수행해 조작감, 가독성, 보상 동기를 조정한다.

### 확장 검수 게이트

- 각 지역 맵은 Godot에서 실제 이동 가능해야 한다.
- 각 지역은 최소 4개 낚시 포인트와 포인트별 depth profile을 가져야 한다.
- 각 지역은 최소 5종의 고유 fish catalog entry와 sprite/thumbnail metadata를 가져야 한다.
- 각 지역은 현 core UI를 재사용하되, 지역별 정보 때문에 HUD가 커지면 실패다.
- 각 지역은 visible snapshot과 실제 입력 play review를 모두 남긴다.

## 화면 책임

### 1. 메인 메뉴

목적: 게임 진입, 이어하기, 에셋 검수 진입.

필요 산출물:
- `bg_main_menu_lake_v01`: 타이틀용 낚시터 배경 이미지.
- `ui_menu_buttons_v01`: 새게임/이어하기/에셋 보기/종료 버튼용 UI sheet.
- `logo_title_nakksigwang_v01`: 제목 또는 타이틀 락업 이미지.
- `cursor_or_focus_marker_v01`: 선택 상태 표시.

완료 기준:
- 첫 화면에서 구버전/도형 느낌이 나지 않는다.
- 버튼과 배경이 같은 아트 방향으로 보인다.
- keyboard/mouse 선택 상태가 명확하다.

### 2. 월드/낚시터 선택 맵

목적: 플레이어가 낚시 포인트를 선택하고 이동한다.

필요 산출물:
- `map_tiles_fishery_v02`: 반복 티가 적은 낚시터 tile set.
- `map_props_fishery_v02`: 나무, 바위, 갈대, 표지판, 부두, 상점, 램프 등 별도 prop atlas.
- `map_player_walk_v01`: 맵 이동 캐릭터 sprite. `char_player_cast`를 맵 캐릭터로 재사용하지 않는다.
- `map_point_markers_v01`: 강/호수/방파제 진입 포인트 표시.
- `fishery_overworld_tilemap_v04.json`: tile layer, object layer, collision, trigger zone, spawn metadata.
- `map_layered_preview_v04.png`: QA용 합성 preview.

완료 기준:
- 맵이 실제 tilemap으로 동작한다.
- prop은 tile에 구워져 있지 않고 배치 데이터로 관리된다.
- 플레이어 이동, 포인트 진입, 충돌/트리거가 동작한다.
- 반복 타일 노이즈가 현재 v01보다 줄어든다.

### 3. 1인칭 낚시 화면

목적: 캐스팅, 대기, 입질, 훅셋, 파이팅, 랜딩을 진행한다.

필요 산출물:
- `bg_fishing_river_upper_v02`: 강 상류 1인칭 배경.
- `bg_fishing_lake_v02`: 호수 1인칭 배경.
- `bg_fishing_sea_breakwater_v02`: 방파제/바다 1인칭 배경.
- `rod_parts_first_person_v02`: 손, 로드, 로드 팁, 릴 바디, 릴 핸들, 줄 고정점.
- `line_visual_parts_v01`: 낚싯줄, 줄 장력 하이라이트, slack 표시.
- `bobber_basic_idle_v01`: 대기 상태 찌.
- `bobber_basic_bite_v02`: 입질/훅셋용 찌 animation.
- `hookset_vfx_v02`: 물결, 튀는 물, 타이밍 링, 타격감 VFX.
- `fish_visibility_silhouette_v01`: 깊거나 먼 물고기 실루엣/그림자 표현.
- `fight_fish_swim_assets`: 실제 전투 가시성 조건에서 보여줄 물고기 sprite.
- `landing_result_panel_v01`: 성공/실패 결과 panel.
- `ui_fishing_hud_v02`: 좌상단 장비 HUD, 우측 compact gauges, 하단 cue badge.

상태별 적용:
- `AIMING`: rod/hand, cast power indicator, compact tackle HUD.
- `CASTING`: `char_player_cast`는 우하단 짧은 액션 컷인으로만 사용.
- `WAITING`: bobber idle/bite, 물결, 수심/미끼 정보.
- `HOOK`: hookset ring, bobber bite peak, 짧은 cue.
- `FIGHT`: rod bend, reel handle, line tension, fish distance/depth/side, fish silhouette/sprite.
- `LANDING/RESULT`: 물고기 결과, 가방/전시/판매 선택.

완료 기준:
- 낚시 화면이 side panel 중심이 아니라 물/찌/줄/로드 중심으로 보인다.
- 입질 타이밍을 즉시 읽을 수 있다.
- 릴 감기/풀기/로드 리프트가 장력과 거리 변화로 읽힌다.
- 깊이와 거리 때문에 물고기가 처음부터 선명하게 보이지 않는다.

### 4. 수족관 화면

목적: 잡은 물고기 전시, 수익, 세트 보너스, 수집 동기 제공.

필요 산출물:
- `bg_aquarium_room_v02`: 수족관 관리실 배경.
- `aquarium_tank_frame_v01`: 수조 프레임/유리/수면/바닥 레이어.
- `aquarium_water_overlay_v01`: 약한 물결/빛 overlay.
- `aquarium_plant_idle_v02`: 수초 animation.
- `aquarium_props_pack_v01`: 돌, 모래 장식, 산소기, 조개, 작은 장식물.
- `aquarium_fish_swim_set`: 전시용 물고기 sprite set.
- `aquarium_fish_turn_set`: 방향 전환 sprite set.
- `ui_aquarium_management_v01`: 전시 목록, 매력도, 수익, 세트 보너스 compact UI.

완료 기준:
- 수조와 목록 사이 여백/밀도가 맞는다.
- 물고기와 수초가 수조 안 레이어에 자연스럽게 들어간다.
- 전시/판매 선택이 보상 동기와 연결된다.

### 5. 도감/컬렉션 화면

목적: 발견 진행, 선호 수심/미끼/서식지 정보 확인.

필요 산출물:
- `bg_collection_book_v01`: 도감 배경 이미지.
- `collection_card_frame_v01`: compact fish entry card.
- `collection_unknown_silhouette_v01`: 미발견 실루엣.
- `collection_fish_thumbnail_set`: 물고기별 작은 thumbnail.
- `collection_badges_v01`: 발견, 희귀도, 서식지, 수심층 badge.

완료 기준:
- 도감이 구버전 fallback처럼 보이지 않는다.
- 발견/미발견 상태가 한눈에 구분된다.
- 정보량 대비 카드 크기가 과하지 않다.

### 6. 상점/업그레이드/장비

목적: 낚싯대 티어, 줄, 바늘, 찌, 미끼, 드래그/릴 성능 선택.

필요 산출물:
- `gear_icon_set_v02`: 미끼, 줄, 바늘, 찌, 드래그, 로드 티어, 릴, 가방.
- `rod_tier_icons_v01`: 티어 1~10 낚싯대 아이콘.
- `bait_icons_v01`: 미끼별 아이콘.
- `hook_line_float_icons_v01`: 장비별 아이콘.
- `upgrade_row_ui_v01`: compact upgrade row/panel.
- `shop_counter_bg_v01`: 상점 또는 장비 화면 배경.

완료 기준:
- 낚시대 업그레이드는 낚시 준비/장비 맥락에서 접근 가능하다.
- 장비 정보가 낚시 화면 HUD와 같은 아이콘 언어를 쓴다.
- 목록은 큰 카드가 아니라 compact row 중심이다.

### 7. 물고기/생물 산출물

목적: 낚시 포인트, 미끼, 수심, 희귀도, 전투 패턴을 시각적으로 구분한다.

P0 물고기:
- 송사리: 얕은 물, 작은 silhouette, 빠른 흔들림.
- 붕어/잉어: 강/호수 중층, 기본 전투.
- 황금잉어: 보상/희귀감, 수족관 대표.
- 메기: 바닥/잠수 패턴.
- 농어: 중상층, 방향 전환/대시.

P1 물고기:
- 참치: 바다/원거리/깊은 수심.
- 장어류: 바닥 회피/erratic.
- 희귀 변종 2~3종.

각 물고기 필요 산출물:
- `swim`: 기본 수영 loop.
- `turn`: 방향 전환.
- `fight_visible`: 전투 중 가까울 때 표시 가능한 sprite 또는 silhouette.
- `thumbnail`: 도감/결과/수족관 목록용.
- metadata: habitat, preferred_depth, bait_affinity, fight_pattern, scale.

완료 기준:
- 물고기마다 수심/거리/패턴 차이가 시각적으로 느껴진다.
- 수족관에서 같은 방향으로만 움직이는 느낌을 줄인다.

### 8. VFX/피드백 산출물

목적: 조작 타이밍과 성공/실패 원인을 감각적으로 전달한다.

필요 산출물:
- `water_ripple_small_v01`
- `water_splash_hookset_v01`
- `perfect_hook_flash_v01`
- `line_tension_warning_v01`
- `slack_warning_v01`
- `fish_dash_wake_v01`
- `fish_dive_bubble_v01`
- `landing_splash_v01`
- `reward_sparkle_v01`

완료 기준:
- primitive arc/circle 없이 주요 피드백이 raster VFX로 보인다.
- VFX가 HUD를 가리지 않고 조작 타이밍을 돕는다.

### 9. UI/UX 산출물

목적: 기능에 맞는 크기와 밀도로 실제 게임 UI를 만든다.

필요 산출물:
- compact HUD frame set.
- small gauge frame set.
- action cue badge.
- result panel.
- inventory row.
- aquarium display row.
- collection entry row/card.
- tab/navigation buttons.
- tooltip/mini popup frame.
- focus/hover/disabled state.

완료 기준:
- 낚시 중에는 필수 정보만 보인다.
- 장비/업그레이드처럼 현재 행동을 직접 바꾸는 컨트롤은 가까운 맥락에 남는다.
- 수족관/도감/상점은 별도 목적 화면으로 분리된다.
- 반복 리스트는 scan-friendly compact row를 쓴다.

### 10. 오디오/진동 대체 피드백

현재 로컬 계획의 주 대상은 이미지지만, 게임 완성 관점에서 별도 산출물로 관리한다.

필요 산출물:
- bite cue sound placeholder/final.
- reel loop sound.
- line tension warning sound.
- splash/hookset sound.
- reward/sell/display sound.

완료 기준:
- 사운드가 없어도 화면 피드백은 동작한다.
- 사운드가 추가되면 같은 phase cue와 연결된다.

## 파이프라인 산출물

### Static image_gen 경로

대상:
- 배경, tile set, prop atlas, icon sheet, UI sheet, VFX sheet.

필수 산출물:
- `art_sources/generated/<category>/<asset>.png`
- `art_sources/generated/prompts/<asset>.prompt.txt`
- `godot_fishing_aquarium/assets/.../<asset>.png`
- `<asset>.json` metadata
- `godot_fishing_aquarium/assets/PRODUCTION_ASSET_MANIFEST.json`

검수:
- magenta/alpha 처리 정상.
- cell bounds/edge touch 없음.
- Godot에서 nearest/filter off 기준으로 선명함.
- 실제 화면 snapshot에서 용도에 맞는 크기/위치.

### LTX/RunPod animation 경로

대상:
- fish swim/turn, bobber bite, character cast/walk, aquarium prop idle.

필수 산출물:
- v02/v03 workflow JSON. 원본 덮어쓰기 금지.
- raw PNG frames: `outputs/ltx/raw/<variant>/frame*.png`.
- postprocessed sprite sheet.
- metadata JSON.
- contact sheet 또는 GIF preview.
- sprite quality report.

검수:
- MP4에서 추출하지 않았음.
- 같은 frame 반복이 아님.
- 배경색/green/magenta spill 제거.
- 프레임 중심/scale이 안정적.
- Godot에서 phase/context 조건에 맞게 표시.

### Godot 통합 산출물

필수 산출물:
- `AssetDB.gd` metadata loading.
- `SpriteSheetAnimator.gd` 또는 동등 helper.
- screen/context별 draw/load routing.
- fallback drawing.
- visual snapshot smoke.
- gameplay smoke.

검수:
- asset missing 시 crash 없음.
- manifest key mismatch 없음.
- 각 화면에서 잘못된 맥락의 asset이 표시되지 않음.
- snapshot과 실제 플레이에서 동일하게 보임.

## 전체 산출물 우선순위

### P0: 전체 화면을 production raster로 닫기

목표: 모든 주요 화면에서 구버전/도형 첫인상을 제거한다.

산출물:
- 메인 메뉴 배경/버튼.
- 도감 배경/카드.
- 낚시 HUD v02.
- hookset/ripple VFX v02.
- 맵 tileset/props v02.
- 수족관 tank frame/overlay.

검수:
- visible snapshot 7장 기준으로 모든 화면이 raster asset 중심.
- 낚시 1회 루프에서 fallback 도형이 핵심 피드백으로 보이지 않음.

### P1: 물고기/전투 감각 확장

목표: fish 종류와 fight pattern 차이를 시각/조작으로 느끼게 한다.

산출물:
- P0 물고기 5종 swim/turn/thumbnail.
- dive/dash/erratic VFX.
- rod bend/line warning 개선.
- fish visibility by depth/distance.

검수:
- 같은 물고기를 잡는 느낌이 반복되지 않는다.
- 실패 원인이 tension/slack/missed/overdrag로 명확하다.

### P2: 수족관 성장/보상 완성

목표: 잡은 물고기를 전시하고 수익/세트/도감 진행이 연결된다.

산출물:
- aquarium prop pack.
- tank layout metadata.
- set bonus UI.
- display/sell result flow.
- collection thumbnail set.

검수:
- 수족관이 낚시 동기를 만든다.
- 전시 목록과 수조가 같은 정보를 중복 과잉 표시하지 않는다.

### P3: 콘텐츠 볼륨과 폴리싱

목표: 낚싯대 티어 10까지 플레이 가능한 성장 흐름.

산출물:
- rod tier icons 1~10.
- quest/reward UI.
- additional fish variants.
- additional map point dressing.
- sound pass.

검수:
- 티어 10까지 목표가 보이고 진행 속도가 조정된다.
- 콘텐츠가 늘어도 HUD가 복잡해지지 않는다.

## 구현 순서

1. 마스터 plan을 source of truth로 고정한다.
2. `art_sources/PRODUCTION_ASSET_PLAN.json`을 P0 전체 산출물 기준으로 확장한다.
3. 남은 static P0 이미지부터 image_gen으로 생성한다.
   - `bg_main_menu_lake_v01`
   - `bg_collection_book_v01`
   - `aquarium_tank_frame_v01`
   - `ui_fishing_hud_v02`
   - `map_tiles_fishery_v02`
4. static postprocess 후 Godot manifest에 등록한다.
5. Godot에서 화면별 적용 위치를 연결한다.
6. visible snapshot smoke를 다시 생성한다.
7. snapshot을 보고 scale/crop/opacity/spacing을 조정한다.
8. RunPod/LTX animated asset은 P0 화면 구성이 안정된 뒤 fish/bobber/aquarium prop 순으로 교체한다.
9. 실제 입력 플레이 5회로 조작감과 시각 피드백을 리뷰한다.
10. strict verification은 마지막 게이트로만 본다.

## 검수 게이트

### 파일 게이트

- PNG 존재.
- prompt 존재.
- metadata JSON 존재.
- manifest 등록.
- Godot load 가능.

### 화면 게이트

- main menu, map, casting, hook, fight, aquarium, collection, asset review snapshot 존재.
- 각 snapshot에서 fallback/shape가 핵심 비주얼로 보이지 않음.
- UI 텍스트/아이콘 겹침 없음.

### 플레이 게이트

- 캐스팅 가능.
- 입질 확인 가능.
- 훅셋 가능.
- 파이팅 성공/실패 가능.
- 결과에서 가방/수족관/판매 흐름 가능.
- 물고기 visibility가 수심/거리와 연결됨.

### 품질 게이트

- animation frame이 전부 같은 동작으로 보이지 않음.
- 스프라이트가 배경색 spill 없이 투명 처리됨.
- tileset 반복 노이즈가 과하지 않음.
- UI density가 기능량에 맞음.

## 이번 계획의 의미

첫 번째 산출물은 시작점일 뿐이다. 완료 목표는 `하나의 이미지 생성 성공`이 아니라, 위 산출물들이 각자 필요한 화면과 phase에 들어가고, 플레이 루프에서 자연스럽게 작동하며, 실제 플레이 리뷰로 폴리싱되는 것이다.
