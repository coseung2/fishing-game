# PLAYTEST REPORT

## Build 2026-06-01 Layer-Specific Shore Tiles Pass

- What changed: `WorldTileMapRenderer.gd`가 레이어별 tileset path를 지원하게 됐다. `map_shore_transition_tiles_v01`를 32px TileMapLayer용 atlas로 만들고, runtime map을 `fishery_overworld_tilemap_v25.json`로 올렸다. v24는 일부 placement가 풀/물 위 이물질처럼 보여 reject했고, v25는 실제 shore-contact edge 5개만 남겼다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_81`
- Tested scenarios: `tests/test_tilemap_assets.py`, Godot headless scene load, `--tilemap-smoke`, visual snapshot smoke, full `python -m pytest tests -q`, and `python tools/run_verification.py`.
- Observed problems: 구조적으로는 큰 진전이다. shore transition이 이제 Sprite2D 임의 배치가 아니라 TileMapLayer 데이터로 들어간다. 다만 atlas 자체는 아직 자유형 overlay 원본에서 줄인 것이어서, 다음에는 진짜 32px terrain transition sheet를 생성해야 한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Directional Shore Overlay Pass

- What changed: `map_shore_transition_overlay_v01`를 image_gen으로 만들고, spill cleanup 후 `ShoreTransitionOverlay`로 runtime에 붙였다. v22는 고alpha 코너/foam placement가 물 위에 떠 있는 지형 덩어리처럼 보여 reject했고, v23은 10개 low-alpha shore-contact placement만 남겼다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_79`
- Tested scenarios: `tests/test_tilemap_assets.py`, Godot headless scene load, `--tilemap-smoke`, visual snapshot smoke, full `python -m pytest tests -q`, and `python tools/run_verification.py`.
- Observed problems: v23은 v22보다 안전하고 v20의 반복 패턴도 피한다. 하지만 overlay 방식은 accent로만 적합하며, 진짜 프로덕션 맵 품질은 다음 pass에서 autotile급 edge/corner terrain set으로 가야 한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Sparse Shore Transition Pass

- What changed: `fishery_overworld_tilemap_v21.json`를 runtime으로 올렸다. v20은 transition tile을 너무 많이 깔아 주황색 계단형 shore band가 반복되어 reject했고, v21은 같은 `transition_tiles` 구조를 유지하되 13개 sparse accent만 사용한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_77`
- Tested scenarios: `tests/test_tilemap_assets.py`, Godot headless scene load, `--tilemap-smoke`, visual snapshot smoke, full `python -m pytest tests -q`, and `python tools/run_verification.py`.
- Observed problems: v21은 v20의 반복적인 주황 계단 패턴을 제거했다. 다만 현재 전환 타일이 방향별 세트가 아니라 한 방향 대각/범용 타일뿐이라, 다음 A02 pass는 directional shore/river corner tile 생성을 목표로 해야 한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Water/Shore Base Tileset Pass

- What changed: `map_tiles_fishery_v07`를 image_gen으로 새로 만들고 `map_tiles_fishery_generated_v07.png`로 후처리했다. runtime map은 `fishery_overworld_tilemap_v19.json`이며, v18의 map cells/collision/props/fishing points/overlay groups는 그대로 두고 base tileset만 교체했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_75`
- Tested scenarios: `tests/test_tilemap_assets.py`, Godot headless scene load, `--tilemap-smoke`, visual snapshot smoke, full `python -m pytest tests -q`, and `python tools/run_verification.py`.
- Observed problems: 넓은 수면은 v18보다 하나의 면으로 읽히고 체커감이 줄었다. 남은 문제는 일부 해안/길/물 경계가 32px 타일 단위로 보이는 것이며, 다음 A02 pass는 transition/corner tile과 배치 규칙을 늘리는 쪽이 맞다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Large Water Overlay Pass

- What changed: `map_water_large_overlay_v01`를 추가하고 runtime map을 `fishery_overworld_tilemap_v18.json`로 올렸다. `WorldMapOverlayRenderer.gd`는 이제 `water_overlays`와 `water_overlay_groups`를 함께 읽어서 작은 ripple/shore overlay와 큰 surface overlay를 별도 atlas로 표시한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_74`
- Tested scenarios: `tests/test_tilemap_assets.py`, Godot headless scene load, `--tilemap-smoke`, visual snapshot smoke, full `python -m pytest tests -q`, and `python tools/run_verification.py`.
- Observed problems: 구조는 통과했고 overlay가 과하게 튀지는 않는다. 다만 넓은 물의 block transition은 아직 base tile source 문제로 남아 있어 다음 A02 작업은 water/shore tile 자체를 다시 설계해야 한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Water Overlay Layer Pass

- What changed: 수면/해안 전용 overlay atlas `map_water_overlay_v01`를 만들고, `WorldMapOverlayRenderer.gd`를 통해 월드맵 위에 별도 레이어로 배치했다. v16에서 보라색 magenta fringe가 보인 ripple/ring placement는 제거하고, v17은 foam/shore/reed/dock shadow 중심 58개 overlay를 사용한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_73`
- Tested scenarios: `tests/test_tilemap_assets.py`, `--tilemap-smoke`, visual snapshot smoke.
- Observed problems: overlay layer는 props처럼 별도 runtime object로 들어가고, first-person fishing에서는 숨는다. 보라 fringe는 줄었지만 넓은 물 block transition은 여전히 base tile 문제로 남아 있다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 ImageGen Tilemap Visual Source Pass

- What changed: `map_tiles_fishery_v06`를 image_gen으로 새로 만들고, `map_tiles_fishery_generated_v06.png`로 후처리한 뒤 runtime map `fishery_overworld_tilemap_v15.json`에 연결했다. v15는 v06의 해안/부두/길 타일을 쓰고, 물 변형 타일은 낮은 빈도의 큰 패치로 섞는다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_72`
- Tested scenarios: `tests/test_tilemap_assets.py`, `--tilemap-smoke`, visual snapshot smoke.
- Observed problems: pass_72 snapshot에서 v06 타일셋은 v05보다 해안/부두/길이 더 자연스럽다. 물은 이전보다 덜 단조롭지만 큰 수면에서는 block transition이 아직 보여서, 다음 맵 pass는 water/shore-only atlas 또는 wave/detail overlay가 맞다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Overworld Tilemap Repetition Polish Pass

- What changed: 월드맵 runtime을 `fishery_overworld_tilemap_v13.json`로 전환했다. v12 스냅샷에서 물이 체커처럼 읽혀 reject했고, v13은 승인된 generated v05 raster tileset은 유지하되 물을 큰 면으로 안정시키고 foam/detail/prop layer로 변화감을 준다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --tilemap-smoke`
- Tested scenarios: `tests/test_tilemap_assets.py`, `--tilemap-smoke`.
- Observed problems: QA 지표상 water transition ratio는 0.024→0.000으로 낮아졌고, grass max horizontal run은 27→15로 줄었다. detail tile은 89→128, prop placement는 25→31로 늘었다. 다음 확인은 non-headless map snapshot에서 물이 너무 단조롭지 않은지와 해안/foam 배치가 자연스러운지 보는 일이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Post-Catch Reward Input Handoff Pass

- What changed: `Tab/V/G` 보상 badge가 단순 안내로 끝나지 않도록 실제 입력 smoke를 추가했다. 포획 직후 지도 화면에서 `V`는 첫 가방 물고기를 바로 전시하고, `G`는 가방을 판매하며, `Tab`은 수족관 화면으로 이동한다. 판매 완료 시 `status_text`도 `가방 판매 완료`로 갱신된다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --post-catch-reward-handoff-smoke`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, Godot headless load, `--post-catch-reward-handoff-smoke`, and `--vertical-slice-smoke`.
- Observed problems: headless handoff는 통과했다. 아직 visible play에서 포획 직후 배지를 보고 실제로 Tab/V/G 행동을 고르는 흐름의 눈검수는 남아 있다.
- Gameplay feel score: input responsiveness 4/5, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation 4/5, visual polish n/a.

## Build 2026-06-01 Post-Catch Reward Handoff Pass

- What changed: 포획 직후 지도 화면의 보상 badge를 한 줄 문구에서 `보상 선택` 헤더와 `Tab 수족관`, `V 전시`, `G 판매` 액션 chip 3개로 바꿨다. 보상 행동을 수족관 화면으로 들어가기 전에 낚시터 흐름 안에서 바로 읽게 하는 목적이다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_69`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--vertical-slice-smoke`, `--screen-asset-context-smoke`, `--ui-text-fit-smoke`, `--visual-snapshot-smoke`, and `python tools/run_verification.py`.
- Observed problems: snapshot `reports/visual_snapshots_generated_pass_69/04_reward_cue_map.png`에서 중앙 하단 badge가 bottom HUD 위에 남고, 세 action chip이 한 badge 안에 들어간다. 다음 확인은 실제 visible play에서 포획 직후 플레이어가 Tab/V/G 중 하나를 바로 누르는지다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation 4/5, visual polish 4/5.

## Build 2026-06-01 Controlled Hold And Dash Line-Out Pass

- What changed: 릴을 놓고 방향/수심 대응이 맞을 때 장력을 흡수하는 controlled-hold relief를 추가했다. 대신 dash 어종은 시작 거리가 더 멀고, 줄이 한계권에 오래 머물면 `line_out_over_time`이 누적되어 overdrag 실패로 이어지게 했다. 타격 성공 보상도 낮춰 F/Space 반복이 전투를 단독으로 끝내지 않게 했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --agent-input-batch --reset-telemetry --telemetry-path=../reports/agent_input_pass_68_dash_distance_final_sessions.jsonl`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--risk-cue-telemetry-smoke`, `--balance-sim-smoke`, `--agent-input-batch`, `--vertical-slice-smoke`, telemetry analysis to `reports/agent_input_pass_68_dash_distance_final_summary.md`, and `python tools/run_verification.py`.
- Observed problems: target은 PASS다. 6 sessions, catch rate 66.7%, avg fight 21.23s, avg max tension 94.8, avg danger time 1.39s, avg risk-cue time 3.20s. dash는 3마리 중 1마리만 성공해 도주형 실패 가능성이 살아났다. 다음 이슈는 반복 보상 cue `aquarium_or_sell`가 실제 화면에서 충분히 보이는지 확인하는 일이다.
- Gameplay feel score: input responsiveness 4/5, fishing readability 4/5, fight tension 4/5, reward clarity 4/5, aquarium motivation n/a, visual polish n/a.

## Build 2026-06-01 Risk Cue De-noising Pass

- What changed: 장력 위험 시간이 길어도 HUD가 계속 같은 강도로 소리치지 않도록, `risk_cue_time`을 행동 가능한 cue 중심으로 재정의했다. 초반/고위험 장력은 `위험`으로 남기고, 오래 지속되는 낮은 red-zone은 `장력 유지` / `버티기` 문구로 낮춰 표시한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --agent-input-batch --reset-telemetry --telemetry-path=../reports/agent_input_pass_67_risk_cue_sessions.jsonl`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--risk-cue-telemetry-smoke`, `--balance-sim-smoke`, `--agent-input-batch`, `--vertical-slice-smoke`, telemetry analysis to `reports/agent_input_pass_67_risk_cue_summary.md`, and `python tools/run_verification.py`.
- Observed problems: target은 PASS다. 6 sessions, catch rate 66.7%, avg max tension 99.6, avg risk-cue time 3.44s. pass_66의 8.56s보다 cue 소음은 크게 줄었다. 다만 avg danger time은 7.52s라 장력 자체가 오래 높은 문제는 남아 있다.
- Gameplay feel score: input responsiveness 4/5, fishing readability 4/5, fight tension 3/5, reward clarity 4/5, aquarium motivation n/a, visual polish n/a.

## Build 2026-06-01 Dash Burst Readability Pass

- What changed: pass_65 이후 너무 쉬워진 중간 튜닝을 되돌리고, dash에만 짧은 burst window, 낮아진 지속 pull, 방향 대응 relief, 낮은 드래그 line-out pressure를 조합했다. 의도는 dash를 즉사성 장력 피크가 아니라 짧게 읽고 대응하는 압박으로 만드는 것이다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --agent-input-batch --reset-telemetry --telemetry-path=../reports/agent_input_pass_66_dash_lineout_sessions.jsonl`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--balance-sim-smoke`, `--agent-input-batch`, `--vertical-slice-smoke`, `python tools/run_verification.py`, and telemetry analysis to `reports/agent_input_pass_66_dash_lineout_summary.md`.
- Observed problems: target은 다시 PASS다. 6 sessions, catch rate 66.7%, avg max tension 100.5, dash catch rate 33.3%. 은어는 line_break, 대물 농어는 overdrag로 실패해 dash의 실패 가능성은 남았다. 다만 danger/risk cue 시간이 길어 HUD 경고가 행동 안내가 아니라 배경 소음처럼 느껴질 수 있다.
- Gameplay feel score: input responsiveness 4/5, fishing readability 4/5, fight tension 3/5, reward clarity 4/5, aquarium motivation n/a, visual polish n/a.

## Build 2026-06-01 Agent Input Dash/Overdrag Fairness Pass

- What changed: dash 계열 전투에서 줄풀림이 capacity에 닿는 즉시 `overdrag`로 실패하지 않고 `line_out_over_time`이 짧게 누적되어야 실패하도록 바꿨다. 또 드래그가 높고 A/D 로드 방향 대응이 맞으면 릴을 감지 않아도 줄풀림이 조금 회복되게 했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --agent-input-batch --reset-telemetry --telemetry-path=../reports/agent_input_pass_65_dash_tuned_sessions.jsonl`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--balance-sim-smoke`, `--agent-input-batch`, and telemetry analysis to `reports/agent_input_pass_65_dash_tuned_summary.md`.
- Observed problems: agent-controlled real-input target은 PASS다. 반복 overdrag는 2건에서 1건으로 줄었고 catch rate는 66.7%로 유지됐다. 대신 은어 dash에서 line_break 1건이 생겨, 다음 pass는 dash 장력 피크가 읽을 수 있는 짧은 burst인지 또는 지속 처벌처럼 느껴지는지 조정해야 한다.
- Gameplay feel score: input responsiveness 4/5, fishing readability 4/5, fight tension 3/5, reward clarity 4/5, aquarium motivation n/a, visual polish n/a.

## Build 2026-06-01 Fishing Phase Snapshot Pass

- What changed: `--fishing-phase-snapshot-smoke`를 추가해 AIMING, WAITING, HOOK, FIGHT near, FIGHT deep/far, LANDING 상태를 고정 snapshot으로 검수한다. 각 phase의 sprite visibility와 cue를 검증하고, 깊고 먼 물고기가 가까운 물고기보다 흐리고 작게 보이는지 확인한다. 비전투 tackle HUD는 조작 설명 반복과 아이콘 겹침을 줄였다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --fishing-phase-snapshot-smoke --snapshot-dir=../reports/fishing_phase_snapshots_pass_64`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, `--fishing-phase-snapshot-smoke`, `--ui-cue-smoke`, `--vertical-slice-smoke`, and non-headless fishing phase snapshots.
- Observed problems: HOOK HUD는 훨씬 작고 텍스트/아이콘 겹침이 사라졌다. FIGHT near/deep 차이는 읽히지만, 실제 입력에서는 장력 위험/도주 타이밍이 얼마나 자주 뜨는지와 중앙 물고기 크기 감각을 추가 검수해야 한다.
- Gameplay feel score: input responsiveness n/a, fishing readability 4/5, fight tension 4/5, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Top UI And Tilemap Variation Pass

- What changed: 비낚시 화면의 상단 title/status/tabs를 compact top bar로 줄였다. 맵은 `fishery_overworld_tilemap_v11.json`을 사용해 v05 생성 tileset은 유지하되 grass/detail variation만 약하게 추가한다. v10의 강한 water variation은 체커/밴드처럼 보여 rejected history로 남겼다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_63`
- Tested scenarios: `tests/test_tilemap_assets.py`, `tests/test_gameplay_asset_context.py`, `--tilemap-smoke`, `--vertical-slice-smoke`, `--ui-text-fit-smoke`, and visual snapshot pass_63.
- Observed problems: 상단 UI는 훨씬 낮아져 맵 공간을 덜 먹는다. v11은 v10보다 안전하지만 물/잔디 반복감 자체는 아직 완전한 production map art는 아니다. 다음 단계는 image_gen 기반 water/shore tileset 재생성 또는 1인칭 phase별 rod/line/bobber/fish visibility 검수다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Fishery Two-Line Mini HUD Pass

- What changed: 낚시터 idle 하단 HUD를 HBox 라벨 행이 아니라 직접 그리는 2줄 mini HUD bar로 교체했다. action, bait/bag, rod/tackle, goal/reward cell을 분리하고 각 cell 안에서 텍스트를 fit 처리한다. 생성 HUD frame과 장비 아이콘을 사용해 지도 화면 오른쪽을 비운 상태로 장비 정보를 유지한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_62`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--vertical-slice-smoke`, `--ui-cue-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, visual snapshot pass_62, and `python tools\run_verification.py`.
- Observed problems: 하단 HUD는 잘림이 줄고 맵 오른쪽은 깨끗해졌다. 다음 polish는 상단 탭/타이틀 영역의 세로 밀도와 지도 타일 반복감, 또는 실제 입력 중 이 하단 HUD가 충분히 즉시 읽히는지 확인하는 쪽이다.
- Gameplay feel score: input responsiveness n/a, fishing readability 4/5, fight tension n/a, reward clarity 4/5, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Fishery Bottom HUD Fold-In Pass

- What changed: 낚시터 idle 지도에서 오른쪽 장비 dock을 완전히 숨기고, 장비/목표/보상 행동을 하단 HUD로 흡수했다. 하단 HUD는 미끼/가방, 낚싯대 업그레이드, 줄, 바늘, 찌 수심, 티어 목표, 포인트 시작, 판매/전시 cue를 짧은 표기로 담는다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_61`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--vertical-slice-smoke`, `--ui-cue-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, visual snapshot pass_61, and `python tools\run_verification.py`.
- Observed problems: 지도 오른쪽 물가/부두가 UI 없이 보이게 됐다. 하단 HUD는 기능을 많이 품고 있어 다음 pass에서 아이콘 기반 HUD sheet를 쓰거나 2줄 mini bar로 분리할지 눈검수할 필요가 있다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Fishery Gear Dock Pass

- What changed: 낚시터 idle 오른쪽 패널을 tall panel에서 compact gear dock으로 바꿨다. 실제 렌더링 rect를 244x228로 고정하고, 숨겨진 RichText child가 패널 크기를 밀어 올리던 순서를 고쳤다. 장비 행은 미끼/찌/낚싯대/가방 4개만 남기고, 줄/바늘 상세는 하단 HUD가 맡는다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_60`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--vertical-slice-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, `--aquarium-reward-smoke`, and non-headless pass_60 visual snapshots.
- Observed problems: 패널은 훨씬 덜 덮지만 여전히 오른쪽 물가 위에 뜬다. 다음에는 지도 자체의 safe UI zone을 만들거나, idle 장비 dock을 상단 HUD/하단 HUD로 완전히 흡수하는 방향을 검토한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Post-Catch Fishery Compact Pass

- What changed: 포획 직후 낚시터 idle 오른쪽 패널을 reward compact mode로 줄였다. 패널은 이제 전체 포획 상태 문장을 반복하지 않고 `보상 대기 · Tab/V/G`와 다음 캐스팅에 필요한 미끼/찌/낚싯대/가방만 보여주며, 실제 보상 행동 안내는 하단 badge가 맡는다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=../reports/visual_snapshots_generated_pass_58`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, full `python -m pytest tests -q`, `--vertical-slice-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, and non-headless pass_58 visual snapshots.
- Observed problems: 보상 문구 중복은 줄었지만 오른쪽 패널은 여전히 물가와 맵 오브젝트 위에 떠 있어 시각 경쟁이 남는다. 다음 pass는 idle 지도에서 장비 패널을 더 접거나 위치/투명도/호출 방식을 조정하는 쪽이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation 4/5, visual polish 3/5.

## Build 2026-06-01 Fight HUD Compact Pass

- What changed: FIGHT 단계의 active tackle HUD를 4줄 이하로 고정했다. 장비 3줄은 `미끼 · T · D · 찌` 한 줄로 접고, 전투 중 HUD 내부 아이콘은 tension/slack/distance/depth 4개만 남겨 물/찌/줄/로드가 더 우선으로 보이게 했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_55`
- Tested scenarios: targeted gameplay asset context tests, broader generated asset/tilemap tests, `--ui-cue-smoke`, `--fight-line-state-smoke`, `--vertical-slice-smoke`, and non-headless pass_55 visual snapshots.
- Observed problems: HUD 밀도는 줄었지만 전투 snapshot은 strike-window 상태라 여전히 중앙 줄/링 강조가 강하다. 다음 실제 입력 검수는 HUD가 충분히 작아진 상태에서 손맛을 방해하지 않는지 확인하는 쪽이다.
- Gameplay feel score: input responsiveness n/a, fishing readability 4/5, fight tension 4/5, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Fight Line State Review Pass

- What changed: `--fight-line-state-smoke`를 추가해 1인칭 전투 줄 피드백을 neutral/danger/slack 세 상태로 고정 검수한다. Headless에서는 줄 폭/색 알파/느슨함 상태명을 검증하고, non-headless에서는 `04_fight_line_neutral.png`, `04_fight_line_danger.png`, `04_fight_line_slack.png`를 저장한다. 중립 cue의 `75%` 포맷 오류도 `75%%`로 수정했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --fight-line-state-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_54`
- Tested scenarios: targeted gameplay asset context tests, broader generated asset/tilemap tests, `--fight-line-state-smoke`, `--vertical-slice-smoke`, `--screen-asset-context-smoke`, and non-headless pass_54 line-state snapshots.
- Observed problems: 세 상태 차이는 이제 고정 검수 가능하다. 다음 단계는 이 스냅샷 기준으로 실제 입력 세션에서 위험/느슨함 전환이 너무 잦거나 색 대비가 과한지 확인하는 일이다.
- Gameplay feel score: input responsiveness n/a, fishing readability 4/5, fight tension 4/5, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 First-Person Fight Readability Pass

- What changed: 전투 중 좌상단 tackle HUD에서 긴 조작 매뉴얼 줄을 제거하고, 장력/줄풀림/수심/로드 대응/현재 대응만 남기도록 압축했다. 줄 렌더링은 `line_feedback_width()`로 분리해 위험/타격 때만 굵고 밝아지며, 일반 전투 상태는 더 얇은 반투명 나일론처럼 보이도록 낮췄다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_53`
- Tested scenarios: targeted gameplay asset context tests, broader generated asset/tilemap tests, `--vertical-slice-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, `--tilemap-smoke`, `--aquarium-reward-smoke`, `--collection-layout-smoke`, `--aquarium-patrol-smoke`, and non-headless pass_53 snapshots.
- Observed problems: hookset/timing and strike-window states still correctly use bright yellow emphasis, so the snapshot remains punchy in a deliberate 타격 상황. Next review should use real input or additional fixed snapshots for neutral tension, danger tension, and slack states separately.
- Gameplay feel score: input responsiveness n/a, fishing readability 4/5, fight tension 4/5, reward clarity n/a, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Aquarium Reward Summary Compact Pass

- What changed: 수족관 하단 reward summary를 화면 표시용 3줄 compact summary로 분리했다. 원본 보상 데이터는 4줄 그대로 유지하되, 실제 수족관 화면에는 수익/전시/매력/보너스를 한 줄로 묶고, 목표/보관 액션을 짧게 압축해 전시 공간을 덜 누르게 했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_52`
- Tested scenarios: targeted gameplay asset context tests, broader generated asset/tilemap tests, `--aquarium-reward-smoke`, `--vertical-slice-smoke`, `--screen-asset-context-smoke`, `--aquarium-patrol-smoke`, `--ui-text-fit-smoke`, `--tilemap-smoke`, `--collection-layout-smoke`, and non-headless pass_52 snapshots.
- Observed problems: 하단 요약은 훨씬 작아졌지만 여전히 탱크 스탠드 위에 얹힌 HUD다. 다음 시각 검수는 실제 입력 중 수족관에 물고기를 추가/판매할 때 이 요약이 충분히 읽히는지, 또는 hover/detail sheet가 필요한지 보는 쪽이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation 4/5, visual polish 4/5.

## Build 2026-06-01 Aquarium Display Focus Pass

- What changed: 수족관 화면의 우측 운영 side panel을 숨기고, 전시/수익/보관 정보는 탱크 하단 reward summary로만 남겼다. 수족관의 화면 책임을 "전시와 보상 확인"으로 좁혀 탱크 오른쪽 끝 물고기와 정보 패널이 경쟁하던 문제를 줄였다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_51`
- Tested scenarios: targeted gameplay asset context tests, broader generated asset/tilemap tests, `--screen-asset-context-smoke`, `--aquarium-patrol-smoke`, `--vertical-slice-smoke`, `--ui-text-fit-smoke`, `--tilemap-smoke`, `--collection-layout-smoke`, and non-headless pass_51 snapshots.
- Observed problems: 수족관 전시 공간은 훨씬 깨끗해졌지만, 하단 reward summary 텍스트는 아직 배경 막대와 겹쳐 보일 수 있다. 다음 수족관 polish는 하단 요약 바의 높이/대비/줄 수를 다듬는 쪽이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 4/5, aquarium motivation 4/5, visual polish 4/5.

## Build 2026-06-01 Aquarium Patrol Depth Polish Pass

- What changed: 수족관 다종 전시에 7개 lane, 레인별 깊이 스케일/투명도, 어종별 이동 위상/속도 차이, lane 기반 z-index를 적용했다. 9마리 전시 스냅샷에서 모든 어종이 한 줄로 몰리거나 같은 크기로 떠 보이는 느낌을 줄이고, 앞/뒤 수층을 도는 느낌을 강화했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --aquarium-patrol-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_50`
- Tested scenarios: gameplay asset context tests, broader generated asset/tilemap tests, Godot parse load, `--aquarium-patrol-smoke`, `--vertical-slice-smoke`, `--screen-asset-context-smoke`, `--ui-text-fit-smoke`, `--tilemap-smoke`, `--collection-layout-smoke`, and non-headless pass_50 aquarium patrol snapshots.
- Observed problems: 9마리 전시가 더 자연스럽게 분산됐지만 오른쪽 운영 패널과 가까운 우측 끝 어종은 여전히 정보 패널과 시각적으로 경쟁한다. 다음 pass는 수족관 우측 패널을 접거나 hover/detail sheet로 바꾸는 UX 판단이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 3/5, aquarium motivation 4/5, visual polish 4/5.

## Build 2026-06-01 Collection Row Art Restyle Pass

- What changed: image_gen으로 `ui_collection_parts_v04`를 새로 생성해 도감 row 배경을 낮은 정보 패널 스타일로 교체했다. 원본은 `art_sources/generated/ui`와 prompt에 보존했고, 후처리로 magenta 제거/metadata를 생성해 Godot runtime이 v04를 사용하게 했다. 미발견 row의 중앙 `단서 잠김` 반복 텍스트를 제거하고 `발견 후 단서 공개`로 짧게 줄여 버튼처럼 보이던 밀도를 낮췄다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_49`
- Tested scenarios: production UI tests, gameplay asset context tests, broader generated asset/tilemap tests, Godot parse load, `--collection-layout-smoke`, `--ui-text-fit-smoke`, `--vertical-slice-smoke`, `--aquarium-patrol-smoke`, `--screen-asset-context-smoke`, `--tilemap-smoke`, and non-headless pass_49 visual snapshots.
- Observed problems: 도감 row는 버튼/스크롤 느낌이 줄었고 정보 목록에 가까워졌다. 다음 polish는 실제 입력 플레이에서 도감 row 선택/상세가 필요할지, 또는 지금처럼 단순 읽기 목록으로 둘지 결정하는 UX 단계다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 3/5, aquarium motivation n/a, visual polish 4/5.

## Build 2026-06-01 Collection Composition Polish Pass

- What changed: 도감 오른쪽 페이지에 별도 `collection_content_rect()` 정보 영역을 만들고, row 리스트를 책 spine에서 더 떨어뜨렸다. 반투명 종이 패널과 좌측 accent를 깔아 배경 장식 위에 텍스트가 바로 얹히지 않게 했고, `--collection-layout-smoke`로 content/list/card가 오른쪽 페이지 안에 들어오는지 검증한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --collection-layout-smoke`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, broader generated asset/tilemap tests, Godot parse load, `--collection-layout-smoke`, `--ui-text-fit-smoke`, `--vertical-slice-smoke`, `--aquarium-patrol-smoke`, `--tilemap-smoke`, `--screen-asset-context-smoke`, and non-headless pass_48 visual snapshots.
- Observed problems: 도감의 정보 영역은 훨씬 안정적이지만, row 카드 텍스처 자체가 작은 scroll-like 장식을 갖고 있어 미발견 row의 `단서 잠김`이 버튼처럼 보일 수 있다. 다음 pass는 collection card art 재생성 또는 row style 분리다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 3/5, aquarium motivation n/a, visual polish 3/5.

## Build 2026-06-01 Player-Facing Text Fit Pass

- What changed: player-facing 텍스트 overflow 대상을 asset review에서 실제 메뉴/낚시/HUD/수족관/도감 화면으로 넓혔다. 일반 Label 계층의 top/status/bottom HUD 텍스트와 `_draw()` 기반 메뉴 버튼 hint, 캐스팅 안내, tackle HUD, context cue, 수족관 reward summary, 도감 row 텍스트가 `fit_text_to_width()`를 거쳐 박스 밖으로 이탈하지 않게 했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --ui-text-fit-smoke`
- Tested scenarios: `tests/test_gameplay_asset_context.py`, broader generated asset/tilemap tests, Godot parse load, `--ui-text-fit-smoke`, `--vertical-slice-smoke`, `--aquarium-patrol-smoke`, `--tilemap-smoke`, `--screen-asset-context-smoke`, and non-headless pass_47 visual snapshots.
- Observed problems: pass_47 snapshot 기준 큰 텍스트 박스 이탈은 줄었지만, 도감 배경 자체에 그려진 장식/인쇄 요소와 runtime row가 시각적으로 겹쳐 보이는 부분은 별도 art/layout pass에서 다듬는 편이 낫다.
- Gameplay feel score: input responsiveness n/a, fishing readability 3/5, fight tension n/a, reward clarity 3/5, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-06-01 Aquarium Patrol And Text Fit Pass

- What changed: `--aquarium-patrol-smoke`를 추가해 현재 fish catalog 9종을 모두 수족관에 넣고, 세 시점의 patrol/turn 상태를 고정 snapshot으로 검수한다. 검수용 수조 한도는 9/9로 맞추고, 다종 전시에서는 lane을 6개까지 쓰며 density scale을 낮춰 겹침을 줄인다. Asset review 카드의 긴 key/라벨은 `fit_text_to_width()`로 카드 안에 맞춰 잘라 UI 박스 밖 이탈을 줄였다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --aquarium-patrol-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_46`
- Tested scenarios: targeted Python gameplay asset tests, Godot parse load, `--aquarium-patrol-smoke`, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless pass_46 visual snapshots.
- Observed problems: 다종 수족관은 읽히지만 실제 플레이에서는 9마리 동시 전시가 화면 정보량을 크게 올린다. 다음 polish는 player-facing 수족관 UI에서 4마리 기본 전시와 확장 수조 전시를 어떻게 구분할지 결정해야 한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 3/5, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-06-01 Full Current Catalog Turn Coverage Pass

- What changed: image_gen으로 `fish_minnow_turn_v01`, `fish_carp_turn_v02`, `fish_golden_carp_turn_v01`을 추가 생성하고 후처리해 Godot sprite sheet/metadata로 등록했다. 송사리, 붕어, 비단잉어에 `turn_asset_key`를 연결했고, 이전 1-row prototype carp turn 대신 2x4 production 규격의 `fish_carp_turn_v02`를 사용한다. Asset review는 21개 manifest asset을 5열 compact grid로 보여준다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_45`
- Tested scenarios: JSON validation, targeted Python visual-asset tests, Godot parse load, `--screen-asset-context-smoke`, `--aquarium-turn-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 45.
- Observed problems: current fish catalog의 primary swim/pulse/turn runtime coverage는 닫혔다. 다음 검수는 실제 수족관 live patrol에서 어종별 turn 타이밍/크기/방향이 자연스러운지와, 5열 asset review가 내부 화면으로 충분히 읽히는지다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-06-01 Current Catalog Turn Coverage Pass

- What changed: image_gen으로 `fish_catfish_turn_v01`, `fish_tuna_turn_v01`, `fish_sea_bream_turn_v01`, `fish_ayu_turn_v01`, `fish_jellyfish_turn_v01`을 생성하고 후처리해 Godot sprite sheet/metadata로 등록했다. 메기, 황금참치, 청줄돔, 은어, 야광해파리에 `turn_asset_key`를 연결했고, asset review는 18개 manifest asset을 5열 compact grid로 보여준다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_44`
- Tested scenarios: JSON validation, targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--aquarium-turn-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 44.
- Observed problems: current catalog의 주요 swim/pulse/turn runtime coverage는 크게 닫혔다. 남은 어종 방향전환 병목은 기존 RunPod/LTX 계열인 잉어/황금잉어 쪽 turn sheet와, 실제 수족관 live patrol 중 각 어종 turn 타이밍이 자연스러운지 확인하는 real-input/visible review다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-06-01 Aquarium Turn Smoke Pass

- What changed: `--aquarium-turn-smoke`를 추가해 대물 농어가 수족관 좌우 patrol의 turn 구간에서 실제로 `fish_bass_turn` texture/region을 쓰는지 검수한다. 첫 pass_42 스냅샷에서 왼쪽 벽 배스가 바깥을 향하는 문제가 보여, turn 구간 scale 규칙을 고쳐 왼쪽 벽에서는 수조 안쪽을 향하게 했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --aquarium-turn-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_42`
- Tested scenarios: targeted gameplay asset tests, Godot parse load, headless `--aquarium-turn-smoke`, non-headless pass_42 aquarium-turn snapshot, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, and `--tilemap-smoke`.
- Observed problems: 배스 turn 순간은 이제 고정 검수 가능하다. 남은 병목은 catfish/tuna/sea-bream/ayu/jellyfish turn sheet 또는 공통 code-driven turn fallback이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-06-01 P0 Fish Swim Coverage Pass

- What changed: image_gen으로 `fish_sea_bream_swim_v01`, `fish_ayu_swim_v01`, `fish_jellyfish_pulse_v01`을 생성하고 후처리해 Godot sprite sheet/metadata로 등록했다. 청줄돔, 은어, 야광해파리는 static icon fallback 대신 각각 `fish_sea_bream_swim`, `fish_ayu_swim`, `fish_jellyfish_pulse`를 사용한다. Asset review 화면은 13개 manifest asset을 4열 compact grid로 보여주도록 조정했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_41`
- Tested scenarios: JSON validation, targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 41.
- Observed problems: 현재 fish catalog의 모든 P0 fish는 swim/pulse sheet를 갖게 됐다. 남은 fish visual 병목은 catfish/tuna/sea-bream/ayu/jellyfish turn sheets와, turn 순간을 고정 검수하는 dedicated aquarium-turn snapshot이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-05-31 Bass Turn Runtime Pass

- What changed: image_gen으로 `fish_bass_turn_v01` 2x4 turn sheet를 생성하고, `fit_scale` 후처리 여백을 적용해 `fish_bass_turn_128x96_8f_v01`로 등록했다. `SpriteSheetAnimator`에 frame index 적용 함수를 추가했고, 수족관 fish 이동을 한 방향 래핑에서 좌우 왕복 patrol로 바꿨다. `turn_asset_key`가 있는 대물 농어는 수조 가장자리에서 turn sheet를 재생한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_40`
- Tested scenarios: JSON validation, targeted Python visual-asset tests, Godot parse load, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 40.
- Observed problems: 수족관 snapshot 기본 전시 fish는 비단잉어라 turn 순간을 정지 이미지에서 직접 보지는 못했다. 다음에는 aquarium turn smoke/snapshot 시나리오를 추가해 배스가 좌우 가장자리에서 turn sheet를 쓰는 장면을 고정 검수할 수 있게 하는 것이 좋다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation 3/5, visual polish 3/5.

## Build 2026-05-31 P0 Fish Swim Expansion Pass

- What changed: image_gen으로 `fish_catfish_swim_v01`, `fish_bass_swim_v01`, `fish_tuna_swim_v01` 2x2 swim sheets를 생성하고, magenta 제거/셀 정렬 후 Godot sprite sheet/metadata로 등록했다. 메기, 대물 농어, 황금참치 catalog는 static icon fallback 대신 각각 `fish_catfish_swim`, `fish_bass_swim`, `fish_tuna_swim`을 사용한다. 에셋 검수 화면은 9개 manifest asset을 3x3 compact grid로 보여주도록 바꿨고, 오른쪽 helper panel은 숨겼다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_39`
- Tested scenarios: JSON validation, targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 39.
- Observed problems: P0 swim coverage는 크게 늘었지만 아직 은어/청줄돔/야광해파리는 icon fallback이고, 방향 전환용 `turn` sheet는 아직 carp 외에는 부족하다. 다음 fish pass는 ayu/sea-bream swim 또는 catfish/bass turn 중 하나를 우선한다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 Minnow Swim Sheet Pass

- What changed: image_gen으로 2x2 `fish_minnow_swim_v01` 원본을 생성하고, magenta 제거/셀 정렬 후 `fish_minnow_swim_96x64_4f_v01` Godot sprite sheet/metadata로 등록했다. 송사리 catalog는 정적 icon fallback 대신 `fish_minnow_swim`을 사용하며, asset review 화면에서도 수족관/전투 가시권 용도로 표시된다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_38`
- Tested scenarios: JSON validation, targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 38.
- Observed problems: 송사리는 첫 per-species swim sheet로 들어갔지만, P0 세트 완료에는 메기/농어/참치/은어 또는 청줄돔 swim/turn sheet가 더 필요하다. 에셋 검수 화면 오른쪽 도움 패널은 여전히 배경 대비가 낮아 별도 UI polish가 필요하다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 Fish Species Icon Atlas Pass

- What changed: image_gen으로 3x3 `fish_species_icons_v01` atlas를 생성하고, magenta 제거/셀 정렬 후 Godot 투명 PNG/metadata로 등록했다. `AssetDB`는 atlas metadata의 `cells` 매핑을 읽어 asset key별 `frame_offset`을 적용하고, fish catalog의 송사리/청줄돔/은어/메기/야광해파리/대물 농어/황금참치가 각자 static raster icon을 참조한다. 도감의 미발견 항목은 generic unknown mark 대신 종별 어두운 silhouette을 사용한다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_36`
- Tested scenarios: targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 36.
- Observed problems: 이 atlas는 정적 icon/silhouette용이다. 전투와 수족관의 반복 생동감은 다음 fish content pass에서 species별 swim/turn sheet를 생성해야 해결된다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 First-Person Line/Rod Feedback Pass

- What changed: 1인칭 낚시 화면에서 줄이 장력/느슨함에 따라 곡선, 두께, 색으로 반응하게 했다. 로드 팁은 물고기 압박과 장력에 따라 더 끌려가고, 전투 중 로드 load arc와 fish pressure wake를 표시한다. 훅셋 단계는 VFX 유무와 관계없이 찌 주변에 선명한 축소 타이밍 링과 `F/Space` 라벨을 항상 그린다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_34`
- Tested scenarios: targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 34.
- Observed problems: 줄 피드백은 확실히 읽히지만 실제 플레이에서는 밝은 노란 줄이 과한지 확인해야 한다. 다음 리뷰는 hookset ring의 읽힘, rod load 표시의 손맛 기여, line thickness/contrast 튜닝에 집중한다.
- Gameplay feel score: input responsiveness n/a, fishing readability 3/5, fight tension 3/5, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 Gear Preparation Panel Pass

- What changed: 낚시터 idle 화면의 우측 장비 패널을 긴 설명형 RichText에서 아이콘 기반 compact row로 교체했다. 미끼, 줄, 바늘, 찌 수심, 낚싯대 티어/업그레이드 상태, 가방 판매 가치를 같은 낚시 준비 맥락에 남겼고, 기존 텍스트 컨트롤은 fishery 화면에서 숨겨 중복 표시를 제거했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_33`
- Tested scenarios: targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, `--tilemap-smoke`, and non-headless visual snapshot pass 33.
- Observed problems: 장비 정보는 이제 맥락에 맞게 compact해졌지만, 실제 입력 중 first-person HUD의 cue/rod bend/hookset VFX가 충분히 읽히는지는 아직 real-input 리뷰가 필요하다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 Collection Book Layout Pass

- What changed: 도감 화면에서 오른쪽 helper panel을 숨기고, 생성된 책 배경의 오른쪽 페이지 안에 1열 compact row 목록을 배치했다. 발견된 물고기는 thumbnail/fallback fish, 서식지, 수심, 희귀도, 미끼 단서를 한 줄에서 읽게 했고, 미발견 항목은 단서 잠김 상태로 통일했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_32`
- Tested scenarios: targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, and non-headless visual snapshot pass 32.
- Observed problems: 현재 fish thumbnail은 sprite asset이 있는 어종에서만 제대로 보이고, 나머지는 fallback/silhouette에 의존한다. P1 fish content pass에서 species별 thumbnail sheet가 필요하다. 다음 P0 병목은 장비/업그레이드 compact UI다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 Overworld Tile/Prop Density Pass

- What changed: 월드맵 runtime을 `fishery_overworld_tilemap_v09.json`으로 승격했다. `map_tiles_fishery_generated_v05.png`는 기존 image_gen 타일의 후처리 버전으로, grass는 v03 질감을 유지하고 water/deep-water만 더 조용하게 처리한다. Prop dressing은 15개에서 25개로 늘리고 scale을 낮춰 큰 빈 필드를 덜 허전하게 만들었다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_29`
- Tested scenarios: targeted Python visual-asset tests, `--tilemap-smoke`, `--screen-asset-context-smoke`, and non-headless visual snapshot pass 29.
- Observed problems: water 반복은 줄었지만 넓은 수면이 약간 평평해졌다. 추가 개선은 후처리보다 image_gen으로 water/shore tile 자체를 다시 뽑는 쪽이 낫다. 다음 P0 병목은 도감/장비 compact UI와 first-person 실입력 cue/rod feel이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity n/a, aquarium motivation n/a, visual polish 3/5.

## Build 2026-05-31 Aquarium Visual Density Pass

- What changed: 수족관 오른쪽 관리 패널을 compact 운영/전시/보관 패널로 줄였고, 하단 reward summary와 중복되던 긴 보상 문구를 제거했다. fish sprite는 수조 안쪽/아래쪽 레인으로 배치하고 scale/opacity를 낮췄으며, aquarium prop도 작고 덜 튀게 조정했다.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --path godot_fishing_aquarium -- --visual-snapshot-smoke --snapshot-dir=reports/visual_snapshots_generated_pass_26`
- Tested scenarios: targeted Python visual-asset tests, `--screen-asset-context-smoke`, `--vertical-slice-smoke`, and non-headless visual snapshot pass 26.
- Observed problems: 수족관은 이전보다 덜 무겁지만, 오른쪽 관리 패널을 항상 노출할지 또는 선택/상세 시트로 숨길지는 실제 입력 리뷰가 필요하다. 맵 prop/y-sort와 도감/장비 compact UI가 다음 P0 병목이다.
- Gameplay feel score: input responsiveness n/a, fishing readability n/a, fight tension n/a, reward clarity 3/5, aquarium motivation 3/5, visual polish 3/5.

## Build

- Date: 2026-05-27
- Build: RunPod raw asset vertical slice ready, polish-loop preflight pass

## What changed

- Fight tuning was softened for the next real-input pass: line break now needs sustained overload, reel/mismatch pressure is lower, recovery relief is stronger, and danger telemetry records the high-tension cue even if the next frame recovers.
- Automated verification is green again: Python tests are `277 passed`, `RISK_CUE_TELEMETRY_SMOKE_OK`, and full `run_verification.py` is PASS. The remaining blockers are real-input sessions and linked qualitative reviews, not code smoke failures.
- Added `tools/playtest_cycle.py`, a one-command operator loop for the remaining real-input polish gate. It runs duplicate-window cleanup when requested, refreshes preflight, optionally launches/watches Godot, and writes `reports/playtest_cycle.json/md`.
- Extended `tools/playtest_cycle.py` with `--review-note`, so a watched run can automatically record the linked suggested review after a new real-input session is detected.
- Added `tools/record_suggested_review.py` so the post-session review can be recorded with `python tools\record_suggested_review.py --note "<what you observed>"` instead of manually copying the long score/check command.
- Current preflight-only cycle result: `READY_TO_WATCH`; next full real-input run should use `python tools\playtest_cycle.py --clean-instances --watch`.
- Goal dashboard now shows RunPod assets as DONE/not needed unless regeneration is requested, so the next visible work is real-input playtesting and linked review rather than asset generation.
- The primary next playtest loop is now `python tools\playtest_cycle.py --clean-instances --watch`, which wraps preflight, launch/watch, and the suggested linked review command.
- Manual preflight now reports duplicate visible Godot project windows, and `tools/ensure_single_godot_instance.py` can dry-run or close duplicates before collecting real-input evidence.
- Completion audit now uses the same watcher-based real-input playtest command in its next completion sequence.
- The in-game one-session playtest card now names the watcher flow and linked review evidence, keeping the Godot preparation panel aligned with the external review reports.
- The watcher now refreshes follow-up reports after a new real-input session and shows review debt, remaining real-input sessions, remaining linked reviews, and next packet launch state.
- Godot 낚시 준비 패널의 한 판 카드에 `점수:`와 `체크:` review seed를 추가해, 플레이 화면 안에서도 리뷰 기록 항목을 바로 확인하게 했다.
- `--telemetry-progress-smoke`가 게임 내 한 판 카드의 score/check seed를 검사하도록 확장했다.
- goal dashboard가 next manual playtest packet의 after-session review flow를 표시하고, handoff validation이 두 리포트의 score/check seed drift를 검사한다.
- goal dashboard에 RunPod approval/download acceptance 규칙을 표시해 raw PNG naming rule과 MP4 preview 제외 조건을 중앙 상태판에서 확인하게 했다.
- active HUD의 장력 위험 cue를 `좌떼기 · 휠↓ · 우클릭 버티기` 중심으로 고쳐, 줄 끊김 직전 릴을 계속 누르지 말고 드래그를 낮추는 행동이 먼저 보이게 했다.
- line-break 세션의 연습/관찰 지표에 `danger_reel_time`과 드래그 반응을 포함해, 실패가 입력 습관 문제인지 수치 압박 문제인지 분리해서 리뷰하게 했다.
- next manual playtest packet에 `After-Session Review Flow`를 추가해 한 판 후 observation point, score/check seed, linked review 명령으로 바로 이어지게 했다.
- manual playtest card의 `Record`는 세션 실행, `After the session, refresh/record review`는 세션 후 리뷰 명령 생성으로 분리했다.
- RunPod asset receiver가 `Required Download Naming Rules`와 near-miss PNG 폴더를 표시해, 오래된 PNG나 preview-adjacent 결과를 필수 raw frame 교체 증거로 오인하지 않게 했다.
- goal handoff validation이 receiver download rule과 required asset 목록의 일치를 검사한다.
- Godot에 `AssetDB.gd`와 `SpriteSheetAnimator.gd`를 추가했다.
- 수족관 fish/prop, 낚시 bobber bite, 전투 fish sprite를 기존 도형 렌더링 위에 얇은 asset layer로 연결했다.
- RunPod LTX 결과가 없을 때도 확인 가능한 placeholder bobber/plant/character sheet를 추가했다.
- 실패 원인을 `line_break`, `slack_lost`, `missed_hookset`, `overdrag`로 분리했다.
- 성공/실패 결과에 다음 행동 피드백을 붙이고 telemetry에도 저장한다.
- 최근 낚시 세션 요약 telemetry를 낚시터 side panel에 표시한다.
- 최근 세션 요약에 다음 행동 피드백도 함께 표시한다.
- FIGHT 중 릴 입력 상태를 code-driven `REEL` indicator로 표시한다.
- 낚시 세션 telemetry를 `user://playtest_sessions.jsonl`에 JSON Lines로 저장한다.
- 수족관 패널에 세트 보너스와 초당 수익을 더 직접적으로 표시한다.
- 수조 아래 reward summary에 수익, 전시 수, 매력, 보너스 배율, 다음 보너스 목표를 표시한다.
- 1차 목표는 vertical slice 완성으로, 2차 목표는 손맛/피드백/보상/밸런싱 polish loop로 고정했다.
- `manual_playtest_preflight.py`를 실플레이 시작 전 점검 관문으로 추가해, 지금 한 판을 시작해도 되는지 또는 이전 세션 리뷰를 먼저 남겨야 하는지 리포트에서 바로 확인하게 했다.
- preflight 리포트는 Godot 실행 파일, 프로젝트 파일, goal refresh, handoff validation, 안전한 record command, telemetry/review 경로, placeholder asset 상태를 한 번에 점검한다.
- full verification에 `manual_playtest_preflight` 단계를 포함해, 자동 smoke PASS와 실제 입력 handoff PASS가 같은 검증 리포트 안에서 확인되게 했다.
- RunPod 다운로드 후 절차도 `receive_runpod_assets.py` 다음에 `manual_playtest_preflight.py --refresh`를 거치도록 정렬해, 에셋 교체 직후 실플레이/리뷰 루프가 안전한 명령으로 시작되게 했다.
- RunPod asset readiness 리포트가 누락 에셋에 대해 v03 RunPod-safe workflow를 직접 가리키도록 고쳐, operator checklist와 readiness 리포트가 서로 다른 workflow 버전을 안내하지 않게 했다.
- RunPod bundle 재생성 시 오래된 중복 workflow JSON을 제거하고 `_v03_runpod_safe` suffix가 두 번 붙지 않도록 고쳐, RunPod ComfyUI에서 선택해야 할 workflow가 3개로 명확해졌다.
- RunPod upload pack의 `START_HERE.md`와 goal orchestrator 안내도 raw output 수신 뒤 `manual_playtest_preflight.py --refresh`를 거치도록 맞춰, 모든 RunPod handoff 문서가 같은 실플레이 진입 순서를 안내한다.
- RunPod 유료 시작 직전용 `runpod_start_preflight.py`를 추가해, API token/Pod/upload pack/workflow/preflight 순서가 모두 맞을 때만 `Ready for cost approval: YES`가 뜨도록 했다.
- `goal_dashboard`와 `next_goal_action`에서도 RunPod start preflight 상태를 표시하고, 비용 발생 start 명령보다 preflight 명령을 먼저 보이게 했다.
- 최종 strict asset verification에서는 RunPod receiver가 `--strict-source`로 실행되도록 해, 실제 다운로드 raw output source 없이 최종 완료 검증을 통과하지 못하게 했다.
- RunPod asset receiver의 no-source 상태는 `WAITING`으로 표시해, 아직 다운로드가 없는 대기 상태와 실제 수신/품질 PASS를 구분하게 했다.
- completion audit, goal dashboard, next goal action에서도 RunPod receiver가 `WAITING/no_source`일 때 별도 blocker로 표시해, 자동 검증 PASS와 최종 에셋 수신 완료를 혼동하지 않게 했다.
- manual playtest preflight에 `final_asset_visuals_pending` 경고를 추가해, 지금 실행 가능한 실플레이는 fallback/input feel 검수이고 최종 비주얼 검수는 RunPod raw PNG 수신 뒤라는 점을 분리했다.
- manual review suggestion과 manual playtest score template의 첫 실행 명령을 `--require-review-before-launch --assert-new` 안전 경로로 통일해, 새 실플레이를 시작하기 전에 미리뷰 세션이 남아 있으면 먼저 리뷰하도록 했다.
- 게임 안 낚시 준비 패널의 에셋 섹션에도 `fallback 손맛/가독성 검수 · 비주얼 최종 보류` 문구를 추가해, 리포트의 `final_asset_visuals_pending` 상태와 같은 의미가 플레이 화면에서도 보이게 했다.
- 잡은 뒤 결과 피드백을 실제 흐름에 맞춰 `수족관 탭에서 V 전시 또는 G 판매`로 변경했다.
- 수족관 전시가 가방 소모, 전시 카운트, 수익/매력 증가, 다음 목표/행동 안내로 이어지는지 확인하는 reward smoke를 추가했다.
- FIGHT 중 위험 상태가 아닐 때도 물고기 패턴에 따라 `돌진`, `잠수`, `흔들림`, `압박 유지` cue가 나오도록 했다.
- compact cue가 방향, 로드 리프트, 짧은 릴 감기처럼 즉시 실행할 조작을 말하도록 정리했다.
- active tackle HUD의 좌측 accent bar를 하단 cue와 같은 경고 색 체계에 연결해 장력 위험/느슨함/줄풀림/타격 상태를 색과 텍스트로 동시에 읽게 했다.
- active tackle HUD의 `대응` 라인과 FIGHT 수치 라인도 현재 경고 색을 쓰게 해, 패널 크기를 늘리지 않고 조작 우선순위를 더 빨리 읽게 했다.
- active tackle HUD의 `대응` 라인에 `위험/느슨/풀림/타격` 라벨을 붙여 색을 놓쳐도 실패 위험과 조작 의도를 읽을 수 있게 했다.
- manual review command suggestion에 Observation Points를 추가해 다음 실제 입력 세션에서 full loop, compact HUD, 경고 라벨, linked review 기록 여부를 바로 확인하게 했다.
- RunPod output import report에 Required Blockers 섹션을 추가해, 필수 에셋별 raw PNG 누락/부족/품질 실패/품질 검수 필요 사유와 다음 행동을 바로 볼 수 있게 했다.
- next goal action report가 RunPod importer의 blocking reason과 per-asset next action을 함께 보여주게 해, 에셋 생성/교체 후속 작업을 한 리포트에서 바로 판단할 수 있게 했다.
- manual playtest run report에도 Review Observation Points를 표시해, 실제 입력 세션 직후 어떤 기준으로 score/check/review를 남길지 같은 문서 안에서 확인하게 했다.
- RunPod operator checklist에 Required Output Blockers를 추가해, RunPod에서 돌릴 필수 workflow와 내려받아야 할 raw PNG glob을 에셋별로 먼저 확인할 수 있게 했다.
- RunPod 필수 에셋의 importer/operator/next-action 안내를 모두 `*_v03_runpod_safe.json` 기준으로 정렬해, 실제 RunPod에서 어떤 workflow를 실행해야 하는지 혼선이 없게 했다.
- 최근 세션의 `리뷰:` 힌트를 실패 원인별 HUD 라벨(`위험/느슨/타격/풀림`)과 연결해, 실제 플레이 후 어떤 cue를 점검해야 하는지 게임 안에서도 바로 보이게 했다.
- RunPod upload pack의 `START_HERE.md`에 Required Raw Outputs를 추가하고 validator가 이를 검사하게 해, RunPod에서 바로 `bobber_basic_bite`, `aquarium_plant_idle`, `char_player_cast`의 workflow/source/raw glob/min frame을 확인할 수 있게 했다.
- RunPod 결과 수신용 `receive_runpod_assets.py`를 추가해, raw PNG 다운로드 후 발견/import/finalize/audit/quality/next-action 갱신을 한 명령으로 이어갈 수 있게 했다.
- manual review suggestion과 manual playtest report에 Review Rubric을 추가해, `cast/hud/tackle/cue/pattern/result/aquarium/reward`를 pass/fail/na로 판단하는 기준을 실제 입력 세션 전에 확인할 수 있게 했다.
- 실패 결과 피드백을 조작 중심으로 강화해, 줄 끊김/느슨함/훅셋 실패/줄풀림 과다 뒤에 바로 바꿀 입력(`좌클릭`, `휠↓`, `F/Space`, `휠↑`, `A/D`)이 보이게 했다.
- 완료 세션 telemetry에 `feedback_action_key`와 `feedback_controls`를 저장하고, 분석/CSV/수동 리포트가 이를 표시하게 해 어떤 다음 행동 힌트가 반복되는지 밸런싱 때 바로 볼 수 있게 했다.
- telemetry 분석이 반복되는 next-action hint를 `repeated_feedback_action`으로 표시하고 다음 플레이테스트 초점에 올리도록 해, 같은 실패가 반복될 때 UI 가독성 문제인지 수치 압박 문제인지 분리해 볼 수 있게 했다.
- polish priority plan도 `repeated_feedback_action`을 `Repeated next-action hint` 항목으로 승격해, 다음 실제 리뷰에서 cue placement 문제인지 fish pressure/drag 수치 문제인지 판단하도록 했다.
- 최근 세션 요약에 `조작:` 줄을 추가해, 결과 피드백을 읽은 뒤 바로 눌러야 할 입력을 side panel 안에서 확인할 수 있게 했다.
- 낚시터 side panel의 에셋 상태를 개별 나열에서 `완료/임시/확인/누락` 그룹 요약으로 바꿔, RunPod placeholder 교체 필요 상태와 다음 수신 행동을 더 짧게 확인할 수 있게 했다.
- `reports/goal_dashboard.md`를 추가해 1차 vertical slice와 2차 polish loop의 현재 단계, RunPod 에셋 교체, 실제 입력 세션, 수동 리뷰 커버리지, 완료 게이트를 한 화면에서 확인하게 했다.
- goal dashboard에 `Execution Brief`를 추가해 RunPod 환경, 에셋 생성/수신, 실제 입력 플레이, 정성 리뷰, 최종 완료 게이트를 서로 다른 작업 맥락으로 분리했다.
- 낚시 중 active tackle HUD에 `조작` 줄을 추가해 훅셋, 릴 감기/풀기, 로드 리프트, 드래그 조절이 마우스 입력과 바로 연결되도록 했다.
- 파이팅 중 마우스 상하 이동을 로드 pitch에 연결해, 잠수하는 물고기에 대해 W/S뿐 아니라 마우스↑/우클릭 로드 리프트로 수심 대응을 할 수 있게 했다.
- 낚시 세션 telemetry와 CSV에 로드 좌우 대응, pitch 범위, 평균 수심 매칭 지표를 추가해 dive/side 대응이 실제 입력에서 쓰였는지 리포트로 확인할 수 있게 했다.
- 1인칭 파이팅 화면의 낚싯대 끝점이 로드 pitch에 따라 위아래로 움직이게 하고, active HUD에 `로드/각도/수심대응`을 표시해 잠수 대응을 눈으로 확인할 수 있게 했다.
- 입질 중 active HUD에 `입질 초반/중반/늦음`과 남은 훅셋 창을 표시하고, 찌 주변에 줄어드는 타이밍 링을 그려 훅셋 순간을 더 즉시 읽게 했다.
- 훅셋 성공도 `perfect/solid/late` 품질로 나누고 전투 시작 장력/거리/피로도에 반영해, 좋은 타이밍이 손맛과 telemetry 양쪽에 남도록 했다.
- 최근 세션 요약과 manual review suggestion이 훅셋 품질을 표시하고, `late` 훅셋은 cue/timing 검토 대상으로 분류하게 했다.
- 최근 세션 요약에 `연습:`과 `관찰:` 줄을 추가해, 다음 실제 입력 플레이에서 무엇을 반복하고 어떤 지표를 볼지 바로 정하게 했다.
- `연습/관찰` telemetry를 CSV, telemetry summary, manual playtest report, manual review suggestion으로 연결해 게임 안 코칭과 외부 리뷰 기록의 기준을 맞췄다.
- manual playtest report에 `Session Coaching` 섹션을 추가해 실제 입력 세션 직후 연습 과제와 관찰 지표를 체크리스트보다 먼저 확인하게 했다.
- manual review record와 summary가 세션별 `practice_focus`, `review_metric`, feedback action/control을 보존하고 집계해, 반복 실패의 원인을 다음 polish pass에서 추적할 수 있게 했다.
- RunPod operator checklist에 터미널용 repair command 블록을 추가해 custom node 설치와 v03 workflow/source image 확인을 생성 전에 점검할 수 있게 했다.
- completion audit에 `Goal Evidence Matrix`를 추가해 1차 vertical slice와 2차 polish loop의 완료 증거와 미충족 항목을 목표 단위로 확인하게 했다.
- completion audit의 sprite/fallback 판정을 정리해, placeholder로 플레이 가능한 로드 상태와 RunPod 최종 에셋 교체 상태를 별도 증거로 보게 했다.
- 파이팅 중 active HUD의 장력/줄풀림 라인에 `위험 n초`, `느슨 n/4초`, `한계 n%`, `타격 n초`를 붙여 실패 직전 원인을 새 패널 없이 읽게 했다.
- manual review suggestion과 manual playtest checklist가 이제 compact risk timing을 별도 관찰 포인트로 묻는다. 실제 입력 리뷰 때 `위험 n초/느슨 n초/한계 n%/타격 n초`가 읽히는지와 과하게 복잡하지 않은지를 함께 기록한다.
- 세션 telemetry에 `line_out_warning_time`, `strike_window_time`, `risk_cue_time`을 추가해, 실제 입력 후 HUD 위험 cue가 얼마나 오래 노출됐는지 CSV/summary/manual review에서 같이 볼 수 있게 했다.
- `--risk-cue-telemetry-smoke`를 추가해 실제 `update_fight()` 경로에서 위험/느슨/풀림/타격 cue 시간이 누적되는지 자동 검증한다. 이 smoke는 full verification에 포함된다.
- 수족관 reward summary와 side panel의 보상 선택 줄을 `가방 n · V 전시 +xG/s · G 판매 yG` 형태로 바꿔, 잡은 물고기를 전시할지 바로 팔지 같은 공간에서 비교하게 했다.
- manual review prompt와 checklist도 `V 전시 +xG/s` 대 `G 판매 yG` 비교를 reward clarity 기준으로 묻도록 갱신했다.
- RunPod asset receiver report에 필수 에셋별 status/quality/matched/min/workflow/next action 표를 추가해, 다운로드 결과가 일부만 들어왔을 때 어떤 에셋을 재생성해야 하는지 바로 보게 했다.
- RunPod operator checklist의 다운로드 후 절차도 `receive_runpod_assets.py --apply --strict` 중심으로 정렬해, 수신/후처리/품질검수/다음 액션 갱신을 한 경로로 보게 했다.
- manual playtest report에 Review Coverage Gate를 추가해, 실제 플레이 직후 리뷰 수/고유 세션 링크/점수 샘플/체크리스트 누락/다음 리뷰 행동을 한 문서에서 확인하게 했다.
- RunPod upload pack에 `RUNPOD_TERMINAL_COMMANDS.md`를 포함해 Pod 안에서도 custom node 설치와 v03 workflow/source image 확인 명령을 바로 열어볼 수 있게 했다.
- RunPod asset receiver 상단에 Source diagnosis를 표시해 upload pack/handoff bundle/raw output 폴더를 잘못 넣었을 때 즉시 알아볼 수 있게 했다.
- completion audit에 `Next Completion Sequence`를 추가해 남은 작업을 RunPod 결과 수신, sprite quality gate, 실제 입력 세션, 정성 리뷰, strict completion gate 순서로 바로 실행할 수 있게 했다.
- RunPod asset handoff의 strict 판정을 최종 completion audit과 분리해, 에셋 수신/품질이 정상인 경우 2차 실플레이 미완료 때문에 receiver가 실패로 보이지 않게 했다.
- manual playtest report 상단에 `One-Session Playtest Card`를 추가해, 실제 입력 한 판 전에 목표/관찰/조작/종료조건/기록명령만 먼저 볼 수 있게 했다.
- Godot 낚시 준비 패널의 플레이 검증 영역도 `한판/관찰/기록` 라인으로 맞춰, 게임 안에서 본 목표와 외부 리뷰 리포트의 목표가 어긋나지 않게 했다.
- goal dashboard에도 `Next Real-Input Session` 섹션을 추가해, 중앙 상태판에서 바로 다음 한 판의 목표와 리뷰 기록 명령을 확인할 수 있게 했다.
- RunPod upload pack의 `START_HERE.md`에 Required Workflow Checklist를 추가하고, 다운로드 후 로컬 명령을 `receive_runpod_assets.py --apply --strict`로 정렬했다.
- RunPod upload pack 생성/검증 리포트에 asset zip, custom node zip, 최종 upload pack의 size와 SHA-256을 남겨, RunPod에 올리는 파일이 최신 검증본인지 확인할 수 있게 했다.
- RunPod operator checklist에 `Copy/Paste Run Sequence`를 추가해 로컬 시작, RunPod 터미널 설치, object_info 검증, v03 workflow 실행, 다운로드 후 로컬 수신/검증 명령을 한 곳에 모았다.
- full verification이 upload pack을 export하기 전에 operator checklist를 먼저 갱신하도록 순서를 조정해, zip 안의 `RUNPOD_OPERATOR_CHECKLIST.md`가 오래된 사본이 되지 않게 했다.
- RunPod goal orchestrator 단독 실행도 checklist 갱신 → upload pack 재생성 → validation 순서로 진행하게 바꿔, 비용 없는 dry-run 한 번으로 최신 handoff pack을 다시 보장한다.
- completion audit의 Next Completion Sequence를 현재 상태에 맞춰 RunPod 환경 시작/수리 → v03 workflow 실행 → receiver import → sprite quality → real-input/review → strict completion 순서로 정렬했다.
- RunPod Pod 시작 명령은 `--apply-start --confirm-cost` 때문에 명시 승인 필요 항목으로 표시해, 로컬 검증과 비용 발생 단계를 분리했다.
- goal dashboard의 Execution Brief도 RunPod asset generation과 RunPod asset receive를 분리해, RunPod 내부 v03 workflow 실행과 로컬 raw-output 수신을 서로 다른 작업으로 보게 했다.
- goal handoff validation을 추가해 completion audit, dashboard, operator checklist, next action이 같은 RunPod 단계/필수 에셋/v03 workflow를 말하는지 full verification에서 자동 검증한다.
- 정성 리뷰 완료 조건에 비어 있지 않은 review note 5개를 추가해, 점수/체크리스트만 채운 리뷰가 2차 polish 완료로 인정되지 않게 했다.
- manual playtest report와 completion audit이 `notes n/5`를 표시해 실제 입력 세션 뒤에 플레이 감각 메모까지 남겼는지 확인할 수 있게 했다.
- goal dashboard 상단과 qualitative review phase도 `Review notes n/5`를 표시해, 중앙 상태판만 봐도 정성 메모 누락을 알 수 있게 했다.
- `run_manual_playtest.py`가 이제 `--score` 또는 `--check`를 기록할 때 비어 있지 않은 `--review-note`를 요구해, 형식만 채운 리뷰가 2차 polish 증거로 쌓이지 않게 했다.
- next goal action도 RunPod asset generation과 RunPod asset receive를 분리해, 다음 행동 리포트에서도 RunPod 내부 생성과 로컬 수신을 혼동하지 않게 했다.
- goal handoff validation이 `next_goal_action`의 generation/receive 분리까지 검사하게 되어, 다음 행동 리포트가 다시 `Generate/import` 한 줄로 합쳐지면 full verification에서 잡힌다.
- next goal action이 `Manual review notes n/5`를 표시하고, 세션/점수/체크가 충분해도 note가 부족하면 정성 리뷰 액션으로 올리게 했다.
- completion audit의 Goal Evidence Matrix도 `점수/노트/체크리스트` 리뷰 샘플을 명시해, 2차 polish 완료 증거가 review note 조건까지 포함하도록 맞췄다.
- goal dashboard와 next goal action이 `Score coverage`를 표시하고, 6개 feel-score 항목이 각각 5회 미만이면 정성 리뷰가 ready로 보이지 않게 했다.
- goal dashboard에 `Manual Score Coverage` 표를 추가해 `input_responsiveness`, `fishing_readability`, `fight_tension`, `reward_clarity`, `aquarium_motivation`, `visual_polish`가 각각 몇 회 부족한지 바로 보이게 했다.
- next goal action의 `Manual Score Coverage Gaps`도 `0/5, missing 5`처럼 부족 샘플 수를 표시해, dashboard를 열지 않아도 다음 정성 리뷰에서 어떤 점수를 채워야 하는지 알 수 있게 했다.
- goal dashboard에 `Manual Checklist Coverage` 표를 추가해 `cast/hud/tackle/cue/pattern/result/aquarium/reward` 리뷰 체크가 각각 몇 회 부족한지 중앙 상태판에서 바로 보이게 했다.
- manual review suggestion 상단에 `Required action`을 추가해, 현재 필요한 일이 실입력 플레이인지 미리뷰 세션 기록인지 먼저 보이게 했다.
- one-session playtest card의 Record 명령을 안전 실행 경로인 `--require-review-before-launch --assert-new`로 맞춰, 리뷰가 밀린 상태에서 다음 판을 계속 쌓지 않게 했다.
- `tools/refresh_goal_reports.py`를 추가해 completion audit이 미완료 exit 1을 내는 상태에서도 dashboard와 handoff validation을 올바른 순서로 다시 생성할 수 있게 했다.
- goal handoff validation이 이제 goal dashboard와 manual playtest card의 안전 실행 명령, manual review suggestion의 `Required action`까지 검사해 실플레이-리뷰 루프가 다시 느슨해지지 않게 했다.
- RunPod receiver와 RunPod-to-Godot handoff가 이제 `refresh_goal_reports.py`를 호출해, raw 출력 수신/후처리 뒤 completion audit, dashboard, handoff validation이 같은 순서로 맞춰지게 했다.
- manual playtest report도 이제 작성 직후 `refresh_goal_reports.py`를 호출하고 결과를 `Goal Report Refresh` 섹션에 표시해, real-input/review 증거가 goal dashboard에 바로 반영되게 했다.
- `run_manual_playtest.py`에 review summary, polish plan, CSV, suggestion 출력 경로 옵션을 추가해 테스트/임시 분석이 실제 `reports/`를 오염시키지 않게 했다.
- goal handoff validation이 manual review suggestion의 telemetry/review source와 review summary/dashboard 카운트 일치까지 검사해, 서로 다른 플레이테스트 세계를 보고 있는 리포트를 완료 증거로 쓰지 못하게 했다.

## How to run

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64.exe' --path 'C:\Users\심보승\Desktop\Obsidian Vault\fishing game\godot_fishing_aquarium'
```

Headless validation:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Obsidian Vault\fishing game\godot_fishing_aquarium' --quit
```

## Tested scenarios

- Godot project load in headless mode.
- Python asset pipeline tests.
- Metadata-based sprite lookup with fallback design.
- Reel indicator and Godot project load after polish changes.
- Automated vertical slice smoke test: `VERTICAL_SLICE_SMOKE_OK`.
- Automated aquarium reward smoke test: `AQUARIUM_REWARD_SMOKE_OK`.
- Automated input-loop smoke test: `INPUT_LOOP_SMOKE_OK`.
- Automated UI cue smoke test: `UI_CUE_SMOKE_OK`.
- UI cue smoke now verifies dash and dive behavior cues in addition to danger/slack/line-out/strike states.
- UI cue smoke now verifies that the active tackle HUD warning accent matches the high-tension cue color.
- Automated balance simulation smoke test: `BALANCE_SIM_SMOKE_OK`.
- Automated failure reason smoke test: `FAILURE_REASON_SMOKE_OK`.
- Godot asset audit generated at `reports/godot_asset_audit.md`.
- RunPod raw-frame readiness generated at `reports/runpod_asset_readiness.md`.
- RunPod job bundle generated at `runpod_jobs/vertical_slice_assets/`.
- Vertical slice asset verification generated at `reports/vertical_slice_asset_verification.md`.
- RunPod asset finalize dry-run generated at `reports/runpod_asset_finalize.md`.
- RunPod output import helper added for downloaded ComfyUI output folders.
- Existing RunPod fish raw frames processed into `fish_golden_carp_swim_ltx_96x48_4f_v03`.
- Telemetry summary generated at `reports/playtest_telemetry_summary.md`.
- Telemetry target check added with `--assert-targets`.
- Telemetry summary now includes fish breakdowns, recent session briefs, risk flags, and tuning notes.
- Fight telemetry now records danger time, slack events, max line-out ratio, strike attempts, and perfect hits.
- Integrated verification runner added at `tools/run_verification.py`.
- Manual playtest launcher/analyzer added at `tools/run_manual_playtest.py`.
- Strict completion gate added: `python tools\run_verification.py --strict-assets --assert-targets`.
- Completion audit added at `reports/completion_audit.md`.
- Completion audit now includes `Next Completion Sequence` with receiver-first RunPod import and final strict completion commands.
- RunPod receiver refresh now updates the goal dashboard after downloaded assets are processed.
- Manual playtest reports now show a one-session card before the full checklist.
- Telemetry progress smoke now verifies the in-game one-session playtest card labels and review handoff.
- Goal dashboard now pulls the current one-session card from `manual_playtest_run.json`.
- RunPod upload-pack validation now checks the receiver-first command and required workflow checklist.
- RunPod upload-pack validation now checks that file fingerprints are present in `START_HERE.md`.
- RunPod operator checklist now exposes a copy/paste execution sequence for the remaining P0 asset-generation path.
- Upload-pack validation now fails if the embedded operator checklist does not include the copy/paste run sequence.
- RunPod goal orchestrator now uses the receiver-first post-download command.
- Telemetry now records `source=real_input` or `source=smoke`; balance targets use real input only.
- Scripted fight simulation now records `source=balance_sim` and verifies mixed success/failure outcomes before manual tuning.
- Verification smoke telemetry is isolated to `reports/verification_telemetry.jsonl`.
- Tuned fight tension spikes down; scripted balance now lands in target range.
- During active fishing, the management side panel is hidden so the water view owns the screen.
- Added compact context cue text near the bottom of the fishing view for hookset, reel, slack, line-out, and tension danger states.
- Added compact active-fishing tackle HUD inside the water view for bait, float depth, line, hook, rod tier, drag, tension, and line-out.
- Added UI cue smoke validation for side panel visibility and danger/cue text states.
- Added fishing preparation panel playtest progress text that counts only `source=real_input` sessions toward the 5-session balance sample.
- Added telemetry progress smoke validation: `TELEMETRY_PROGRESS_SMOKE_OK`.
- Manual playtest report now includes a checklist plus new/recent real-input session summaries.
- Manual playtest checklist now covers active tackle HUD, result feedback, aquarium reward summary, line-out ratio, and strike success.
- Added RunPod raw-frame readiness report so remaining placeholder replacements are visible before processing.
- Adjusted scripted balance scenarios so stronger fish use lower drag, keeping catch rate in the target range.
- Added RunPod job bundle export for missing LTX workflow handoff.
- Added strict vertical-slice asset verification so required placeholder replacements are checked directly.
- Added RunPod asset finalize tool to process ready raw frames and refresh verification reports in one step.
- Added RunPod output import tool to copy downloaded PNG frames into expected raw folders before finalization.
- Added one-command RunPod-to-Godot handoff tool for import, sprite finalization, asset audit, and completion audit.
- Added sprite quality report for alpha coverage, frame motion, metadata sizing, and placeholder status.
- RunPod-to-Godot strict handoff now includes sprite quality inspection before completion audit.
- Sprite quality inspection now also creates `reports/sprite_contact_sheet.png` for quick visual review of frame crops, transparency, and motion.
- Manual playtest reports now include `Asset Visual Review`, so visual asset blockers and the contact sheet are visible before starting real-input sessions.
- Vertical-slice smoke now checks bobber sprite visibility during waiting/hook phases and fight fish sprite visibility during fight, not only aquarium sprites.
- Successful catch smoke now verifies that the caught-session feedback points the player to the aquarium tab before exhibition.
- Full verification rerun after catch-result feedback update: Python tests `34 passed`, Godot verification `PASS`.
- Manual playtest report now prints target and remaining real-input sessions; current sample is `0/5`.
- Telemetry summary now includes `Sample progress` and `Next Playtest Focus` so the next manual pass has explicit review targets.
- RunPod handoff reports now show exact source image filenames and intended frames/fps for the remaining placeholder assets.
- RunPod handoff bundle now includes `source_images/` so the missing bobber/prop/character workflows can be uploaded with matching source PNGs.
- RunPod handoff bundle can now be exported as `runpod_jobs/vertical_slice_assets.zip` with workflows, source images, README, and manifest.
- RunPod downloaded output can now be imported from either a folder or zip; handoff source images are ignored during raw-frame import.
- RunPod handoff zip now has an automated validation report for manifest, workflows, source images, and zip contents.
- Manual playtest runs can now record qualitative feel scores and notes with `--score` and `--review-note`.
- Manual qualitative reviews now summarize into `reports/manual_playtest_review_summary.md` with average scores, low-score focus, and recent notes.
- Combined polish priorities now summarize into `reports/polish_priority_plan.md` from telemetry, qualitative reviews, and completion blockers.
- Aquarium reward smoke now verifies exhibition bag removal, exhibit metric, positive income/appeal, fish list text, and reward actions.
- Full verification rerun after aquarium reward smoke update: Python tests `45 passed`, Godot verification `PASS`.
- Fishing preparation panel now shows `다음 검수` so the next real-input session has an in-game observation target, not only an external report target.
- Fishing preparation panel asset list now labels loaded sheets as `RunPod`, `RAW`, `임시`, `누락`, or `출처?` so placeholder blockers are visible in-game.
- RunPod output import report now checks variant-specific minimum frame counts and marks downloads as `insufficient_frames` before finalize can accidentally promote them.
- RunPod output import report now separates required remaining assets from optional already-ready fish replacement.
- One-command RunPod-to-Godot handoff report now repeats the required/optional import summary at the top, so asset blockers are visible without opening the separate import report.
- Added `reports/next_goal_action.md` to summarize the next concrete command for RunPod assets, real-input playtests, or the final strict gate.
- RunPod job bundle manifest/README now includes required flags and final minimum sprite frame counts for each required asset.
- RunPod bundle validation now verifies required/min-frame manifest fields in both the folder and zip copy.
- Strict RunPod-to-Godot handoff now stops after failed import and marks follow-up steps `SKIP`, preventing stale raw frames from being finalized.
- Full verification now refreshes the RunPod-to-Godot handoff dry-run report so stale strict failure reports do not drive next-action summaries.
- Completion audit now includes required RunPod frame matched/min status alongside placeholder and sprite-quality blockers.
- Added playtest telemetry CSV export for spreadsheet review of tension, slack, line-out, strike, and result fields.
- Manual playtest runner now refreshes the real-input CSV export automatically after each run/analyze pass.
- FIGHT context cue now includes fish behavior responses: dash asks for side matching and short reeling, dive asks for rod lift/depth control, erratic asks for A/D tracking, steady asks for controlled pressure.
- Full verification rerun after behavior-cue polish: Python tests `57 passed`, Godot verification `PASS`.
- Manual playtest focus and checklist now require behavior-cue review so the next real-input sessions judge whether dash/dive/erratic cues produce clear player actions.
- Full verification rerun after playtest-guidance update: Python tests `59 passed`, Godot verification `PASS`.
- Telemetry now records fish pattern, preferred depth range, max/min fish depth, and max side displacement for each session.
- Telemetry summary and CSV export now include pattern breakdown plus depth/side metrics, making dash/dive/erratic tuning visible after real-input sessions.
- Full verification rerun after telemetry expansion: Python tests `59 passed`, Godot verification `PASS`.
- Polish planning now promotes problematic pattern telemetry into `Pattern feel` priorities, and next-goal reporting shows the top polish priorities beside RunPod and real-input blockers.
- Full verification rerun after polish-plan wiring: Python tests `60 passed`, Godot verification `PASS`.
- RunPod import reports now diagnose upload handoff bundles versus downloaded output folders and list the exact v02 workflow/raw PNG path needed for each missing asset.
- Full verification rerun after RunPod import diagnostic update: Python tests `61 passed`, Godot verification `PASS`.
- RunPod bundle validation now checks that bundled workflow JSONs reference the expected source image names and raw PNG save prefixes before upload.
- Full verification rerun after bundle preflight update: Python tests `62 passed`, Godot verification `PASS`.
- Added `reports/runpod_operator_checklist.md` so the RunPod upload, workflow execution, raw PNG expectations, and local import commands live in one operator-facing checklist.
- Full verification rerun after active-fishing sprite smoke coverage: Python tests `65 passed`, Godot verification `PASS`, completion audit still blocked only by missing RunPod assets and 0/5 real-input sessions.
- RunPod output discovery now runs in the verification gate. Current discovery report finds no downloaded required raw PNG candidates in `Downloads`, project candidates, or `F:/AI/ComfyUI/output(s)`.
- RunPod bundle validation now generates `reports/runpod_source_contact_sheet.png`; current source seeds pass validation and are visible for pre-generation review.
- Cached RunPod environment validation currently needs attention: `reports/runpod_environment_validation.md` shows missing Deno LTX node types in the saved `/object_info`, so the active RunPod `/object_info` should be refreshed after confirming custom nodes are installed.
- Added a fetch helper so the next RunPod pass can refresh `/object_info` with `python tools\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict` before spending generation time.
- Fishing preparation panel now shows adaptive manual review checkpoints under `플레이 검증`, so real-input sessions have in-game checks for bite cues, fail reasons, landing flow, and pattern feel.
- RunPod pod discovery found the existing `fishing-ltx23-l40s_alchemist_community` Pod but it is currently `EXITED`, so no running ComfyUI proxy URL is available yet.
- Added a dry-run RunPod Pod start report at `reports/runpod_pod_start.md`; it selects `tt1byoynu1iadf` and prints the explicit `--apply` command needed to start it.
- Added a post-start wait report at `reports/runpod_comfyui_wait.md`; current check confirms the Pod is still `EXITED` and no running ComfyUI URL is available.
- Goal dashboard now summarizes the same blockers in `reports/goal_dashboard.md`, so the next operator step and the remaining completion evidence are visible without opening every individual report.
- RunPod raw PNG import now blocks bad generation outputs before finalize: corrupt/transparent/green-only frames fail, and static or mismatched frame sequences require review.
- RunPod environment repair guide now identifies which missing ComfyUI node types have local custom node candidates before starting generation.
- RunPod handoff bundle now creates `*_v03_runpod_safe.json` workflow copies that remove unavailable utility nodes while preserving original v02 files.
- RunPod custom-node bundle now packages local Deno LTX plugin candidates into `runpod_jobs/custom_nodes/runpod_custom_nodes.zip` for faster environment repair.
- Manual playtest reviews can now record structured checklist results with `--check`, so repeated HUD/cue/pattern/reward failures show up in the review summary.
- Manual review command suggestions now draft a `--score`/`--check` command from the latest real-input telemetry to reduce post-playtest reporting friction.
- Recent in-game session summaries now show a compact `리뷰:` hint so the player knows which structured checklist fields to record after a catch or failure.
- RunPod upload pack now combines asset workflows and custom nodes into `runpod_jobs/upload_pack/runpod_upload_pack.zip` with `START_HERE.md`.

## Observed problems

- RunPod 필수 에셋은 이제 receiver/finalize/quality gate에서 pass 상태다.
- Pod `tt1byoynu1iadf`는 자산 수신 후 정지되어 현재 running ComfyUI URL은 없다. 추가 생성이 필요할 때만 다시 시작한다.
- `reports/manual_playtest_preflight.md`는 `READY_TO_LAUNCH` 상태다.
- `reports/next_goal_action.md`의 P0는 이제 RunPod 생성이 아니라 real-input 세션 5회와 linked qualitative review 5개 수집이다.
- Manual playthrough is still required for final input feel and visual placement, but deterministic vertical slice and input-loop paths now pass.
- Character cast sprite is placeholder until RunPod LTX output is accepted.
- Reel spin is currently code-driven, which is stable enough for this slice.
- Completion audit is expected to remain incomplete until RunPod assets replace placeholders and real-input playtest sessions reach 5/5.
- RunPod receiver는 아직 `no_source` 상태다. Required Download Naming Rules는 준비됐지만 downloaded raw PNG source가 적용되지 않았다.
- real-input sample은 아직 0/5다. manual card가 실행/리뷰 흐름을 분리했지만 실제 플레이 세션과 linked review 증거는 아직 필요하다.
- `reports/manual_playtest_run.md` currently shows 5 remaining real-input sessions.
- `reports/playtest_telemetry_summary.md` currently asks for one real-input full loop and a check that compact HUD/context cues explain tension, slack, hookset, and fish behavior responses.
- `reports/playtest_sessions_real_input.csv` now includes pattern/depth/side fields for spreadsheet review once real-input sessions exist.
- `reports/runpod_asset_readiness.md` currently shows 1 ready asset and 3 missing raw-frame jobs: bobber, aquarium prop, and character cast.
- `reports/goal_dashboard.md` and `reports/completion_audit.md` currently show RunPod receiver as `WAITING`, meaning no downloaded raw PNG output source has been applied yet.
- `reports/manual_playtest_preflight.md` currently allows launch but warns that final asset visuals are pending.
- `runpod_jobs/vertical_slice_assets/source_images/` currently contains the three required source PNG seeds generated from the existing Godot sheets.
- `runpod_jobs/vertical_slice_assets.zip` has been generated for direct upload/handoff.
- `reports/runpod_output_import.md` now warns when the upload handoff bundle is passed as the import source instead of a downloaded RunPod output folder.
- `reports/runpod_output_import_zip_dry_run.md` confirms the upload handoff zip is not mistaken for downloaded raw output.
- `reports/runpod_bundle_validation.md` currently passes for all three missing asset jobs.
- `reports/manual_playtest_run.md` now includes a qualitative review section and score command template.
- `reports/manual_playtest_review_summary.md` currently has 0 reviews and asks for a manual playtest with score and note.
- `reports/polish_priority_plan.md` currently marks real-input sample collection and placeholder asset replacement as P0.

## Severity

- S0: none observed.
- S1: manual full input feel verification still pending, but deterministic success and failure loops pass.
- S2: placeholder assets are functional but not final quality.
- S3: UI still needs compact polish pass after full playthrough.

## Gameplay feel score

- input responsiveness: 3/5 pending manual feel pass
- fishing readability: 4/5 bobber cue, reel indicator, behavior-aware compact context cue, and failure labels are wired
- fight tension: 4/5 scripted balance simulation is in target range, real-input balance pass pending
- reward clarity: 4/5 aquarium income and bonus text exposed
- aquarium motivation: 3/5 set bonus exists, presentation pass pending
- aquarium motivation note: reward summary now exposes why exhibiting fish matters, but real play motivation still needs manual review
- visual polish: 2/5 asset path exists, final RunPod assets pending

## Next fixes

- RunPod에서 남은 `bobber_bite`, `aquarium_prop`, `character_cast`는 bundle manifest/README가 가리키는 `*_v03_runpod_safe.json` workflow를 실행하고 raw PNG를 교체한다.
- RunPod bundle README의 `required`와 `final min frames`를 확인해 bobber/prop은 4장 이상, character cast는 8장 이상 확보한다.
- 다운로드 후 `python tools\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict`로 raw PNG를 먼저 수신한다.
- receiver가 통과하면 `manual_playtest_preflight.py --refresh`와 `run_manual_playtest.py --require-review-before-launch --assert-new` 순서로 실제 입력 검수를 진행한다.
- `reports/runpod_output_import.md`에서 required 항목의 `matched/min`과 `insufficient_frames`가 없는지 확인한다.
- `reports/runpod_output_import.md`에서 required 항목의 `quality`가 `pass`인지 확인한다. `quality_review`는 같은 동작 반복이나 크기 불일치 의심, `quality_failed`는 재생성 대상이다.
- one-command handoff를 쓸 때는 `reports/runpod_to_godot_assets.md` 상단의 `Required import missing/insufficient`도 0인지 확인한다.
- 에셋 교체 후 `reports/sprite_quality_report.md`에서 정지 프레임이나 metadata mismatch가 없는지 확인한다.
- 실제 입력으로 캐스팅, 훅셋, 파이팅, 랜딩, 수족관 전시를 녹화/검토한다.
- 실제 플레이 직후 `--score input=...,readability=...,fight=...,reward=...,aquarium=...,visual=... --review-note "..."`로 정성 손맛 리뷰를 남긴다.
- 실제 플레이 직후 `--check cast=pass,hud=pass,tackle=fail,cue=pass,pattern=fail,result=pass,aquarium=na,reward=na`로 체크리스트 결과도 함께 남긴다.
- 기록할 값이 애매하면 `reports/manual_review_command_suggestion.md`의 초안 명령을 열어 수정해서 사용한다.
- `reports/manual_playtest_review_summary.md`의 낮은 점수 항목을 다음 polish 우선순위로 사용한다.
- `reports/polish_priority_plan.md`를 다음 작업 순서의 단일 기준으로 사용한다.
- `reports/next_goal_action.md`에서 지금 바로 실행할 1순위 명령을 확인한다.
- `reports/runpod_environment_repair_guide.md`에서 missing Deno LTX node의 로컬 후보와 no-local-candidate 항목을 확인한다.
- RunPod에서 Deno LTX 노드가 없으면 `runpod_jobs/custom_nodes/runpod_custom_nodes.zip`을 ComfyUI `custom_nodes/`에 풀고 재시작한 뒤 `/object_info`를 다시 받는다.
- 한 파일로 올릴 때는 `runpod_jobs/upload_pack/runpod_upload_pack.zip`을 사용하고 내부 `START_HERE.md`를 따른다.
- RunPod에서는 bundle manifest/README가 가리키는 `*_v03_runpod_safe.json` workflow를 우선 실행한다.
- 낚시터 준비 패널의 `실플레이 n/5`가 5/5가 될 때까지 smoke가 아닌 실제 조작 세션을 쌓는다.
- 낚시터 준비 패널의 `다음 검수`를 보고 이번 세션에서 전체 루프, 실패 이유, 수족관 보상, 장력/느슨함 가독성 중 무엇을 확인할지 정한다.
- 낚시터 준비 패널의 `에셋` 섹션에서 `임시`로 표시되는 항목이 RunPod 결과물로 교체됐는지 확인한다.
- `python tools\run_manual_playtest.py`로 실제 입력 세션 증가량과 telemetry summary를 함께 기록한다.
- `reports/manual_playtest_run.md`의 checklist와 new/recent session briefs로 누락된 검수 항목을 확인한다.
- 수동 플레이 후 `tools/analyze_playtest_telemetry.py`로 실패 원인과 장력 곡선을 확인한다.
- 필요하면 `reports/playtest_sessions_real_input.csv`를 열어 세션별 장력/느슨함/줄풀림/타격 성공률을 표로 비교한다.
- pattern별 손맛은 `reports/playtest_telemetry_summary.md`의 `Pattern Breakdown`과 CSV의 `fish_pattern`, `max_fish_depth`, `max_abs_fish_side` 필드로 비교한다.
- `reports/playtest_telemetry_summary.md`의 Risk Flags와 Tuning Notes로 UI 가독성 문제와 장력/슬랙 수치 문제를 먼저 구분한다.
- 결과 피드백이 다음 시도에서 릴/드래그/훅셋 행동을 바꾸게 만드는지 확인한다.
- 성공 피드백이 실제 수족관 탭 이동과 `V` 전시 흐름을 충분히 알려주는지 실제 입력으로 확인한다.
- danger time이 길면 지속 압박을 낮추고, max line-out이 높으면 드래그/줄풀림 cue를 먼저 점검한다.
- 수동 플레이 5회 이상 후 `--assert-targets`가 통과하도록 파이팅 수치를 조정한다.
- 매 패스 종료 전 `python tools\run_verification.py`를 실행한다.
- 최종 완료 전 `python tools\run_verification.py --strict-assets --assert-targets`를 통과시킨다.
- 완료 여부는 `python tools\completion_audit.py` 결과의 blocker가 0개인지로 확인한다.
- 전투 HUD를 더 작고 선명하게 정리한다.
- active tackle HUD가 물 화면을 가리지 않는지 실제 해상도에서 확인한다.
- `user://playtest_sessions.jsonl` 로그를 기준으로 장력/느슨함 밸런스를 조정한다.
## 2026-05-31 Generated Static Asset Pass

- Build/date: 2026-05-31 static image_gen integration pass.
- What changed: image_gen source art was added for the overworld tileset, map prop atlas, river/lake/sea fishing backgrounds, aquarium room background, HUD sheet, and gear icons. The overworld map now uses generated PNG tiles/props via `fishery_overworld_tilemap_v03.json`; first-person fishing selects generated backgrounds by habitat; aquarium prefers the generated room background.
- How to run: `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --tilemap-smoke`.
- Tested scenarios: Python static asset/tilemap/context tests, Godot tilemap smoke.
- Observed problems: background and UI assets need visible play review for crop/scale and HUD overlap; remaining rod/hand/reel/ripple graphics are still drawn primitives.
- Severity: S2 visual composition polish still pending; no S0/S1 issue found in smoke tests.
- Gameplay feel score: input responsiveness unreviewed, fishing readability 4/5 expected from stronger backgrounds but needs visible play, fight tension unchanged, reward clarity unchanged, aquarium motivation 4/5 visual background improved, visual polish 3/5 and improving.
- Next fixes: visible Godot run, HUD icon wiring, generated UI sheet slicing into actual HUD controls, replacement of remaining primitive fishing feedback with sprite assets.

### Follow-up Visual Pass

- Snapshot evidence: `reports/visual_snapshots_generated_pass_5`.
- Added generated gear icons to active fishing HUD.
- Added generated first-person rod/hand/reel parts to casting and fight screens.
- Added generated HUD gauge/cue parts and generated hookset/ripple VFX.
- Current feel note: fishing screen now reads much more like a raster game scene. The rod scale and hookset VFX strength still need live input tuning.

### Menu And Collection Production Pass

- Snapshot evidence: `reports/visual_snapshots_generated_pass_12`.
- Added generated raster backgrounds for the main menu and collection screens.
- Main menu now has a stronger lakeside production-art first impression while keeping the left side readable for title/buttons.
- Collection cards now sit on the right-hand page of the generated book background instead of covering the illustrated aquarium page.
- Added generated menu button/focus/status UI and generated collection card/badge UI, using `preserve_aspect` postprocessing to avoid warped UI cells.
- Tested: `python -m pytest tests\test_process_static_generated_assets.py tests\test_tilemap_assets.py tests\test_gameplay_asset_context.py -q` now reports 11 passed, plus `--main-menu-smoke`, `--screen-asset-context-smoke`, and `--visual-snapshot-smoke`.
- Remaining visual issue at this stage: top navigation, right helper panels, and aquarium overlay were identified as the next P0 visual targets.

### Global Chrome And Aquarium Overlay Pass

- Snapshot evidence: `reports/visual_snapshots_generated_pass_16`.
- Added generated top navigation/right helper/bottom bar chrome from `ui_global_chrome_v01`.
- Added subtle generated aquarium water shimmer, surface, bubbles, and reward bar overlay from `aquarium_tank_parts_v01`.
- Constrained aquarium fish and prop sprites to the visible tank bounds.
- Tested: `11 passed`, `--screen-asset-context-smoke`, and `--vertical-slice-smoke`.
- Remaining visual issue: map terrain repetition and primitive map player are now the most obvious P0 artifacts in the snapshot set.

### Overworld Map Asset Pass

- Snapshot evidence: `reports/visual_snapshots_generated_pass_23`.
- Added `map_player_walk_v01` to replace the primitive map player marker.
- Added `map_tiles_fishery_v02` and promoted runtime map loading to `fishery_overworld_tilemap_v06.json`.
- Tested: `python -m pytest tests\test_process_static_generated_assets.py tests\test_tilemap_assets.py tests\test_gameplay_asset_context.py -q` reports `11 passed`; Godot `--tilemap-smoke` and `--screen-asset-context-smoke` pass.
- Observed problem: v02 improves the old generated terrain pass, and v06 avoids the rejected v05 checkerboard-water issue, but large grass/water regions still show visible repetition. Next polish should tune map layer variation and prop scale/y-sort instead of claiming the map is visually final.
- UI note: the fishery idle right panel is now more compact, reducing world-view obstruction while keeping equipment/recent-result context visible.

### First-Person Rod And Hookset Visual Pass

- Snapshot evidence: `reports/visual_snapshots_generated_pass_24`.
- Lowered and reduced generated rod/hand/reel parts so casting, hookset, and fight screens keep more water and bobber space readable.
- Retuned hookset VFX draw sizes so the splash is clearer without turning the bobber timing cue into a large effect.
- Tested: targeted Python tests `11 passed`, Godot `--screen-asset-context-smoke`, `--ui-cue-smoke`, and `--vertical-slice-smoke`.
- Remaining issue: rod bend, line tension thickness, and hookset timing feel still need real-input review, because snapshot evidence proves composition but not handfeel.

## 2026-06-01 Agent Input Drag/Rod Lift Review Pass

- Build/date: 2026-06-01 pass 56, agent-controlled real-input telemetry review.
- What changed: the headless real-input actor now exercises rod lift during dive/deep fish states and adjusts drag through the same runtime `adjust_drag()` path when tension or line-out pressure demands it.
- How to run:
  - `Godot_v4.6.2-stable_win64_console.exe --headless --path godot_fishing_aquarium -- --agent-input-batch --telemetry-path=reports/agent_input_pass_56_final_sessions.jsonl`
  - `python tools/analyze_playtest_telemetry.py --input reports/agent_input_pass_56_final_sessions.jsonl --output reports/agent_input_pass_56_final_summary --source real_input`
- Tested scenarios: six agent-controlled `real_input` sessions across steady/dash/dive fish, including catches, overdrag failures, and line break failure.
- Observed results: catch rate 50.0%, average fight duration 14.83s, average max tension 99.13, average rod lift time 2.13s, drag adjustments 62.
- Severity: no S0/S1 issue found. Dash fish still intentionally threaten overdrag/line-out and need human feel review before further softening. Remaining S3 risk is whether the repeated post-catch `Tab,V,G` reward cue is noticed.
- Gameplay feel score: input responsiveness 4/5 from automated input path coverage; fishing readability 4/5; fight tension 4/5; reward clarity 3/5 pending human review; aquarium motivation 3/5; visual polish 3/5.
- Next fixes: use a visible/manual play session to judge whether `수족관 탭에서 V 전시 또는 G 판매` is noticed quickly enough. If overdrag or dive line-break feels unfair after cue review, tune punishment timing or burst tension.

## 2026-06-01 Post-Catch Reward Cue Polish

- Build/date: 2026-06-01 pass 57, post-catch reward handoff polish.
- What changed: after a catch returns the player to the map, a compact bottom-center badge now shows `Tab 수족관 · V 전시 +...G/s · G 판매 ...G`. The top status line was shortened to `포획 · 보상 선택 대기 · 리뷰: 보상` so player-facing text no longer carries internal `result/aquarium/reward` wording across the screen.
- Snapshot evidence: `reports/visual_snapshots_generated_pass_57/04_reward_cue_map.png`.
- Tested scenarios: vertical slice catch flow, aquarium reward smoke, screen asset context smoke, and text-fit smoke.
- Observed results: the reward action is now visible in the play context immediately after catching, while the aquarium screen still keeps the detailed compact reward summary under the tank.
- Severity: no S0/S1 issue found. Remaining S3 risk is still human judgement: verify during visible play that the badge is noticed and that the bottom HUD does not compete with it.
- Gameplay feel score: reward clarity moves from 3/5 expected to 4/5 pending human play review; visual polish unchanged at 3/5 until visible play confirms placement.
- Next fixes: review the pass_57 snapshot and then run a visible/manual catch to confirm whether players move to Tab/V/G without reading side-panel text.
