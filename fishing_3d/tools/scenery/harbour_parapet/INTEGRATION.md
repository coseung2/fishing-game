# 솔바람항 서쪽 방파제 바다 쪽 흉벽 (#513) - 통합 안내

기준 브랜치: `scenery/breakwater-2`,
커밋 `b7b61ace63cca618632b5316d1a3f77e0965b82c`.
`fishing_3d/maps/EstuaryBreakwater.gd` Git blob SHA-1
`0542b80e18e8593ce6f59d082f87e3c396ca73ad`.

## 무엇을 바꾸는가

`_breakwater_scan()`의 **서쪽 바다 측 주 흉벽(시드 13)**의
그리는 메시만 새 GLB 모듈로 교체한다. 다음은 그대로 남긴다.

| 기존 요소 | 수치 및 위치 |
|---|---|
| 주 흉벽의 시각 범위 | 중심 x=-2.25, 폭 .92m; 밑면 y=1.70m/높이 1.52m; 길이 z=-58..34.6m |
| 반복 주기 | 기준 7.5m, 기존 `Harbour.cast`의 실제 길이/미세 yaw·roll·중심 오차/이음 간격 유지 |
| 안쪽 낮은 턱/step | 중심 x=-1.62, 폭 .42m, 밑면 y=1.98m, 높이 .40m, 시드 14 |
| 흉벽 충돌 | 중심 (-2.25,DECK+.55,-12), 크기 (.9,1.3,92), 기존 호출 그대로 |
| 실제 걷는 데크 | DECK=2m, 기존 `solid(.4,DECK-.1,...)`, 진입 램프 그대로 |
| 벽등 | 중심 x=-1.79, y=2.86, z=24/8/-8/-24/-40, 기존 `_night_lights` 그대로 |
| 물에 빠진 사람을 위한 구명환 | (-1.75,3.10,-9), 기존 위치 그대로 |
| 동선·낚시 판정 | `solid`, `on_breakwater`, `cast_blocked`, 기존 철제 난간, 경고판, 낚시 자리, 접근 램프, 방파제 끝 등대 그대로 |
| 기존 실제 물선 | `SolbaramCastSeawall` 본체와 `HarbourConcreteWear.encrust`의 y=-.12..+.58m 따개비/파래 그대로 |

해당 기준 맵과 `Harbour.gd`에서 명시적 사다리 생성 코드는
발견하지 못했다. 따라서 사다리 위치를 새로 정하거나 이동시키지
않으며 패치는 흉벽 시각 호출에만 국한한다. 최신 로컬 head의
추가 사다리/소품도 그대로 두고 통합 시 접촉을 확인한다.

흉벽 자체는 바다 기준 y=1.70m 이상이므로, 새 모듈의 바다 쪽
하단 생물·변색은 파도 물보라/염분이 닿는 하단의 표현이다.
**실제 조간대 물선이라고 부르지 않으며**, 기존 본체의 물선
따개비/파래를 겹쳐 새로 뿌리지 않는다. 배수관은 실제 관통
형상이나 기존 벽 충돌은 그대로므로 관통 보행/낚시 기능이 생기지 않는다.

## 선택적 패치

ZIP은 실제 `EstuaryBreakwater.gd` 파일을 덮어쓰지 않는다.
새 `HarbourParapet.gd` 및 선택적
`tools/scenery/harbour_parapet/EstuaryBreakwater_Parapet_b7b61ace.patch`를
넣었다. 대상 브랜치에서 먼저 문맥을 검사한다.

```powershell
git apply --check fishing_3d/tools/scenery/harbour_parapet/EstuaryBreakwater_Parapet_b7b61ace.patch
# 확인 후:
git apply fishing_3d/tools/scenery/harbour_parapet/EstuaryBreakwater_Parapet_b7b61ace.patch
```

정확한 Git blob을 검증한 격리 사본에서 `git apply --check`를
통과했다. 별도 #353 위판장/수협 선택 패치를 격리 사본에 먼저
적용한 경우에도 이 새 흉벽 패치의 문맥 검사가 통과했다.
최신 로컬 변경이 있으면 작은 호출부만 맞추고 강제 적용하지 않는다.

연결부는 원본 `Harbour.cast`에 블록/이음 보고 구조를 넘겨 실제
시드 13의 생성 위치를 받는다. 원래 그려질 메시를 한 번 만들기에
GLB 미임포트/형상 불일치 시 그 **원래 메시가 그대로 fallback**된다.
성공 시 원래 주벽 메시만 새 모듈로 교체하고 원래 `joint_fill`을
같은 중심·양쪽 pose로 재현한다. 각 이음의 recessed backer와
시드 14 턱은 원본과 같은 cap 재질로 그린다. 모델 생성기가
원래 물체를 다시 만들거나 덧그리지 않는다.

## 모델·LOD·정점색

- 로컬 좌표 x=±.46, y=0..1.52, z=±3.75, -X 바다/ +X
  보행로. 참조 길이 7.5m에서 실제 `report.blocks[i].size.z`에
  모듈을 길이방향만 맞춘다. 법선은 역전치로 보정하며 배치 node의
  회전은 원래 jitter 그대로다.
- 근경/원경 GLB 6쌍
  (`cast_joint/spall_rebar/drain_stain/mortar_patch/marine_band/mixed_weather`).
  패널, 실제 오목한 거푸집/배수구, 파손 단면과 철근, 보수 모르타르,
  낮은 생물층을 **메시와 정점색**으로 포함한다.
- 구조물 원래 월드 중심 및 start 값을 mm 단위로 써 SHA-256으로
  해시한다. 처음에는 아직 사용하지 않은 모델에서 고르고, 이후 전체
  후보 중 바로 이전 모델을 제외한다. 같은 모델이 옆에 반복되지 않으며,
  카메라 심사 좌표나 장소 이름을 배치 코드에 넣지 않는다. 기존
  본체의 조간대 생성 코드는 손대지 않았다.
- 원래 블록 한 개에는 near/far pair가 같은 OBB로 놓인다. 일반
  실행 중 거리 34m의 Godot visibility range로 근경/원경을 선택하고
  fade margin은 0, 먼쪽 끝 거리 제한은 없다. 심사 카메라용 좌표
  또는 화면 사각형으로 배치하지 않는다. 세부 물체가 많은 near
  상태는 기존 둥근 흉벽보다 삼각형이 많을 수 있다. 재질별 실제
  GPU draw 호출/Windows p95는 로컬 측정 대상이다.
- `concrete`는 기존 `Harbour.cast_concrete` cap 머티리얼을 복제
  (`forms=0`: 실제 메시 형태와 가짜 패널선 중복 방지).
  `oxide/bio`는 새 `HarbourParapetDetail.gdshader`, material_role
  1/2. 정점색 보존, 기존 scan 재질과 세계 좌표의 날씨·물때를
  사용할 수 있다.

## 테스트

`ParapetModelTrial.gd`는 실제 임포트한 12개 GLB와 원래
`Harbour.cast` 보고 구조, 원래 이음 뒷판을 사용한다. 각 모듈의
삼각형수/재질/정점색/실제 OBB, near/far 감소, 실제 관통 배수구,
오목한 파손 형태와 생물 형상, 6종 위치해시/인접 제외, 실제
각 블록의 먼/가까운 LOD 설정, 기존 램프/구명환 지지면과 새
GLB+이음의 ray 접촉을 수치로 검증한다. collision node를 추가하지
않는지와 비정상 치수에서 fallback이 원자적으로 이뤄지는지도 검사한다.

```powershell
godot --path fishing_3d --headless --import
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour_parapet/ParapetModelTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour/ConcreteWearTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour/WalkDeckLevelTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour/RailWearTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tests/Smoke.gd
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tools/BakePlaces.gd
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tests/PhotorealShot.gd ++ builds/captures/harbour-parapet
```

실제 Windows Godot 4.6.2 Forward+에서 평소 시작 시점/걸어가는
시점, 양쪽 벽면, 밤 벽등/구명환/최신 사다리, 걷는 길, 낚시 판정,
LOD 경계, 1080p 중앙값·p95·draw calls를 전후 비교한다. 여기서
전체 맵 실주행과 블라인드 화면 품질은 확인하지 못했다.
새 스크립트/셰이더 `.uid`는 격리 임포트에서 생성한 값을 보존하며,
4.8용 GLB `.import` 대신 로컬 Godot 4.6.2에서 임포트하도록 한다.
새 에셋 경로 Git LFS 정책은 원본 프로젝트 `.gitattributes`에 따라
검토한다.

## 최종 격리 검증 기록

12개 최종 GLB의 SHA-256 모두 독립 대조가 성공했다(기준은 함께
제공하는 asset manifest). Godot Linux 4.8 격리 fixture에서 실제
GLB 파일을 임포트했다. 기준 SHA의 `Harbour.cast()` 본문 전체와
`HarbourConcreteWear` 원래 chip/joint-fill 함수는 그대로 추출해
사용했고, 게임 전체 재질·장소 의존성 대신 텍스처가 없는 cap
factory와 원래 Mesher의 surface/vertex/finish 함수만 사용했다.
최종 시험은 종료코드 0:

| 유형 | near tris | far tris | 재질 수 (near/far) |
|---|---:|---:|---:|
| cast_joint | 4496 | 1138 | 1/1 |
| spall_rebar | 4784 | 998 | 2/2 |
| drain_stain | 3200 | 1450 | 1/1 |
| mortar_patch | 2918 | 1724 | 1/1 |
| marine_band | 4994 | 1118 | 2/2 |
| mixed_weather | 5558 | 1822 | 3/3 |

```
PARAPET_JOINTS 12 gap_mm=15.12124..17.07949 filler_margin_mm=12.00458
PARAPET_FIXTURES 54 near_delta_mm=1.40154 far_delta_mm=8.65006
PARAPET_MODEL_TRIAL blocks=13 variants=[2,3,5,0,4,1,3,5,1,3,0,4,3]
allnear=54536 allfar=18498 near_surfaces=21 far_surfaces=21
block_lengths_m=3.268716..7.594718 old_parapet=29016
checks=14434 failures=0
```

전체 13개 실제 기존 블록 위치/이음, 6종 모두 대표·동종 인접 0건,
near/far 원래 OBB 유지, 54개 벽등/구명환 위치의 기존 벽·실제
새 벽 ray 비교(최대 차이 above), drain_stain/mixed_weather의
실제 관통 배수구 세 곳(near/far 각각), 실제 파손 오목 깊이
(spall near/far 120.65/90.27mm, mixed 69.18/59.76mm), 정점색,
실제 낮은 생물층과 별도 산화/철근 삼각형, 변형한 잘못된 블록
입력에서 원자적 fallback 및 충돌 node 미생성을 검증했다.

새 주 흉벽 13개를 모두 근경으로 표시하는 경우 54,536tris,
모두 원경이면 18,498tris이다(새 메시만; 원래 이음 backing은
별도 유지). 이전 둥근 주 흉벽+backing 29,016tris. 각 LOD의
13모듈 합 재질 표면은 21개이고, near/far 전환은 34m의 일반
거리 기준이다. 이것은 실제 Windows draw calls나 p95
측정값이 아니다.

독립적으로 Blender 스튜디오 near 6종의 모델 이미지를 확인했다.
거푸집 분할선/타이홀, 관통 배수구와 수직 물때, 노출 철근,
보수 모르타르 단면 및 낮은 생물층의 기하 형상이 구별된다.
스튜디오 렌더에서는 의도적으로 맵의 고급 콘크리트/물·조명 셰이더를
재현하지 않았으므로 실제 게임의 실사도/시각 품질 승인은 아니다.
실제 Windows 4.6.2 전체 장면에서 같은 시점 전후를 확인하고
사용자 및 블라인드 리뷰를 거쳐 통과 여부를 결정한다.
