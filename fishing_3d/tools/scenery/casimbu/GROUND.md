# Casimbu Riffle 지면 v2

기준 원격 c953c9c43ba0a50d8f595ad3209bc48d2fd67848. 기존 220×220 1m 격자·원본 정점/삼각형·캐스트·보행 충돌·게임/건설 RNG를 유지한다. `CasimbuGround.lay`와 `scatter` 호출은 이전과 같다.

## 개선 근거

RTX 1차 피드백: east_gallery 및 좌·우 숲 바닥이 검고 상류에서 자갈이 숲에 보임, 물속 바닥 자갈 무늬가 균일, 우안에서 본 서안 백사장 양끝이 대칭 봉우리처럼 보임. 실제 스캔 64×64 면적 표본의 선형 휘도 중앙값: forest_leaves_03 .0379, forest_ground_04 .1071, dry_river_pebbles .1487, coast_sand_01 .1782, dark_rock .0119. 기존 숲의 .0379 스캔에 선형 정점색 .138~.186, baked AO, hollow .5~1.1, ARM까지 중복 적용되어 실제 스캔 대비 지나치게 어두웠다.

- 숲: 기존 forest_ground_04 흙 스캔 51–87%, forest_leaves_03 낙엽 13–49%를 연속 비정형 패치로 섞는다. 정점 색은 흙의 실제 반사율을 대체하지 않고 옅은 색·접지 보조로만 적용한다. 마른 숲의 AO·hollow 중복 감쇠는 줄이고 기존 AO/노멀/ARM 및 환경 그림자를 유지한다. 공용 ambient나 노출은 변경하지 않는다.
- 하상: 실제 연속 river cx/hw에서 물가 거리를 계산해 고립 자갈, 실리카 모래, 짙은 암반 패치를 분리한다. 물길 방향으로 섞인 자갈 막대, 노출 암반은 부분적으로만 보인다. 마른 숲(동측 d≥7m, 서측 d≥18m) 자갈 가중치 0. 기존 바위/낱돌은 그대로 두며 독립 seed 528174420의 침수 조약돌(배치면 y≤−.74m, 기존 낚시점과 카누 제외)을 더한다.
- 서안: 기존 _beach는 양단 z[-26,-14]/[26,40]에서 d=8/13/18m일 때 1.84/3.44/5.04m의 forest↔beach 높이 차를 만들므로 실제 물리 지형을 m단위 내리는 것은 하지 않는다. 대신 모래/흙/낙엽의 비대칭적인 띠가 높은 면에 얇게 이어지도록 서로 다른 불규칙 전이를 사용한다. 서안 봉우리의 실제 높이 자체는 바뀌지 않는다.
- 실제 2.08cm/12.5cm 미세지면은 soil/pebbles의 기존 높이 스캔 재사용. 시각적 추가 변위는 5cm 이내, 낚시 선반 주변은 기존 calm 구역 유지. 기존 collision 원본은 재생성하지 않는다.
- 모든 자료는 기존 Poly Haven CC0 자산 forest_leaves_03, forest_ground_04, dry_river_pebbles, coast_sand_01, dark_rock, namaqualand_stones_01/namaqualand_rocks_01 조약돌 재사용. SOURCES/Credits 원래 출처 및 해시 유효, 신규 LFS 없음.

## 검증

GroundTrial.gd: 원래 546개 지형 표본, 동일 원본 mesh arrays, collision concave faces, 캐스트 및 RNG 결과 검사; 5개 PBR 재질군 리소스 결손 검사. CPU twin region 가중치 합·범위, 숲 자갈 0, 물속 sand/gravel 변화와 서안 불규칙성 검사. RTX A/B 동일 카메라 실제 확인은 별도 필요하며, 이 문서는 시각 승인이나 봉우리 형상 해결을 주장하지 않는다.

Godot 4.6.1 실제 맵 terrain-only GroundTrial 수치: 546개 높이·원래 메시 배열 동일, collision concave 1개 동일, 캐스트 286점 동일, RNG 동일. 기존 shore 낱돌 644개 유지, 별도 침수 조약돌 59개 추가. 지역 가중치 954점에서 sand .24–.86 / gravel .11424–.72352 / 낙엽 .13–.49 / 서안 비대칭 전이 최대 .4377648, 실패 0. Forward+ RTX 시각 승인과 GPU frametime은 아직 미검증.
