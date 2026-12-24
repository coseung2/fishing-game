# 후지 호숫가: 실측 분지·먼 숲 (Forward+)

정상의 모양과 눈 줄기는 기존 `fuji_dem.bin`과 `FujiLake.fuji()`가 맡는다. 이 작업은 그 앞의 세 산띠를 대체한다. [확정 사진](../../../../../docs/references/fuji_lake.md) 중 Alpsdake의 단풍 사진에서는 **수면·낮은 호안·수목이 덮인 경사·정상**의 높이 관계를, lumoplank의 반사 사진에서는 **실루엣과 수면에 비치는 상대 높이**를 참고했다. 사진을 게임 자산으로 가공하지 않았다.

## 통합과 범위

`FujiLake.build()`에서 기존 `fuji()`를 그대로 호출한다. 다음 세 `ridges()`만 잇는다:

```gdscript
if not scanned or not preload("res://assets/photoreal/fuji/ridges/FujiRidges.gd").build(self):
    # 기존 3개 ridges(...) 호출
    pass
```

단위는 게임 미터. 지형은 기존 사각 땅의 반폭 121 m에서 접합한다. 첫 줄은 기존 땅 **아래로** 2 m 안쪽까지 겹친다. 보행 반경 71 m와 겹치지 않는다. 호수의 원래 `height/shore`를 접합에 읽을 뿐 바꾸지 않는다. 접합 바깥 100 m에서 게임의 분지 높이가 실측 높이로 이어진다. 지도 밖의 실제 저지대가 플레이 수면을 뚫지 않도록 게임 호수면 위에 둔다. 이는 가와구치코를 그대로 재현한 지도가 아닌 **실측 주변 지형을 압축·접합한 배경**이다. 충돌체·게임 난수·캐스트·날씨·수면·공유 재질에는 손대지 않는다.

- 입력: 반사 사진의 카메라 35.497930° N, 138.769066° E. 원본 후지 DEM의 정상 35.36072° N, 138.72743° E 방향에 게임 시선을 맞춘다. 게임 1 m = 실측 약 7.04 m(0.142배), 호수 기준 높이 831 m. 높이와 수평 위치를 같은 비율로 축소한다. 스폰은 지리상 해당 카메라 방향의 기준점이지 실좌표로 옮긴 플레이 위치는 아니다.
- 레거시 3줄 대신 360° 방사 표본 512 × 45개. 원본은 해발 536.5~1763.5 m. 안쪽은 촘촘하고 먼 쪽은 성긴 기하 LOD. 16개 프러스텀 구획, 합계 45,056 삼각형. 기존 실측 정상(385², 28 km)은 중복 생성하지 않는다.
- 산기슭은 원래 Poly Haven 스캔 `pine_a`, `broad_a`의 입체 l2/l3 모델을 쓴다. 각 나무의 뿌리를 실제 삼각형의 세 꼭짓점에서 보간하여 16 cm 묻는다. 167 m 안쪽 양옆의 비교적 접근 가능한 숲에는 l2, 그 너머는 l3 고정이라 걸으며 갑작스레 바뀌지 않는다. 59개 공간·수종별 배치 모두 주 카메라와 반사 카메라가 같은 기하를 본다. 물밑 지형은 물 아래 거울 카메라에서 제외한다.
- 빈 사면은 기존 CC0 낙엽 스캔과 별도로 구운 숲 미세요철에 경사·사면 방위·군락 색을 섞는다. 미세요철은 280개 군락·1,112개 비대칭 가지무리에서 생긴 주기적 높이장의 경사/그늘이다. 사진의 굳은 명암이나 둥근 구형 메시를 붙이지 않는다. 색과 개체 분포, 숲 미세요철은 실측 식생도가 아닌 시드 48927로 만든 표현이다. 구름·비·밤의 색은 기존 `far_air`, `day_light`, `rain_wet`를 따른다.

## 원천과 재현

- [AWS Terrain Tiles (Mapzen/Tilezen)](https://registry.opendata.aws/terrain-tiles/), [원본 구성](https://github.com/tilezen/joerd/blob/master/docs/data-sources.md), [저작권·표기](https://github.com/tilezen/joerd/blob/master/docs/attribution.md). 일본 육지의 글로벌 SRTM/GMTED 지형은 USGS가 배포한다. NASA / USGS SRTM, USGS GMTED2010; 이 지형의 변환을 원 제공자가 보증하지 않는다. **혼합 원본 전부를 CC0라 하지 않는다.**
- 다운로드 2026-12-23. `https://s3.amazonaws.com/elevation-tiles-prod/terrarium/12/{x}/{y}.png`, x 3625~3628·y 1614~1616, 12장. 각각의 바이트와 SHA-256은 [tiles.sha256](tiles.sha256). 원본은 저장소 밖에만 보관. Mercator 픽셀의 중심에서 Terrarium의 세 채널을 해발고도로 풀어 쌍선형 보간한다.
- `kawaguchi_relief.png` = 61,701 B, SHA-256 `25282a055551fcc1dd10e6471a7e4d69cc5528ffd3ace1bfe260e770540dbc7d`. RG는 해발 데시미터의 상·하위 바이트, B는 계절 수종 혼합 예정값, A는 경사. 8-bit RGBA를 **Image**로 무손실 import하며 압축 텍스처로 읽지 않는다.
- `stand_microrelief.webp` = 310,182 B, SHA-256 `f87f0eb28138d825f747347cb6bbb45211b3946472588e3396f2074eda9c007e`. 프로젝트 자체 절차 생성(외부 이미지 없음), 512² RGB, 무손실 WebP, 게임에서는 밉맵·VRAM 압축. 경기장 내 기존 `forest_leaves_02` 및 스캔 나무의 출처는 [SOURCES](../../../../assets/photoreal/SOURCES.md)에 있다.
- Python 3 + NumPy/Pillow. PNG/WebP 컨테이너의 인코딩이 다른 빌드에서는 파일 해시는 달라질 수 있지만 `--check`는 해발·색 필드의 **디코딩된 모든 채널**과 타일별 원본 SHA를 확인하며 다시 쓸 필요가 없다.

```text
python fishing_3d/tools/scenery/fuji/ridges/bake.py --cache <원본-폴더>
python fishing_3d/tools/scenery/fuji/ridges/bake.py --cache <원본-폴더> --offline --check
godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/fuji/ridges/validate.gd
```

## 구조 검증과 남은 게이트

Godot 4.6.1로 호안 함수/시드와 실제 스캔 파일을 사용하는 독립 시험을 2회 실행했다. 방향이 뒤집힌 면 0, 접합선 최대 오차 0.001 m 미만, 802그루(소나무 l2/l3 59/376, 활엽수 l2/l3 44/323), 나무 총 193,500 삼각형. 가장 가까운 뿌리는 맵 중심 반경 121.55 m. 두 번의 뿌리 위치 서명은 `625242bd79ac34e031227c70ed5690d9b21722433cf294a8be27ef3a28e00e6d`이다. 사면 기하와 숲을 하나의 패스로 전부 그릴 때의 상한은 238,556 tris이며 프러스텀·수면 거울 패스 포함 실제 GPU 비용은 이 수가 아니다.

스폰 눈높이 2.62 m, 후지 방향(−6°)의 지형 최고 각도는 근경·중경·원경 구간(<320 / <700 / ≥700 m)에서 1.4°·2.3°·3.7°. 정면(0°)은 1.1°·2.4°·4.0°. 지형이 기존 약 14° 정상보다 낮은지, 여러 거리의 능선이 서로 구분될 수 있는지 검사한 값이며 수목·하늘·물까지 보인다는 증명은 아니다.

**미검증**: 실제 Windows RTX 플레이 시점, 반사 밝기와 실루엣, 구름/비/야간, 1080p FPS·PresentMon p95·VRAM, 독립 블라인드 리뷰. 고정된 `spawn_front`, `ridge_reflection`, 좌·우 시점에서 같은 시각으로 전후를 비교한다. 수치나 헤드리스 출력을 시각 합격으로 올리지 않는다.

### Final visual refinement (spawn_right)
Only catchment (not the Fuji summit DEM or its material): bounded organic ground microrelief (<1.57 m) outside the authored seam and wetted shore; the root interpolation reads the very same triangulated points. Targeted irregular grove densification / third-scale variation on the right hillside without new near tree assets or shared changes. Godot 4.6.1 structural trial: 45,056 terrain tris unchanged, 1,062 trees / 265,432 tree tris, 16 terrain and 58 mirror-visible grove batches, 0.000 m seam error, root radius minimum 123.54 m. Root digest `4a1d888b12812b59653051122146dde0f549cbb98db85bc43713354c1f88579b`. All 8-angle depth tests passed; summit-facing -6° near/mid/far 1.7°/2.2°/3.7°. This remains a software structure result, not an RTX judgment.

### Layered opposite bank (user feedback, HOLD)
The 1,062 existing trees / 265,432 tree triangles and the exact preexisting catchment geometry remain unchanged. New deterministic seed 48927083 places real existing scan L2/L3 meshes at the rendered triangle depth, in three irregular shore-distance strata with 2 subrows each and short broadleaf clumps at the first stratum. Keep true shore distance >=1.8m, dry support, independent construction RNG; central projected height has headroom cap and the summit, torii, close vegetation and mirror code are not changed.

Godot 4.6.1 structural gate PASS: 1,610 trees / 610,150 tree tris (under existing 650,000 limit), +548 roots / 344,718 tris; 16 terrain + 60 mirror-visible batches. Terrain triangles unchanged 45,056, exact zero seam error, minimum root radius 123.54m; root digest 36408f5f061cb780c5858c70db9bc097429fa9bfe64f589bea5c1993437f99cd. Actual GPU main and reflected frame cost not implied by one-pass tris. 203/165/180 added roots, actual shore medians 4.9078/12.1203/19.603m, heights 2.8857–5.8646 / 8.3175–10.9900 / 12.2103–14.9893m. Tallest front to shortest back ratio 2.08. Prior root signature remains the exact baseline; augmentation does not re-roll the previous stands.

CPU projected coverage evidence, **not an RTX screenshot or approval**: exact locked 11 camera poses, FOV70, 640×360; raster actual catchment triangles to depth buffer, take visible opposite-bank dry terrain (z < -90, shore 0–35m, y > .45) as denominator; raster actual scan glTF mesh positions/UV + alpha texture threshold .4 and z-buffer. No camera-facing approximations, texture silhouette hulls or synthetic opacity plates. No near scene/props, water, summit, lighting, wind, shader pruning, GPU alpha-to-coverage/MIP or reflection in this test. Thus actual scene coverage is not implied. Two views have no ROI (gravel_down, maple_crown). Three strata projections and multiple-stratum overlap are separately counted. For example spawn_front added strata cover 1561/388/107 ROI pixels individually, 344 pixels contain >=2 strata. Neighboring foreground clumps overlap rather than line straight across.

| Fixed camera | ROI pixels | baseline % | candidate % |
|---|---:|---:|---:|
| spawn_front | 4639 | 5.30 | 37.38 |
| spawn_left | 3401 | 4.15 | 43.22 |
| spawn_right | 3800 | 5.42 | 44.97 |
| gravel_down | 0 | — | — |
| maple_root | 4326 | 5.13 | 46.44 |
| pine_root | 3967 | 5.67 | 43.33 |
| stone_lantern | 4187 | 5.88 | 44.11 |
| jetty_shallows | 4649 | 4.26 | 41.64 |
| bridge_approach | 3877 | 5.39 | 43.56 |
| ridge_reflection | 4751 | 5.81 | 38.20 |
| maple_crown | 0 | — | — |

80% is **not reached**. On spawn_front left/middle/right thirds are 11.56/51.87/34.23%; ridge_reflection 2.30/51.41/39.55%. The still-exposed lateral, raised shoulders are the largest gaps; existing thin L2/L3 canopies and visible stem-level openings limit closure even in the center. Absent an actual RTX view, raising trees or expanding opacity to fill a quota could hide the mountain/torii or create a cutout. Next step is a visual ROI audit of lateral slope and real foliage gaps and use terrain-specific, denser 3D low riparian shrubs/scan grove geometry in these pockets (budget switch from sparse far L3, or separately authorized assets); do not change summit DEM or near trees for this coverage-only metric. 11-view RTX and mirror/performance review remains HOLD.

Reproducible:
```
godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/fuji/ridges/CoverageExport.gd -- <temp-data.json>
cd fishing_3d
python tools/scenery/fuji/ridges/coverage.py <temp-data.json> --project . --output ../builds/captures/2026-12-24-fuji-ridge-depth
```
Python NumPy/Pillow and g++ (native shared rasterizer built in a temporary folder). Evidence comparison_sheet.png and coverage.json plus all paired fixed-view masks. Orange exposed; green existing scan; cyan/purple/yellow new depth strata. Black/grey outside selected ground ROI, **not missing game graphics**. No new binary, no extra checked-in generated images.
