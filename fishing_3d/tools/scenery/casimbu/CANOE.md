# 카심부 여울: 두 카누 전용 입체 후보

기준: `01f8aa934876e3903cfd8ac603be17871130a5d0`, 기존 [카심부 레퍼런스](../../../../docs/references/casimbu_riffle.md)와 [Canoas no Rio Xingu](https://commons.wikimedia.org/wiki/File:Canoas_no_Rio_Xingu.JPG), Cleiton Rone, 2014-05-02, CC BY-SA 3.0. 사진은 지역 카누의 형태 비교용이며 치수를 실측하지 않았고 텍스처/모델에 픽셀을 복제하지 않는다. 기존 플레이 카메라 `canoe_edge` / `camp_across`, 1920×1080 day:clear를 그대로 재촬영한다. 시각 승인/RTX p95·VRAM은 별도 게이트다.

## 기존 계약 유지

- 기존 `boat('canoe','b8453a')` 호출은 먼저 그대로 수행해 기존 재질 캐시/구성 난수 소비를 유지한다. 루트 `(13.2,0,9), yaw .4`, `float_on_water(canoe,.5)` 정확한 호출 순서·모션 난수·캐스트 차단 반경 및 보행/충돌 불변. scanned 분기에서만 기존 세 가지 render-only child를 분리해 이 원본 루트에 `CasimbuDugoutVisual`을 연결. `CasimbuProps.shelf(self,visual)`의 원래 코일·말뚝 그대로, 실제 새 금속 선수 고리 `EYE=(0,.405,-2.49)`에서 기존 말뚝의 실제 감은 줄 `(14.945,.705,7.605)`로 14개 닫힌 미터 단위 로프 링크를 연결한다. 실제 부상 루트가 움직이면 10Hz 이하로 변환만 갱신하며 난수/물리/전역 좌표 호출 없음. CPU에서 계산해 MultiMesh에 전달하는 정확한 변환을 시험할 수 있으나 Dummy 서버의 GPU readback으로 주장하지 않는다.
- 반대쪽 원래 `beach_camp()` 루트 `x=cx(0)-hw(0)-1.8, y=height(x,0)+.12,z=0`, rotation `(.03,-.35,.06)` 그대로. 실제 그려지는 `drawn_height` 기준으로 시각 child의 평면 기울기 및 최소 필요 높이만 계산해 가장 낮은 접지점을 5mm 모래에 앉힌다. 기존 캠프 엔진/샤프트 전체, 코일 등은 이 child를 부모로 받으므로 시각 접지와 원래 장착점이 함께 유지된다. 모래 위 새 입체 말뚝·로프는 순수 render-only. 기존 천막 기둥 물리/모래톱/공유 MapBase/water 모두 그대로.
- 실제 `MapBase.weather`의 도크 물 plane 기본 위치는 y=0 (`water_at` 미지정), 카심부 `lift(9)=0`, sea swell 미설정. 수면 layer2 / 반사 카메라 cull mask1은 공용 그대로, 이 hull/stake/rope layer1 명시. 카누 전용 shader의 `CAMERA_POSITION_WORLD.y<-.015 && world_at.y<-.001`에서만 잠긴 면을 반사 카메라에서 제거하여 마른 부분 반사를 유지. 새 수면 클립이나 물 셰이더 공용 변경은 없다. 로프가 y=0 위에 있는지 단위검사한다.

## 형태 및 실제 소재

- 미터 단위 5.2m×약 .902m, 외부 타원에 가까운 파낸 통나무 껍질 및 내부 굴곡·두께 있는 테두리·끝단 봉합. 반대면 중복이나 가짜 판이 아닌 폐쇄된 단일 껍질; 실제 내측 바닥과 외측 용골, 양끝의 높아진 곡면. 손으로 깎은듯한 국부 2.5mm 안팎 변형, 별개 목재 좌석 3개 및 선외기 받침, 3개 받침목 위 두 좁은 낱판 footboard, 실제 패들 축/잎, 닫힌 금속 선수 고리. 공용 기존 deck/cylinder는 scanned에서만 제거. 카누 폭/길이는 기존 게임 스케일 기반이지 역사적 실측값이 아니다.
- nominal keel y=-.135m, central inner floor -.078m, rim .270m(중앙 외부깊이 .405m, 내측 굴착 깊이 .342m); 실제 수면 이하의 외형 면적 적분상 y=0에서 0.181290m³(약 181L) 배수량, 선체 목재 부피 .303061m³. 두 판의 높이는 y=.024–.04m로 작은 빌지 위에 실제 지지. 빈 카누의 상대적 부력과 freeboard를 비교하는 기하 수치이며 현장 선체 중량, 하중, 선종 수리 실험 또는 물리 시뮬레이션은 아니다. 실제 투명 수면과 빌지 경계는 RTX에서 재검토한다.
- 기존 Poly Haven CC0 [rough_wood](https://polyhaven.com/a/rough_wood)와 [rusty_metal_02](https://polyhaven.com/a/rusty_metal_02) 실제 색/노멀/ARM만 사용(기존 `assets/photoreal/SOURCES.md`, `Credits.txt` 원본 출처 및 SHA). V축 방향을 파낸 통나무와 개별 목재의 길이 방향으로 매핑하고 거칠기 및 결을 살렸다. 기존 빨강/녹색은 상단 좁은 불규칙 도막만 남기며 물에 닿는 표면에서 실제 datum 기준 어두운 젖음 띠, 마른 쪽은 노출된 목재. 기존 지역 `CasimbuFabric.gdshader` 로프 직조 재사용, 외부 새 자산/새 LFS 없음.

## 오프라인 재현 및 단위검사

`python tools/scenery/casimbu/bake_canoe.py` (NumPy, 입력 사진 및 다운로드 없음). `canoe_report.json` 실제 원문 해시/부재/체적. 폐쇄 edge 및 양의 체적을 각 부재별 검증. `godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/casimbu/CanoeTrial.gd` 테스트 단독; `-- actual`이면 최신 full map 실제 hook까지 사용. 정확한 Godot 4.6.1 `14d19694e`로 분리 프로젝트에서 actual OBJ/PBR fresh import 종료 0, 이전 v1의 검증을 보존하되, 0.9m 폭·0.405m 외부깊이·13.5cm 흘수의 v2는 새 임포트와 동일 검사를 재실행한다. 로프 CPU 전달 변환의 양끝 일치, 실제 부상 변화에 따라 업데이트; 고정 캠프 로프 process 없음. 전체 최신 맵 실제 terrain/rope/engine/float/cast/RNG 검사는 별도 실제 실행하고 보고할 것. RTX 렌더 승인으로 부르지 않는다.

| 실제 output | bytes | SHA-256 |
| --- | ---: | --- |
| `dugout.obj` | 546541 | `ce14264ea4fbad6c1ecc7343bea40262744e16fe0bd2b3bf420dcfb9d7f31b77` |
| `rope_link.obj` | 14188 | `a02adc537d999a7f7f610a00e5e9b3e039ca4976f6b949d38a4443de4ede1385` |
| `mooring_stake.obj` | 6087 | `0a252e05cd07e80b23dfc7015b40dde3960324594da91453b465c394efed0cbb` |

## 확대 수정판 실제 통합 검사

최신 01f8aa93 실제 프로젝트 Godot 4.6.1 전체 에디터 임포트 종료 0, `CanoeTrial.gd -- actual` **79/79** 종료 0. 실제 imported shell volume .356576824m³, 중앙 keel -.135m, inner -.078m; 기존 .27m engine 하단 중앙 ray 실제 받침 상면 .2927504m. Pitch/roll/heave 극값 샘플에서 최소 freeboard .209208m / 최고 keel -.099938m. 실제 모래톱 contact -5.000007mm, 25mm 이내 138 vertices, support span 3.033274m, 원본 float registration seed797.46466875, 선외기 축 장착 1개, 두 원본 루트 및 cast 차단 확인. Geometry-only: 실제 RTX 화면/물 반사/성능 미검증.
