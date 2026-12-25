# 낙우송 호수 · 드러난 뿌리 & 무릎뿌리 (선택형 에셋)

> 저장소에는 무릎뿌리(knee_01~04)만 넣었다. 아치 뿌리(arch_01~04)는 나무와 떨어져 보인다는 심사를 받아 빼고, 밑동에 이어 붙는 `ground_branch_roots`로 바꿨다. 생성기에는 그대로 남아 있다.
기준: coseung2/fishing-game `scenery/cypress-2@e661477d86af2d7b22bcf16be06f7681623d0136`.
기존 파일 교체, 지도 훅, 난수 호출, 충돌체, 기존 무릎뿌리 변경 없이 **새 파일만** 제공한다. 원본은 이미 늪지 지도에서 기존 `wet(..., knees)` 경로를 끈다. 이 후보는 그 경로를 켜지 않는다. 모델만 추가해서는 플레이 화면이 변하지 않는다.

## 설치
1. ZIP의 `fishing_3d/`만 동일 커밋의 작업트리에 겹쳐 푼다. `review/`는 독립 조형 검수 시트로 게임에 넣지 않는다. 기존 게임의 Git LFS 파일은 먼저 실제 바이너리로 받는다.
2. Godot 4.6.1에서 임포트. 각 GLB에 **동봉된 .import**와 `RootBark.tres`를 함께 둔다. 원본 껍질 스캔의 해시는 `assets/photoreal/cypress/trees/scan.json`에 있다. 새 텍스처·외부 애드온·런타임 생성기 없음.
3. 필요 시 `res://assets/photoreal/cypress/loose_roots/arch_01_l0.glb` 또는 `knee_01_l0.glb` 등 한 파일을 PackedScene으로 읽는다. 01~04, l0/l1 총 16개. 각각 메시 노드 1개, 표면 1개, identity transform. 기존 `CypressRootShapes.tree()`, `_finish()`를 또 씌우지 않는다. `.import`에서 이미 같은 BayouTree 셰이더와 bark_diff/nor/arm을 연결한다. `model_height=4`는 이 기존 셰이더의 무릎(<3m)·큰 줄기(>5m) 추가 변형을 모두 끄기 위한 분기값이지 에셋의 물리 높이가 아니다. gust=0으로 땅속 끝은 움직이지 않는다. per-instance 데이터가 없어도 기본 재질이 실체로 동작한다.
4. 신규 산포/콜라이더는 승인된 별도 연결 단계에서만. 기존의 안전한 렌더 전용 pose 리스트를 그대로 받아 선택할 경우 순서/시드/콜라이더/캐스트·접지 필드는 바꾸지 않는다. 각 pose에 **L0 또는 L1 하나만** 그린다. 기존 무릎뿌리가 보이지 않는 깊은 곳에 억지로 수면 높이까지 띄우지 않는다.

## 모양과 규격 (m)
| 에셋 | 길이 또는 흙 위 높이 | L0/L1 삼각형 | 형태 |
|---|---:|---:|---|
| arch_01 | 길이 0.76 | 1,120 / 360 | 진흙을 타고 낮게 비틀린 뿌리 |
| arch_02 | 길이 1.04 | 1,120 / 360 | 한쪽 팔꿈치가 굵고 반대쪽이 가늘어지는 뿌리 |
| arch_03 | 길이 1.37 | 1,120 / 360 | 두 번 솟고 옆으로 틀어진 중간 홈 |
| arch_04 | 길이 1.69 | 1,120 / 360 | 길게 침식돼 드러나 한쪽으로 기우는 뿌리 |
| knee_01 | 높이 0.34 | 1,144 / 312 | 낮고 넓은 발등형 |
| knee_02 | 높이 0.58 | 1,144 / 312 | 가늘고 휘어진 중간 허리 |
| knee_03 | 높이 0.69 | 1,144 / 312 | 갈라진 두 봉우리와 굵은 옆마디 |
| knee_04 | 높이 0.86 | 1,144 / 312 | 축이 휘고 끝이 다시 돌아나온 뒤꿈치형 |

각 GLB는 하나의 연결된 닫힌 입체다. 아치 양 끝은 y=0 기준 흙 속으로 뾰족하지 않게 잦아들고 중간은 실제로 비어 있다. 양 끝 캡이 묻히고 중앙 아래가 열리는지 배치 때 확인할 것. 긴 축은 X, Y=0은 흙 높이. L0 중앙 아래 높이는 각각 5.8, 11.3, 7.1, 21.4cm. 평지와 ±8° 단순 횡경사에서 아치 끝점의 최소 매입은 5.6cm. 초과 경사, 울퉁불퉁한 실지형에서는 양 끝/중간 바닥을 각각 샘플한 뒤 등고 방향으로 돌리거나 해당 pose를 생략한다. 걷기/캐스트 동선을 침범하는 곳에는 임의로 심지 않는다. 수심 2.5m 구간의 독립 무릎뿌리는 완전 수중인 것이 정상이다.

UV: 나무 생성기처럼 둘레 U 한 주기, 축을 따라 V=1−길이/1.9m. 텍스처는 **기존 Charlotte Baglioni, Poly Haven Metasequoia Bark (CC0)**. 낙우송 실물 스캔이 아닌 근연종 대체재이며 새 사진을 쓰지 않았다. 절차 형상은 이 작업에서 만든 것이다. 기존 Caddo 자료(맵 레퍼런스 C/D)를 방향 기준으로 삼았으며 사진에서 치수를 복원하지 않았다.

## 검증
`fishing_3d`에서:
```sh
python tools/scenery/cypress/loose_roots/grow_roots.py
python tools/scenery/cypress/loose_roots/check_roots.py
blender -b --python-exit-code 1 -P tools/scenery/cypress/loose_roots/bvh_check.py -- assets/photoreal/cypress/loose_roots
godot --headless --audio-driver Dummy --import --path .
godot --headless --audio-driver Dummy --path . --script res://tools/scenery/cypress/loose_roots/LooseRootsTrial.gd
```
- 같은 생성기 재실행 시 GLB SHA-256 일치. `geometry_checks.json`에는 원본 바이너리 해시와 크기, 표면 법선, 부피, 아치 매입, 실루엣 수치가 있다. 생성기: Python 3 + NumPy. 검사기: NumPy + Pillow. 스크립트는 오프라인용이다.
- 모든 GLB: 열린 간선·뒤집힌 공유 간선·퇴화 면·퇴화 UV·비인접 자기 교차(Blender BVH) 0. 한 연결 성분, Euler=2, 양의 부피.
- 8쌍×18방향 L0/L1 실루엣 IoU: 최저 0.9195. 4.6.1 공식 Godot 임포트/인스턴스 생성·단위 법선·탄젠트·크기·실제 텍스처/셰이더 연결: **18,936 검사, 실패 0**, 16개 LOD 메시 합계 11,744 삼각형.
- 실제 Windows RTX 플레이·깊은 수면 반사·비탈 접지·p95/VRAM과 시각 승인은 **미검증**, 로컬 재촬영 필요. 스튜디오 시트는 Blender CPU 조형 확인용으로 인게임 품질 증거가 아니다.
