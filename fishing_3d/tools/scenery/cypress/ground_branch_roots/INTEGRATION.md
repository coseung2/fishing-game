# 낙우송 호수: 지면을 타는 분기 노출근 v1 (독립 선택 에셋)
기준: coseung2/fishing-game, scenery/cypress-2@e661477d86af2d7b22bcf16be06f7681623d0136.
현재 scenery/cypress-3에 그대로 덧붙일 새 파일만 제공한다. 기존 arch/knee, bald cypress, 승인된 oak, 산포, 충돌, 캐스트, RNG, 기존 재질/설정/맵/웹 파일을 수정하지 않는다. 모델은 자동 배치하지 않는다.

## 형태
본체의 중간에서 실제로 1~2회 분기하며, 몸통에서 뻗어 나와 짧은 굴곡을 지나 땅으로 잠긴다. OpenVDB 볼륨 합집합으로 분기를 하나의 닫힌 메시로 연결한 뒤 두 LOD를 독립 절삭했다. 원형 호스나 겹쳐 둔 별개 분기 메시, 잘린 끝, 판, 새 텍스처는 없다. 기존 실제 스캔 3장을 사용하는 외부 ShaderMaterial.

| 모델 | X 전체 길이 (m) | 몸통 부근 단면 폭 (m) | 지상 최고점 (m) | 분기 | L0/L1 tris |
|---|---:|---:|---:|---:|---:|
| branch_01 | 2.148 | .306 | .126 | 1 | 1350/430 |
| branch_02 | 2.403 | .342 | .138 | 2 | 1350/430 |
| branch_03 | 2.769 | .264 | .129 | 1 | 1350/430 |
| branch_04 | 2.732 | .303 | .132 | 2 | 1350/430 |

L0의 각 분기 끝 매입 직전 실측 단면 폭은 0.045–0.053m, 단면 가장 높은 곳도 −0.013~−0.033m. 실제 GLB에서 측정했다. 최종 캡은 더 깊게 닫힌다. L1도 모두 지상 최고점 ≤.141m. 두 LOD 합계 1780tris/종.

## 설치·별도 조합 기준
1. ZIP의 fishing_3d/ 아래 파일만 작업트리에 추가한다. 먼저 게임의 기존 원본 LFS를 실파일로 받아야 한다. 이 패키지에 원본 bark 3장이나 기존 shader의 복제본은 없다. review/는 검수용 스튜디오 시트이고 게임에 넣지 않는다.
2. Godot 4.6.1로 임포트. `res://assets/photoreal/cypress/ground_branch_roots/branch_01_l0.glb` ~ 04, l0/l1. 일치하는 .import와 BranchRootBark.tres를 유지한다. 각 PackedScene은 identity transform, 메시 하나, 한 표면에 실제 bark 재질 하나, collision 없음. LOD 0·1 중 하나만 표시한다. 자동 LOD 비활성.
3. 모델 원점 = 지면(y=0)과 가시 몸통의 기부 경계가 만나는 지점. +X가 뻗어나가는 방향. −X 쪽으로 .274–.297m heel이 들어가도록 실제 굵은 몸통 또는 버트리스 측면에 붙인다. 기부 단면 너비 .25–.35m에 맞는 줄기를 선택. 기준 장면 원통은 반지름 .42m 중심 (-.42, 0)이며, 원점이 몸통의 +X 접선에 위치한다. 나무 중심에 붙이는 모델이 아님. 동일 pose에 맞춰 root yaw를 회전하고 땅에 묻히는 heel을 촬영으로 확인한다. 무릎뿌리·기존 detached arch pose를 자동 대체하지 않는다.
4. 하부는 y=−.165~−.205m까지 내려간다. 실제 지형에서는 먼저 나무 기부 좌표와 전체 root 중심선, 분기 끝 양쪽 가장자리의 높이를 검사한다. 경사 방향과 기준 평면이 어긋나면 지면 법선/등고선 방향에 맞추고, 굴곡 때문에 길게 뜨거나 끝이 노출되면 그 pose는 생략한다. 임의로 높이만 올리지 않는다. 기존 물속 .2m 아래이면 자연히 잠기며 2.5m 구역도 수면으로 띄우지 않는다. 걷기·캐스트 경로에 충돌체를 추가하거나 기존 난수를 소모하지 않는다. 새로운 배치 승인 전에는 어떤 맵도 변경하지 않는다.
5. UV는 원래 tree bark convention과 같은 U 둘레 1주기, V 실제 축 이동/1.9m. 각 분기의 축적 길이는 모근과 이어지고, seam은 per-face chart로 처리. 작은 폐쇄 끝 캡의 UV만 국소 chart. 기존 BayouTree.gdshader와 bark_diff/nor/arm, model_height=4.0으로 무릎/성목 변형 모두 회피, gust=0. 기존 텍스처는 **Charlotte Baglioni, Poly Haven Metasequoia Bark, CC0-1.0**, Taxodium 직접 스캔이 아닌 근연종 대체. 원본 `assets/photoreal/cypress/trees/scan.json`의 SHA-256 일치 3/3. 새 아트·형상은 본 작업에서 제작했다.

## 검증 실행
`fishing_3d`에서 (전부 로컬 오프라인):
```sh
blender -b -t 2 --python-exit-code 1 -P tools/scenery/cypress/ground_branch_roots/grow_branch_roots.py
python tools/scenery/cypress/ground_branch_roots/check_branch_roots.py --report tools/scenery/cypress/ground_branch_roots/geometry_checks.json
blender -b -t 2 --python-exit-code 1 -P tools/scenery/cypress/ground_branch_roots/bvh_check.py -- assets/photoreal/cypress/ground_branch_roots
godot --headless --audio-driver Dummy --path . --import
godot --headless --audio-driver Dummy --path . --script res://tools/scenery/cypress/ground_branch_roots/BranchRootTrial.gd
godot --path . res://tools/scenery/cypress/ground_branch_roots/BranchRootFixture.tscn
```
생성기/검사기: Blender 4.3.2 및 포함 NumPy/SciPy, 검사기는 Python+NumPy+Pillow; 2-thread 동일 빌드 8개 바이트 완전 동일. 원본 GLB 검사결과 8/8 한 성분·닫힌 manifold·Euler=2·양의 체적·뒤집힌 공유 간선/퇴화 면·UV/비인접 표면교차 0. LOD 실제 실루엣 18방향 최소 IoU .9398. 1cm 수직 레이+실제 표면 중심/정점 sample에서 몸통 겹침 654–836 지점/LOD, 몸통 바깥 작은 둥근 옆면의 y>2mm 돌출은 0~40/4553~7336 visible samples(≤.61%); 모든 해당 점은 매입된 지점에서 가로 1cm 이내. 넓게 떠 있는 구간 없음. 수치 자체는 RTX 현장 지면과 무관.
Godot 공식 4.6.1 실제 GLB 임포트 및 PackedScene 인스턴스, 원본 PBR shader/texture binding, normals/tangents/UV/치수: 12,504 검사 0 실패, 8 meshes 7,120tris. 독립 fixture scene headless 실행 종료 0. `review/caddo-ground-branch-roots-studio.jpg`는 동일 실물 bark 맵, 중립 바닥면, 기준 원통으로 Blender CPU 측면·위 조형을 비교한 것; 게임 조명·지형·RTX 검증이 아니다.
실제 Windows RTX 게임 내 위치/지면, 반사 렌더링·프레임 p95·VRAM은 미검증. 승인된 나무와 맞붙인 동일 플레이 카메라 근경/중경에서 접합부의 끊김, UV seam, 뿌리의 색 차이, 실제 지형 위 뜬 부분을 로컬에서 확인 후 적용할 것. No push/merge.
