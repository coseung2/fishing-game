# 제주 원경 3섬 후보 — 2026-12-24

작업 기준 SHA: `37f5e48a242685ddea46eb88c58044f6f384b3ba`.
기존 배치와 높이 파라미터 유지. 정확한 지질 DEM 재건은 아님.
레퍼런스 기준은 기존 `docs/references/jeju_rocks.md` A/B/D/H의 서귀포
해식 절벽·곰솔 가장자리, 검은 회색 암벽 및 건조 위쪽의 적갈색 풍화.
세 섬별 실제 측량 치수와 수목 종은 확인되지 않았으므로 동일 실제 섬의
형상 복제라고 설명하지 않는다. 기존 레퍼런스의 승인 상태도 변경하지 않는다.

## 통합 범위

`JejuRocks.gd`의 기존 scanned-only sea island 3호출만
`JejuOffshoreIslands.add(self, at, radius, high, seed)`로 교체한다.
부모 담당자가 통합한다. 기존의 `Columns.island()`나
Hallasan/oreum 4호출, Basalt, Water, surf(), STACKS/YEO, collision,
height(), cast(), global game RNG에는 변경이 없다. 생성기는 독립 seed.
기존 해면 교차 링의 정확한 3D 좌표를 유지한다. 원경 visual-only
노드에는 새로운 물리체, 그늘 투사, near LOD나 floating card가 없다.
수면 아래 지오메트리는 반사 카메라에서 제외한다.
섬별 원래 위치/radius/high/seed: (-430,0,-560)/82/74/11;
(300,0,-820)/74/66/23; (560,0,-470)/66/58/37.

## 제작 방식

- 기존 160×44 높이·외곽 함수를 보존한 dry cliff 부분에 가변층리,
  실제 0–3m 규모 고르지 않은 탈락면·절리, 비대칭 파셋을 만든다.
  중심과 아래 cap까지 실제 watertight geometry. 정상부는 보간된 노멀,
  급사면은 실제 facet 노멀. 기존의 수직 평활 점토 주름을 줄이는 후보.
- 절벽 아래 노출된 완경사에 독립 시드 불규칙 닫힌 angular talus,
  지면에 박혀 있고 새 수중 반사 형상을 만들지 않음.
- 기존 Poly Haven CC0 scan 재사용:
  `assets/photoreal/seaside_rock_{diff,nor,arm}.webp`,
  `forest_leaves_03_{diff,nor,arm}.webp` (기존 SOURCES.md)
  전용 World PBR triplanar, 색/노멀/roughness/AO, 암면의 2단 스케일.
  forest leaves texture는 토양 바닥의 대용이며 잎 면적용 판이 아님.
- crown의 실제 삼각형 위에 기존 `ScanTrees` pine_a/pine_b L3
  입체 scan proxy만 뿌리 연결. 3.1–8.5m 높이, 비대칭 군락,
  4.7m 이상 간격, 하층·암벽·물에는 배치하지 않는다.
  600~900m 원경에서 L3 only, 한 island 두 MultiMesh (종별),
  별도 그림자 draw 없음. 새로운 바이너리/LFS 없고 기존 스캔만 재사용.

## 검증

Godot 4.6.1, 독립 프로젝트에 정확 SHA asset 원본과 기존 동일 source
SHA-256의 import cache만 복사해 실제 MeshInstance/MultiMesh 생성 검증.
`--headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/jeju/OffshoreIslandTrial.gd`
전체 게임 import 준비 뒤 `-- actual-stand` 옵션으로 stand 시점의 실제
drawn_height + 1.62m를 사용한다. 고립 시험에서는 nominal JSON y였다.

25,725/25,725 PASS, 종료 0, script/shader error 없음(최종 재실행).
각 섬 land triangle/welded edge/positive CW volume, talus 각각,
0 degenerate, 0 reversed normal, 0 non-manifold. 물선 교차 640/섬
원본과 정확 동일. 기존 지형 높이나 범위/물결 shape는 손대지 않음.
tree support: 실제 삼각형 barycentric/interpolation 오차 최대 0.00000764m,
root origin은 0.20m 묻힘. isolated cold 생성 시간은 첫 섬 스캔 캐시 포함,
Godot 실제 게임 startup은 별도로 측정해야 함.

| seed | 수정된 dry 격자점 | talus 개수/tri | scan 나무/tri | land tri | 총 tri | 고립 ms |
|---|---:|---:|---:|---:|---:|---:|
|11|3,844|38/1,824|39/6,240|14,080|22,144|3,930|
|23|3,870|27/1,296|46/7,360|14,080|22,736|1,277|
|37|3,834|29/1,392|46/7,360|14,080|22,832|1,772|
|합계|11,548|94/4,512|131/20,960|42,240|67,712|6,979|

총 제출 가능한 기하 67,712 (목표 ≤110k; 미러에 모두 보이면 별도 draw,
전경 기존 물/산 terrain 포함하지 않음). RTX 실기 FPS/p95/VRAM 아님.
CPU 1920×1080 FOV70 fixed look JSON projection bounding, 실제
occlusion/alpha/mirror/빛/near props를 포함하지 않으므로 **잠재 screen ROI**:
spawn 세 섬 모두, left/edge/coast seed11, right seeds23,37,
field/surf seeds11,23; above/back/rim/wall에는 해당 섬 ROI 없음.
고정 카메라 본래 구도를 변경하지 않는다. 실제 seed11/23/37의
baseline/candidate bounds는 JSON evidence로 남긴다.

최종 고립 시험 로그·JSON:
`builds/captures/2026-12-24-jeju-offshore-islands/OffshoreIslandTrial.{log,json}`.
실제 게임 11뷰 같은 시각/광원/eye, 미러의 해면 경계, 실기 RTX 1080p
p95/VRAM 비교와 독립 시각 판정은 미실행(HOLD). 실제 멀티메시
GPU 성능과 원경 실루엣 질의 승인을 숫자로 대신하지 않는다.
