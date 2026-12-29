# B1 — 안개골 고사리 GPU 컬링 시험 (실험 전용)

기준 `9758d4ebfef61e3c371f69aa0144d4dfa361b96a` / stock Godot 4.8 공식 `6b1d9928d`, Windows x64 Forward+. 원래 ScanCover 셀/2단계 메시·재질·배치·거리·그림자·반사와 기능을 유지하고 개체별 GPU 프러스텀 압축만 시험한다. 기본 게임에는 자동 활성화하지 않는다. 실기 전 성능 및 시각 합격 주장을 하지 않는다.

## 지금 검증된 것 / 검증할 것

- 클라우드 실제 Godot 4.8: `--cpu-only` 16/16,  `--guard-only` 26/26. 후자는 통합 후보의 실제 GDScript를 미니 프로젝트에서 로드하여 헤드리스 거부/복구 및 실제 통합 코드의 row-scaled pose, 근·중경 원본 바이트 일치, WPO 경계, 잘못된 shear 거부와 local plane 패킹 확인. 삼각형 수·렌더 시간·사용자 체감 검증이 아니다.
- 공식 Godot 4.8의 별도 작은 Forward+ 프로젝트에서 GLSL import 성공, compute SPIR-V 13,440B·compile error 0 확인. 이 소스-only 환경에는 실제 LFS 자산·Vulkan GPU가 없으므로 `--live`, 실제 Boot/F8, GPU buffer 및 PresentMon은 실행하지 않았다. Linux CPU나 스크린샷만으로 Windows RTX 결과라고 해석하지 않는다.
- `--live`: 원본 ScanCover_fern_ 멀티메시의 원본 메타/배치 버퍼/재질·LOD·layers·static collision·RNG를 비교한다. 디버그 readback마다 양 프러스텀 union의 CPU 독립 오라클로 visible count, 각 surface 명령의 instanceCount, 전체 12-float transform multiset, 원본 버퍼 및 카메라 plane을 대조한다. 바람 여유 계산은 통합 모듈의 별도 증명을 읽는다. 시점 12개, 연속 급회전 및 프러스텀 기록 대조, TAA·FSR2 기본 복귀, 재부착/장소 해제까지 검사. 디버그 readback은 실측 회차와 분리한다.
- 이 모듈은 소스 `ScanCover_fern_*` 이름/laid 메타가 실제로 잡힌 부분만 시험한다. 이름 충돌/자동변경으로 미선택된 것은 원본 유지; `replaced_nodes/source_instances/skipped` 수를 그대로 보고한다. 실제 맵 전체를 바꿨다고 하지 않는다.

## B1 통합 안전 경계

- 원본 `ScanCover.spread`의 level 0 `WaterBlocks.laid` 메타가 같은 셀 level 1에 쓰인 원본 변환과 동일한 것을 이용한다. CPU 변환을 12-float 행 형식 그대로 한 번 pack하고 별도 immutable SSBO에 올린다. 프레임마다 원본 GPU readback/CPU 개체 순회/업로드는 하지 않는다. 진단 모드에서만 원본 GPU 버퍼와 byte multiset 대조한다.
- 공식 `understory/fern.glb.import`의 내장 LOD 생성 OFF를 가드한다. 기존 셀 LOD 거리 및 같은 재질은 그대로이며, TreeScan의 vertex/alpha scissor 때문에 엔진 shared shadow-mesh 경로도 선택되지 않는다. 원본 shadow-only 및 cast-shadow 대상은 건드리지 않는다.
- WPO sphere: 실제 source basis는 row 또는 column orthogonality 및 singular-value 범위 확인, 바람의 보수적 최대값(gust≤1, 실제 rain≤.9)을 사용한다. X/Z 회전, nonuniform scale 반영한 개체별 scale ratio의 셀 상한으로 면 바깥 이동까지 커버한다. 원래 셀 AABB는 대칭으로만 확대하여 LOD 거리 중심을 유지한다.
- 프레임 전 main+mirror 실제 camera frustum 합집합. TAA/temporal upscale(예: FSR2), motion-vector compositor, 추가 카메라/반사 프로브, 설정/원본 변경/바람 한도 이탈 시 원본으로 되돌린다. 원본 및 destination을 같은 프레임에 중복 노출하지 않도록 GPU setup/dispatch failure latch 및 복원 경로 도입. 기존 품질 옵션은 바꾸지 않는다.
- GPU 작업은 stock main RD의 storage/indirect dependency 추적만 사용한다. reset→cull→finalize compute barrier; 모든 surface command의 instanceCount만 갱신. 별도 RD submit/sync 없음. GPU 실행, Vulkan validation 및 실제 빠른 회전/반사/비 화면 비교는 Local 검증 필수.

## Local 사용법 (별도 워크트리, 테스트 세이브만)

1. 기준 커밋과 B1 후보 파일을 받는다. 다른 작업과 독립된 워크트리, 실제 Git LFS·import 완료, 기존 사용자 프로필은 절대 쓰지 않는다.
2. 시험 워크트리에만 기존 파일을 덮지 **않고** `fishing_3d/override.cfg`를 임시 생성한다. 검증마다 고유한 이름 `B1QA-날짜-회차`를 사용한다. 이 파일은 커밋하지 않는다.

   ```ini
   [application]
   config/use_custom_user_dir=true
   config/custom_user_dir_name="B1QA-20261229-A1"
   ```

   아래 `--profile-tag`와 동일해야 한다. 하네스가 실제 `user://` 마지막 폴더명을 로그로 확인하고 일치하지 않으면 실행을 거부한다. 초기 작업폴더/프로필에 같은 이름이 없는지 별도 확인한다.
3. Windows 공식 Godot 실행파일과 프로젝트 절대 경로를 지정하고, `--rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080`을 사용한다. 실제 렌더 자동 시험은 저장소의 `tools/hidden.ps1`로 사용자의 포커스/마우스를 빼앗지 않는다. `++` 구분자 뒤는 사용자 인자다.

   ```powershell
   $G = "C:\tools\Godot_v4.8-stable_win64.exe"
   $P = (Resolve-Path .\fishing_3d).Path
   $Out = (Join-Path (Get-Location) "builds/captures/B1-Mist")
   New-Item -Force -ItemType Directory $Out | Out-Null
   pwsh "$P\tools\hidden.ps1" 1800 "$Out\live.log" $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverTrial.gd ++ --live --profile-tag=B1QA-20261229-A1
   ```

4. 실제 플레이 화면에서 사람이 직접 A/B하고 싶을 때만 아래처럼 화면이 보이는 실행을 한다(자동 실기와 구별). 제목 화면 이후 물안개 계곡을 선택하고 이동이 가능한 상태에서 1초 이상 기다린다. **F8** ON/OFF, **F9** 원본 강제 복원, **F10** 상태 로그. 처음부터 OFF. `active=true`가 아니면 B가 아니다. 장소/카메라 바뀌면 자동으로 복원한다. 탭 전환·게임 메인 메뉴·수족관·타 맵에서 켠 결과는 정식 합격 판정이 아니다.

   ```powershell
   & $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverTrial.gd ++ --play --profile-tag=B1QA-20261229-A1
   ```

   F9 후 기존 고사리가 보이는지, 다시 F8이 되는지, 맵 왕복 시 원본 배치인지, 잘못된 장소에서 켜지지 않는지 확인한다. 임시 override.cfg는 작업 종료 뒤 해당 실험에서 생성한 것만 정리.

## 성능·시각 A/B

동일 9758d4eb 기반 후보 코드(옵션만 다름), 동일 장비/해상도/품질/날씨·세이드, 동일한 원본 asset import·프로필 상태. A=OFF, B=ON; 같은 측정 구간을 ABBA 순서로 최소 5쌍. cold/첫 지도 진입과 warm/재방문은 분리한다. 프레임 레이트/PresentMon, GPU Frame Time/VRAM/GPU Busy, CPU frame p95 / GPU timestamp, 간접 명령 수와 오버헤드, 원본/교체 배치 수를 보고한다. A/B 차이가 없는 버텍스 및 프레임이면 성과로 부르지 않는다.

`--bench=off` 또는 `--bench=on`, 각 시점 120프레임 워밍업 + 300프레임 측정, 12개 고정 시점(기존 look/views/mist_valley.json). 내부 GDScript frame time은 PresentMon이 아니다. readback/debug snapshot 호출이 없으며 `--out=...` 캡처는 타이밍 종료 뒤에만 만든다. 각 회차마다 동일 조건의 새 임시 프로필 또는 동일한 warm-cache 복제본을 준비하고 `override.cfg` 및 `--profile-tag` 일치.

```powershell
pwsh "$P\tools\hidden.ps1" 1800 "$Out\A1.log" $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverTrial.gd ++ --bench=off "--out=$Out\A1" --profile-tag=B1QA-20261229-A1
# 동일한 조건을 복제한 B1용 프로필 태그로 바꾼 뒤
pwsh "$P\tools\hidden.ps1" 1800 "$Out\B1.log" $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverTrial.gd ++ --bench=on "--out=$Out\B1" --profile-tag=B1QA-20261229-B1
```

- 필수: GPU 진짜 실행, 디버그 오류 0, shader compile 오류 0, 누락/중복 0, indirect surface마다 count 정확, 원래 pose/mesh/material/LOD/충돌·RNG 그대로. 빠른 회전·이동·거울 물가·고사리 근접/비·노을·낮 조건에서 팝·깜박임·멀리 있는 반사의 사라짐 없어야 함. 12개 카메라 외 실제 보행/급회전 영상도 독립 검수.
- 성능 기준(제안): 5쌍 warm에서 GPU time 중앙값 ≥0.30ms 또는 ≥5% 절감(둘 중 하나), PresentMon p95 회귀는 측정 오차 내(≤0.20ms 또는 ≤2% 중 더 엄격한 한계), 12개 시점 중 어떠한 대표 시점에서도 지속적인 프레임·메모리 회귀, 첫 진입 PSO 악화, VRAM 누수 없음. 5회 ON/OFF·지도 왕복 후 유휴 안정 메모리 확인.
- 이득이 작거나 측정 오차라면 HOLD. TAA/FSR2 및 추가 카메라 등의 fallback은 실패 없이 원본 유지해야 함. 기존 셀 거리 판정을 보존하는 B1만 다루며 per-instance LOD·새 임포스터·전체 맵 확대는 별도 승인과 실측.
