# 모든 산출물 통합 로드맵

작성일: 2026-05-31

이 문서는 첫 번째 에셋, 첫 번째 화면, 첫 번째 맵을 목표로 삼지 않는다. 목표는 픽셀 스타일 1인칭 낚시 + 수족관 성장 게임을 이루는 모든 산출물을 한 묶음의 제품 계획으로 관리하는 것이다.

## 목표 정의

최종 목표는 다음 세 가지가 모두 닫힌 상태다.

1. 플레이 가능한 core loop
   - 맵 이동 -> 낚시 포인트 선택 -> 1인칭 캐스팅 -> 입질 -> 훅셋 -> 파이팅 -> 랜딩/실패 -> 가방/판매/수족관 전시.

2. 생산 가능한 에셋 체계
   - image_gen static asset, RunPod/LTX raw frame animation, 후처리 sprite sheet, metadata, Godot manifest, 화면 적용, snapshot 검수를 반복 가능한 체계로 유지.

3. 확장 가능한 콘텐츠 구조
   - 낚싯대 티어 10까지의 성장, P0/P1 어종 확장, 이후 4배 크기의 적도/중위도/극지방 지역 확장.

## 전체 산출물 트리

```text
Game Product
├─ Core Gameplay
│  ├─ map exploration
│  ├─ first-person casting
│  ├─ bite / hookset timing
│  ├─ fight model
│  ├─ depth / bait / point rules
│  ├─ landing / failure result
│  └─ aquarium / sell / collection loop
├─ Production Visuals
│  ├─ screen backgrounds
│  ├─ editable tilemaps
│  ├─ prop atlases
│  ├─ fish sprite sets
│  ├─ character / rod / reel / bobber sprites
│  ├─ VFX sheets
│  └─ UI / icon sheets
├─ Content Data
│  ├─ fish catalog
│  ├─ fishing point depth profiles
│  ├─ bait / hook / line / float rules
│  ├─ rod tier 1-10 progression
│  ├─ quests
│  ├─ aquarium rewards / set bonuses
│  └─ regional unlock data
├─ Engine Integration
│  ├─ AssetDB / metadata loading
│  ├─ SpriteSheetAnimator
│  ├─ TileMap / object layer loading
│  ├─ context-specific rendering
│  ├─ fallback drawing
│  └─ save / telemetry
├─ UX And Play Feel
│  ├─ compact fishing HUD
│  ├─ context cues
│  ├─ gauge readability
│  ├─ screen responsibility split
│  ├─ failure reason clarity
│  └─ result / reward clarity
├─ Verification
│  ├─ Python unit tests
│  ├─ Godot smoke tests
│  ├─ visual snapshots
│  ├─ asset QC reports
│  ├─ real input playtest logs
│  └─ play review reports
└─ Large Region Expansion
   ├─ equatorial 4x region
   ├─ mid-latitude 4x region
   ├─ polar 4x region
   ├─ regional fish sets
   ├─ regional first-person points
   └─ regional quest / reward progression
```

## 산출물 묶음별 완료 기준

### D1. Core Gameplay

범위:
- 맵 이동, 포인트 진입, 캐스팅, 대기, 입질, 훅셋, 파이팅, 랜딩, 실패, 보상 선택.

완료 기준:
- 실제 입력으로 5회 이상 플레이 세션이 기록된다.
- 성공과 실패가 모두 가능하고, 실패 이유가 구분된다.
- 결과가 수족관/판매/가방/도감 진행 중 하나 이상으로 연결된다.
- 자동 smoke가 아니라 real input 로그와 리뷰가 남는다.

### D2. First-Person Fishing Screen

범위:
- 강/호수/바다 배경, 손/로드/릴/줄, 찌, 물결, 수심/거리/장력, 물고기 실루엣/스프라이트, 하단 cue.

완료 기준:
- 낚시 화면의 주 시각 요소가 도형 fallback이 아니라 raster/sprite asset이다.
- HUD가 물, 찌, 줄, 로드, 물고기 반응을 가리지 않는다.
- 입질, 훅셋, 파이팅, 랜딩이 서로 다른 시각 반응을 가진다.
- 물고기는 깊이/거리 조건 때문에 처음부터 선명하게 보이지 않는다.

### D3. World Map And Fishing Points

범위:
- editable tilemap, props, collision, trigger, spawn, fishing point metadata.

완료 기준:
- tilemap JSON과 tileset PNG가 Godot에서 로드된다.
- props는 배경에 구워지지 않고 object/layer data로 관리된다.
- 포인트별 habitat, depth profile, allowed fish table이 연결된다.
- 타일 반복감과 물/육지 경계가 snapshot에서 허용 수준이다.

### D4. Aquarium Management

범위:
- 수족관 배경, tank frame, water overlay, fish display, prop display, 전시 목록, 수익, 세트 보너스.

완료 기준:
- 수족관은 낚시 화면 안의 보조 패널이 아니라 별도 화면으로 완성된다.
- fish/prop이 수조 안 레이어에 자연스럽게 배치된다.
- 전시 목록은 compact row로 보이고, 수조와 목록 사이 간격이 일정하다.
- 잡은 물고기를 전시/판매할 이유가 보상 수치와 UI로 읽힌다.

### D5. Collection / Codex

범위:
- 발견/미발견 목록, thumbnail, silhouette, 서식지, 수심, 미끼, 희귀도, 획득 기록.

완료 기준:
- collection 화면이 구버전 fallback 패널처럼 보이지 않는다.
- 카드/행 크기가 정보량에 맞고 과하게 크지 않다.
- 발견되지 않은 물고기는 silhouette로 구분된다.
- 물고기 정보가 실제 낚시 전략으로 이어진다.

### D6. Gear / Upgrade / Progression

범위:
- 낚싯대 티어 1~10, 줄, 바늘, 찌, 미끼, 드래그, 가방, 퀘스트/보상.

완료 기준:
- 낚싯대 업그레이드는 낚시 준비 맥락에서 접근 가능하다.
- 장비 아이콘과 HUD 아이콘 언어가 일관된다.
- 티어 10까지 필요한 목표, 비용, 해금 조건이 표시된다.
- upgrade row는 compact하게 보이고 큰 카드로 화면을 낭비하지 않는다.

### D7. Fish Asset And Behavior Set

범위:
- P0 fish 5종, P1 fish 확장, swim, turn, fight-visible, thumbnail, silhouette, metadata.

완료 기준:
- 각 물고기는 habitat, preferred depth, bait affinity, rarity, fight pattern, aquarium appeal을 가진다.
- 최소 5종은 수족관/도감/결과 UI에 표시된다.
- 최소 3종은 전투 패턴이 체감상 다르다.
- turn sprite 또는 코드 방향 전환 규칙으로 한 방향 반복감을 줄인다.

### D8. UI / UX System

범위:
- HUD, gauge, cue badge, result panel, compact list row, tab, button, tooltip, focus state.

완료 기준:
- 화면별 책임이 분리된다: 낚시, 수족관, 도감, 장비, 맵.
- 낚시 중에는 조작에 필요한 정보만 남는다.
- 장비/업그레이드처럼 현재 행동에 직접 영향을 주는 컨트롤은 맥락 가까이에 있다.
- 반복 리스트는 compact row를 사용한다.

### D9. Asset Production Pipeline

범위:
- image_gen, RunPod/LTX, raw PNG, postprocess, metadata, manifest, Godot import, QC.

완료 기준:
- visible art는 SVG/절차적 도형이 아니라 raster/sprite/tilemap asset이다.
- creative prompt는 prompt file로 남는다.
- MP4 preview에서 frame을 추출하지 않는다.
- source image, processed output, metadata, manifest, report가 서로 추적 가능하다.

### D10. Verification And Play Review

범위:
- unit test, Godot smoke, visual snapshot, strict verification, real input play review.

완료 기준:
- 자동 검증과 눈검수, 실제 입력 검수가 분리되어 기록된다.
- `PLAYTEST_REPORT.md`, `CHANGELOG.md`, `TODO.md`, visual review report가 최신이다.
- visual snapshot만 보고도 화면별 남은 문제가 구분된다.
- real input review가 5회 이상 쌓이고 낮은 점수/failed checklist가 해결된다.

### D11. 4x Regional Expansion

범위:
- 적도, 중위도, 극지방 대형 지역, 지역별 fish catalog, point backgrounds, quests, rewards.

완료 기준:
- core production process가 M5까지 닫힌 뒤 시작한다.
- 각 지역은 현재보다 약 4배 큰 playable map data를 가진다.
- 각 지역은 최소 4개 fishing point와 5종 고유 fish를 가진다.
- 기존 HUD와 관리 UI를 재사용하되, 지역 정보 때문에 화면이 과밀해지지 않는다.

## 실행 웨이브

### Wave 0. 계획과 기준 고정

목표:
- 첫 산출물 중심 사고를 제거하고 전체 산출물 WBS를 source of truth로 고정한다.

작업:
- 이 문서와 `docs/MASTER_PRODUCTION_DELIVERABLE_PLAN.md`를 기준 문서로 둔다.
- `art_sources/PRODUCTION_ASSET_PLAN.json`의 asset key를 전체 산출물 기준으로 확장한다.
- TODO와 handoff가 첫 산출물이 아니라 전체 산출물을 가리키게 유지한다.

### Wave 1. 현재 화면 전체를 production raster 중심으로 전환

목표:
- 메뉴, 맵, 낚시, 수족관, 도감, 에셋 검수 화면에서 구버전/도형 첫인상을 제거한다.

작업 순서:
1. 최신 snapshot 7장을 기준으로 가장 어색한 화면부터 조정한다.
2. 수족관 fish/prop/list scale을 조정한다.
3. 맵 prop/y-sort/tile 반복감을 조정한다.
4. 낚시 화면 rod/bobber/fish/VFX/HUD overlap을 조정한다.
5. 도감/장비 화면의 compact density를 맞춘다.

검수:
- visual snapshot pass가 화면별로 남는다.
- snapshot review에서 S1/S2 문제가 줄어든다.

### Wave 2. Core loop 손맛 완성

목표:
- hold-to-win이 아닌 낚시 전투를 만든다.

작업 순서:
1. 입질 cue와 hookset timing을 조정한다.
2. 릴 감기, 줄 풀림, 드래그, 로드 리프트의 효과를 눈에 보이게 만든다.
3. tension, slack, distance, stamina, depth 변화를 telemetry와 HUD에 연결한다.
4. 실제 입력 5회로 실패 이유와 조작 선택을 검토한다.

검수:
- 5회 real-input review.
- failed checklist 0.
- 실패 원인 설명이 플레이어가 다음 행동을 바꾸게 만든다.

### Wave 3. Fish/content vertical expansion

목표:
- P0 물고기 5종과 전투 패턴 차이를 완성한다.

작업 순서:
1. P0 fish 5종의 sprite/thumbnail/metadata를 정리한다.
2. point/depth/bait table과 fish catalog를 연결한다.
3. swim/turn/fight-visible 표시 규칙을 수족관과 전투 화면에 적용한다.
4. 수족관 전시 가치와 도감 정보를 연결한다.

검수:
- 물고기별 패턴 차이가 플레이 리뷰에 남는다.
- 같은 화면에서 같은 방향 반복감이 줄어든다.

### Wave 4. Progression to rod tier 10

목표:
- 짧은 반복 플레이가 티어 10까지 이어진다.

작업 순서:
1. rod tier 1~10 data와 icon/UI를 만든다.
2. 퀘스트와 보상 요구 조건을 구성한다.
3. 장비/상점/업그레이드 화면을 compact row로 정리한다.
4. 수익/전시/판매/업그레이드 경제를 튜닝한다.

검수:
- 티어 10까지 목표가 끊기지 않는다.
- 장비 선택이 낚시 결과에 영향을 준다.

### Wave 5. Full verification and production hardening

목표:
- 프로토타입이 아니라 반복 개발 가능한 작은 제품 상태로 만든다.

작업:
- strict verification.
- missing asset fallback 확인.
- performance/snapshot/playtest report 정리.
- 화면별 S0/S1/S2 문제 제거.
- next content expansion 준비.

### Wave 6. 4x region expansion

목표:
- 같은 생산 체계를 큰 지역 콘텐츠에 적용한다.

작업 순서:
1. 중위도 4x region으로 pipeline stress test.
2. 적도 region으로 색/복잡도와 fish readability 검증.
3. 극지방 region으로 visibility/weather/deep water 규칙 검증.
4. 지역별 fish/quest/reward/codex/aquarium 확장.

검수:
- 각 지역별 map, fish, point, quest, reward가 core loop와 연결된다.
- 큰 맵에서도 UI가 과밀해지지 않는다.

## 현재 다음 실행 단위

전체 목표는 위 산출물 전체지만, 다음 실행 단위는 Wave 1의 visual integration이다.

우선순위:
1. 수족관 fish/prop/list scale과 여백 조정.
2. 맵 prop/y-sort/tile 반복감 조정.
3. 1인칭 낚시 rod/bobber/fish/VFX overlap 재검수.
4. 장비/도감/업그레이드 compact UI 정리.

이 순서는 첫 산출물을 완료하기 위한 순서가 아니라, 전체 산출물 중 가장 visible한 품질 리스크를 줄이는 순서다.

## 완료 판단 원칙

각 산출물은 아래 네 조건이 모두 맞아야 완료다.

1. 파일이 있다.
2. Godot가 로드한다.
3. 올바른 화면/상태에서 자연스럽게 보인다.
4. 실제 플레이나 snapshot review에서 품질 문제가 해결됐다.

따라서 `파일 생성`, `테스트 통과`, `manifest 등록`은 중간 증거일 뿐이고, 최종 완료 증거는 화면 맥락과 플레이 리뷰다.
