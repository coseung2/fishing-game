# B3 최종 실험 — 산빛 메인 식생 셀 합치기

기준 #415 exact head `0ed13782e15e478fb80457c3736b56789187ad5c`, Godot 공식 stock 4.8 `6b1d9928d`, Windows Forward+. B2(4,333 노드/37,331 source slots, p50 약 +9ms) 실패 후 **마지막 독립 구조 실험**. 이 숫자는 과거 실패 기준점이지 B3 A/B의 성능 baseline이 아니다. 실제 B3는 반드시 동일 #415 빌드 stock과 비교한다.

## 대상과 원칙

- 산빛 메인 **실제 ScanTree** 20m 셀 중 27/60m의 #415 finer 모델이 완전히 있는 family만 선택. #415 source에 27/92 legacy fallback도 있으므로 강제 전환 금지. 후보는 실제 mesh/material/scenario/레이어/LOD/렌더 속성이 모두 호환되는 종별 family×LOD로 합친다. 보통 수십 그룹, 100 미만을 확인한다. 기존 교차 판·임포스터·새 자산 추가 없음.
- 원본 나무 인스턴스를 숨기는 것만 허용; 원래 노드/laid/mesh/material/렌더 레이어/거리/충돌/RNG/terrain·cover는 유지한다. 그림자·거울·언덕 far group은 완전히 원본. 이름 중복으로 자동 할당된 `@MultiMeshInstance3D@...`도 실제 재질/LOD 기반으로 독립 확인.
- 재배치된 world root/basis는 정확한 float32 원본 값(부호 있는 0만 비교시 동일 취급), 종별 실제 메시와 동일한 색/바람/normal/material. 원본 root.xz hash를 바꾸면 안 된다.
- 모드:
  - **stock**: 원래 플레이.
  - **merged_no_cull**: 합친 그룹에서 27/60 GPU 개체별 exclusive LOD만; 프러스텀은 제외하지 않는 진단 대조.
  - **merged_gpu**: 합친 그룹별 GPU LOD+frustum, 원래 renderer indirect destination에 직접. 3G dispatch, copy 0.
  - **merged_packed**: 같은 그룹/LOD/frustum, 통합 staging; 3 dispatch + 2G GPU→GPU copy. 선택 수를 CPU로 읽어 copy 길이 정하지 않는다. 전체 capacity 복사량 실제 보고.
- stock에서 20m 셀 기준으로 선택된 LOD와 개체 기준 27/60이 다를 수 있으므로 **같은 LOD인 개체/화면 영역**의 픽셀 및 근경 silhouette를 비교; merged_no_cull vs merged_gpu/packed는 동일 개체 LOD 정책이므로 cull이 화면에 없는 것만 제외해야 한다. TreeScan alpha-to-coverage는 stock Godot 4.8 ALPHA pass이며 부분 투명 잎 끝의 depth write가 없을 수 있어, 현재 큰 그룹의 sort pivot 및 unordered compaction은 겹친 잎이나 WaterReal alpha pass의 합성 순서를 바꿀 수 있다. 단순히 alpha scissor라서 order-independent라고 가정하지 않는다. 겹친 수관/waterline, dawn/wet 및 반복 정지 프레임과 급회전/걷기에서 검증. Alpha-to-coverage/겹친 잎 depth tie, 삼각형/개체 draw 순서가 달라졌을 때의 밝기·스파클/움직임을 특히 확인. 의도된 LOD 경계는 픽셀 동일이 아니라 시각 비열등성/팝 없음. no-cull도 세 tier 전체 동시 그리기는 허용하지 않는다.

## 시험 하네스

`GpuCoverB3Trial.gd` — 제품 맵 자체가 아닌 독립 SceneTree 시험. `--cpu-only` 20 checks: 27/60 half-open, 실제 world root vs 로컬 셀, 여러 셀에서 합친 raw transform multiset/실제 중복 누락, 비균일 scale sphere support와 경계. 공식 Godot4.8 headless에서 20/20 통과. 실제 B1/B2/B3/Source 후보 파일 복사본으로 세 모드의 headless guard 포함 29/29 통과, 종료코드0. 실제 렌더/GPU/LFS는 이 환경에서 실행되지 않음.
- `GpuCoverB3SourceTrial.gd`: 동일 mesh/state 셀 병합, 동일 종이지만 다른 lod_bias 또는 mesh RID 분리, 12 source nodes→9 destinations, 8 physical poses/24 LOD slots, auto-name 9, legacy 92m 보존, 원본 visibility/pose 유지, 112B ABI. 공식 4.8 synthetic 41/41, ERROR0. 실제 산빛 coverage와 다른 fixture 수치.
- `python tools/gpu_cover/gpu_trees_b3_cpu_oracle.py`: 별도 120-cell 합성 oracle 339 source main nodes→12 destinations, world 2181 bitwise poses, 8724 LOD+8724 frustum, 19629 AABB, 10000 WPO/flare checks PASS. 공용 compute GLSL은 B2 exact SHA256 0849beca54ff2d89a6509d7e57570b88cab035401ccc038382ae0cddbb64689e; stock 4.8 import SPIR-V 23956B, compile error empty.

- `--guard-only`: 실제 통합 후보가 헤드리스에서 모든 세 모드의 활성화를 거부하고 복구하는지 검사.
- `--diag=merged_no_cull|merged_gpu|merged_packed`: **계측과 반드시 별개로** 실제 산빛 맵의 기존 나무 노드/원래 GPU buffer를 구하고, 각 그룹의 members 전체를 원본 world pose bytes로 다시 구성. 정확 multiset, 27/60 actual tier, 같은 실제 mesh/material species, auto-named 수, 대조 source slots/physical trees 3배, 실제 original member count와 합친 group count, GPU debug original_match, 멀티메시의 간접 surface command count를 확인. CPU 프러스텀 + 거리 독립 오라클, 실제 current eye plane/eye_pos, 가시 단계 중복/누락. 통합 GPU 후보의 original_match와 별개로 하네스가 원본 MultiMesh buffer를 직접 검증한다. 그룹 출처가 모호하거나 누락되더라도 성공하지 않는다.
- 14개 산빛 canonical fixed cameras, 실제 GPU 선정 root에 대해 26.8/26.99/27.01/27.2 및 59.8/59.99/60.01/60.2 왕복, 연속 180° snap turns. 거리 sweep의 카메라는 진단용이고 보행 가능성/게임 동선을 주장하지 않는다.
- active 상태에서 TAA, FSR1, FSR2, 다른 카메라 current, 기존 원본 노드 transform mutation(테스트 씬에만 .03m 후 즉시 원복) 각각 강제하고 원본 노드가 그대로 복구되는지 확인. 재 attach, detach 후 원래 source visibility/poses/raw buffers/mesh/metadata, cover·mirror·shade·far·legacy LOD, static collision/RNG 비교. 지원되지 않는 기능 guard의 비활성 이유를 기록한다. 실제 후보는 GI/SDFGI·VoxelGI·LightmapGI, extra view와 스케일링도 안전 거부한다. 채택 위해 stock 그래픽 품질을 꺼서는 안 된다.
- `--bench=stock|merged_no_cull|merged_gpu|merged_packed`: 실측 전용. 120 warm+300 frame samples/view, frame_active 저비용 bool만 확인, status/perf snapshots 시작/종료만, candidate 도중 fallback/콜백 누락이면 해당 회차 무효. Debug buffer readback 없음. internal frame time은 PresentMon이 아니며, screenshot은 시간 측정 종료 뒤에만. `--motion=static` 기존 14개 시점, `--motion=turn` 첫 시점에서 매 프레임 yaw 180°, `--motion=boundary` 실제 tree root의 27/60 전후 카메라 이동. 마지막 둘은 stress test, 정상 플레이 동선은 별도.
- `--gpu-capture`: 비동기 GPU timing counters 분해 시험 전용. CPU snapshots와 별개로 종료 후 8프레임 추가 기다려 GPU receipt 지연도 따로 기록. GPU ns/표본수/ID를 확인한다. frame ID가 제공되지 않으면 300프레임의 정확한 GPU 경과라고 주장하지 않는다. GPU timestamps가 장치/드라이버에서 제공되지 않으면 N/A. CPU packet time과 GPU time 섞지 않는다.
- `--play`: 실제 Boot/menu 이후 산빛으로 이동, **기본 stock**, **F8** stock→merged_no_cull→merged_gpu→merged_packed→stock, **F9** 무조건 원본 복구, **F10** 상태/카운터 출력. 한 런에 모드 변경은 원본부터 재 attach만 하며 맵은 다시 건축하지 않는다. 타 맵/카메라 바뀌면 복구. 수동 실기만 화면 띄우며 자동 캡처/실측은 숨은 데스크톱.

## Local 실행 (기존 세이브·사용자 PC 간섭 금지)

#415 원본의 실제 LFS/import 후 B3 파일만 있는 독립 워크트리. 그 안에만 아래 임시 `fishing_3d/override.cfg`를 새로 만들고, 실제 디스크에 이전 이름이 없는 고유 테스트 profile로 지정(기존 override.cfg는 덮지 않음).
```ini
[application]
config/use_custom_user_dir=true
config/custom_user_dir_name="B3QA-20261229-A1"
```
실험 하네스가 실제 `ProjectSettings.globalize_path("user://")` 폴더명이 지정된 `--profile-tag`와 정확히 일치하지 않으면 종료한다. 실제 사용자 세이브에 접속·복사·저장하지 않는다. 모드별 cold는 서로 다른 빈 test profile, warm은 동일한 준비 방법/원본으로 복제한 별도 test profile.

```powershell
$G="C:\tools\Godot_v4.8-stable_win64.exe"
$P=(Resolve-Path .\fishing_3d).Path
$Out=(Join-Path (Get-Location) "builds/captures/B3-Sanbit")
New-Item -Force -ItemType Directory $Out | Out-Null
pwsh "$P\tools\hidden.ps1" 1800 "$Out\A1.log" $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverB3Trial.gd ++ --bench=stock --profile-tag=B3QA-20261229-A1 "--out=$Out\A1"
# 같은 조건의 새 B3QA-B1 tag로 override.cfg 및 --profile-tag 변경 후
# --bench=merged_no_cull|merged_gpu|merged_packed / --motion=turn|boundary
# 별도 raw readback 진단: --diag=merged_gpu 또는 --diag=merged_packed
```
```powershell
& $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverB3Trial.gd ++ --play --profile-tag=B3QA-20261229-A1
```
Local 실제 플레이는 F8 전환 후 `active=true`/mode, coverage와 120프레임 워밍업을 확인. 세 번 이상 F8/F9, map leave/re-enter 복구, 커서 포커스/설정 보존 확인. 테스트에서만 생성한 임시 override.cfg는 완료 후 지우고 commit/push하지 않는다.

## 최종 RTX 합격·중단 기준

1. **Same-tier correctness**: 먼저 merged_no_cull↔merged_gpu↔merged_packed에서 개체별 LOD는 동일하므로, 카메라/시드/날씨/시간을 고정한 same-tier 화면에 의도치 않은 픽셀 차이 0 목표. 화면 밖만 frustum cull, 실제로 보이는 수목/반사·그림자/cover는 동일해야 함. 동일 camera path로 2회 A/A 먼저 생성, 시각 전용 `--fixed-fps 60`로 물·안개·바람 변수 통제; 성능 측정에는 사용 금지. 시간에 따라 다른 물·나무의 픽셀은 A/A 차이 영역을 별도 표시. 원래 stock과 merged에서 tier가 실제 다르게 선택된 나무는 별도 비열등성 판단. 급회전/걷기 시 alpha-to-coverage 드로우 순서 변화에 따른 크라운 실루엣 팝·흰 띠·깜박임·노이즈 특히 확인. 시각 검수는 독립 리뷰, 숫자만으로 합격 선언 금지.
2. **실측**: #415 stock 동일 장비/1080p/Forward+ /품질, 5쌍 이상 순서를 교차·균형(ABBA/BAAB, seed 기록; 모드 동일 런의 입력 비교 가능하나 전환 후 warmup). 14개 static 시점, snap-turn/boundary 그리고 실제 플레이 카메라 이동. PresentMon full-frame p50/p95/p99, CPU ms, GPU busy/frame, VRAM steady/peak, 첫 지도/PSO cold 및 warm 별도로. **full-frame p50 ≥1.5ms 단축, p95 회귀 없음**이 채택 필수. A/A 노이즈 범위 먼저 정해 반복된 p95 악화는 실패. GPU stamp만 1.5ms 개선되거나 일부 카메라만 좋아진 것을 합격으로 치지 않는다.
3. 계측은 source physical trees·LOD slots·selected original nodes·auto named·legacy/unproved families·group 수, CPU packet_us(원래 node structural guard 포함) 및 source_guard_us(그 부분만 별도)/enqueue_us/queue_wait_us/render_cpu_us, packet bytes, dispatch×group/복사×group/copy_bytes/draw_commands, GPU compute/copy/total ns와 실제 frame IDs. 시간 구간 중 readback/스크린샷 없음. Direct 3G dispatch, copy0; packed 3 dispatch, 2G copy/capacity bytes. **merged groups가 수십개**인지 먼저 검증하고, 수천 node 검사 비용 때문에 CPU 병목이 남으면 그것도 실패 원인으로 그대로 보고. 동일 원본 subset이어야 mode간 비교 유효.
4. Guard 및 no regress: 모든 원본 선택 nodes 보존·GPU source world multiset exact·누락/중복0·original material/LOD/collision/RNG/shadow/mirror/cover 변경0·fallback 복원 정상. TAA/FSR 활성, 잘못된 카메라, source 변경, 셰이더 오류/지원불가에서는 stock을 유지. 임시 후보가 첫 진입 PSO나 p99/VRAM/수명 주기 누수 악화하면 채택하지 않는다. 이전 B2와 같은 손실이 반복되거나 기준 미달이면 마지막 실험 HOLD/종료, 밀도/품질을 깎아서 맞추지 않는다.

결과 전달 시 정확 #415 기반 후보 SHA, 모드와 실제 coverage, A/A·A/B 반복 CSV/캡처/PresentMon, 장비·드라이버·날씨·시점·warm/cold, GPU 타이밍 지원 여부, 실패/미검증 항목 기록. 제품 파일/베이크/main/PR 변경 및 로컬 PC에서의 자동 실행은 본 독립 워커 범위 밖.
