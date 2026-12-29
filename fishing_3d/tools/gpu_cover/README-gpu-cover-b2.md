# B2 — GPU 식생 컴팩션의 병목과 개체별 실메시 LOD 검증안

실험 전용, stock Godot 4.8 공식판, Windows Forward+. 기존 제품/맵/베이크/재질/충돌/시드/운영 배포를 바꾸지 않는다. 이전 안개골 B1 실측(780배치·17,744 원본 인스턴스, 거의 동일 화면, p95 30.6→35.7ms)은 **성능 실패 기준점**이다. 이 수치를 산빛 B2의 비교 baseline으로 직접 쓰면 안 된다.

## 선택 구조와 비교 대상

| 모드 | 내용 | 비교 |
|---|---|---|
| stock | 기존 렌더링, 원본 모든 셀/거리 | 기준 A |
| b1 | 기존 배치별 compute/파라미터 | 안개골 기존 B1 재현 |
| b1_fast | 공용 카메라 plane + 정적 정보, 배치별 직접 출력 | b1과 같은 셀/메시/가시 결과 |
| packed | 통합 staging/컴팩션 + 각 원래 MultiMesh 간접 출력 복사 | b1_fast 및 b1과 같은 셀/가시 결과 |
| tree_lod | packed에서 산빛 main ScanTree L0/L1/L2만 개체별 27/92m 독점 라우팅 | 산빛 packed 같은 셀 기준과 별도 비교 |

- **A단계 병목 해소**: 안개골에서 동일 소스 그룹/원본 pose/재질/거리로 b1→b1_fast→packed. stock 비교도 포함. 한 모드라도 소스 대상 수나 class가 바뀌면 직접 비교 제외.
- **B단계 시범**: 산빛에서 stock→packed→tree_lod. 3단계 기존 실메시를 쓴다. 27m 미만 L0, 27m 이상~92m 미만 L1, 92m 이상 L2. 개체의 실제 world root 거리(셀 중심 아님), 프러스텀 이전 LOD 하나만 선택. 메인만 바꾸고 별도 ScanTreeMirror/Shade/Far, cover 반사·그림자·기존 LOD는 유지. 보간/dither를 지금 구현했다고 주장하지 않는다.
- B1 동일-tier는 의도된 가시 변화가 없어 같은 시점/시간에서 원본과 *같은 픽셀*을 목표. 동일 카메라/시드/시간에서 b1↔b1_fast↔packed 비교. B2 개체 LOD는 의도된 메시 차이가 있으므로 픽셀 동일성을 강요하지 않고 품질 저하·팝·누락·중복을 별도 판정한다.

## 시험 도구

`GpuCoverB2Trial.gd`는 별도 `SceneTree` 시험 스크립트. 구분:

- `--cpu-only`: 순수 수학 계약 22개. 27/92 양쪽·정확 경계, root와 셀 차이, 미러 union/경계/비균일 scale, 중복을 숨기지 않는 전체 transform multiset.
- `--diag=b1|b1_fast|packed|tree_lod`: 실제 맵 GPU readback **검증 전용**. 원본 source/compact raw label/count/stride, per-surface instanceCount, 독립 CPU sphere/frustum oracle, B2 3단계별 source multiset·한 개체 중복 방지·독점적 선택, 실제 root에 대한 27/92 왕복, 연속 180° snap turn. dedicated mirror/shadow/far node 및 원본 pose/재질/거리/layer/복구 버퍼 비교. `GPU_COVER_B2_DIAG_FINGERPRINT`는 순서에 무관한 가시 transform multiset을 배치별 해시 후 정렬해서 비교. **이 해시가 같은 화면의 증명은 아니다.** LOD 단계별 변화가 의도된 경우 별도 판정.
- `--bench=stock|b1|b1_fast|packed|tree_lod`: 실측 전용. 디버그 버퍼 readback 없음. 매 시점 120 warm + 300 internal frame samples, candidate 상태 확인(락 없는 frame_active bool, status/perf snapshot은 전후만), 누적 counter snapshot 전후 차이. 도중 fallback·mode 불일치·render callback 정지 시 B 결과 무효. `--motion=static` 전체 canonical 시점, `--motion=turn` 같은 시점에서 매 프레임 180° yaw, `--motion=boundary` 실제 산빛 나무 root의 27/92 전후를 부드럽게 이동하는 stress(카메라 스크립트이며 보행 가능성 검증 아님).
- `--gpu-capture`: 후보의 비동기 GPU timestamp 표본을 추가 기록하는 분해용 실험. 실제 프레임 시간 최종 측정은 우선 옵션 OFF로. 종료 후 8프레임 더 기다려 지연 GPU 표본을 별도 출력한다. CPU 카운터는 원래 300프레임 구간 전후만 뺀다. GPU timestamp는 ns 단위이며 대응 frame id/제출 id가 필요하다. 이 ID를 남기고 지연/누락 표본을 기록한다. 대응 ID 없이 8프레임 추가된 합계를 정확한 300프레임 GPU 시간으로 나누지 않는다. Timestamp read 결과는 이미 완료된 GPU 프레임만 사용; buffer sync/submit/forced readback 금지.
- `--play`: 실제 Boot 메뉴에서 정상 낚시 맵 선택. 기본 stock; **F8** stock→b1→b1_fast→packed→stock 구조만 순환, **F11** 산빛에서 packed↔tree_lod만 별도 전환, **F9** 강제 원본복원, **F10** 현재 mode/status/counters. 전환 전 detach, 맵 재건축 없음, 선택 후 `active=true`/mode 확인. 로딩/장소/카메라 바뀌면 OFF. 사용자가 직접 시험할 때만 화면 보이는 실행, 자동 측정은 `hidden.ps1`.

현재 클라우드 Godot 4.8 공식판으로 `--cpu-only` **22/22 통과**, 실제 통합 GpuCoverB1/B2 스크립트 최종 후보와 `--guard-only` **31/31 통과**(4모드 headless 복원·파싱 포함). 별도 stock GLSL import의 RDShaderFile compute SPIR-V 23,956B, compile error 0. shaderc/독립 CPU oracle(`python tools/gpu_cover/gpu_cover_b2_cpu_oracle.py`) 49,692 pose-view 및 1,244 surface-command 검사 오류 0. 실제 integration adapter CPU fixture(`godot --headless --audio-driver Dummy --script res://tools/gpu_cover/GpuCoverB2SourceTrial.gd`): 원본 이름 중복으로 자동 이름 변경된 2개 나무 family + cover pair, 8 nodes / 16 LOD slots / auto-name 3개, 원본 pose multiset 및 112B ABI 통과. 실제 LFS 자산과 GPU가 없는 환경이라 나머지 GPU/실기/성능 경로는 아직 실행하지 않음. 하네스의 live diagnostic schema는 현재 통합 소스를 기준으로 작성했으나, 통합 최종 head에서 실제 GPU 데이터로 검증해야 함.

## 지원 범위와 원본 보호

- 안개골은 이전 B1과 같은 fern source selection만 비교한다. 산빛은 직접 자식의 생성 순서/원본 pose/고정 mesh·shader/LOD 역할을 대조한 complete ScanTree L0/L1/L2 family와 TreeScan 재질의 grass/meadow/fern/shrub/herb/dock ScanCover pair만 적용한다. 이름 중복으로 자동 이름 변경된 source도 동일 role로 잡되, 원래 개체 중복 자체를 제거하지 않는다.
- ScanTreeShade/Mirror/Far 전부, shared-layer cover의 원래 cell 거리·미러 union, hard stone/deadwood/root(원본 숨기면 WaterBlocks gather가 달라질 수 있음), wetland/litter/weed 및 미확인 shader·asset·family는 원본 유지. 이는 모든 ScanCover를 교체했다는 뜻이 아니다. status.coverage에서 실제 선택 tree/cover nodes, LOD slot 수, auto-name 수 및 이름이 확인되는 미선택 원인, 미검증 laid nodes를 보고한다. auto-name 때문에 이름 기준 미선택 수는 하한임을 함께 기록한다.
- stock RD storage uniform은 각 binding에 하나의 RID만 허용한다. packed는 staging에서 각 stock MM으로 full-capacity pose와 indirect-command 2N GPU 복사(visible=0이어도 복사). b1_fast는 공용 view buffer와 직접 기존 output RID, 3N dispatch/복사 0 조건. packed 복사와 barriers가 GPU/CPU를 상쇄할 수 있어 실제 RTX 성능만 채택 근거다.

## 실행 예시 (Local, 기존 세이브 금지)

후보 파일을 적용한 독립 워크트리, 모든 LFS/import 확인, 동일 Godot/RTX 드라이버. 실험용 워크트리에만 **기존 override.cfg가 없을 때** 임시 `fishing_3d/override.cfg`를 만들고 실제 루트 폴더를 고유한 값으로 지정한다. 해당 이름이 디스크에 없음을 사전 확인:
```ini
[application]
config/use_custom_user_dir=true
config/custom_user_dir_name="B2QA-20261229-A1"
```
하네스가 실제 `user://`의 마지막 폴더가 `--profile-tag`와 일치하는지 확인하고 다르면 실행 거부. 개발/실제 게임 저장 파일 복사나 덮어쓰기 금지. 실험마다 새 profile 또는 동일하게 복제한 warm 실험 profile을 사용.

```powershell
$G="C:\tools\Godot_v4.8-stable_win64.exe"
$P=(Resolve-Path .\fishing_3d).Path
$Out=(Join-Path (Get-Location) "builds/captures/B2-Mist")
New-Item -Force -ItemType Directory $Out | Out-Null
pwsh "$P\tools\hidden.ps1" 1800 "$Out\b1-A1.log" $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverB2Trial.gd ++ --bench=b1 --place=mist_valley "--out=$Out\A1" --profile-tag=B2QA-20261229-A1
# 다음 회차에는 동일 warm/cold 조건의 B2QA-B1 tag로 override.cfg 및 --profile-tag 변경:
# --bench=b1_fast 또는 --bench=packed / --motion=turn / --gpu-capture
# 검증만: --diag=packed --place=mist_valley
# 산빛: --bench=stock|packed|tree_lod --place=sanbit_reservoir / --motion=boundary
```
```powershell
& $G --path $P --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/gpu_cover/GpuCoverB2Trial.gd ++ --play --profile-tag=B2QA-20261229-A1
```
명령은 실험용 파일만 대상으로 하고, 사용 종료 후 이번에 만든 untracked override.cfg만 정리한다. TAA/FSR2, 모션 벡터, 추가 카메라 등 candidate의 비활성 이유는 그대로 관측한다. 사용자의 설정을 자동 변경해서 B를 억지로 켜지 않는다.

## 관측 및 병목 판정

무조건 fps 하나로 결론 내리지 않는다. counter는 해당 실제 render-frame 수로 정규화한다:

| 계측 | 의미 | 주의 |
|---|---|---|
| packet_us | CPU plane/instance bounds/패킷 준비 | 정적/매 프레임 분리 |
| enqueue_us | CPU 렌더 작업 제출/큐 API 비용 | 완료 시간 아님 |
| queue_wait_us | enqueue→render-thread callback 시작 지연 | 대기열/스케줄, GPU 실행 시간이 아님 |
| render_cpu_us | callback 내 RD update/dispatch/copy/명령 호출 CPU | shader GPU 시간과 분리 |
| packet_bytes | 동적 CPU→GPU 업로드량 | 정적 최초 업로드 별도 |
| dispatches/copies/copy_bytes/draw_commands | 제출 명령·복사 바이트·간접 surface 수 | 실제 GPU 메인 패스 횟수/geometry stats와 구별 |
| gpu_compute_ns/gpu_copy_ns/gpu_total_ns | 같은 render-frame ID의 async GPU timestamp(3단계 compute 합계, stage별 세부 미계측) | 지원 안 되면 N/A, 측정 샘플 수/지연 명시 |
| PresentMon/ETW/GPU Busy | 실제 프레임 p50/p95/p99·GPU busy/CPU frame | GDScript 내부 timer는 PresentMon 아님 |
| RenderDoc/Profiler/PIX 등 | 메인/미러/그림자 각각 draw·primitives/GPU ms | 독립 캡처, 타이밍 회차와 섞지 않음 |
| VRAM, cold/warm | peak/steady 이후 detach/맵 왕복, cold title/arrival 및 PSO | 새 후보가 첫 진입을 느리게 하는 것 분리 |

기대 횟수: b1 직접셀의 다수 dispatch 및 plane 업로드, b1_fast는 공용 view 업로드 1회/프레임, packed는 보통 3 compute dispatch/프레임 + 원래 MultiMesh별 pose/indirect-command 복사. copy가 capacity 전체인지/선택 분량인지 분명히 한다. GPU→CPU 선택 수를 읽어 복사 분량을 정하면 실험 목표 위반. 각 mode의 실제 소스 배치·인스턴스·surface count와 fallback 수, 프레임 callback 수를 보고해 작업량 차이를 은폐하지 않는다.

## RTX 합격 기준

- 안개골/산빛 각각 동일 런타임/해상도/품질/드라이버/시드/시간대; A/A 반복으로 노이즈 범위 측정 먼저. 1080p 동일 카메라. stock 및 후보 **5쌍 이상**: 예) 고정 시드로 순서 ABBA 또는 BAAB를 균형 있게 섞고, 각 구조 비교는 독립 교차 회차. 모드가 실제 활성되고 120프레임 이상 안정된 뒤 측정. 기본 300프레임/시점, 평균 FPS만 보지 않음. static, snap-turn, boundary 이동 결과를 분리하고 동일 순서·같은 입력/시드로 비교. FPS 제한/VSync/driver 정책 고정.
- B1 최적화: CPU packet/큐 부담 감소와 동일 GPU visible multiset/hash, 동일 셀/메시/거리/재질. 정적 same-pixel 비교는 별도 고정 timestep(예: --fixed-fps 60) **시각 전용** 실행으로 한다. 물·바람·안개가 변하면 A/A 동일 조건으로 동적 픽셀 노이즈를 먼저 확정하고 같은 영역으로 비교. 이것을 성능 측정 프레임으로 사용하지 않는다.
- tree_lod: 27/92 경계 정지·미세 왕복(±.2m/±.01m)·실제 걷기/달리기와 급회전 영상. 각 프레임 동일 개체가 두 LOD에 중복 제출·아무 LOD에도 빠짐 0. 가까운 지면/나무뿌리·잎 실루엣·노멀/광량이 갑자기 크게 바뀌거나 반사·그림자 누락이 없어야 한다. 실제로 보행할 수 있는 카메라 캡처는 Local 동선; 아래 하네스 threshold 카메라는 충돌 판정 아님. 동일 픽셀 대신 독립 블라인드 전후 비열등성. 필요 시 LOD 품질 HOLD (현 세 가지 메시를 유지, 새 디더/히스테리시스는 별도 작업).
- **성능 채택**: 동일 맵 stock 대비 메인 GPU 시간 중앙값 **≥1.5ms 실제 절감**(사용자 목표), 전체 PresentMon p95 회귀 없음(측정 오차를 A/A로 문서화, 지속적인 상승이면 실패). p99/VRAM/최초 PSO/장소 진입/반사/그림자 회귀 없어야 함. mode가 실제 활성되지 않은 회차, readback·스크린샷 혼입 회차는 제외/재시험. 결과는 선택 기준이지, 실측 전 합격 보장이 아니다.
- lifecycle: 5번 이상 F8/F11/F9 전환 반복, 이동/메뉴/맵 왕복, 원본 노드/카운트/LOD/레이어/재질/충돌·RNG 및 GPU 메모리 누수 확인. B1 기존 하네스의 TAA/FSR2 안전복귀 시험도 재수행. GPU 실패/장치 기능 미지원 시 기존 stock 보존.
- 캡처/로그/CSV는 동일 head/장비명/드라이버/모드/날씨/시점/프로필/냉온상태를 기록하고 기존 builds/captures 규약으로 전달. 구현자 스스로 시각 합격 선언 금지.
