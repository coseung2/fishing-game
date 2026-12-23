# Caddo Lake: 수면 위 낙우송과 육지의 참나무

6월 하순~7월의 캐도 호수, 맑은 저녁을 기준으로 했다. 기준 사진은 [맵 레퍼런스](../../../../../docs/references/cypress_bayou.md)의 C(부푼 밑동·가지의 모스), D(숲의 빈 공간)와 E(여름 수관). 사진 픽셀을 텍스처나 메시로 가져오지 않았다. 현지 종 조합 근거는 [Texas Parks and Wildlife의 공원 자연 안내](https://tpwd.texas.gov/state-parks/caddo-lake/nature/).

## 모델과 출처

|모델, 시드|L0|L1|L2|L3|
|---|---:|---:|---:|---:|
|낙우송 `bald_fluted`, 184903|158,348|83,512|11,822|4,432|
|낙우송 `bald_fork`, 184921|158,488|83,612|12,468|4,472|
|육지 물참나무 `water_oak`, 44173|116,380|60,928|9,174|2,920|
|무릎뿌리 `knee`, 184907|512|352|180|100|

수치는 한 그루/한 뿌리의 모든 재질 합산 삼각형. GLB 단위는 m, Y는 위, 뿌리 중심이 원점이다. 낙우송(*Taxodium distichum*)은 높이 20.72/19.85m의 성목 두 종형이다. 넓고 비대칭인 수관 아래에 수평으로 뻗는 가지의 빈틈을 냈다. 세로로 홈이 들어간 밑동을 물속까지 잇고, 실루엣이 불규칙한 무릎뿌리는 별개 수체다. 물참나무(*Quercus nigra*, 14.85m)는 육지 경계를 위해 별도 모델링했다. 모든 형상·표피 패턴은 이 프로젝트의 절차적 원작이다. 제3자 완성 수목, 잎 아틀라스 또는 외부 생성 도구를 쓰지 않았다. 원본 형상을 다른 저작물의 CC0 스캔이라고 표기하지 않는다.

- 낙우송 껍질: [Metasequoia Bark](https://polyhaven.com/a/metasequoia_bark), Charlotte Baglioni, [CC0-1.0](https://polyhaven.com/license), 촬영 폭 1.9m. 낙우송 자체의 현장 스캔이 아니라 근연 낙엽침엽수의 수피 스캔이다. 원본 albedo·OpenGL tangent normal·ARM을 확인한 뒤 WebP 2048/2048/1024로 변환했다. [scan.json](../../../../assets/photoreal/cypress/trees/scan.json)에 원본별 URL·바이트·SHA256과 출력 SHA256이 있다.
- 물참나무 수피는 기존 [Jolcham Oak Bark 01](https://polyhaven.com/a/jolcham_oak_bark_01) (Charlotte Baglioni, CC0)을 재사용한다. 이 역시 *Q. nigra* 자체를 스캔한 자료가 아니다. 별도 복사본은 없다.
- 잎·모스의 미세 표면은 시드 184913의 256² 텍스처 2장. 선형 노멀 XY와 거칠기는 비색상 맵에 같이 패킹한다. 분해되지 않는 부드러운 원뿔이나 교차 평면을 쓰지 않고, 여름 잎은 닫힌 입체 가지·깃털 모양 작은 잎 묶음으로 제작했다. 근거리 낙우송의 일부 잔가지 끝에서는 12–23mm 낱잎이 두 줄로 교차한다. 모든 바늘잎을 낱개로 만든 것은 아니다. 스패니시 모스(*Tillandsia usneoides*)는 밝은 회녹색의 굵기 다른 입체 실줄기로 묶었다. 가까운 낙우송 1그루에는 72군락이 붙으며 L2에 24, L3에 18이 남는다. 각 LOD에서 남는 모스 뿌리는 삭제하지 않은 원래 나뭇가지에 박힌다. 먼 단계에서 가지를 줄일 때도 마지막 매달림 위치까지 원래 곡선을 보존한다.
- 각 메시의 SHA256·바이트·표면별 삼각형·LOD별 모스 및 지지 가지 수는 [bake.json](../../../../assets/photoreal/cypress/trees/bake.json)에 있다. 셰이더는 나무마다 다르게 흔들리는 높이 고정 띠 대신 세계 수면 높이를 따라 침수 목질의 색·거칠기를 조정한다. 반사 카메라에서만 실제 수면 아래에 잠긴 목질을 자른다. 가지와 모스는 같은 바람장을 받는다.

## 맵 연결과 부하

`CypressTrees.wet(world, full, knees)`와 `CypressTrees.inland(world, oaks)`는 원래 맵이 정한 Transform3D 배열을 받아 **그리기 노드만** 만든다. 훅은 scanned 분기에서만 기존 crowns, 물가/육지용 모스, 무릎뿌리 배치를 대체한다. 원래 좌표 추첨·소비 순서와 `_trunks`·캐스팅·플레이 충돌은 맵 소유다. 물가/육지의 과거 정규화된 수관 단위를 각각 13/15.8로 되돌린 뒤 y 피벗만 +0.37/+0.26m 조정하여 줄기가 물바닥/흙 속에서 시작한다. XZ와 방위, 크기 변화는 보존된다.

선정된 물가 6·육지 3그루만 네 단계(27±3.5, 92±8, 142±12m)로 그린다. 그 외 1,095그루에는 동일한 실제 3D 수형의 L2/L3만 사용한다. 물가 46±5m, 육지 35±5m에서 같은 패턴의 상보적인 디더로 바뀐다. 그림자용 1회, 72m 범위. 중·원경은 주 화면과 반사 카메라가 같은 저렴한 두 메시를 공유한다. 9개 표본에만 저해상도 반사 프록시를 둔다. 군락은 11/20m 타일로 나누며, 각 타일은 실제 변환한 메시 AABB와 뿌리까지 거리로 범위를 정한다. 뿌리는 가까이서 L1, 멀리서 L3만 그린다.

## 재현·검증

Python 3, NumPy 2.3.5, Pillow 13.0.0 및 Godot 4.6.1(`14d19694e`)을 사용했다. 명령은 저장소 루트 기준. 외부 다운로드는 원본 스캔 재현을 명시적으로 선택했을 때에만 필요하다.

```sh
T=fishing_3d/tools/scenery/cypress/trees
A=fishing_3d/assets/photoreal/cypress/trees
OPENBLAS_NUM_THREADS=1 python "$T/grow.py" --out /tmp/caddo-tree-repeat
python "$T/bark_scan.py" /tmp/caddo-cc0-source --out /tmp/caddo-tree-repeat --fetch
OPENBLAS_NUM_THREADS=1 python "$T/check.py" --assets "$A" --json /tmp/caddo-tree-geometry.json
godot --headless --path fishing_3d --import
godot --headless --path fishing_3d --script res://tools/scenery/cypress/trees/TreeTrial.gd
godot --headless --path fishing_3d --script res://tools/scenery/cypress/trees/StandBudget.gd ++ --json=/tmp/caddo-tree-stand.json
```

모델·텍스처·manifest 11개는 별도 디렉터리에 재생성해 바이트 일치. [geometry_checks.json](geometry_checks.json)은 네 모델/네 단계 합계 40개 표면을 검사한다. 퇴화 삼각형, 열린/비다양체 간선, 감기 불일치 모두 0. 뒤집힌 평균 정점 노멀의 표면별 비율 최대 0.18%(허용 0.2%). 실제 전환 거리에서 8방향으로 찍은 CPU 실루엣의 최소 IoU는 표본 0.8612, 군락 0.8066; 최대 투영면적 변화는 각각 5.03%, 8.90%. 나무 한 그루의 투영 기하 검사지 플레이 화면 판정은 아니다.

[stand_budget.json](stand_budget.json)은 24d748d6 원본이 실제 생성한 물가 110/육지 994그루와 무릎뿌리 138개를 최종 헬퍼에 넣어 11개 고정 시점의 출력을 계산한 것이다. `StandBudget.gd`는 기본값으로 실제 맵을 생성하며 기준점 비교 시에만 `--poses=...`를 받는다(각 행은 basis.x, basis.y, basis.z, origin; 키 wet, inland, knees). 753개 배치 중 1080p/세로 FOV 70° 프러스텀·거리 범위에 든 주 화면 후보는 **204.53만–271.50만** 삼각형(최대 스폰). 물 반사 최대 235.64만, 72m 단일 그림자 범위 최대 196.77만. 보이지 않는 가지를 셰이더가 걸러내기 전 수치다. 그림자 cascade나 모든 맵 자산을 합친 GPU 실측치가 아니다.

Godot 4.6.1에서 소스 및 Windows 프리셋으로 내보낸 독립 PCK를 각각 다시 열어 TreeTrial 2,219/2,219 통과. 독립 PCK가 47,985,912바이트인 것은 필요한 엔진 리소스를 포함한 시험 묶음 크기이며 전체 게임 패키지 증감량이 아니다. 이 검증기는 Linux headless다. Windows Forward+에서 두 밑동, 서식지 숲 내부, 바람·물 반사 및 27/35/46m 전환을 실제 플레이 카메라로 비교해야 하며 **RTX 시각 승인·FPS·PresentMon p95·VRAM은 미검증**이다.
