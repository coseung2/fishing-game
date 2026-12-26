# 네그루강 저수기 강변 지면

기준은 10~11월 오후 14:30~15:00 맑음이다. 아나빌랴나스 사진 30의 **따뜻하고 밝은 모래**, 사진 20의 **밝은 윗면·산화철색 옆면·침식 구멍이 있는 라지**, 사진 7의 **흙과 식물 파편이 쌓인 나무발**을 구분한다. 참조 사진은 게임 텍스처로 쓰지 않는다. 현지 암석을 직접 스캔했다는 뜻이 아니다.

## 무엇을 그리는가

* **모래와 퇴적물:** 실측한 30m 너비의 큰 패임은 30m로, 그 위 2m 너비의 작은 모래결은 2m로 읽는다. 두 원본의 16비트 변위에서 만든 높이장과 실제 컬러·GL 노멀·ARM을 함께 쓴다. 모래/흙의 최대 높이 차는 각각 38/43mm로 연출한 값이지 네그루강의 측량값이 아니다. 10m 폭 근경을 480칸(20.833mm)으로 나눈다. 42m 폭 중경은 12.5cm 격자다. 깊은 강 한가운데서는 지형과 절대로 만날 수 없는 격자를 끄며, 원본 강바닥은 가리지 않는다.
* **라지와 낱돌:** 불규칙한 너비의 사암 선반 10개. 씻긴 가장자리, 실제 관통 구멍과 얕게 패인 웅덩이, 파묻힌 바닥과 마모된 측면이 있다. 각 꼭짓점이 기존 지형 경사를 따라가며, 마른 부분은 주변 스캔 굴곡 위 최대 6.5cm, 물 아래는 최대 19cm만 더 솟는다. 돌/모래의 마른 specular는 각각 0.072/0.082, 물에 잠긴 암면은 더 짙고 반짝인다. 미러 카메라는 y=0 아래 조각만 버린다. 원본 물/반사 파일은 수정하지 않는다. 낱돌 141개는 물때선 양옆에 분산한다. 부두 앞 폭 32m 투척창과 계류선 근처에는 돌을 놓지 않는다.
* **하층 식생과 접지:** 6종 모양(재해석한 열대 활엽수 낙엽과 야자 소엽) 292장. 넓은 모래톱 가운데에는 깔지 않고 후미와 뿌리 주변에 모인다. 앞뒷면과 옆면이 있는 접힌 낱잎이다. 마른 구간 안쪽에는 닫힌 줄기·잎·이삭이 있는 사초형 작은 군락 83개를 심는다. 이 모델이 실제 현장 종 동정을 대신하지 않는다. 집의 실제 기둥 12개, 카폭의 7개 판근 끝과 뿌리 방향, 원래의 반침수 트렁크 70개 좌표를 읽는다. 트렁크 중 접지 텍스처 128m 사각 안에 있는 뿌리만 찍는다.
* **게임 상태:** 전용 배치 시드 81160197. 원본 지형 메시와 트라이메시 충돌, 물리/보행, 스폰·리셋·캐스트·공용 수면, 낚시/건설 RNG에는 손대지 않는다. 스캔 티어 밖에는 아무것도 추가하지 않는다.
* **LOD:** 라지 4형 × 3단계(15/43/132m), 자갈 4형 × 2(6.6/25m), 잎 6형 × 2(6.2/18m), 사초 3형 × 2(12/53m). 작은 낱잎·자갈은 눈 카메라 전용, 라지·사초는 거울 카메라에도 보인다. `cull_back`만 사용한다. 실제 플레이 시점의 성능/LOD 튐은 캡처로 따로 판단한다.

## 지도와 연결

`maps/photoreal/AmazonGround.gd`의 독립 훅 두 개다.

1. 원래 `AmazonBlackwater.terrain()`의 `ground(230, 1.15, ...)` 결과를 `var land`로 받고, 그 직후 `if scanned: preload("res://maps/photoreal/AmazonGround.gd").lay(self, land)`. 보호된 원본 호출을 생략하지 않는다. `lay` 재호출 시 기존 노드를 반환한다.
2. `forest()`에서 원래 `_trunks`와 완성된 카폭이 준비되면 `if scanned: preload("res://maps/photoreal/AmazonGround.gd").root_contacts(self, _trunks)`. 새 카폭은 `world` 메타 `amazon_kapok_root_tips`(world-space, 길이 7의 `PackedVector3Array`)에 실제 팁을 제공한다. 원본 A/B는 메타 없이 실제 버트리스 7개의 메시를 읽는다.

## 원본·변환·재현

`sources.json`: 공식 다운로드 URL, 원본 바이트/SHA-256 11건, 저자, 가로·세로 치수. 라이선스 [Poly Haven CC0](https://polyhaven.com/license). 패키지 전체 크레디트는 통합 담당이 관리한다.

| 스캔·저자 | 사용 |
|---|---|
| [Aerial Beach 01](https://polyhaven.com/a/aerial_beach_01), Rob Tuytel | 30m 거시 모래 색·변위 |
| [Damp Beach Sand](https://polyhaven.com/a/damp_beach_sand), Dimitrios Savva | 2m 미세 모래 색·GL 노멀·ARM·변위 |
| [Dry Riverbed Rock](https://polyhaven.com/a/dry_riverbed_rock), Amal Kumar | 2m 사암면 PBR·변위. 라지 윤곽/구멍은 창작 메시 |
| [Mud Forest](https://polyhaven.com/a/mud_forest), eye-candy.xyz | 2.35m 젖은 흙의 변위. 기존 색·노멀·ARM 3장은 중복 복제하지 않음 |

원본은 저장소 밖 `<raw>/<PolyHaven ID>/<sources.json의 파일명>`에 둔다. 아래 경로 기준은 `fishing_3d/`. Python 3.12.16, NumPy 2.3.5, SciPy 1.17.0, Pillow 13.0.0, ImageMagick 7.1.1-43 Q16에서 검증했다. `convert`로 16비트 원본 변위 채널을 읽는다. 높이·노멀·ARM은 무손실 WebP, Godot 2K PBR은 GPU 압축·mip/비등방 필터다. 노멀 XY(BC5)에서 Z를 복원한다.

```sh
T=tools/scenery/amazon_blackwater/ground
O=assets/photoreal/amazon_blackwater/ground
RAW=/absolute/path/to/source_scans
python -B "$T/bake_scans.py" "$RAW" "$O"
python -B "$T/bake_forms.py" "$RAW" "$O/shore_forms.glb"
python -B "$T/verify_forms.py" "$O/shore_forms.glb"
godot --headless --audio-driver Dummy --editor --path . --import
godot --headless --audio-driver Dummy --path . --script res://tools/scenery/amazon_blackwater/ground/GroundTrial.gd
```

`outputs.json`에 최종 10개 파생물(32,038,622 B)의 크기와 SHA-256이 있다. 두 독립 출력에 대해 **10개 모두 바이트 단위 동일**. Godot가 glTF의 CCW를 내부 CW로 가져오므로 생성기와 실제 엔진 양쪽에서 면 방향을 따로 검사한다. 거칠게 꺾인 곳은 삼각형 순서를 바꾸는 대신 필요한 코너의 스무딩 노멀만 분리한다.

## 검증과 남은 판정

* `Godot 4.6.1.stable.official.14d19694e` 임포트 + `GroundTrial`: **1,251/1,251**. 실제 지형 105,800면이 위를 향하고 원본 충돌·메시가 유지된다. 38메시·60,876면은 **모든 LOD 합**이다. 파일 안 198개 독립 연결체가 각각 닫혔고 체적 양수다. 각 에지에 반대로 향한 두 면, 모든 코너 노멀이 바깥 방향. 모든 라지 LOD에서 최소 1개 관통 구멍. 35개는 LOD별 반복 포함 수다. 시험용 단일 반전·면 제거·전체 반전을 모두 잡는다.
* 원래 숲을 실제로 생성한 검사에서 원래 트렁크 70(그중 접지 텍스처 범위 안 10), 카폭 판근 7, 기둥 12 확인. 실게임의 앞선 건설 RNG 소비에 따라 텍스처 안 트렁크 수는 달라질 수 있다.
* 스폰 거리만으로 추가 장식 26배치/44,918면, 멀리 있는 것 포함 전체 416 LOD 노드. 460,800면 근경 격자는 부두 스폰에서 꺼진다. **프러스텀, 그림자, 반사, GPU를 반영한 실측 드로콜/프레임타임이 아니다.**
* RTX 시각·FPS/p95·VRAM은 미검증. 고정 11컷 가운데 `sand_margin`의 따뜻한 모래·물때뭉치, `west_recreio`/`east_igapo`의 라지 구멍·수면 접촉·반사, `palafita_front`/`kapok_roots`의 접지, `palm_understory`의 사초·바닥 경계와 전환을 같은 시간·날씨로 비교한다. 기존 키트의 이끼 볼더/갈대가 새 라지를 가리는지도 본다. 보행 영상과 실제 GPU 확인 전 실사 승인으로 간주하지 않는다.
