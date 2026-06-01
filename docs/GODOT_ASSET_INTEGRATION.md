# Godot 에셋 통합 메모

## 목표

1차 vertical slice에서는 ComfyUI/LTX에서 만든 raw PNG 프레임을 후처리한 뒤 Godot에서 안전하게 표시한다. 에셋이 없거나 metadata가 깨져도 기존 도형 fallback이 계속 동작해야 한다.

현재 작업 목표는 두 단계로 고정한다.

1. 1차: `RunPod LTX raw PNG -> sprite sheet -> Godot 표시 -> 낚시 1회 -> 가방/수족관 전시`까지 닫힌 vertical slice.
2. 2차: 실제 입력 5회 이상을 기준으로 낚시 손맛, compact HUD/context cue, 성공/실패 피드백, 수족관 보상 동기, 밸런스 telemetry를 polish.

## 구조

- `res://scripts/assets/AssetDB.gd`
  - sprite metadata JSON을 읽는다.
  - `asset_key`로 texture, cell size, frame count, fps를 반환한다.
  - 로드 실패 시 빈 Dictionary를 반환한다.
- `res://scripts/assets/SpriteSheetAnimator.gd`
  - `Sprite2D.region_rect`를 사용해 sprite sheet frame을 갱신한다.
  - texture filter는 nearest로 고정한다.
- `res://scripts/Main.gd`
  - 기존 `_draw()` 기반 화면을 fallback으로 유지한다.
  - `SpriteAssetLayer`에 수족관 물고기, 수족관 장식, 찌 입질, 전투 물고기 sprite를 얹는다.
  - 전투 중 릴 감기 상태는 code-driven reel indicator로 표시한다.
- 낚시 완료/실패 세션은 `user://playtest_sessions.jsonl`에 JSON Lines로 저장한다.
- `--vertical-slice-smoke` user arg로 자동 vertical slice 검증을 실행한다.
- `--aquarium-reward-smoke` user arg로 전시 후 수익/매력/다음 목표/행동 안내가 실제로 연결되는지 검증한다.
- `--input-loop-smoke` user arg로 캐스팅/입질/훅셋/랜딩 함수 경로를 자동 검증한다.
- `--ui-cue-smoke` user arg로 낚시 중 side panel visibility와 context cue 상태를 자동 검증한다.
- `--balance-sim-smoke` user arg로 scripted fight를 여러 번 돌려 성공/실패가 모두 가능한지 확인한다.

## 현재 asset key

Godot와 audit 도구는 `res://assets/sprites/ASSET_MANIFEST.json`을 공유한다.

| asset_key | metadata |
|---|---|
| `fish_golden_carp_swim` | `res://assets/sprites/fish/fish_golden_carp_swim_ltx_96x48_4f_v03.json` |
| `fish_carp_swim` | `res://assets/sprites/fish/fish_carp_swim_64x32_4f_v06.json` |
| `bobber_basic_bite` | `res://assets/sprites/bobber/bobber_basic_bite_32x32_4f_v02.json` |
| `aquarium_plant_idle` | `res://assets/sprites/aquarium/aquarium_plant_idle_48x48_4f_v02.json` |
| `char_player_cast` | `res://assets/sprites/character/char_player_cast_64x64_8f_v02.json` |

## Fallback 원칙

- fish metadata가 없으면 `_draw_fish()` 도형 렌더링을 사용한다.
- bobber metadata가 없으면 기존 원형 찌를 그린다.
- prop metadata가 없으면 수족관 기본 배경만 표시한다.
- RunPod 생성 에셋이 들어오면 같은 파일명 규칙과 metadata 구조로 교체한다.

## 검수 체크리스트

- `python tools\verify_godot_asset_integration.py --strict`가 `reports/godot_asset_integration.md`를 만들고 PASS하는가.
- `ASSET_MANIFEST.json`, `AssetDB.gd`, `Main.gd`의 vertical slice asset key 목록이 서로 어긋나지 않는가.
- Godot headless 로드가 성공하는가.
- `--vertical-slice-smoke` 실행이 `VERTICAL_SLICE_SMOKE_OK`를 출력하는가.
- `--aquarium-reward-smoke` 실행이 `AQUARIUM_REWARD_SMOKE_OK`를 출력하는가.
- `--failure-reason-smoke` 실행이 `FAILURE_REASON_SMOKE_OK`를 출력하는가.
- 수족관 화면에서 prop sprite가 보이는가.
- 전시된 붕어/비단잉어 계열 물고기가 sprite로 보이는가.
- 낚시 `WAITING/HOOK` 단계에서 bobber sprite가 보이는가.
- 전투 중 visibility가 충분할 때 fish sprite가 보이고, 멀거나 깊으면 fallback/실루엣이 자연스럽게 동작하는가.
- FIGHT 중 릴 입력 상태가 `REEL` indicator 회전으로 읽히는가.
- 낚시 중 관리 side panel이 숨겨지고, 하단 context cue가 현재 행동을 짧게 알려주는가.
- 장력 위험, 느슨함, 줄 풀림, 도주 타격 타이밍이 cue 색과 문구로 구분되는가.
- 낚시 완료 후 `user://playtest_sessions.jsonl`에 session telemetry가 누적되는가.
- 에셋 파일을 임시로 빼도 crash 없이 도형 fallback이 동작하는가.

## 자동 smoke 실행

Godot를 실행하기 전, manifest/code wiring을 먼저 확인한다.

```powershell
python tools\verify_godot_asset_integration.py --strict
```

이 검증은 `ASSET_MANIFEST.json`, `AssetDB.gd`, `Main.gd`의 필수 asset key와 실제 metadata/png 로드 가능 여부를 확인한다. RunPod raw PNG를 수신한 뒤에는 `receive_runpod_assets.py --apply --strict`가 이 검증과 full verification을 이어서 통과해야 한다.

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --vertical-slice-smoke
```

검증 범위:

- 필수 sprite metadata/PNG 로드
- 낚시 성공 처리
- 가방 적재
- 성공 telemetry feedback이 수족관 탭 이동과 `V` 전시 흐름을 안내
- 수족관 전시
- 수족관 prop/fish sprite visibility
- 낚시 `WAITING/HOOK` bobber sprite visibility와 `FIGHT` fish sprite visibility
- caught session telemetry 생성

수족관 보상 검증:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --aquarium-reward-smoke
```

검증 범위:

- 가방 물고기 전시 후 가방에서 제거
- 수족관 전시 목록 추가
- `exhibited` metric 증가
- 초당 수익과 매력도 양수 전환
- 수조 아래 reward summary가 수익, 전시 수, 매력, 보너스, 다음 목표, `V/G` 행동을 표시

실패 원인 검증:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --failure-reason-smoke
```

검증 범위:

- `line_break`
- `slack_lost`
- `missed_hookset`
- `overdrag`
- 각 실패 원인의 telemetry 기록
- 각 실패 원인의 사용자 표시 문구

입력 루프 검증:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --input-loop-smoke
```

검증 범위:

- 낚시 포인트에서 캐스팅 충전 시작
- 캐스팅 릴리즈 후 `CASTING -> WAITING`
- 입질 후 `HOOK`
- 훅셋 후 `FIGHT`
- 랜딩 후 가방 적재
- 가방 물고기 수족관 전시
- telemetry `source=input_smoke` 기록

UI cue 검증:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --ui-cue-smoke
```

검증 범위:

- idle 낚시터에서는 관리 side panel 표시
- active 낚시 중에는 관리 side panel 숨김
- 훅셋, 장력 위험, 느슨함, 줄 풀림, 타격, 랜딩 cue 문구 표시

화면별 에셋 배치 검증:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --screen-asset-context-smoke
```

검증 범위:

- 모든 manifest 에셋과 production UI texture 로드
- 맵 화면에서 `char_player_cast`가 플레이어 대체로 보이지 않음
- `AIMING/CASTING`에서만 캐스팅 컷인 표시
- `WAITING/HOOK`에서만 찌 에셋 표시 및 입질 pulse 적용
- 전투 물고기가 거리/수심에 따라 선명도와 크기를 낮춤
- 수족관에서 fish sprite와 `aquarium_plant_idle` 표시
- 에셋 검수 화면이 manifest 에셋을 모두 나열하고 runtime sprite를 남기지 않음

밸런스 시뮬레이션 검증:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium' -- --balance-sim-smoke
```

검증 범위:

- 여러 물고기 difficulty/pattern에 대해 scripted fight 실행
- `source=balance_sim` telemetry 기록
- 성공과 실패가 모두 발생하는지 확인
- 실제 손맛 판정은 아니므로 최종 밸런싱에는 `real_input`만 사용

## 통합 검증

아래 명령은 Python 테스트, Godot 에셋 감사, 성공 루프 smoke, 수족관 보상 smoke, 입력 루프 smoke, UI cue smoke, 밸런스 시뮬레이션 smoke, 실패 원인 smoke, telemetry summary 생성을 한 번에 실행한다.

```powershell
python tools\run_verification.py
```

수동 플레이 로그가 5회 이상 쌓이고 RunPod 에셋 교체가 끝난 뒤에는 최종 게이트를 강제할 수 있다.

```powershell
python tools\run_verification.py --strict-assets --assert-targets
```

completion audit까지 실패 조건으로 묶는 최종 완료 확인:

```powershell
python tools\run_verification.py --strict-assets --assert-targets --strict-completion
```

출력:

- `reports/verification_summary.json`
- `reports/verification_summary.md`
- `reports/balance_sim_summary.json`
- `reports/balance_sim_summary.md`
- `reports/verification_telemetry.jsonl`
- `reports/completion_audit.json`
- `reports/completion_audit.md`

`run_verification.py`가 만드는 smoke/simulation telemetry는 `reports/verification_telemetry.jsonl`에 격리된다. 실제 플레이 밸런싱 파일인 `user://playtest_sessions.jsonl`과 섞지 않는다.

현재 목표가 완전히 끝났는지 확인:

```powershell
python tools\completion_audit.py
```

이 명령은 placeholder 에셋, missing 에셋, RunPod required frame 부족, 수동 플레이 로그 부족, 목표 밸런싱 실패를 명확한 blocker로 표시한다.

## 에셋 감사

```powershell
python tools\audit_godot_assets.py
```

placeholder가 하나라도 남아 있으면 실패 처리:

```powershell
python tools\audit_godot_assets.py --fail-on-placeholder
```

출력:

- `reports/godot_asset_audit.json`
- `reports/godot_asset_audit.md`

`source_type`이 `placeholder`인 항목은 RunPod raw frame으로 교체해야 하는 임시 에셋이다. 게임 안 낚시터 준비 패널에서도 같은 항목이 `임시`로 표시된다. `OK`처럼 일반 성공 상태로 표시하지 않도록 smoke가 검증한다.

1차 vertical slice 필수 에셋만 엄격히 검증:

```powershell
python tools\verify_vertical_slice_assets.py --strict
```

출력:

- `reports/vertical_slice_asset_verification.json`
- `reports/vertical_slice_asset_verification.md`

## RunPod Raw 준비도

RunPod에서 생성한 raw PNG가 어느 에셋까지 준비됐는지 확인:

```powershell
python tools\check_runpod_asset_readiness.py
```

누락 raw가 있으면 실패 처리:

```powershell
python tools\check_runpod_asset_readiness.py --fail-on-missing
```

출력:

- `reports/runpod_asset_readiness.json`
- `reports/runpod_asset_readiness.md`

준비된 raw frame은 아래 명령으로 Godot 에셋으로 교체한다.

```powershell
python tools\process_vertical_slice_assets.py --apply
```

특정 에셋만 교체:

```powershell
python tools\process_vertical_slice_assets.py --apply --only bobber_basic_bite
```

raw frame을 처리하고 필수 에셋 검증 리포트까지 한 번에 갱신:

```powershell
python tools\finalize_runpod_assets.py --apply
```

아직 raw가 부족하면 strict 모드는 실패한다.

```powershell
python tools\finalize_runpod_assets.py --apply --strict
```

출력:

- `reports/runpod_asset_finalize.json`
- `reports/runpod_asset_finalize.md`

일반적인 RunPod 다운로드물에는 이 하위 도구를 직접 쓰기보다 `receive_runpod_assets.py`를 먼저 사용한다. receiver가 import, finalize, audit, sprite quality, next action 갱신을 한 번에 묶어서 오래된 raw frame이 실수로 승격되는 상황을 줄인다.

## RunPod Job Bundle

RunPod에 올릴 누락 workflow 묶음을 만든다.

```powershell
python tools\export_runpod_job_bundle.py
```

출력:

- `runpod_jobs/vertical_slice_assets/RUNPOD_JOB_MANIFEST.json`
- `runpod_jobs/vertical_slice_assets/README.md`
- `runpod_jobs/vertical_slice_assets/workflows/*.json`
- `runpod_jobs/vertical_slice_assets/source_images/*.png`

기본값은 아직 raw frame이 없는 에셋만 포함한다. 이미 준비된 에셋까지 모두 넣으려면:

```powershell
python tools\export_runpod_job_bundle.py --include-ready
```

bundle manifest와 README에는 각 job의 `required`, LTX 생성 프레임 수, 최종 sprite 최소 프레임 수가 함께 들어간다. 현재 필수 job은 `bobber_basic_bite`, `aquarium_plant_idle`, `char_player_cast`이며 최종 최소 프레임은 각각 4, 4, 8장이다.
`python tools\validate_runpod_bundle.py`는 workflow/source image/zip 포함 여부뿐 아니라 이 `required`와 `final min frames` manifest field가 zip 안에도 들어갔는지 검증한다.

## RunPod Output Import

RunPod/ComfyUI 결과 폴더를 통째로 내려받은 뒤, variant 이름이 들어간 PNG를 로컬 raw 폴더로 가져온다.

```powershell
python tools\import_runpod_outputs.py --source C:\path\to\downloaded\ComfyUI\output --apply
```

다운로드 zip도 그대로 넣을 수 있다. strict 모드는 필수 에셋의 누락뿐 아니라 최소 프레임 수 부족도 실패 처리한다. 현재 필수 기준은 `bobber_basic_bite` 4장, `aquarium_plant_idle` 4장, `char_player_cast` 8장이다. `fish_golden_carp_swim`은 이미 준비된 선택 교체 항목이라 기본 import 리포트에서는 optional로 표시되며, 직접 `--only fish_golden_carp_swim`을 지정하면 strict 대상이 된다.

```powershell
python tools\import_runpod_outputs.py --source C:\path\to\downloaded\runpod_output.zip --strict
```

특정 에셋만 가져오기:

```powershell
python tools\import_runpod_outputs.py --source C:\path\to\downloaded\ComfyUI\output --apply --only bobber_basic_bite
```

가져온 뒤 하위 단계만 따로 검증해야 한다면:

```powershell
python tools\finalize_runpod_assets.py --apply --strict
```

출력:

- `reports/runpod_output_import.json`
- `reports/runpod_output_import.md`

`runpod_output_import.md`는 각 에셋의 `scope`, `status`, `matched/min`, 매칭된 PNG 예시를 표시한다. 필수 항목에 `missing` 또는 `insufficient_frames`가 나오면 LTX 출력 프레임을 더 받아야 하며, 바로 finalize하지 않는다.

다운로드물 import, sprite sheet 생성, asset audit, sprite quality, completion audit를 한 번에 묶는 기본 경로:

```powershell
python tools\receive_runpod_assets.py --source C:\path\to\downloaded\runpod_output.zip --apply --strict
```

`runpod_to_godot_assets.py`는 receiver 내부/디버그용 하위 경로로 남겨둔다. 일반 handoff에서는 `receive_runpod_assets.py`를 먼저 실행하고 `reports/runpod_asset_receiver.md`의 Required Asset Status를 본다.
`reports/runpod_to_godot_assets.md` 상단에는 import 단계의 required/optional 요약이 함께 표시된다. `Required import missing` 또는 `Required import insufficient`가 0이 아니면 아직 `bobber_basic_bite`, `aquarium_plant_idle`, `char_player_cast` 중 필요한 raw PNG가 부족한 상태다.
`--strict`에서 import가 실패하면 finalize/audit/quality/completion 단계는 `SKIP`으로 기록되고 실행되지 않는다. 이렇게 해야 이전에 남아 있던 raw frame을 실수로 최종 에셋으로 승격하지 않는다.
`python tools\run_verification.py`는 이 handoff를 dry-run으로 다시 실행해 `reports/runpod_to_godot_assets.*`가 오래된 strict 실패 리포트로 남지 않게 갱신한다.

여러 리포트 중 다음에 무엇을 해야 할지 빠르게 확인하려면:

```powershell
python tools\next_goal_action.py
```

출력:

- `reports/next_goal_action.json`
- `reports/next_goal_action.md`

이 리포트는 RunPod 필수 에셋 교체, 실제 입력 5회 수집, 최종 strict gate 중 지금 가장 먼저 해야 할 명령을 우선순위로 정리한다.

## Telemetry 분석

Godot `user://playtest_sessions.jsonl`은 Windows에서 보통 아래에 저장된다.

```text
C:\Users\심보승\AppData\Roaming\Godot\app_userdata\Fishing Aquarium Tycoon\playtest_sessions.jsonl
```

분석 명령:

```powershell
python tools\analyze_playtest_telemetry.py --input "$env:APPDATA\Godot\app_userdata\Fishing Aquarium Tycoon\playtest_sessions.jsonl" --output reports\playtest_telemetry_summary.json
```

목표 범위까지 자동 판정:

```powershell
python tools\analyze_playtest_telemetry.py --input "$env:APPDATA\Godot\app_userdata\Fishing Aquarium Tycoon\playtest_sessions.jsonl" --output reports\playtest_telemetry_summary.json --assert-targets
```

출력:

- `reports/playtest_telemetry_summary.json`
- `reports/playtest_telemetry_summary.md`

이 요약은 catch rate, 평균 전투 시간, 최대 장력, slack time, 실패 원인을 기준으로 다음 밸런싱 작업을 고르는 데 사용한다.
리포트에는 물고기 패턴별 `Pattern Breakdown`도 포함된다. `fish_pattern`, `max_fish_depth`, `min_fish_depth`, `max_abs_fish_side`를 함께 보면서 dash는 좌우 대응이 과한지, dive는 수심/로드 리프트가 읽히는지, erratic은 A/D 추적이 납득되는지 확인한다.
리포트에는 `Sample progress`와 `Next Playtest Focus`도 포함된다. 이 항목은 다음 실제 입력 플레이에서 확인할 우선순위, 예를 들어 입질 가독성, slack 경고, 장력 위험, line-out 압박, 물고기 행동 cue, 수족관 보상 연결을 짧게 정리한다.
Godot 낚시터 준비 패널도 같은 목적의 `다음 검수` 문구를 표시한다. 게임을 켠 상태에서는 패널의 `실플레이 n/5`와 `다음 검수`를 보고 이번 세션에서 캐스팅/입질/훅셋/결과, HUD 가독성, 실패 이유, 수족관 보상 연결 중 무엇을 확인할지 바로 결정한다. 같은 패널의 `에셋` 섹션은 각 sprite를 `RunPod`, `RAW`, `임시`, `누락`, `출처?`로 표시한다.

기본 분석은 `source=real_input` 세션만 포함한다. `--vertical-slice-smoke`와 `--failure-reason-smoke`가 만든 smoke 세션은 작동 검증에는 쓰지만 최종 손맛/밸런싱 목표에는 포함하지 않는다. 모든 로그를 보고 싶을 때만 `--source all`을 사용한다.

스프레드시트에서 세션별 장력/슬랙/줄풀림/타격 성공률과 패턴별 수심/좌우 이동을 직접 보고 싶으면 CSV로 내보낸다.

```powershell
python tools\export_playtest_csv.py
```

출력:

- `reports/playtest_sessions_real_input.csv`
- `reports/playtest_sessions_csv_export.json`
- `reports/playtest_sessions_csv_export.md`

## 수동 플레이 수집

실제 플레이 감각 검증은 smoke로 대체하지 않는다. 아래 명령은 Godot를 일반 창으로 실행하고, 종료 후 `real_input` 세션 증가량과 밸런스 요약을 리포트로 남긴다.
이 명령은 `reports/playtest_sessions_real_input.csv`도 함께 갱신한다.

```powershell
python tools\run_manual_playtest.py
```

Godot를 열지 않고 현재 telemetry만 다시 분석:

```powershell
python tools\run_manual_playtest.py --no-launch
```

기본 목표는 실제 입력 5회이며, 리포트에는 목표 세션 수와 남은 세션 수가 함께 기록된다. 목표 샘플 수를 바꿔 임시 밸런스 패스를 보고 싶다면:

```powershell
python tools\run_manual_playtest.py --target-sessions 10
```

플레이 직후 정성 리뷰를 같이 남기려면 1~5점 점수와 짧은 메모를 붙인다. 점수는 `reports/manual_playtest_run.md`에 표시되고, 입력한 리뷰는 `reports/manual_playtest_reviews.jsonl`에 누적된다.

```powershell
python tools\run_manual_playtest.py --score input=3,readability=4,fight=3,reward=4,aquarium=3,visual=2 --review-note "bite cue readable, slack warning late"
```

체크리스트 항목도 구조화해서 남길 수 있다. 값은 `pass`, `fail`, `na` 중 하나다.

```powershell
python tools\run_manual_playtest.py --no-launch --check cast=pass,hud=pass,tackle=fail,cue=pass,pattern=fail,result=pass,aquarium=na,reward=na --review-note "tackle HUD crowded; pattern cue late"
```

정성 리뷰가 쌓이면 `reports/manual_playtest_review_summary.md`에 평균 점수, 낮은 점수 항목, 최근 메모, 다음 polish focus가 정리된다. 수동으로 다시 요약하려면:

최근 real-input telemetry를 바탕으로 리뷰 명령 초안을 만들 수도 있다.

```powershell
python tools\suggest_manual_review_command.py
```

결과는 `reports/manual_review_command_suggestion.md`에 저장된다.
첫 실제 입력 세션 전에도 이 제안기는 `reports/manual_playtest_preflight.json`의 placeholder 상태를 읽어 `Visual Review Context`를 표시한다. 이 문맥이 `final_visual_blocked`이면 제안된 `visual` 점수는 최종 비주얼 판정이 아니라 fallback 상태 참고값이다.

```powershell
python tools\analyze_manual_reviews.py
```

수치 텔레메트리, 정성 리뷰, completion audit를 합친 다음 작업 우선순위는 아래 리포트에서 확인한다.

```powershell
python tools\build_polish_plan.py
```

출력:

- `reports/polish_priority_plan.json`
- `reports/polish_priority_plan.md`

최소 1개 이상의 새 실제 입력 세션이 없으면 실패 처리:

```powershell
python tools\run_manual_playtest.py --require-review-before-launch --assert-new
```

출력:

- `reports/manual_playtest_run.json`
- `reports/manual_playtest_run.md`
- `reports/playtest_telemetry_summary.json`
- `reports/playtest_telemetry_summary.md`

`manual_playtest_run.md`에는 이번 플레이에서 확인할 `Next Playtest Focus`, checklist, 새로 추가된 real-input 세션 요약, 최근 real-input 세션 요약이 함께 기록된다. 게임 안 낚시터 준비 패널에는 같은 방향의 짧은 `다음 검수` 문구가 표시되므로, 플레이 중에는 외부 문서를 계속 열어두지 않아도 된다.
같은 리포트의 `Asset Visual Review` 섹션은 `reports/sprite_contact_sheet.png`와 asset별 placeholder/RunPod/raw 상태를 보여준다. RunPod 에셋을 교체한 뒤 실제 플레이를 시작하기 전에 이 섹션으로 아직 fallback/placeholder가 남았는지 확인한다.
`asset_visual_review_state=final_visual_blocked` 또는 `asset_placeholder_keys`가 기록된 세션의 `visual` 점수는 `reports/manual_playtest_review_summary.md`에서 provisional visual로만 남고, 최종 `visual_polish` 평균/샘플 수에는 들어가지 않는다. 이런 세션은 조작감, cue 가독성, 보상 흐름 검수에는 사용할 수 있지만 최종 비주얼 polish 증거는 RunPod raw PNG 교체 뒤 다시 기록해야 한다.

현재 1차 목표 범위:

- sessions: 5회 이상
- catch rate: 45~70%
- average fight duration: 8~35초
- average max tension: 45~105
- average slack time: 2.5초 이하
