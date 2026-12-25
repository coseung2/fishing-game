# 낙우송 밑동 / 무릎뿌리 독립 형상 후보

기준 `bf52364759e1a34283a68ef3351e36d9baa179bf` (별도 detached worktree).
캐도 호수의 성목 부푼 밑동과 모스(기존 `docs/references/cypress_bayou.md`
C,D,E). 기존의 실제 촬영 레퍼런스·라이선스 상태 변경 없음.
사용하던 Metasequoia Bark CC0 스캔/ORM/노멀/재질과 나뭇잎·모스·
상부 가지·기존 물참나무 유지. 신규 texture/GLB/LFS 없음.

## 통합과 구조

- `maps/photoreal/CypressRootShapes.gd`: 수직으로 분리된 flute 세부를
  지닌 bell 밑동. 기존 GLB L0..3, 반사 proxy, 그림자, 먼 숲 모두
  같은 절차 변형. 원래의 짧은 root flare는 진흙 속 또는 수면 아래
  가려지므로 노출되는 4.95m 밑동 구간에 불규칙 flute 종결을 연장한다.
  큰 원래 하부 root footprint 내부, 최대 원래 instance scale에서
  3m 직경 이하. 모든 vertex Y와 위쪽 가지/잎/모스 위치, UV, 컬러,
  인덱스, 재질은 유지. 상부 normal reencoding 오차 <.001.
  변형 구간은 미분한 normal/tangent로 PBR bark 따라옴.
- 기존 원본 wet 110그루/육상 994그루/무릎뿌리 pose, rotation, scale,
  `_trunks`·cast radius·map RNG·collision은 변경하지 않는다.
  물참나무는 원본 메시 그대로 반환. 새 코드에 게임 RNG 없음.
- 6개의 짧고 둥근 lobed knee 변형, 닫힌 입체이며 뾰족 원뿔 아님.
  원래의 .5–1.4배 높이 scale·.10m 매설에서 바닥 위 .20–.992m.
  224 tri near / 90 tri far, 같은 knee LOD/반사/그림자 계약.
  가까운 L1 기존 352, 먼 L3 기존100 tri에 비해 감소.
  138개 모두 near+far+shadow worst submission만 가정하면
  76,176→55,752 tri(−20,424), tree tri topology count 동일.
  변형별 MultiMesh bin split으로 draw 수 상승 가능(최대 knee
  138×3 nodes; 실제 fixed-view submit count/RTX timing 별도).
- `CypressTrees.gd`의 좁은 raw tree / shade / knee / far hook만.
  공유 셰이더/공용 모듈/지면/물/맵 자체/충돌/배치 무변경.

## 실제 기하 검증

고립 Godot 4.6.1에서 exact SHA 원본 GLB hydration SHA-256 확인,
GLTFDocument로 직접 실제 리소스를 불러와 검사.
`--headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/cypress/trees/RootShapeTrial.gd`

396,679/396,679 PASS, exit 0. 8 wet bole LOD mesh 각각 비매니폴드
간선/degenerate/reversed 0, 양의 Godot CW volume.
6×2 knee meshes 동일. 가장 큰 local radial bounding diameter는
기존 최대 scale 1.25×1.08에서 2.78–2.928m. 원래 전체 숨은 root
radial bound 4m급을 기준으로 승인하지 않는다.

`--headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/cypress/trees/RootExposureTrial.gd`
정확한 원본 map의 base RNG seed1849, ground noise4417, pier 30
선행 range draw, scanned cypress loop 재현. 110 original wet tree,
138 original knees 인벤토리 일치. 기존 1m raw terrain triangle
interpolation/원래 pivot(-.03m) 사용. 이후 micro ground relief나
실제 수면 미세파/광학 투명도를 가정하지 않는다. L0 실제 triangle에서
하부 bole의 연결된 closed shell만 분리(저층 가지 제외), 노출 단면
y=max(0,drawn bed) 및 +1.3m 실측(geometry-only).
110/110 단면, 수심 0–2.554m(중앙1.567m).

| 항목 | 원본 min/median/max m | 후보 min/median/max m |
|---|---|---|
| 실제 bed 직경 |2.322 /2.947 /3.843|1.607 /2.053 /2.691|
| 수면/지면 노출 직경 |.986 /1.735 /3.673|1.152 /1.860 /2.617|
| 노출 flute radial crest–valley |.109 /.275 /.830|.189 /.394 /.701|
| 노출+1.3m 직경 | — |.834 /1.550 /2.495|
| 노출 직경 / +1.3m 직경 비 | — |1.049 /1.196 /1.408|

76개 수심 >.9m 밑동은 원본 대비 노출 직경 비 .979 /1.196 /1.250;
그중 3개만 미세 감소(최대2.1%), 나머지 증가. 얕은 34개는 비
.688 /.712 /1.000으로 축소(3m 목표 준수 위해 원래 분지 넓은
4m급 뿌리 폭은 감소). 모든 110개에서 노출부가 그 위 1.3m보다
두꺼운 bell이며 median flute 깊이 43.6% 증가. 뿌리를 인위적으로
끌어올리지 않는다. 절대 실측 지질/수종 외관은 주장하지 않는다.

로그/JSON:
`builds/captures/2026-12-24-cypress-root-shapes/RootShapeTrial.{log,json}`
및 `RootExposureTrial.{log,json}`. 고립 geometry 검증은 full map
Godot import, 기존 TreeTrial/StandBudget, RTX 시점 승인과 별개다.
최종 같은 11개 시점(특히 west_waterline/east_curtain), waterline
반사/LOD/캡처/프레임 시간/VRAM, 독립 visual review는 Local 담당 HOLD.
