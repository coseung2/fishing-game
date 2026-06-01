# 전체 산출물 프로덕션 실행 계획

작성일: 2026-05-31

이 문서는 첫 번째 이미지, 첫 번째 스프라이트, 첫 번째 타일맵을 목표로 삼지 않는다. 목표는 픽셀 스타일 1인칭 낚시 + 수족관 성장 게임을 이루는 모든 산출물을 같은 품질 게이트로 생산하고, 실제 Godot 화면에서 플레이 가능한 상태로 닫는 것이다.

최신 실행 기준은 `docs/ALL_OUTPUTS_PRODUCTION_EXECUTION_PLAN.md`다. 이 문서는 장기 누적 실행 로그와 상세 맥락을 유지하고, 새 문서는 모든 산출물 포트폴리오를 A01~A13으로 묶어 다음 작업을 고를 때 기준으로 삼는다.

## 2026-06-01 실행 계약

이번 목표는 "첫 번째 산출물 완성"이 아니라 아래 전체 산출물 포트폴리오를 완성 가능한 생산 단위로 쪼개고, 각 단위가 Godot 화면과 실제 플레이에서 검수될 때까지 닫는 것이다.

완료 판단은 개별 파일 생성이 아니라 `기획된 산출물 -> 생성/후처리 -> Godot 적용 -> 화면 검수 -> 실제 플레이 검수`가 모두 연결됐는지로 한다.

### 전 산출물 묶음

| 번호 | 산출물 묶음 | 포함 항목 | 완료 증거 |
| --- | --- | --- | --- |
| O1 | 화면 배경 | 메인 메뉴, 월드맵, 강/호수/바다 1인칭 낚시, 수족관, 도감, 장비 화면 | visible snapshot에서 `_draw()` 도형 첫인상이 사라지고 HUD 안전 영역이 확보됨 |
| O2 | playable map | tileset, prop atlas, object layer, collision, trigger, spawn, fishing point metadata | Godot에서 이동/충돌/포인트 진입이 가능하고 prop이 배경에 구워져 있지 않음 |
| O3 | 1인칭 낚시 장비 | 손, 로드, 로드 팁, 릴 바디/핸들, 줄, 찌, 드래그/장력 표시 | AIMING/WAITING/HOOK/FIGHT phase별 시각 피드백이 구분됨 |
| O4 | 낚시 VFX | bite, hookset ring, ripple, splash, line tension, slack, fish dash wake, dive bubble | 훅셋 타이밍과 실패 원인이 primitive 도형 없이 읽힘 |
| O5 | 물고기 세트 | swim, turn, fight-visible, thumbnail, silhouette, species metadata | 최소 P0 5종이 수족관/전투/도감/결과 UI에서 서로 다르게 보임 |
| O6 | 캐릭터/액션 | map walk, cast cut-in, fishing stance | `char_player_cast`는 맵 캐릭터가 아니라 캐스팅/낚시 액션 맥락에서만 보임 |
| O7 | 수족관 | room, tank frame, water overlay, plant/prop, display fish, reward UI | 전시/판매/수익/세트 보너스가 수족관 별도 화면에서 compact하게 동작함 |
| O8 | 도감/컬렉션 | book background, compact row/card, locked silhouette, thumbnail, habitat/depth/bait badges | 발견/미발견과 전략 정보가 과한 카드 없이 읽힘 |
| O9 | 장비/성장 | rod tier 1-10, bait/line/hook/float icons, upgrade rows, quests/rewards | 티어 10까지 목표가 있고 업그레이드는 낚시 준비 맥락 가까이에 있음 |
| O10 | UI/UX 시스템 | HUD, gauges, cue badge, result panel, tabs, rows, tooltip, focus/hover states | 화면별 책임이 분리되고 텍스트가 UI 박스 밖으로 나가지 않음 |
| O11 | 데이터/경제 | fish catalog, point depth profiles, bait affinity, fight pattern, aquarium appeal, save/telemetry | 화면 표시와 실제 판정이 같은 데이터를 사용함 |
| O12 | 검수/리포트 | Python tests, Godot smokes, visual snapshots, asset review, real-input play reviews | 자동 검증과 눈검수, 실제 입력 리뷰가 분리되어 최신화됨 |
| O13 | 4배 지역 확장 | 적도, 중위도, 극지방 대형 맵, 지역 어종, 지역 퀘스트, 지역 포인트 | core pass 완료 뒤 같은 게이트로 지역별 map/fish/quest가 연결됨 |

### 산출물별 공통 Definition of Done

각 산출물은 다음 6단계를 모두 통과해야 완료다.

1. asset key와 intended context가 `art_sources/PRODUCTION_ASSET_PLAN.json` 또는 대응 manifest에 정의된다.
2. source PNG/raw frame, prompt, 후처리 결과, metadata가 추적 가능하다.
3. Godot runtime 경로에 배치되고 `AssetDB` 또는 화면별 loader에서 참조된다.
4. 잘못된 화면이나 phase에서 보이지 않는다.
5. visible snapshot 또는 asset review 화면에서 scale, crop, alignment, spacing 문제가 없다.
6. 실제 플레이 흐름에서 조작/보상/정보 전달에 기여한다.

파일만 있거나 smoke만 통과한 상태는 `완료`가 아니라 `준비됨`으로 본다.

### 병렬 실행 트랙

| 트랙 | 담당 산출물 | 병렬 가능 작업 | 합류 게이트 |
| --- | --- | --- | --- |
| A. Map/Environment | O1, O2, O13 | tileset/prop/background 생성, map JSON, collision/trigger | map smoke + snapshot |
| B. Sprite/Creature | O3, O4, O5, O6, O7 | fish, bobber, rod/reel, character, aquarium prop sheets | AssetDB load + context smoke |
| C. UI/UX | O8, O9, O10 | HUD, compact rows, result panels, menu/collection/gear UI | text-fit smoke + visual review |
| D. Gameplay/Data | O5, O9, O11 | fish catalog, depth/bait table, fight pattern, tier 1-10, economy | simulation + real-input telemetry |
| E. QA/Integration | O12 | tests, Godot smokes, visual snapshots, playtest reports | strict verification + human review debt check |

병렬 작업은 가능하지만, 어떤 트랙도 `Godot 적용 + 화면 검수 + 플레이 의미` 없이 완료 처리하지 않는다.

### 현재 다음 실행 기준

다음 작업은 특정 첫 산출물을 끝내는 것이 아니라, 전체 산출물 중 현재 품질 병목을 줄이는 순서로 진행한다.

1. 낚시터 idle/포획 직후 UI의 중복 문구와 오른쪽 패널 밀도를 줄인다.
2. 최신 visual snapshot에서 수족관, 낚시 화면, 맵, 도감, 장비 화면의 S1/S2 시각 문제를 다시 목록화한다.
3. O1~O10 중 fallback 도형이 핵심 비주얼로 남은 항목을 우선 교체한다.
4. O5 물고기 세트는 현재 core coverage를 유지하되, 실제 수족관/전투에서 크기와 turn 타이밍을 검수한다.
5. O9 티어 10 진행과 O11 데이터/경제가 화면 UI와 같은 값을 쓰는지 확인한다.
6. core pass가 충분히 닫힌 뒤 O13의 중위도 4배 지역부터 확장한다.

## 최종 목표

완료 상태는 다음이 모두 충족된 상태다.

- 메인 메뉴, 월드맵, 1인칭 낚시, 수족관, 도감, 장비/업그레이드, 에셋 검수 화면이 production raster/sprite/tilemap 기반으로 보인다.
- 낚시 core loop가 실제 입력으로 5회 이상 검증된다.
- 캐스팅, 입질, 훅셋, 파이팅, 랜딩, 실패 원인이 화면과 조작으로 구분된다.
- 잡은 물고기가 가방, 판매, 수족관 전시, 도감 진행, 티어 성장으로 연결된다.
- 낚싯대 티어 10까지의 진행 목표와 보상이 존재한다.
- 현재 core production pass가 닫힌 뒤 같은 파이프라인으로 현재보다 4배 큰 적도, 중위도, 극지방 지역과 지역별 어종을 확장한다.

## 산출물 생산 원칙

- 최종 화면에 보이는 아트는 SVG나 절차적 도형이 아니라 raster PNG, sprite sheet, tilemap/prop atlas를 기본으로 한다.
- 스크립트는 창작물을 그리지 않는다. 스크립트 역할은 후처리, 슬라이스, 크로마키, 정렬, 메타데이터, manifest, Godot 연결, 검증이다.
- 이미지 생성 에셋은 `art_sources/generated/...`에 원본과 prompt를 보존한다.
- Godot runtime에는 후처리된 PNG와 metadata만 넣는다.
- LTX/RunPod 애니메이션은 MP4 preview에서 프레임을 뽑지 않고 raw PNG frame에서 sprite sheet를 만든다.
- 기존 `_draw()` 표현은 fallback/debug로 남기되 production 완료 증거로 보지 않는다.
- 각 에셋은 맞는 화면과 상태에서만 사용한다. 예를 들어 `char_player_cast`는 맵 캐릭터가 아니라 캐스팅 액션 연출이다.

## 산출물별 생성 경로

첫 번째 산출물은 목표가 아니다. 모든 산출물은 아래 경로 중 하나로 라우팅하고, 최종적으로 Godot 적용과 플레이 검수를 통과해야 완료다.

| 경로 | 사용 대상 | 만들 것 | 사용하지 않을 것 |
| --- | --- | --- | --- |
| ima2gen / image_gen 정적 이미지 | 배경, UI 파츠, 아이콘, tileset, prop atlas, fish thumbnail/silhouette, rod tier icon | 원본 PNG, prompt, 후처리 PNG, metadata, Godot manifest | SVG 대체물, 스크립트가 그린 임시 도형 |
| generate2dmap 방식 | 월드맵, 4배 지역 맵, 낚시 포인트, collision/trigger/object layer | tileset PNG, prop atlas, tilemap JSON, collision, fishing point metadata, QA preview | 배경 한 장에 props/collision을 모두 구워 넣은 flat map |
| generate2dsprite 방식 | fish swim/turn, bobber, VFX, character action, animated prop | raw sheet, transparent sheet, frame PNG, metadata, contact sheet/QC | raw single-row body animation 생성물, 맥락 없는 잡다한 atlas |
| RunPod/LTX raw frame | 움직임 품질이 필요한 fish swim/turn, bobber bite, character cast, aquarium prop | v02/v03 workflow, raw PNG frames, postprocessed sprite sheet, metadata | MP4 preview에서 추출한 프레임, RIFE/업스케일이 섞인 sprite production path |
| Godot runtime data | fish catalog, depth profile, bait affinity, rod tier 1~10, quest, economy, save | JSON/resource data, AssetDB mapping, smoke/playtest reports | 화면만 있고 판정 데이터가 따로 노는 표현 |

정적 배경/타일/아이콘/prop은 우선 ima2gen/image_gen으로 만든다. 애니메이션이 필요한 생물/찌/캐릭터 액션은 RunPod/LTX 또는 generate2dsprite 기반 시트로 만들고, 실패하면 Godot 코드 애니메이션으로 보완하되 production source는 raster sheet로 유지한다.

## 전체 산출물 매트릭스

| 그룹 | 주요 산출물 | Godot 적용 위치 | 완료 기준 |
| --- | --- | --- | --- |
| 메인 메뉴 | 배경, 타이틀, 버튼, 포커스 마커 | 시작 화면 | 첫 화면이 프로토타입 패널처럼 보이지 않고, 새게임/이어하기/에셋 보기/종료가 명확하다 |
| 월드맵 | tileset, prop atlas, object layer, collision, trigger, player walk | 맵 이동 화면 | tilemap으로 이동/충돌/포인트 진입이 가능하고, prop이 배경에 구워져 있지 않다 |
| 낚시 배경 | 강 상류, 호수, 바다/방파제, 날씨/시간 변형 | 1인칭 낚시 화면 | HUD-safe margin이 있고 bobber/line/fish visibility가 배경에 묻히지 않는다 |
| 낚시 장비 | 손, 로드, 릴, 줄, 찌, 드래그/장력 표시 | 1인칭 낚시 화면 | 캐스팅/대기/입질/파이팅 단계마다 상태가 읽힌다 |
| 낚시 VFX | bobber bite, hookset ring, ripple, splash, line slack/tension cue | WAITING/HOOK/FIGHT/LANDING | 훅셋 타이밍과 실패 원인이 즉시 이해된다 |
| 물고기 | swim, turn, fight-visible, thumbnail, silhouette, metadata | 전투, 수족관, 도감, 결과 UI | 수심/거리/미끼/포인트에 따라 보임과 잡힘이 달라지고, 종별 실루엣이 구분된다 |
| 캐릭터 | map walk, cast, idle/fishing stance | 맵, 캐스팅 컷인 | 캐스팅 에셋을 맵 캐릭터로 오용하지 않는다 |
| 수족관 | room background, tank frame, water overlay, props, display fish | 수족관 화면 | 물고기/수초가 수조 안에 자연스럽고, 전시/판매 보상이 읽힌다 |
| 도감 | book background, compact row, rarity marker, locked silhouette | 도감 화면 | 발견/미발견과 수심/미끼 전략 정보가 한눈에 들어온다 |
| 장비/성장 | rod tier 1~10 icon, bait/line/hook/float icons, upgrade row | 낚시 준비/장비 화면 | 업그레이드는 낚시 준비 맥락 가까이에 있고 compact row로 보인다 |
| UI/UX | HUD, gauge, cue badge, result panel, tab, tooltip, focus states | 모든 화면 | 기능량에 맞는 밀도이며 낚시 중 물/찌/줄을 가리지 않는다 |
| 데이터 | fish catalog, point depth profile, bait affinity, quest, reward, save | runtime data | 화면 표시와 실제 판정이 같은 데이터를 쓴다 |
| 검수 | snapshots, asset review screen, contact sheet, playtest report | reports + Godot view 4 | 자동 통과와 눈검수/실플레이 검수를 분리해 기록한다 |
| 지역 확장 | 적도/중위도/극지방 4배 맵, 지역 어종, 지역 퀘스트 | 확장 월드맵/포인트 | core pipeline 완료 후 같은 게이트로 지역별 산출물을 닫는다 |

## 실행 웨이브

### Wave 0. 기준 고정

목표:
- 현재 작업의 목표를 첫 산출물이 아니라 전체 산출물 완료로 고정한다.

작업:
- 이 문서를 실행 기준으로 사용한다.
- `docs/MASTER_PRODUCTION_DELIVERABLE_PLAN.md`는 산출물 정의, `docs/ALL_DELIVERABLES_ROADMAP.md`는 장기 로드맵, 이 문서는 실행 순서 기준으로 둔다.
- `art_sources/PRODUCTION_ASSET_PLAN.json`의 모든 asset key가 화면, 맥락, priority, source, output, prompt를 가진다.

완료 게이트:
- TODO/handoff가 첫 PNG 생성이 아니라 전체 산출물 계획을 가리킨다.

### Wave 1. 현재 화면 전체 production raster pass

목표:
- 모든 주요 화면에서 구버전 도형/패널 첫인상을 제거한다.

산출물:
- 메뉴 배경/버튼.
- 월드맵 tileset/prop atlas.
- 강/호수/바다 1인칭 낚시 배경.
- 수족관 배경/tank parts/prop.
- 도감 book background/row parts.
- 장비 compact icon row.

완료 게이트:
- `--visual-snapshot-smoke` 7장 기준으로 핵심 비주얼이 fallback 도형처럼 보이지 않는다.
- UI 겹침, 과한 여백, 잘못된 에셋 용도 사용이 S1/S2로 남지 않는다.

### Wave 2. 낚시 화면 손맛 pass

목표:
- 낚시 화면을 실제 플레이 중심으로 재구성한다.

산출물:
- bobber idle/bite sprite.
- hookset timing ring/splash/ripple.
- rod bend/line tension/line slack cue.
- reel/drag visual feedback.
- fight fish visibility sprite.

완료 게이트:
- 좌클릭 홀드/릴리즈, 좌클릭 릴 감기, 우클릭 로드 리프트, 휠 드래그가 화면 변화와 연결된다.
- 실패 원인 `line_break`, `slack_lost`, `missed_hookset`, `overdrag`가 플레이어에게 다음 행동을 알려준다.
- 실제 입력 5회에서 `input`, `readability`, `fight`, `result` 리뷰가 누적된다.

### Wave 3. P0 어종 세트 pass

목표:
- 한두 마리 시연이 아니라 기본 게임에 필요한 P0 어종 세트를 만든다.

P0 어종:
- 송사리/피라미 계열: 얕은 물, 초반 튜토리얼.
- 붕어/잉어 계열: 호수/강, steady 패턴.
- 메기 계열: 깊은 바닥, dive 패턴.
- 농어/배스 계열: 중상층, dash 패턴.
- 희귀/야광/대형 계열: 조건형, erratic 또는 long-fight 패턴.

각 어종 산출물:
- `fish_<id>_swim`: 수족관/전투 기본.
- `fish_<id>_turn`: 방향 전환 또는 코드 방향 전환 보완.
- `fish_<id>_thumbnail`: 도감/결과/수족관 row.
- `fish_<id>_silhouette`: 미발견/깊은 수심/먼 거리.
- metadata: habitat, depth range, bait affinity, rarity, fight pattern, stamina, aquarium appeal.

완료 게이트:
- 최소 5종이 수족관/도감/결과 UI에 표시된다.
- 최소 3종은 파이팅 패턴이 다르게 느껴진다.
- 깊이/거리/투명도 규칙으로 물자마자 물고기가 너무 선명하게 보이지 않는다.

### Wave 4. 수족관 성장 pass

목표:
- 수족관을 낚시 화면의 보조 패널이 아니라 별도 전시/성장 화면으로 완성한다.

산출물:
- tank frame/water overlay/bubble layer.
- aquarium prop pack.
- fish display placement rules.
- compact display list.
- income/appeal/set bonus/result reward UI.

완료 게이트:
- 잡은 물고기 -> 전시/판매 선택 -> 수익/도감/퀘스트 진행이 명확하다.
- 수조와 목록 사이 여백과 크기가 맞고, 기능에 비해 UI가 커 보이지 않는다.

### Wave 5. 티어 10 진행 pass

목표:
- 낚싯대 티어 10까지 반복 플레이할 이유를 만든다.

산출물:
- rod tier 1~10 icon/state.
- tier unlock quest data.
- bait/line/hook/float progression.
- upgrade cost/reward balance.
- compact upgrade row.

완료 게이트:
- 다음 티어 목표가 항상 보인다.
- 장비 업그레이드가 낚시 준비 맥락에서 바로 가능하다.
- 티어가 오를수록 수심/원거리/대형어 대응이 실제로 넓어진다.

### Wave 6. UX density polish pass

목표:
- 기능이 늘어도 화면이 다시 어지럽거나 과하게 넓어지지 않게 한다.

화면 책임:
- 메인 메뉴: 진입.
- 월드맵: 이동과 포인트 선택.
- 낚시 화면: 조작과 피드백.
- 수족관: 전시/수익/보관.
- 도감: 발견/전략 정보.
- 장비: 현재 낚시에 영향을 주는 준비와 업그레이드.
- 에셋 검수: production UI가 아니라 검수 도구.

완료 게이트:
- 낚시 화면에는 낚시 조작에 필요한 HUD만 남는다.
- 반복 리스트는 compact row다.
- 장비/업그레이드처럼 현재 행동에 직접 영향을 주는 컨트롤은 멀리 분리하지 않는다.

### Wave 7. 실제 입력 검수와 밸런스 pass

목표:
- 자동 smoke가 아니라 사람이 실제 조작했을 때 손맛과 실패 원인이 납득되는지 확인한다.

검수:
- real-input session 5회.
- linked qualitative review 5개.
- score: input, readability, fight, reward, aquarium, visual.
- checklist: cast, hud, tackle, cue, pattern, result, aquarium, reward.

완료 게이트:
- 낮은 점수와 failed checklist가 남지 않는다.
- `PLAYTEST_REPORT.md`, `CHANGELOG.md`, `TODO.md`, visual review가 최신이다.

### Wave 8. 4배 지역 확장 pass

목표:
- core production process를 완료한 뒤, 같은 산출물 게이트로 적도/중위도/극지방 지역을 확장한다.

지역 공통 산출물:
- `region_<climate>_tileset_v01`
- `region_<climate>_props_v01`
- `region_<climate>_map_v01.json`
- `region_<climate>_preview_v01.png`
- `bg_fishing_<climate>_<point>_v01`
- `region_<climate>_fish_catalog.json`
- 지역별 fish swim/turn/thumbnail/silhouette.
- 지역별 questline/reward/unlock data.

지역별 목표:
- 중위도: 현재 맵의 production-ready 4배 확대판. 먼저 만든다.
- 적도: 밀림 강, 맹그로브, 산호 라군. 색이 화려해도 fish readability를 해치지 않게 한다.
- 극지방: 얼음 호수, 빙하 해안, 깊은 차가운 바다. 시야/날씨/깊은 수심을 변수로 쓴다.

완료 게이트:
- 각 지역은 최소 4개 낚시 포인트와 5종 고유 어종을 가진다.
- 각 지역은 현재보다 약 4배 큰 playable map data를 가진다.
- HUD와 관리 UI는 지역 정보가 늘어도 과밀해지지 않는다.

## 병렬 작업 오케스트레이션

서브에이전트나 병렬 작업을 쓸 때는 산출물을 다음 트랙으로 나눈다.

### Track A. Map/Environment

담당:
- tileset, prop atlas, object layer, collision, fishing point trigger, 4배 지역 맵.

출력:
- source PNG/prompt.
- processed tileset/prop atlas.
- map JSON.
- QA preview.
- Godot tilemap smoke.

### Track B. Sprite/Fish/Character

담당:
- fish swim/turn/thumbnail/silhouette.
- map player walk.
- character cast/fishing stance.
- bobber/reel/rod parts.

출력:
- raw generated sheet.
- processed transparent sprite sheet.
- metadata JSON.
- AssetDB manifest entry.
- context smoke.

### Track C. UI/UX

담당:
- HUD, gauge, cue, compact rows, result panels, menu, 도감/수족관/장비 UI.

출력:
- UI sheet.
- layout rules.
- screen responsibility checklist.
- visual snapshot review.

### Track D. Gameplay/Data

담당:
- fish catalog, depth profile, bait affinity, fight pattern, rod tier 1~10, quest/reward.

출력:
- data JSON/GDScript constants.
- telemetry fields.
- balance simulation.
- real-input review prompt.

### Track E. QA/Integration

담당:
- Python tests, Godot smoke, visual snapshots, asset review, playtest reports.

출력:
- test report.
- snapshot folder.
- visual review.
- PLAYTEST_REPORT update.
- next TODO.

병렬 규칙:
- Track A/B/C는 이미지 생성과 후처리를 병렬 진행할 수 있다.
- Track D는 에셋 이름과 화면 맥락을 먼저 고정한 뒤 병렬 가능하다.
- Track E는 각 wave 끝에서 반드시 합류한다.
- 어떤 트랙도 “파일 생성 완료”만으로 done 처리하지 않는다. Godot 적용과 검수까지 끝나야 done이다.

## 2026-06-01 모든 산출물 실행 계획

이 절은 "첫 번째 산출물"을 다음 목표로 잡지 않기 위한 최신 실행 기준이다. 다음 작업은 특정 PNG나 첫 스프라이트 하나를 끝내는 것이 아니라, 아래 전체 산출물 묶음이 각각 같은 파이프라인과 검수 게이트를 통과하도록 진행한다.

### 산출물 운영 단위

| 운영 단위 | 목표 산출물 | 생성 경로 | Godot 적용 위치 | 완료 게이트 |
| --- | --- | --- | --- | --- |
| P1. 화면 셸 | 메인 메뉴, 상단/하단 HUD, 탭, 결과 패널, compact row, focus/hover 상태 | ima2gen/image_gen UI sheet | 모든 화면의 chrome/layout | 텍스트 fit, UI 박스 이탈 0건, 낚시 화면 비가림 |
| P2. 월드맵 | fishery tileset, prop atlas, object layer, collision, point trigger, map player walk | generate2dmap + image_gen | 맵 이동 화면 | tile/object/collision 분리, 포인트 진입 가능, 반복 타일 S2 이하 |
| P3. 1인칭 포인트 | 강/호수/바다 배경, 물 표면, 원거리/수심 visibility layer | ima2gen/image_gen background | AIMING/WAITING/HOOK/FIGHT | 찌/줄/물고기 가독성, HUD safe area 확보 |
| P4. 낚시 장비 | 손, rod tier 1-10, rod bend, reel body/handle, line, float, tackle icons | image_gen static + sprite postprocess | 낚시 HUD/장비/파이팅 | phase별 상태 차이, 장비 업그레이드 맥락 유지 |
| P5. 낚시 피드백 | bobber bite, hookset ring, ripple, splash, dash wake, dive bubble, slack/tension cue | RunPod/LTX raw 또는 generate2dsprite | WAITING/HOOK/FIGHT/LANDING | 훅셋 타이밍과 실패 원인이 즉시 읽힘 |
| P6. 어종 세트 | swim, turn, fight-visible, thumbnail, silhouette, species metadata | RunPod/LTX raw 또는 generate2dsprite | 수족관/도감/전투/결과 | 종별 크기/패턴/수심/미끼 차이가 보이고 판정과 일치 |
| P7. 수족관 | room, tank frame, water overlay, plant/prop, fish display, compact management row | image_gen + generate2dsprite | 수족관 화면 | 전시/판매/수익/세트 보너스가 별도 화면에서 동작 |
| P8. 도감 | book/page parts, locked silhouette, discovered row, habitat/depth/bait badges | ima2gen/image_gen + existing fish assets | 도감 화면 | 미발견/발견 정보가 compact row로 읽힘 |
| P9. 성장/퀘스트 | rod tier 1-10 data, upgrade cost, bait/line/hook/float unlock, quest/reward | runtime data + UI icons | 낚시 준비/장비/결과 | 티어 10까지 반복 목표와 보상이 끊기지 않음 |
| P10. 데이터/저장/텔레메트리 | fish catalog, point depth profile, bait affinity, fight model, aquarium appeal, save, logs | JSON/GDScript data | runtime 전체 | 화면 값과 판정 값이 같은 데이터에서 나옴 |
| P11. 검수 체계 | unit tests, Godot smokes, visual snapshots, contact sheets, play review, completion audit | tools/reports | reports + asset review screen | 자동/눈검수/실제입력 검수가 분리되어 최신화 |
| P12. 4배 지역 확장 | 중위도, 적도, 극지방 4배 맵, 지역 어종, 지역 포인트, 지역 퀘스트 | generate2dmap + generate2dsprite + data | 확장 월드맵/포인트/도감/수족관 | core 완료 뒤 같은 게이트로 지역별 최소 4포인트/5어종 |

### 현재 병목 기준 우선순위

P0 fish coverage 자체는 이미 핵심 어종 swim/turn coverage가 닫힌 상태로 본다. 다음 우선순위는 새 첫 에셋을 더 뽑는 일이 아니라, 전체 산출물의 약한 고리를 순서대로 줄이는 것이다.

1. P1/P2: 맵 화면 상단 탭/타이틀 밀도와 지도 타일 반복감을 줄인다.
2. P3/P4/P5: 1인칭 낚시에서 rod/line/bobber/fight fish가 실제 조작 피드백으로 읽히는지 phase별 snapshot으로 다시 확인한다.
3. P7/P8: 수족관/도감이 별도 목적 화면으로 보이면서 compact density를 유지하는지 검수한다.
4. P9/P10: 티어 10, 수심, 미끼, 어종 선호, 수족관 보상이 같은 runtime data로 연결되는지 확인한다.
5. P11: full verification PASS와 별개로 visual/manual review debt를 분리해 최신화한다.
6. P12: core pass가 `실제입력 5회 + visual review S1/S2 해소`까지 닫힌 뒤 중위도 4배 지역부터 시작한다.

### 병렬 작업 계약

- Map/Environment 트랙은 P2/P3/P12를 맡고, 타일맵/배경/포인트 데이터를 만든다.
- Sprite/Creature 트랙은 P4/P5/P6/P7을 맡고, raw sheet, 후처리 sheet, metadata, AssetDB entry를 만든다.
- UI/UX 트랙은 P1/P7/P8/P9를 맡고, 화면 책임과 compact density를 지킨다.
- Gameplay/Data 트랙은 P6/P9/P10을 맡고, fish/depth/bait/fight/economy를 같은 데이터로 묶는다.
- QA/Integration 트랙은 P11을 맡고, 모든 트랙의 Godot 적용과 검수 증거를 수집한다.

각 트랙은 병렬 진행할 수 있지만, 합류 게이트는 항상 `asset plan -> 생성/후처리 -> Godot 적용 -> snapshot -> gameplay smoke -> play review` 순서다. 중간 산출물만 존재하는 상태는 `준비됨`이고, 완료가 아니다.

### 다음 실행 순서

바로 이어서 할 일은 다음 순서다.

1. 최신 visual snapshot 기준으로 상단 navigation/title/status 밀도를 줄여 맵과 낚시 공간을 더 크게 만든다.
2. 지도 타일 반복감과 shore/water 경계 품질을 눈검수하고, 필요하면 image_gen 기반 tileset 재생성 계획으로 넘긴다.
3. 1인칭 낚시 phase별 고정 snapshot을 다시 뽑아 rod/line/bobber/fish visibility가 조작 피드백으로 읽히는지 평가한다.
4. 수족관/도감/장비 화면의 compact row와 간격을 다시 검수해 텍스트 UI 박스 이탈을 잡는다.
5. 실제 입력 5회 검수로 손맛, cue, 실패 원인, 보상 동기를 조정한다.
6. core pass가 닫히면 중위도 4배 지역을 첫 확장 대상으로 만들고, 그 다음 적도와 극지방으로 같은 파이프라인을 반복한다.

## 완료 선언 조건

이 계획은 다음이 모두 만족될 때 완료로 본다.

- 모든 주요 화면이 production raster/sprite/tilemap 기반이다.
- P0 어종 세트가 수족관/도감/전투/결과 UI에 연결된다.
- 낚싯대 티어 10까지의 진행과 보상이 동작한다.
- real-input 5회와 qualitative review 5개가 통과한다.
- strict verification과 visual review가 모두 통과한다.
- 중위도, 적도, 극지방 4배 확장 계획이 asset plan과 data plan에 반영되고, core pipeline 완료 후 바로 실행 가능한 상태다.
