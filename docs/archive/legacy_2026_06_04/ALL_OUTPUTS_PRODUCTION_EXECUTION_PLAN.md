# 모든 산출물 프로덕션 실행 계획

작성일: 2026-06-01

이 문서는 첫 번째 PNG, 첫 번째 스프라이트, 첫 번째 타일맵을 목표로 삼지 않는다. 목표는 `픽셀 스타일 1인칭 낚시 + 수족관 성장 게임`을 구성하는 모든 산출물을 같은 방식으로 계획하고, 생성하고, Godot에 적용하고, 실제 플레이에서 검수하는 것이다.

## 현재 실행 상태 2026-06-01

- 최신 A02 layer-specific tileset 진행: pass_81에서 shore transition을 free-position Sprite2D overlay가 아니라 별도 tileset을 쓰는 TileMapLayer로 옮겼다. `WorldTileMapRenderer.gd`는 레이어별 tileset path를 지원하고, runtime map은 `fishery_overworld_tilemap_v25.json`다. v24는 위치가 어긋난 전환 타일이 이물질처럼 보여 reject했다. 다음 A02 병목은 renderer 구조가 아니라 진짜 32px terrain transition sheet 생성이다.
- 최신 A02 directional overlay 진행: pass_79에서 `map_shore_transition_overlay_v01`를 image_gen으로 생성하고 `fishery_overworld_tilemap_v23.json`의 `ShoreTransitionOverlay`로 적용했다. v22는 high-alpha 코너/foam 배치가 물 위에 떠 있는 지형 덩어리처럼 보여 reject했고, v23은 10개 low-alpha shore-contact placement만 남긴다. 다음 A02 병목은 overlay accent를 더 늘리는 것이 아니라 autotile급 방향별 edge/corner terrain set을 생성하고 tile placement rule을 확장하는 일이다.
- 최신 A02 transition 진행: pass_77에서 `fishery_overworld_tilemap_v21.json`를 runtime으로 올렸다. v20은 전환 타일을 과하게 배치해 주황색 계단형 해안 band가 반복되어 reject했고, v21은 `transition_tiles` 레이어를 13개 sparse accent로 낮췄다. 다음 A02 병목은 generic diagonal transition이 아니라 방향별 shore/river corner tile 세트를 생성하고 배치 규칙을 확장하는 일이다.
- 최신 A02 base-source 진행: pass_75에서 `map_tiles_fishery_v07`를 image_gen으로 생성하고 `fishery_overworld_tilemap_v19.json`를 runtime으로 승격했다. v19는 v18의 map/collision/props/fishing points/overlay groups를 유지하면서 base water/shore tileset만 `map_tiles_fishery_generated_v07.png`로 바꾼다. broad water의 체커감은 줄었고, 다음 병목은 해안/길/수면 경계의 32px grid 노출을 줄이는 transition/corner tile coverage다.
- 최신 A02 layer 진행: pass_74에서 `map_water_large_overlay_v01`를 추가해 `fishery_overworld_tilemap_v18.json`의 `water_overlay_groups`로 배치했다. `WorldMapOverlayRenderer.gd`는 이제 작은 water/shore overlay atlas와 큰 surface overlay atlas를 함께 렌더링하며, `--tilemap-smoke`는 atlas 2개 이상을 검증한다. 이는 모든 산출물을 위한 runtime layer 구조를 강화한 것이고, 최종 맵 아트 승인은 아니다. 다음 A02 병목은 overlay 추가가 아니라 water/shore base tile source 자체의 block transition 개선이다.
- 최신 A02 layer 진행: pass_73에서 `map_water_overlay_v01`와 `WorldMapOverlayRenderer.gd`를 추가해 수면/해안 디테일을 별도 runtime overlay layer로 분리했다. runtime map은 `fishery_overworld_tilemap_v17.json`이며, broad water block transition은 아직 남아 있으므로 다음 맵 pass는 compatible water/shore large-surface variants 또는 animated shimmer layer가 맞다.
- 최신 A02 visual source 진행: pass_72에서 image_gen 기반 `map_tiles_fishery_v06`를 생성/후처리해 runtime map `fishery_overworld_tilemap_v15.json`에 연결했다. v15는 v06의 해안/부두/길 visual source를 쓰고 물 변형 타일을 낮은 빈도 패치로 섞는다. 남은 맵 병목은 큰 수면의 block transition이며, 다음은 water/shore-only atlas 또는 wave/detail overlay layer가 맞다.
- 최신 A02 진행: pass_71에서 `fishery_overworld_tilemap_v13.json`를 runtime으로 승격했다. v12는 수치상 반복을 줄였지만 물이 체커처럼 보일 위험이 있어 reject했고, v13은 승인된 generated v05 tileset과 prop atlas를 유지하면서 물은 큰 면으로 안정시키고 detail/prop layer로 변화감을 준다. QA 지표는 `reports/tilemap_water_readability_v13.md`에 남긴다.
- 최신 닫힌 작업: pass_70 `--post-catch-reward-handoff-smoke`. 포획 직후 지도 화면에서 보이는 `Tab/V/G` 보상 cue가 실제 입력으로 `수족관 이동/전시/판매`를 수행하는지 검증한다.
- 현재 목표는 여전히 A01~A13 전체 산출물 체계 완성이다. pass_70은 reward loop의 UI/입력 연결을 닫은 작은 진전이지, 전체 목표 완료가 아니다.
- 다음 병목 선택은 첫 PNG 생성이 아니라 Wave 2/3 기준으로 한다. 우선 후보는 `v12 map non-headless snapshot 눈검수`, `image_gen 기반 water/shore tileset 재생성`, `1인칭 낚시 phase별 rod/line/bobber/fish 배치 눈검수`, `visible play에서 post-catch reward 선택 검수`다.
- core loop의 화면/입력/보상 연결이 계속 안정적이어야 4배 지역 확장으로 넘어간다.

## 운영 원칙

- 산출물 하나가 생겼다고 완료가 아니다. 완료는 `asset plan -> 생성/후처리 -> Godot 적용 -> snapshot -> gameplay smoke -> play review`가 닫힌 상태다.
- 최종 화면에 보이는 에셋은 SVG나 임시 도형이 아니라 PNG, sprite sheet, tilemap, prop atlas, runtime metadata를 기본으로 한다.
- 스크립트는 창작물을 그리지 않는다. 스크립트는 후처리, 슬라이스, 정렬, 크로마키, metadata, Godot 연결, 검증만 맡는다.
- 정적 배경, UI 파츠, 아이콘, tileset, prop atlas는 `ima2gen/image_gen`을 우선 사용한다.
- 애니메이션이 필요한 물고기, 찌, VFX, 캐릭터 액션은 `RunPod/LTX raw PNG` 또는 `generate2dsprite`로 만들고, MP4 preview에서 프레임을 추출하지 않는다.
- map은 한 장짜리 배경으로 끝내지 않는다. tileset, object layer, collision, trigger, fishing point metadata를 분리한다.
- 화면 UI는 기능량에 맞게 compact하게 둔다. 낚시 중에는 물, 찌, 줄, 로드, 장력, 물고기 반응이 주인공이어야 한다.

## 전체 산출물 포트폴리오

| ID | 산출물 그룹 | 포함 산출물 | 주요 생성 경로 | Godot 적용 | 완료 증거 |
| --- | --- | --- | --- | --- | --- |
| A01 | 화면 셸/UI | 메인 메뉴, 탭, HUD, cue badge, result panel, compact row, focus/hover | ima2gen/image_gen UI sheet | 모든 화면 | 텍스트 이탈 0건, 낚시 화면 비가림, visual snapshot 통과 |
| A02 | 월드맵 | tileset, prop atlas, object layer, collision, spawn, fishing point trigger | generate2dmap + image_gen | 맵 이동 화면 | 이동/충돌/포인트 진입 가능, prop이 배경에 구워지지 않음 |
| A03 | 1인칭 낚시 배경 | 강 상류, 호수, 바다/방파제, 수면, 수심/거리 visibility layer | ima2gen/image_gen | AIMING/WAITING/HOOK/FIGHT | bobber/line/fish가 배경에 묻히지 않음 |
| A04 | 낚시 장비 | 손, rod tier 1-10, rod bend, reel body/handle, line, float, tackle icons | image_gen static + sprite postprocess | 낚시 HUD/파이팅/장비 화면 | phase별 상태 차이가 읽힘 |
| A05 | 낚시 피드백/VFX | bobber bite, hookset ring, ripple, splash, dash wake, dive bubble, slack/tension cue | RunPod/LTX 또는 generate2dsprite | WAITING/HOOK/FIGHT/LANDING | 훅셋 타이밍과 실패 원인이 즉시 이해됨 |
| A06 | 어종 세트 | swim, turn, fight-visible, thumbnail, silhouette, metadata | RunPod/LTX 또는 generate2dsprite | 전투/수족관/도감/결과 | 종별 크기, 패턴, 수심, 미끼 차이가 보임과 판정에 모두 반영됨 |
| A06B | 교배/모듈러 어종 | body shape, tint mask, pattern, tail, fin, shine/aura, gene metadata, offspring preview | image_gen mask sheet + local Comfy/generate2dsprite | 수족관/교배/도감/판매 | 완성 PNG 무한 생산이 아니라 유전형 조합으로 개체 외형이 재조립됨 |
| A07 | 캐릭터 액션 | map walk, cast cut-in, fishing stance | generate2dsprite 또는 image_gen sheet | 맵/캐스팅 화면 | cast asset은 맵 캐릭터로 오용되지 않음 |
| A08 | 수족관 | room background, tank frame, water overlay, plant/prop, display fish, reward summary | image_gen + generate2dsprite | 수족관 화면 | 전시/판매/수익/세트 보너스가 별도 화면에서 compact하게 동작 |
| A09 | 도감/컬렉션 | book/page background, row parts, locked silhouette, thumbnail, habitat/depth/bait badges | image_gen + fish assets | 도감 화면 | 발견/미발견과 전략 정보가 compact row로 읽힘 |
| A10 | 장비/성장 | rod tier 1-10 icon/state, bait/line/hook/float icons, upgrade rows, quests | image_gen icons + runtime data | 낚시 준비/장비/결과 | 티어 10까지 반복 목표와 보상이 끊기지 않음 |
| A11 | 데이터/경제 | fish catalog, point depth profile, bait affinity, fight pattern, aquarium appeal, save, telemetry | JSON/GDScript data | runtime 전체 | 화면 표시와 판정이 같은 데이터를 사용 |
| A12 | 검수 체계 | unit tests, Godot smokes, visual snapshots, contact sheets, play review, completion audit | tools/reports | reports + asset review screen | 자동 검증, 눈검수, 실제 입력 검수가 분리되어 최신화 |
| A13 | 지역 확장 | 중위도/적도/극지방 4배 맵, 지역 어종, 포인트, 퀘스트 | generate2dmap + generate2dsprite + data | 확장 월드맵/포인트/도감 | core 완료 후 같은 게이트로 지역별 최소 4포인트/5어종 |

## 산출물 카드 형식

모든 산출물은 아래 정보를 가진 카드로 관리한다. 카드가 없으면 생성하지 않는다.

```json
{
  "asset_key": "fish_catfish_swim",
  "group": "A06",
  "intended_context": ["aquarium", "fight_visible", "collection_result"],
  "source_pipeline": "generate2dsprite",
  "source_prompt_path": "art_sources/generated/prompts/fish_catfish_swim_v01.prompt.txt",
  "raw_source_path": "art_sources/generated/fish/fish_catfish_swim_v01.raw.png",
  "processed_path": "godot_fishing_aquarium/assets/sprites/fish/fish_catfish_swim_96x64_4f_v01.png",
  "metadata_path": "godot_fishing_aquarium/assets/sprites/fish/fish_catfish_swim_96x64_4f_v01.json",
  "godot_manifest": "godot_fishing_aquarium/assets/sprites/ASSET_MANIFEST.json",
  "screen_smoke": "--screen-asset-context-smoke",
  "snapshot_evidence": "reports/visual_snapshots_generated_pass_xx",
  "play_review_status": "pending"
}
```

## 실행 웨이브

### Wave 0. 전체 인벤토리 잠금

목표:
- 현재 있는 에셋, fallback 도형, SVG/임시 표현, Godot 적용 위치를 모두 분류한다.

작업:
- `art_sources/PRODUCTION_ASSET_PLAN.json`과 Godot manifest를 맞춘다.
- 각 산출물을 A01~A13 그룹 중 하나에 배정한다.
- `fallback_allowed`, `production_required`, `needs_regeneration`, `integrated`, `reviewed` 상태를 둔다.

게이트:
- 모든 주요 화면의 남은 fallback 도형이 목록화된다.
- 첫 산출물 중심 TODO가 아니라 A01~A13 중심 TODO가 된다.

### Wave 1. 화면 셸과 핵심 UI 교체

목표:
- 게임 첫인상을 프로토타입 패널에서 production UI로 바꾼다.

범위:
- A01 메인 메뉴, 상단/하단 HUD, 탭, result panel, cue badge.
- A09 도감 row, A10 장비 compact row.

게이트:
- `--ui-text-fit-smoke`
- visual snapshot에서 텍스트 박스 이탈 0건.
- 낚시 화면 HUD가 물/찌/줄을 가리지 않음.

### Wave 2. 월드맵과 포인트 환경

목표:
- 맵을 editable/playable tilemap으로 유지하면서 visual repetition을 줄인다.

범위:
- A02 fishery tileset, shore/water tiles, prop atlas, object layer, collision, fishing point trigger.
- A03 강/호수/바다 1인칭 배경과 수면 visibility layer.

게이트:
- `--tilemap-smoke`
- 맵 이동/충돌/포인트 진입 가능.
- prop과 collision이 배경에 구워져 있지 않음.

### Wave 3. 1인칭 낚시 손맛

목표:
- 낚시 화면을 장비/찌/줄/장력/물고기 피드백 중심으로 구성한다.

범위:
- A04 rod tier 1-10, rod bend, reel body/handle, float, tackle icons.
- A05 bite, hookset, ripple, splash, line slack/tension, dash/dive cues.

게이트:
- `--fishing-phase-snapshot-smoke`
- AIMING/WAITING/HOOK/FIGHT/LANDING 스냅샷에서 필요한 에셋만 보임.
- 실제 입력에서 실패 원인이 다음 행동으로 연결됨.

### Wave 4. 기본 어종 세트

목표:
- 한두 종 시연이 아니라 core loop용 어종 묶음을 완성한다.

P0 어종:
- 송사리/피라미 계열: 얕은 물, 튜토리얼.
- 붕어/잉어 계열: 강/호수, steady.
- 메기 계열: 깊은 바닥, dive.
- 농어/배스 계열: 중상층, dash.
- 희귀/야광/대형 계열: 조건형, erratic 또는 long-fight.

각 어종 산출물:
- swim sheet.
- turn sheet 또는 code-driven turn 보완.
- fight-visible sprite.
- thumbnail.
- silhouette.
- habitat/depth/bait/fight/aquarium metadata.

게이트:
- 최소 5종이 수족관/전투/도감/결과 UI에 모두 연결됨.
- 최소 3종은 파이팅 패턴 차이가 체감됨.
- 물자마자 물고기가 너무 선명하게 보이지 않음.

### Wave 5. 수족관과 컬렉션 성장

목표:
- 수족관을 낚시 보조 패널이 아니라 별도 관리/전시 화면으로 만든다.
- 교배는 수족관 성장 루프의 핵심 장기 동기로 둔다. 완성 물고기 PNG를 대량 생성하지 않고, 체형별 modular layer와 gene metadata로 개체를 만든다.

범위:
- A08 room, tank frame, water overlay, prop pack, display fish, reward summary.
- A09 collection book, silhouettes, badges, discovered row.
- A06B modular fish parts: base silhouette, body/belly/fin/tail masks, pattern overlays, tail/fin variants, shine/aura overlays.
- A11 개체 데이터: FishSpecies와 FishIndividual을 분리하고 genes, parents, generation, mutation, rarity_score, appeal을 저장한다.

게이트:
- 잡은 물고기 -> 전시/판매 -> 수익/도감/퀘스트 진행이 명확함.
- 수조와 목록 사이 여백이 맞고, 작은 기능이 큰 패널을 차지하지 않음.
- 교배 결과 개체가 저장/로드되고, 부모 gene 조합과 화면 외형이 일치함.
- 교배 UI는 부모 선택, 결과 확률/힌트, offspring preview, 전시/판매 결정을 한 맥락에서 보여주며 수조 화면을 과밀하게 만들지 않음.

### Wave 6. 티어 10과 데이터 일치

목표:
- 낚싯대 티어 10까지 반복 플레이 목표를 만든다.

범위:
- A10 rod tier 1-10, bait/line/hook/float unlock, upgrade cost/reward.
- A11 fish catalog, depth profiles, bait affinity, fight model, economy, save, telemetry.

게이트:
- 장비 화면과 실제 판정이 같은 데이터를 사용.
- 티어가 오를수록 깊은 수심, 원거리, 대형어 대응이 실제로 넓어짐.
- `--balance-sim-smoke`와 real-input telemetry가 한쪽 결과로 쏠리지 않음.

### Wave 7. 실제 입력 검수와 폴리싱

목표:
- 자동 smoke가 아니라 실제 조작 기준으로 손맛과 UI 가독성을 닫는다.

검수:
- real-input session 5회 이상.
- linked qualitative review 5개.
- score: input, readability, fight, reward, aquarium, visual.
- checklist: cast, hud, tackle, cue, pattern, result, aquarium, reward.

게이트:
- 낮은 점수와 failed checklist가 남지 않음.
- `PLAYTEST_REPORT.md`, `CHANGELOG.md`, `TODO.md`, visual review가 최신.

### Wave 8. 4배 지역 확장

목표:
- core pass를 닫은 뒤 같은 산출물 게이트로 지역을 확장한다.
- 지역 확장은 새 배경만 추가하는 일이 아니다. 지역별 fish catalog, modular gene pool, 교배 변이, 수족관 보너스까지 같이 확장한다.

지역:
- 중위도: 현재 맵의 production-ready 4배 확대판. 첫 확장 대상.
- 적도: 밀림 강, 맹그로브, 산호 라군.
- 극지방: 얼음 호수, 빙하 해안, 깊은 차가운 바다.

지역별 산출물:
- region tileset.
- region prop atlas.
- playable map JSON.
- collision/object/trigger/fishing point metadata.
- 지역 1인칭 배경.
- 지역 어종 5종 이상.
- 지역 체형/색/무늬/꼬리/지느러미 gene pool.
- 지역 교배 변이와 희귀 효과.
- 지역 quest/reward/unlock data.

게이트:
- 각 지역 최소 4개 낚시 포인트.
- 각 지역 최소 5종 고유 어종.
- 지역 정보가 늘어도 HUD와 관리 UI가 과밀해지지 않음.

## 병렬 오케스트레이션

| 트랙 | 담당 | 병렬 작업 | 합류 게이트 |
| --- | --- | --- | --- |
| Track A. Map/Environment | A02, A03, A13 | tileset/prop/background 생성, map JSON, collision/trigger | map smoke + snapshot |
| Track B. Sprite/Creature | A04, A05, A06, A07, A08 | fish, bobber, rod/reel, character, aquarium prop sheets | AssetDB load + context smoke |
| Track C. UI/UX | A01, A08, A09, A10 | HUD, compact rows, result panels, menu/collection/gear UI | text-fit smoke + visual review |
| Track D. Gameplay/Data | A06, A10, A11 | fish catalog, depth/bait table, fight pattern, tier 1-10, economy | simulation + real-input telemetry |
| Track E. QA/Integration | A12 | tests, Godot smokes, visual snapshots, playtest reports | strict verification + review debt check |

병렬 작업은 가능하지만, 어느 트랙도 파일 생성만으로 완료하지 않는다. 모든 트랙은 Godot 화면과 플레이 검수를 통과해야 합류할 수 있다.

## 다음 작업 선택 규칙

다음 작업은 "첫 번째 산출물"이 아니라 현재 가장 큰 병목을 고른다.

우선순위:
1. 화면에서 prototype/fallback 첫인상을 만드는 요소.
2. 낚시 조작 피드백을 방해하는 요소.
3. 텍스트가 UI 박스 밖으로 나가거나 공간을 과하게 쓰는 요소.
4. 데이터와 화면 표시가 따로 노는 요소.
5. core loop 완료 전에는 지역 확장을 시작하지 않는다.
6. core loop가 닫히면 중위도 4배 지역부터 확장한다.

## 완료 선언 조건

아래가 모두 만족될 때만 목표를 완료로 본다.

- A01~A12 core 산출물이 모두 production raster/sprite/tilemap/data 기반으로 연결된다.
- 주요 화면에서 fallback 도형은 debug/failure fallback으로만 남는다.
- 낚시 1회 루프가 실제 입력으로 반복 검수된다.
- 잡은 물고기가 판매, 전시, 도감, 티어 성장으로 이어진다.
- 티어 10까지 반복 목표가 존재한다.
- strict verification, visual review, real-input review가 모두 통과한다.
- A13 중위도/적도/극지방 4배 확장 계획과 asset/data 카드가 준비된다.
