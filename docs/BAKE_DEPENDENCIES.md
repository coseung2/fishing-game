# 장소 베이크 의존성 감사

기준: `716705be01031a84493f90ae8f4e5e8ce6b2facd`. 11개 장소의 실제 `keep()` 생산 경로를 검토했다. 게임의 지형·식생·소품·낚시 동작은 바꾸지 않았다.

## 지문 범위와 갱신 원칙

- `fishing_3d/maps/Baked.gd`의 기존 `SHARED` 5개 경로 및 순서, 장소 자체 스크립트·장소 look JSON, 기존 `ALSO` 항목과 순서를 보존한다. 오래된 지문을 그대로 받아들이는 우회 경로를 만들지 않는다.
- `Fidelity.gd`는 모든 장소에서 스캔 티어/베이크 경로를 결정하며 실제 캐시 생산자의 원본 위치에도 영향을 준다. **11개 장소의 `ALSO`에 명시**한다. 이 파일이 바뀌면 11개 모두 다시 굽는다.
- 다른 의존성은 아래처럼 실제 저장하는 배열·배치·수치·키 집합 또는 그 입력에 관계되는 장소에만 추가한다. 예를 들어 파랑 스펙트럼은 `sea>0`인 방파제·제주와 자체 파랑을 굽는 먼바다만 해당한다.
- 현재 지문 구현은 텍스트의 CRLF를 LF로 정규화한 뒤 이어 붙여 SHA-256을 계산한다. 아래의 실제 JSON·TSCN 입력은 텍스트이므로 같은 방식으로 포함한다. GLB/OBJ/PNG/DEM BIN 등 바이너리 내용은 현재 지문 방식으로 읽지 않는다. **저장된 지형·배치·메시 배열·원본 모델 메트릭에 영향을 주는 바이너리가 바뀌면 해당 장소를 수동으로 다시 굽고 검증**한다. 단순 바이너리 파일 전체 해싱이나 런타임 비용을 추가하지 않았다.
- 정적 소스 경로 검사는 오타·새 스크립트 의존성 누락을 막는 보조 장치다. 모든 동적 데이터 경로 또는 엔진 내부 의존성을 자동으로 증명하는 것은 아니다. 도달하더라도 런타임 렌더링/음향/어종 표시만 담당하는 스크립트는 검토한 예외에 경로 및 이유를 남긴다. 기존 예외를 변경하거나 새 예외를 등록할 때 실제 `keep()` 생산 경로를 다시 조사한다.

## 실제 생산 경로와 이번 추가 항목

모든 행에서 공통으로 추가되는 `res://maps/Fidelity.gd`는 생략했다. 경로는 `res://` 상대 위치다.

| 장소 | 추가 텍스트 경로 및 근거 | 구워 저장하는 주요 결과/기존 지문 |
|---|---|---|
| 산빛 저수지 (`sanbit_reservoir`) | `assets/photoreal/sanbit_hills_dem.json`: ScanHills의 DEM 격자·단위 입력 | ground, hills, stones, sown, SanbitHeadland |
| 솔개 강굽이 (`solgae_bend`) | `maps/StreamCourse.gd`: 실제 하천·지면/수변 격자 계산; `assets/photoreal/sanbit_hills_dem.json`: ScanHills DEM 입력 | ground, hills, river/shore grid, BankFace, SolgaeBankRoots, SolgaeDress |
| 물안개 계곡 (`mist_valley`) | `assets/photoreal/sanbit_hills_dem.json`: ScanHills DEM 입력 | falls_massif, falls_contacts, pavilion, log_bridge, 지면/산줄기, 뿌리·낱돌 배치; 기존 Mist 생성기/Timber/ScanCover/AquariumMeshes |
| 솔바람항 방파제 (`estuary_breakwater`) | `maps/photoreal/SeaWaves.gd`: waves; `maps/photoreal/harbour/HarbourTetra.gd`: armour 방향 및 surf 입력; `maps/photoreal/MarketStall.gd`, `maps/photoreal/harbour/HarbourAngler.gd`: 숲 바닥 배치의 기존 구조물 회피 입력; `maps/photoreal/harbour/HarbourSkiff.gd`: 선단 분기 및 배 기하 키 집합; `maps/photoreal/harbour/HarbourFisheryArchitecture.gd`: 수산시설 대체/배치 및 회피 입력 | surf, waves, harbour_* (잔디·숲바닥·거품·벽·난간·문자·부두 장비·배·마을/수산시설 import memo). 실제 구조물 입력 stamp 및 원본 검증도 유지 |
| 낙우송 호수 (`cypress_bayou`) | `maps/WaterBlocks.gd`: ScanTrees가 남기는 laid 정보가 LooseRoots 및 Outer feet 입력으로 쓰임; `maps/photoreal/NatureKit.gd`, `maps/photoreal/Wetland.gd`, `assets/photoreal/nature/kit.json`: Outer deadwood 조각 가용성 및 치수, 젖은 숲 배치; `maps/photoreal/ScanCover.gd`: 숲 바닥·잔해·건식 배치 활성 분기; `scripts/fishing/Yoyo.gd`: YoyoBayou stable_hash 및 실제 지점 생성 | cypress_moss_*, cypress_loose_roots, shore_plan, forest_floor, duck_geometry, outer_wet/dry, debris_bins, ridge_apron, cypress_yoyo |
| 후지산 호숫가 (`fuji_lake`) | `maps/photoreal/ScanCover.gd`: 실제 island/wood/headland cover 저장 경로의 자산 준비 조건 | island_cover, wood_seats/cover, headland_wood/seats/cover, hill_wood; 기존 TreeFeet |
| 아마존 네그루강 (`amazon_blackwater`) | 지도별 추가 없음. 기존 IgapoTrees/AmazonRidges 확인 | bank_trees, palms, shrubs, thicket, jara, deadfall, floor_plants, negro_shelf, negro_stands, ground/rise_spots |
| 카심부 여울 (`casimbu_riffle`) | `maps/PlainShapes.gd`: Props.rounded_arrays가 box 기하를 저장; `scripts/fishing/SightFish.gd`: setup 어종 수/키 집합이 CasimbuSightView의 sight_fish_* 생성 입력 | ground, pedral, rounded, canoe_feet, rapids_bed, outer_foam, turtle_support/rest, crevice_shrubs, ridge_field/tiles, wood/root/rooted, grass/leaf/far_foliage, shore_stones, sight_fish_* |
| 노을 갯골 (`tidal_flat`) | `assets/AquariumMeshes.gd`: TidalNetMotor의 woven 배열; `maps/photoreal/Timber.gd`: 기둥 long/along → 실제 nets 배열; `assets/photoreal/tidal_worms/worm/ragworm_whole.tscn`, `.../worm/ragworm_fragment.tscn`, `.../pit/cut_scoop.tscn`, `.../pit/cut_slump.tscn`: worm_sizes 생성에 쓰는 모델 루트와 변환 선언 | runnels/rills/flat_n, ground/weir_cut/weir_floor, riprap/nets, outer_layout, seepweed/reeds/pine/far/tone, near, stone_points/spill_shades/weir_sound_pcm, worm_sites/sizes/ground |
| 푸른여 먼바다 (`open_sea`) | `maps/photoreal/SeaWaves.gd`: waves; `maps/photoreal/OffshoreRock.gd`: 섬/암초 arrays; `maps/photoreal/CharterBoat.gd`, `assets/AquariumMeshes.gd`: fleet/own_boat shape/배 메시 배열 | waves, isle_*, reef, fleet, own_boat, ground |
| 제주 검은여 갯바위 (`jeju_rocks`) | `maps/photoreal/JejuColumns.gd`: ridge/rockfall/skirt/fallen/columns와 자갈 계산; `maps/photoreal/JejuSeaStacks.gd`: yeo/stack bundle; `maps/RockKit.gd`: gap_floor skin 및 basalt 가용성; `maps/photoreal/DryWall.gd`: wall_v2 실제 shape_jeju; `maps/photoreal/SeaWaves.gd`: waves | ground, ridge/rockfall/skirt/fallen/columns, yeo/stack bundles, gap_floor, wall_v2, surf, field_grass/fracture/boundary_gravel, island seated trees; 기존 JejuOffshoreIslands |

## 기존 자산의 수동 재베이크 예

- 산빛/솔개/물안개: `sanbit_hills_dem.bin`과 해당 장소 고도·산줄기 원본
- 낙우송: Caddo bare-earth/riparian envelope 이미지, 나무·뿌리·Yoyo 원본 GLB
- 카심부: 풀·자갈·관목 GLB, 카누 OBJ, 저장되는 물고기 모델 메시
- 노을 갯골: 돌/낙조 물막이 모델 L0와 갯지렁이/구덩이 GLB; TSCN 입력은 위 지문에 포함
- 솔바람항: 실제 수산시설/마을 geometry/import proof 원본·임포트 설정. 기존 HarbourImportMemo 검증 유지.

이 표는 모든 미술 파일을 열거한 것이 아니다. 자산이 저장된 배열 또는 기하 메트릭의 생산 입력인지 먼저 확인한다.

## 이 변경을 적용한 뒤 해야 할 검증

먼저 소스 의존성 검사를 실행한다. 이 검사는 장소 스크립트에서 실제 소스의 GDScript 경로를 따라가고, 지문으로 보호되지 않는 경로가 명시적으로 검토된 예외인지 확인한다. 동적 경로도 현재 검토된 표현만 허용한다. 새 클래스·새 경로가 추가되면 검사 결과를 바탕으로 `ALSO` 또는 검토된 예외를 고친다(검사를 비활성화하지 않는다).

```powershell
python -I ci/bake_dependencies.py
python -I ci/bake_dependencies.py --inventory
python -I ci/test_gate_split.py
```

정확한 기준 SHA에서 기존 11개 저장 지문은 모두 일치했고, 이번 추가로 **11개 모두 새 지문이 된다**. 소스만 복사한 Godot 4.8 격리 테스트에서도 실제 `Baked.key_of`로 확인했다. 실행 결과가 아니라 지문 변화만 증명하며, 기존 `.bin`이나 `.key`는 이 변경에서 수정하지 않는다.

Windows Forward+ 공식 베이크 도구를 각 장소의 실제 소스/원본 자산이 있는 작업트리에서 실행한다. **키 파일만 바꾸는 것으로 대체하지 않는다.**

```powershell
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tools/BakePlaces.gd -- sanbit_reservoir mist_valley solgae_bend estuary_breakwater cypress_bayou fuji_lake amazon_blackwater casimbu_riffle tidal_flat open_sea jeju_rocks
godot --headless --path fishing_3d --audio-driver Dummy --script res://tests/BakedPlacesTrial.gd
```

11개가 모두 `BAKE ... same`, `BAKE done, 0 different`인지, 기존 필수 파트 및 원격 LFS 바이너리와 개별 키가 올바른지 확인한다. 실제 RTX 4070에서 첫 진입·재방문·동일 시점 화면/낚시 회귀는 별도 확인한다.
