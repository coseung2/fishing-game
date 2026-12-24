# Casimbu Riffle: 지면 및 하상

- 기존 지형의 220×220 1m 간격 좌표, 정점/삼각형/색과 충돌은 그대로 유지한다. 낚시·보행·RNG에는 손대지 않는다.
- `CasimbuGround.lay(world)`: `terrain()` 호출 직후 기존 물가 재질의 젖음/거울/스와시 값을 유지하고 이 맵 전용 스캔으로 바꾼다. `GroundPatch` 공용 실제 2.08cm/12.5cm 격자를 재사용한다. 높이 스캔의 최대 마른 흙 3.4cm, 자갈 4.4cm, 서안 백사장에서는 12%로 약 5mm이다. 낚시 선반 주변은 8%로 줄여 기존 충돌과 접지 차이를 줄인다.
- 기존 스캔 잎자국 흙은 숲, 하천 조약돌 스캔은 동쪽 암반/침수 하상, 좌측 하안은 잔모래 PBR로 분리한다. 서안 백사장 마스크는 기존 `cx/hw/_beach` 계열에 연속적으로 이어지고 거칠기/노멀/AO를 별도 보존한다.
- `scatter(world, soil)`: 전용 seed 528174403, 기존 Poly Haven 3D 낱돌 LOD 재사용. 하상 및 동쪽 낮은 물가, 4.5–17cm 돌의 일부를 미세하게 잠기게 배치한다. 낚시 선반 5.5m, 카누 3.8m 안 및 주 백사장 제외. 실제 행동 입력이나 충돌을 바꾸지 않는다.
- 기존 스캔 CC0 재사용: Poly Haven forest_leaves_03, dry_river_pebbles, coast_sand_01, namaqualand_stones_01 및 namaqualand_rocks_01 (기존 `assets/photoreal/SOURCES.md` 원본 해시·라이선스 및 `Credits.txt`). 신규 외부 다운로드/신규 바이너리 없음.
- `GroundTrial.gd`로 원래 지형 메시, 546개 표본 높이, 3D 낱돌 수량 검증. 실제 Forward+ 시점은 작업 완료 후 별도 A/B로 확인해야 한다.
