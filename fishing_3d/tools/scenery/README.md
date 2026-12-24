# 실사화 풍경 엔진

새 맵을 산빛 저수지처럼 만들 때는 [맵 실사화 인계서](../../../docs/SCENERY_PLAYBOOK.md)부터 읽는다.

장소 하나의 데스크톱 실사화 모습을 명세 파일 하나로 만든다. 어종 엔진(`tools/fish`)처럼 명세 → 자동 제작 → 검수 사진 → 시험 순서다.

## 1. 명세: `maps/photoreal/<장소 id>.json`

```json
{
  "place": "solgae_bend",
  "ground": {"main": "forest_leaves_02", "alt": "dry_river_pebbles", "uv": 0.3, "alt_uv": 0.32, "saturation": 0.35, "gain": 1.0, "alt_gain": 1.0},
  "stone": "mossy_rock",
  "rock": "dark_rock",
  "trees": {"set": "impostor", "models": ["pine_sapling_medium", "island_tree_02", "fir_tree_01", "island_tree_01"]},
  "air": {"vfog": 0.002, "fill": 0.42, "haze": 0.6, "shore_fade": 1.4, "shore_foam": 0.35}
}
```

- `ground`: Poly Haven 텍스처 id. 지형에서 `ground_color`의 알파가 1인 곳에 `main`, 0인 곳에 `alt`가 깔린다. 알파를 쓰지 않는 맵은 전부 `main`이다. `uv`·`alt_uv`는 m당 반복 수(작을수록 크게)다. `saturation`은 맵 원래 지면색이 스캔을 물들이는 정도(0 회색 ~ 1 그대로), `gain`은 밝기 배율이다.
- `stone`: `stone()`·`boulders()`의 화강암·자갈 스캔. 지정하면 둥근 저폴리 돌이 울퉁불퉁한 돌로 바뀐다.
- `rock`: `RockKit.stone_material`(현무암 셰이더)에 덧입히는 스캔. 맵 코드가 따로 지정하지 않은 곳에 쓰인다.
- `trees`: 나무 아틀라스 세트. `models`는 Poly Haven 나무 모델 id 4개다. 칸 순서는 `nature/trees.webp`와 같아서 소나무, 자작/활엽, 가문비, 활엽이다. 맵마다 `crowns(..., kinds)`가 어느 칸을 쓰는지 확인한다. 기존 세트 `impostor`를 그대로 쓰면 굽기를 건너뛴다. 새 세트는 이름(영소문자·숫자·밑줄)을 새로 붙인다.
- `air`: `weather()`에 덮어쓰는 키. `vfog` 볼류메트릭 안개 밀도(0 끔), `fill` 주변광 배율, `haze` 깊이 안개 배율, `shore_fade` 물가가 투명해지는 수심(m), `shore_foam` 물가 찰랑임 세기, 그 밖에 `weather()`가 받는 키(`exposure`, `contrast`, `saturation`, `sun_energy` 등).

### 구조물·소품 재질 (`paint`, `surface`)

```json
"paint": {"f1efe8": {"scan": "painted_metal_02", "scale": 0.8, "detail_only": true, "rough": 0.4},
          "8b8f8c": {"scan": "concrete_floor_02", "scale": 0.5, "tint": 0.3}},
"surface": {"concrete_wall_004": "concrete_wall_007"}
```

- `paint`: 맵 코드의 `paint('<hex>')`·`material('<hex>')`·`box(..., '<hex>')`가 쓰는 단색을 스캔 재질로 바꾼다. 키는 코드에 적힌 6자리 hex 그대로다. `detail_only: true`는 원래 색은 두고 스캔의 요철·거칠기·AO만 입힌다(도장 철판, 겔코트). `tint`는 0이면 스캔 색 그대로, 1이면 hex 색을 곱한다. `rough`·`metal`로 값을 고정할 수 있다. 맵 코드에서 `rg -o "(paint|material|box)\('[0-9a-f]{6}'" maps/<맵>.gd`로 쓰이는 색을 찾는다.
- `surface`: `surface('<에셋 id>')`가 쓰는 1K 재질(`assets/materials`)을 같은 배율·색조의 2K 스캔으로 바꾼다.

### 물가 자연물 키트 (`kit`)

```json
"kit": {"seed": 37760, "wet_rim": 0.22, "caustics": 0.8, "swash": 0.035,
        "cover": [["reeds", -0.9, 0.5, 210, 0.55, 0.95], ["fern", 6.5, 14.0, 120, 0.8, 1.3]],
        "rocks": {"count": 10, "pieces": ["boulder_wet", "slab_moss"], "d": [-0.6, 0.8], "tall": [0.8, 1.7]},
        "wood": [["log", 6, 6.0, 16.0, 0.8, 1.1, false], ["pine", 14, 6.0, 20.0, 8, 13, true]],
        "cover_range": 150}
```

- 맵이 `waterside_kit()`(`MapBase`)를 부르면 이 표대로 4절의 키트 조각을 물가에 깐다. 거리는 모두 물가에서 뭍 쪽으로 잰 m이고 음수는 물 쪽이다.
- `cover`: `[조각, 거리 시작, 끝, 개수, 크기 최소, 최대]`. MultiMesh로 깔린다. `cover_range`(기본 140 m)를 넘으면 그리지 않는다.
- `rocks`: 물가에 반쯤 잠긴 바위. `tall`은 높이(m) 범위이고, 물에 잠긴 부분은 젖는다(`water`, 기본 0).
- `wood`: `[조각, 개수, 거리 시작, 끝, 크기 최소, 최대, 나무인가]`. 나무는 크기가 높이(m)이고 줄기에 충돌체가 붙는다. 통나무는 양 끝 지면에 맞춰 기울고, 그루터기는 밑동 둘레의 가장 낮은 곳에 앉는다.
- `wet_rim`: 수면 위로 젖은 땅이 올라오는 높이(m). 지면(`Ground.gdshader`)이 그 높이까지 어둡고 윤기 있게 젖고, 물에 가까울수록 더 짙어지며, 마지막 물결이 닿은 자리에 조금 더 짙은 선이 남는다. `wet_rim`이 없거나 0이면 지면을 그대로 둔다. 젖은 띠의 윗선은 물가를 따라 `wet_breakup`(m, 기본 `wet_rim`의 0.6배)만큼 오르내린다. `wet_gloss`(기본 0.36)는 젖은 땅의 거칠기로, 낮을수록 하늘을 더 반사하고 0이면 거울처럼 된다.
- `caustics`: 얕은 물 바닥에 햇빛이 모여 생기는 일렁이는 빛 그물의 세기(0 끔). 실사 수면(`WaterReal`)이 물 너머로 보이는 바닥에 그리고, 수심 몇 cm부터 짙어져 수심 몇 m에 걸쳐 옅어지며, 물이 탁할수록(`murk`) 빨리 옅어진다. 멀어질수록 선이 부드럽게 퍼지다가 한 화소가 빛 그물 한 칸(약 0.9 m)을 덮을 만큼 멀어지면(1080p, 눈높이 1.7 m에서 대략 15~25 m) 사라진다. 햇빛을 받은 바닥 색에 곱해지므로 그늘진 바닥에서는 약하고, 장소의 해 세기(`sun_energy`, 실사 수면의 `sunlight`)를 따라 해가 없으면 꺼진다.
- `swash`: 물가 물선이 물러나는 깊이(m, 0 끔). 4절의 물가 물선 움직임을 켠다. 물선은 쉬는 높이에서 이 값만큼 아래까지 물러났다가 다시 쉬는 높이까지 올라오므로, 1:5로 비탈진 둑이면 물선이 그 다섯 배쯤 땅 위를 오간다. 수면 자체는 그 자리에 그대로 있어 찌와 배의 높이는 바뀌지 않는다. 지금 값은 산빛 0.03, 후지 0.035, 솔개 0.025, 물안개 0.02, 아마존 0.015다.
- 키트 없는 물가 (`shore`): 키트가 없는 장소도 장소 표 맨 위에 `"shore": {"swash": 0.02, "wet_rim": 0.25}`를 두면 키트와 같은 `swash`, `wet_rim`, `wet_breakup`, `wet_gloss`로 물가 물선과 젖은 띠를 그린다. 키트가 있으면 키트 값이 먼저다. 둘 다 물 높이는 장소가 만든 수면 노드의 높이를 기준으로 잡는다(`MapBase._shore_ground`, 수면이 생기기 전에는 키트의 `water`). 젖은 띠의 테두리 폭은 `wet_edge`로 줄 수 있다. 지금은 이 표를 쓰는 장소가 없다. 하구(0.045/0.3), 카심부 여울(0.02/0.25), 갯벌(0.02/0.047)은 `kit`으로 옮겨 같은 값을 쓴다. 갯벌은 예전에 장소 코드(`TidalFlat.gd`)가 직접 넣던 낮고 평평한 띠를 이제 이 값으로만 그리며, 그 띠를 그대로 지키려고 키트에 `wet_breakup` 0, `wet_edge` 0.022, `wet_gloss` 0.34를 함께 둔다. 새 장소에 `kit`이나 `shore`를 두면 검수와 CI 게이트가 장소 표에서 알아서 찾는다.
- 키트가 있는 장소와 장소 표 맨 위에 `"mirror_clip": true`를 둔 장소(키트 없는 실사 장소 두 곳인 제주 갯바위, 먼바다. 사이프러스 늪 제외)에서는 지면이 거울이 뒤집히는 평면(y 0)을 알아, 물 아래에서 올려다보는 반사 거울 카메라가 그 아래의 지면을 빼고 그린다. 사이프러스 늪은 지면과 수심 조건이 같지만, 그 장소는 그대로 두기로 해서 빠져 있다. 그래서 물가 얕은 물에서도 반사가 바닥 밑면에 가리지 않고 둑과 하늘을 비춘다.
- 물가가 어디인지는 맵이 정한다. `kit_spot(rng, 띠, 시작, 끝)`이 물가에서 그만큼 떨어진 (x, z)를, `kit_shore`가 바위 자리를, `kit_clear(x, z, 여유)`가 잔교·건물·길을 피할지, `kit_path`가 산책로인지, `kit_rock_ok`가 원래 있던 큰 바위와 겹치는지 답한다. 산빛 저수지(`Reservoir.gd`), 후지산 호숫가(`maps/FujiLake.gd`), 솔개 강굽이(`maps/SolgaeBend.gd`), 물안개 계곡(`maps/MistValley.gd`), 아마존 흑수강(`maps/AmazonBlackwater.gd`), 카심부 여울(`maps/CasimbuRiffle.gd`), 갯벌(`maps/TidalFlat.gd`), 하구 방파제(`maps/EstuaryBreakwater.gd`)가 예다. 아마존은 키트를 낮은 군락으로만 깐다. 두 둑의 10 m마다 앞쪽 5 m 안에 군락 1~2개를 두어 나머지 5 m는 흰 모래가 물가를 따라 이어지고, 선착장 양옆 8 m 안에는 두지 않으며 그 바깥 10 m에는 하나씩만 둔다. 풀은 물선(-0.5~0.6 m)과 숲 발치(5 m부터)에만 나서 물가의 흰 모래 띠도 그대로다. 바위는 물가 0.4 m 안에만 두어 2~12 m 물속에 선 고사목과 늘 1 m 넘게 떨어지므로, 땅만 짓는 키트 시트와 게임이 키트를 같은 자리에 놓는다. 갯벌은 염생 풀포기(`tussock`, `grass`)만 깔고 바위·나무·통나무는 두지 않는다. 수문 아래 갯골 위쪽 40 m(z -24~16)의 양쪽 둑 10 m마다 군락 하나(길이 1.4~1.8 m)나 둘(각 0.9~1 m)을 두어, 군락이 10 m마다 2 m를 넘지 않는다. 또 둑 10 m마다 풀포기 바닥 넓이(`kit.json` 폭과 깊이의 타원, 크기 제곱)의 합이 그 10 m에 풀포기 띠 폭 1.7 m를 곱한 넓이의 20%를 넘으면 그 뒤의 풀포기는 빼서(`kit_keep`), 칸마다 진흙의 80% 이상이 드러난다. 뺀 풀포기도 개수에 들어가므로 다른 칸의 풀포기 자리는 그대로다. 그 군락 자리에서는 원래 습지 갈대 다발과 조개 무더기를 뺀다. 하구 방파제도 풀포기(`tussock`, `grass`)만 깐다. 서쪽 마른 모래둑(x -52~-12)에서는 파도가 닿는 곳(z 41.6)과 해안선에서 4.8 m 가운데 더 먼 곳부터 2 m 띠에, 동쪽 하천 양쪽 흙 물가(z 38~58)에서는 물선에서 0.4~1.8 m 안에 10 m마다 군락 1~2개를 둔다. 파도 띠, 두 방파제(콘크리트와 테트라포드) 위에는 두지 않는다. 키트 풀포기가 실제로 들어간 군락 자리에서만 원래 사구 풀과 하천 어귀 갈대 다발을 빼고, 풀포기가 하나도 안 들어간 군락은 원래 풀을 그대로 둔다. 모래둑에서는 군락 띠와 그 위 0.5 m 안에서만 빼서, 띠 아래 파도 쪽 사구 풀은 남는다. 그래서 실사 티어는 사구 풀과 갈대를 키트 다음에 깐다. 던지는 수는 그대로 두고 놓기만 건너뛰어 실사 티어가 아닐 때와 나머지 자리는 그대로다.

## 2. 찾기와 제작

```powershell
python -I tools/scenery/search.py textures moss rock
```
```powershell
python -I tools/scenery/search.py models tree
```
```powershell
python -I tools/scenery/produce.py <장소 id>
```

`search.py`는 조건에 맞는 id 목록과 미리보기 시트(`tools/scenery/review/search.png`)를 만든다. `produce.py`는 다음을 순서대로 한다.

1. 스캔을 받아 MD5를 확인하고 WebP로 바꾼 뒤 출처표와 크레딧에 기록한다.
2. 새 나무 세트면 모델을 받아 Blender로 굽고 아틀라스를 만든다.
3. Godot에서 가져오고 밉맵과 VRAM 압축을 켠다.
4. 두 렌더러로 찍은 검수 시트 `tools/scenery/review/<장소>.png`를 만든다.
5. 지도 목록 시험과 장소 시험을 돌린다.

나무를 다시 구울 때는 `--rebake`를 붙인다. 원본은 저장소 밖 `~/Sanbit-originals`에 둔다.

## 3. 기준

- 게임 동작은 바꾸지 않는다. 맵 코드를 고쳐야 하면 `if scanned:` 분기 안에서 고친다.
- 검수 시트에서 확인할 것: 물가가 곧은 선이 아니라 지형을 따라가는지, 돌과 소품이 땅에 앉아 있는지, 해를 등진 면에 그늘이 지는지, 나무와 지면 색이 장소와 맞는지(제주는 검은 현무암, 열대는 짙은 녹색 등), 화면이 뿌옇게 바래지 않았는지.
- 스캔은 장소당 3~4종, 나무 세트는 꼭 필요할 때만 새로 만든다. 나무 모델은 1천만 삼각형을 넘으면 굽기가 느리다.
- 커밋하는 파일은 명세 JSON, 새 스캔·아틀라스(`assets/photoreal`)와 그 `.import`, `SOURCES.md`, `Credits.txt`, 그리고 고친 맵 코드다. `review/`는 추적하지 않는다.

## 4. 자연물 키트 (`nature/`)

진짜 3D 나무·풀·수초·고사리·통나무·바위를 GLB로 굽는다. 임포스터 아틀라스와 달리 어느 쪽에서 봐도 입체이고 그림자를 드리운다.

```powershell
cd tools/scenery/nature; npm ci --ignore-scripts; npm run bake
```

- 도구: `@threenative/procedural-environment` 0.1.28(MIT, 굽기 전용 개발 의존성, 게임에 실리지 않음). 목록은 `bake.mjs`의 `VEGETATION`·`ROCKS`이고, 같은 버전·프리셋·시드면 같은 바이트가 나온다. 조각을 늘릴 때는 GLB를 고치지 말고 목록에 줄을 더해 다시 굽는다.
- 산출물: `assets/photoreal/nature/<id>.glb`(LFS), 껍질·잎 텍스처(`<처음 쓰는 조각>_<bark|leaf>_<color|normal>.webp`, 여러 조각이 같은 텍스처면 한 장을 같이 쓴다), 바위 텍스처 두 장, 조각별 크기·삼각형 수를 적은 `kit.json`, 그리고 이 모두의 `.import`. 생성기는 텍스처를 GLB 안에 넣지만 베이크가 꺼내서 GLB가 uri로 가리키게 하므로, Godot은 GLB 옆에 추출본을 만들지 않고 커밋된 텍스처를 쓴다. `.import`는 밉맵과 VRAM 압축을 켜고 노멀맵은 2채널(RGTC)로 가져온다(셰이더가 z를 다시 계산한다). uid는 경로에서 나오므로 다시 구워도 같은 파일이 나온다. 먼 LOD는 Godot 가져오기가 만든다.
- 게임에서: `NatureKit.piece('pine', 14.0)`이 높이 14 m 소나무를 밑동이 y 0에 오게 돌려준다. 바위는 `NatureRock.gdshader`를 입고, `NatureKit.wet(node, 수면 높이)`로 물에 잠긴 부분이 젖는다.
- 바람: 나무와 피복은 `maps/photoreal/NatureFoliage.gdshader`를 입는다. 조각 밑동(y 0)은 그대로 두고 꼭대기로 갈수록 장소의 공용 바람(`maps/Wind.gdshaderinc`)으로 휘고, 잎은 따로 떤다. 나무는 갈대보다 뻣뻣하고 통나무·그루터기는 움직이지 않는다. 맵은 배치한 뒤 `NatureKit.foliage_materials()`를 `windy()`에 넘긴다. GLB의 `_WIND`·`_ROCK`·`_COVER`·`_WET` 정점 속성은 쓰지 않는다. 휘는 양은 조각 안의 높이로 정한다.
- 내려받은 식물: 맵이 `scenery()`로 놓는 Poly Haven 고사리·풀·쐐기풀·잡초·관목·민들레(`MapBase.SWAYING`, 뻣뻣함 1.0~2.6)도 실사 티어에서는 내려받은 재질의 색·법선·거칠기 맵을 그대로 옮긴 `NatureFoliage.gdshader`를 입고 `windy()`에 넘겨져 키트 피복과 같은 바람에 휜다. 잎에는 키트 잎과 같은 역광(`LEAF_GLOW`)을 주고, 법선 맵이 없는 재질은 법선 세기를 0으로 둔다. 메시는 건드리지 않고 사본마다 같은 재질을 덮어 쓴다. `scenery()`로 이 모델을 놓는 곳이면 어디든 흔들리므로 카심부·물안개·솔개·제주와 산빛 저수지 둑(`SetDressing`)이 바뀌고, 사이프러스 늪은 `MapBase.STILL_PLANTS`로 지금처럼 멈춰 둔다(검수는 그곳 식물이 재질을 덮어쓰지 않았고, 흔들리는 잎 셰이더는 더더욱 안 입었는지 본다). 뿌리 덩이(`root_cluster_01`)와 바위는 움직이지 않는다. 실사 티어가 아니면 지금처럼 멈춰 있다. 검수: CI `look` 아티팩트의 `plant_sway_forward_plus.png`는 식물 하나씩 세게 부는 바람 속에서 3분의 1초 간격으로 두 번 그려, 첫 장 위에 바뀐 화소를 빨갛게 칠한 것이다. 로그의 `PLANT_SWAY <id> moved=<n>px`가 식물마다 움직인 화소 수이고, 재질이 안 바뀌었거나 바람에 안 붙었거나 칸 넓이에 비례한 기준(666x333 칸에서 150화소, 식물이 늘어 칸이 작아지면 그만큼 낮게) 미만으로 움직이면 실패한다. 로컬에서는 `godot --rendering-method forward_plus --path . --script tools/scenery/plant_sway_preview.gd ++ review/plant_sway.png`.
- 물가 물선: 1절 `kit`의 `swash`가 있는 장소는 물가가 고정된 선이 아니다. 물선이 약 5초마다 한 번씩 빠르게 둑을 타고 올라왔다가 천천히 물러나고, 물가를 따라 위상과 닿는 높이가 달라 한 줄로 오가지 않는다(`maps/Swash.gdshaderinc`). 실사 수면(`WaterReal`)은 가장자리를 그만큼 옮기고, 물가 거품은 그 가장자리를 따라가며 물이 올라올 때 넓고 짙어졌다가 물러날 때 옅어진다. 지면(`Ground.gdshader`)은 물이 방금 물러난 자리, 곧 지금 물선과 마지막 물결이 닿은 높이 사이에 짙고 윤기 나는 젖은 막을 남기고, 그 막은 몇 초에 걸쳐 마른다. 수면·지면·`MapBase.swash_at`은 장소의 시계(`swell_time`)와 같은 `SWASH_*` 상수를 써서 함께 움직이고, CI 게이트가 두 쪽 상수가 같은지 검사한다. 실사 티어가 아닐 때는 그대로다. 검수: `tools/scenery/shore_swash_preview.gd`가 1절 `kit`이나 `shore`를 둔 장소(지금 여덟 곳)를 모두 게임처럼 통째로 지어, 지면·수면이 그 값을 받았는지 확인하고 가운데에서 가까운 얕은 물 몇 곳에서 열여섯 방향으로 물선이 가장 멀리 오르내리는 둑을 고른다. 로그의 `SHORE_SWASH <장소> at= rise= travel=` 줄이 그 둑과 움직인 거리이고, 값을 못 받았거나 물선이 2 cm 미만으로 움직이면 실패한다. CI 게이트는 그리지 않고 확인만 한다(통째로 지은 장소는 소프트웨어 렌더러에서 한 곳 그리는 데 몇 분 걸린다). PNG를 넘기면 그 둑을 한 줄씩 그린다(왼쪽: 물결 꼭대기, 오른쪽: 물러나는 길의 70%): `godot --rendering-method forward_plus --path . --script tools/scenery/shore_swash_preview.gd ++ review/shore_swash.png`. 거리는 두 시트 모두 `tools/scenery/ShoreLap.gd`가 셰이더가 그리는 지면 메시 위에서 잰다.
- 바다 거품: 제주 갯바위의 거품 띠(`maps/Foam.gdshader`)는 이미 바다 너울(`Swell.gdshaderinc`)을 장소의 시계로 따라 너울이 밀려오면 바위에서 멀리까지 하얗게 퍼졌다가 빠지면 좁아진다. 하구 서쪽 모래밭의 밀려오는 파도(`maps/Surf.gdshader`)도 실사 티어에서는 `on_swell` 1로 같은 너울을 따른다. 물마루가 오면 물이 모래를 더 높이 타고 오르고 흰 띠와 그 뒤의 젖은 모래가 넓어지며, 골이 오면 물러나며 좁아진다. 너울 물마루가 띠를 비스듬히 지나가므로 오르내림이 해변을 따라 흘러간다. 실사 티어가 아니면 `on_swell` 0으로 예전처럼 제 박자대로 친다. 검수: `shore_swash_preview.gd`가 하구를 지을 때 해변 파도가 너울에 붙었는지 보고 `SHORE_SURF estuary_breakwater on the swell`을 찍는다.
- 배치: 많이 깔리는 피복은 `NatureKit.mesh(id)`로 메시와 조각 안 위치를 받아 MultiMesh로 깔고, 나무·바위·통나무는 `NatureKit.piece(id, 높이)`로 하나씩 둔다(나무마다 LOD가 따로 걸린다). 물가 배치는 1절의 `kit` 표와 `MapBase.waterside_kit()`이 맡는다. 지금은 산빛 저수지, 후지산 호숫가, 솔개 강굽이, 물안개 계곡, 아마존 흑수강, 카심부 여울, 갯벌, 하구 방파제에 깔린다.
- 검수: CI의 `look` 아티팩트에 `nature_forward_plus.png`(위: 나무, 아래: 풀·통나무·바위, 왼쪽 회색 기둥이 1.75 m)가 있다. 로컬에서는 `godot --rendering-method forward_plus --path . --script tools/scenery/nature_preview.gd ++ review/nature.png`. 같은 아티팩트의 `sanbit_kit_forward_plus.png`는 산빛 저수지의 실사 지면과 키트 층만 지어 그린 것이다(위: 잔교에서 본 맞은편 물가, 가운데: 배에서 본 물가 두 곳, 맑은 하늘 아래 장소 색을 입힌 실사 수면). 수면은 장소 스크립트가 넘기는 물 값 위에 실사 티어 `air`를 게임처럼 덮어 쓰고, 컷마다 거울 카메라를 따로 두어 실제 게임처럼 반사·얕은 바닥 비침·물가 거품·젖은 띠가 보이므로, 반사 대상이 무엇인지 알아볼 수 있는지와 갈대·바위 밑동이 물속 바닥에 닿아 보이는지를 이 시트로 판정한다. 여덟 장 모두 세 번째 줄은 물가의 얕은 물(수심 0.12~0.6 m, 해를 가장 등진 컷의 시선을 따라 처음 나오는 곳)을 3 m 앞, 1.5 m 높이에서 가까이 본 같은 컷 두 장으로, 왼쪽은 장소의 `caustics`, 오른쪽은 caustics 0이라 두 장의 차이가 곧 바닥의 빛 그물이다. CI 로그의 `PLACE_PREVIEW_SHALLOW` 줄이 그 지점(`at`, `depth`), 물이 거울에서 읽은 장면 밝기(`light`), 빛 그물이 4/255 이상 밝힌 화소 비율(`lit`)과 가장 많이 밝힌 양(`peak`)을 남기고, 키트에 `caustics`가 있는 장소는 `lit`가 0.02 미만이거나 `peak`가 6 미만이면 실패한다. 아마존 흑수강, 카심부 여울, 갯벌은 빛 그물을 두지 않아(물 표현은 따로 조정) 줄만 남긴다. 네 번째 줄은 세 번째 줄 컷이 보는 곳에서 열여섯 방향으로 둑을 찾아, 물선이 가장 멀리 오르내리는 둑(벽이나 가파른 바위는 물선이 거의 안 움직인다. 거리는 셰이더가 그리는 지면 메시 위에서 잰다)의 쉬는 물선이 닿는 곳을 2.5 m 앞, 1.2 m 높이에서 본 같은 컷 두 장으로, 왼쪽은 물결이 가장 높이 올라온 때, 오른쪽은 물러나는 길의 70%쯤 간 때라 물선과 거품이 물러난 거리와 그 위에 남은 젖은 막이 보인다. `PLACE_PREVIEW_SWASH` 줄이 그 지점(`at`), 두 때 사이에 수면이 내려간 높이(`rise`)와 물선이 땅 위로 옮겨 간 거리(`travel`)를 cm로 남기고, `travel`이 2 cm 미만이면 실패한다. `fuji_kit_forward_plus.png`는 후지산 호숫가를 같은 방식으로 그린 것이다(위: 호수 가운데서 본 서북쪽 물가, 가운데: 서쪽과 동쪽 물가). `solgae_kit_forward_plus.png`는 솔개 강굽이다(위: 낚시 자리에서 본 물굽이, 가운데: 서쪽과 동쪽 둑). `mist_kit_forward_plus.png`는 물안개 계곡이다(위: 낚시 바위에서 본 하류, 가운데: 왼쪽과 오른쪽 둑). `amazon_kit_forward_plus.png`는 아마존 흑수강이다(위: 선착장에서 본 맞은편 둑, 가운데: 선착장 서쪽과 동쪽 둑). `casimbu_kit_forward_plus.png`는 카심부 여울이다. 키트는 낚시 바위 바로 아래쪽 동쪽 낮은 둑 10 m(강을 따라 z 5.5~15.5)에만 두세 군락으로 두고, 낚시꾼이 서는 자리에서 4.5 m 안에는 두지 않으며, 그 군락 자리에는 원래 물가 풀(`forest()`의 edge·bank 다발)을 빼서 둘이 겹치지 않는다(위: 물웅덩이 가운데서 본 그 둑, 가운데: 위쪽과 아래쪽에서 본 같은 둑). `tidal_kit_forward_plus.png`는 갯벌이다(위: 갯골 아래쪽에서 본 오른쪽 둑, 가운데: 갯골 안에서 본 왼쪽과 오른쪽 둑). `estuary_kit_forward_plus.png`는 하구 방파제다(위: 서쪽 방파제 뿌리 쪽에서 본 서쪽 모래둑, 가운데: 모래둑 가까이에서 본 모래둑과 하천 어귀에서 상류 쪽으로 본 양쪽 하천 둑). 스폰 A는 동쪽 바다를 보고 서므로 키트를 보지 않는다. 갯벌과 하구 키트는 풀포기만이라 `pieces=0`이고 `least`는 5로 남으며, CI 게이트는 장소 명세(JSON)의 `kit`에서 풀(`cover`)과 바위·나무(`rocks.count`, `wood`)를 두는지 읽어, 바위·나무가 없으면 `pieces=0`을 요구한다(카심부도 이렇다). 물가를 자체 모델로만 꾸며 `cover`까지 비운 장소는 시트를 건너뛰고 로그에 `skipped`를 남긴다. 여덟 장 모두 `PLACE_PREVIEW_HOLD` 줄이 바위·통나무·그루터기·나무 하나하나가 셰이더가 그리는 지면 메시(물밑 포함, `ShoreLap.ground_y`)에 닿는 점의 가장 적은 수(`least`)를 남긴다. 점은 조각 자신의 바닥에서 고른다. 가장 낮은 띠(높이의 12%, 적어도 10 cm)의 꼭짓점을 가운데 기준 네 쪽으로 나눠 쪽마다 가장 낮은 꼭짓점 하나, 그리고 띠 가운데에 가장 가까운 꼭짓점 하나다. 지면이 그 점에서 8 cm 안으로 올라오거나 묻으면 닿은 것이다. 같은 줄의 `out`은 물선에서 1 m 넘게 물 쪽으로 나간 키트 수(풀 포함), `seen`은 스폰 A(`spawn()`)와 시트의 왼쪽·오른쪽 둑 컷(가운데 줄 두 장, 낚시꾼이 양옆으로 내려오는 자리)이 시선 좌우 25도, 2~40 m 안에서 보는 키트 수다. `least`가 3 미만이거나, `out`이 0이 아니거나, 왼쪽·오른쪽 컷이 키트를 하나도 못 보면(검사가 빈 곳을 보는 것이므로) 실패한다. 3점 미만인 조각은 `PLACE_PREVIEW_AFLOAT` 줄에 이름, 자리, 점마다 지면 위로 뜬 높이(m, 음수는 묻힘)를 남긴다. 키트는 `height()`가 아니라 그 메시 높이(`MapBase.drawn_height`)에 놓인다. 메시는 꼭짓점 사이를 평면 삼각형으로 잇고 가파른 물가의 단차를 한 칸에 걸친 비탈로 그리므로, 그 차이만큼 조각이 뜨거나 묻히지 않게 하려는 것이다. 바위·통나무·그루터기·나무는 놓인 뒤 `MapBase.kit_settle`이 같은 점(`MapBase.kit_feet`, 같은 꼭짓점이나 1 cm 안의 점은 하나로 세고, 셋이 안 되면 띠의 양 끝을 더하며, 기울여 놓은 통나무는 하단 30%가 아니라 꼭짓점 전부에서 고른다) 가운데 셋이 그 메시에서 5 cm 안에 닿을 때까지 내려 앉히고, 그러려면 조각 높이의 40%를 넘게 묻어야 하는 자리(가파른 비탈, 깊이 팬 땅)는 버리고 다른 자리를 찾는다. 검사는 같은 다섯 점을 시트가 따로 읽은 메시 삼각형(`ShoreLap.ground_y`)으로 잰다. 로컬에서는 `godot --rendering-method forward_plus --path . --script tools/scenery/place_kit_preview.gd ++ <장소 id> review/<장소>_kit.png`. 새 장소를 더하면 이 스크립트의 `PLACES`와 `ci/godot_gate.py`의 `LOOK_PLACES`에 한 줄씩 넣는다.
- 아직 안 쓴 후보: WeedsJS(기존 GLB에 이끼 덮기), `dgreenheck/ez-tree`(수종별 LOD 나무).
- 수면 원인 검사: 게임 화면에서 수면이 어느 순간 어두워지거나 단색으로 꺼지는 원인을 볼 때는 `tools/scenery/water_ab_probe.gd`를 쓴다. 장소를 게임처럼 통째로 짓고(날씨, 해, 하늘, 실사 티어 `air` 포함) 돌리면서, 한 눈으로 같은 프레임에 다섯 장을 그린다. A는 게임 그대로의 수면, A2는 그와 똑같은 복사본(A/A, 같은 수면을 두 번 그렸을 때 저절로 나는 차이), C0은 빛 그물을 끈 수면, C1은 빛 그물을 0.8(또는 `caustics=`)로 둔 수면, N은 수면이 없는 화면이다. 눈은 `eye=<x>,<y>,<z> yaw=<도> pitch=<도> fov=<도>`로 실제 촬영 눈을 주고, 안 주면 스폰 자리 낚시꾼 눈(1.59 m, 시야 68도)이다. 크기는 기본 1920x1080이고 게임 창의 MSAA 4x와 SMAA를 쓴다. 장소의 원래 수면은 게임에서 쓰지 않는 렌더 층 14로, 복사본은 11~13으로 옮겨 각 화면이 다른 수면만 빼고 그린다. 그래서 게임이 층 2에 두는 물고기·찌·낚싯줄·물보라는 다섯 장 모두에 똑같이 들어가고, 거울(층 1)에는 어느 수면도 들지 않는다. 시계는 셋을 따로 찍는다: `clock`은 장소 시계(장소를 지은 때 0, 물선·너울의 `swell_time`), `time`은 같은 프레임에 GPU에서 읽은 렌더러 TIME(물결·빛 그물·거품), `wall`은 엔진이 뜬 뒤 실제 초다. 첫 프레임에 `WATER_AB <장소> start clock= time= wall=`을 한 번 찍으니 `time`에서 `clock`을 뺀 값으로 두 시계 사이를 옮긴다. `--fixed-fps 60`으로 돌리면 프레임마다 `clock`과 `time`이 1/60초씩만 가서 읽느라 늦어져도 건너뛰는 순간이 없다. 볼 구간은 `spans=<시작>-<끝>,<시작>-<끝>`으로 여러 개를 주거나 `from=`·`to=`로 하나를 주며, 둘 중 하나는 꼭 줘야 한다(양 끝 포함, `on=clock|time`으로 어느 시계로 셀지 고름, 기본은 `clock`). 다섯 화면은 기본으로 매 프레임 그린다. `skip=1`을 주면 구간 밖에서는 다섯 화면과 장소의 반사 거울을 그리지 않고 장소만 돌려 시계를 게임처럼 진행시키다가 구간 0.1초 전부터 둘 다 다시 그려, 실행이 짧아진다. 0.1초 안에 시작하는 구간은 첫 프레임부터 그린다. 구간 안의 프레임은 하나도 빼지 않고 모두 그리고 줄을 찍는다. 구간마다 끝에 `WATER_AB <장소> span <시계> <시작>-<끝> first= last= step= frames= OK`를 찍는데, 이 값은 실제로 찍힌 줄의 시각으로 센다. 찍힌 줄이 양 끝에 닿지 않거나 두 프레임 넘게 건너뛰면 `SHORT`를 찍고 실패한다. 영역은 두 가지다. 눈에서 8화소 간격 격자로 한 번 정하는 자동 영역(시선이 땅보다 수면을 먼저 만나고 수면이 화소를 바꾸는 곳이 물, 그중 바닥이 0.6 m보다 얕은 곳이 얕은 물, 80 m 안에서 수면 위 땅을 만나는 곳이 마른땅)은 첫 프레임에 N과 차이가 없던 곳을 빼므로 암전 자리를 놓칠 수 있다. 그래서 `roi=<이름>:<왼>,<위>,<오른>,<아래>`(화면 비율 0~1, 여러 개)로 고정 상자를 주면 상자 전체(4화소 간격)를 매 프레임 재고, 시작할 때 `WATER_AB <장소> roi <이름> box=<화소> water=<자동 물 비율>`을 찍는다. `WATER_AB` 줄은 네 장(A/A2/C0/C1)마다 얕은 물·물·마른땅 평균 밝기와 물에서 마른땅 기준을 뺀 `gap`, A와 A2의 평균·최대 차이(`aa`), 얕은 물에서 C1이 C0보다 밝힌 평균(`lift`)과 4/255 이상 밝힌 비율(`lit`), 상자마다 `roi_<이름>=`과 마른땅 기준을 뺀 `roi_<이름>_gap=`을 남긴다. 마른땅 기준은 `roi=dry:...` 상자가 있으면 그 상자이고, 없으면 자동 마른땅 영역이다. 둘 다 없으면(`regions dry=0`) 실패하며, 어느 쪽을 썼는지 `regions` 줄의 `base=`에 남긴다. 화면 전체 광량이 바뀌어도 `gap`은 거의 그대로이고(물과 땅이 함께 어두워지는 만큼 비례해서 조금 줄 뿐이다), 물만 어두워지면 `gap`이 움직인다. A에서 물이 꺼질 때 C0도 함께 꺼지면 빛 그물이 아닌 원인이고, A만 꺼지면 빛 그물 쪽이다. `keep=`가 없으면 PNG는 기본으로 프레임마다(`sheet=`로 띄울 수 있다) A, A2, C0, C1, N과 영역 지도(상자는 빨간 테)를 한 줄로 붙이고, 한 파일에 80줄까지 담는다. 구간이나 파일이 여럿이면 `<이름>_<구간>_<번호>.png`로 저장하고, 파일마다 `WATER_AB <장소> png <파일> span= rows= clock=<첫 줄>-<끝 줄> time=<첫 줄>-<끝 줄>`을 찍어 PNG의 줄과 로그 시각을 맞춰 볼 수 있다. `keep=<폴더>`를 주면 축소 PNG 대신 줄마다 A·C0·C1·N 네 장을 그린 크기 그대로(기본 1080p) `<장소>_s<구간>_<줄>_clock<초>_time<초>_<A|A2|C0|C1|N>.png`로 남기고(A2는 `aa` 수치로 판정하므로 기본으로는 남기지 않고, `keep_views=5`를 주면 다섯 장 모두 남긴다), 끝에 `WATER_AB <장소> keep <폴더> files=<수>`를 찍는다. 장소 전체를 한 프레임에 다섯 번 그리므로 CI의 소프트웨어 렌더러로는 정해진 시간 안에 끝나지 않아, CI는 스크립트가 문법 오류 없이 읽히는지만 본다(`--check-only`). 실제 검사는 그래픽 카드에서 돌린다. 그래픽 카드에서 닷츠가 고른 눈과 상자로 세 암전 창(후지 둘, 산빛 하나)을 볼 때는 `godot --rendering-method forward_plus --fixed-fps 60 --path . --script tools/scenery/water_ab_probe.gd ++ fuji_lake review/fuji_ab.png eye=-3.6,2.585,13.4 yaw=27.951 pitch=-29.863 fov=68 spans=7.6-9.0,9.1-10.2 keep=review/fuji_frames roi=near1:0.583333,0.364815,0.718750,0.394444 roi=near2:0.703125,0.411111,0.796875,0.441667 roi=dry:0.182292,0.671296,0.307292,0.737963 roi=far:0.479167,0.166667,0.630208,0.203704`와 `... ++ sanbit_reservoir review/sanbit_ab.png eye=-32,2.016,15.658 yaw=0 pitch=-30.65 fov=68 spans=9.6-10.2 keep=review/sanbit_frames roi=water:0.593750,0.375000,0.968750,0.740741 roi=near:0.408854,0.349074,0.494792,0.464815 roi=dry:0.072917,0.637037,0.312500,0.848148`. 두 줄 모두 끝에 `skip=1`을 붙이면 구간 밖 프레임(후지는 612프레임 중 약 460프레임)을 그리지 않아 훨씬 빨리 끝난다. 영상의 암전 시각이 촬영 시작이나 렌더러 TIME 기준이라 이 구간에서 암전이 안 보이면, 첫 줄 `start clock= time=`의 차이만큼 `spans`를 옮기거나 같은 숫자에 `on=time`을 붙여 다시 돌린다.

## 5. 포토스캔 나무·하층 식생·산줄기 (산빛 저수지)

`tools/scenery/trees/`가 Poly Haven 원본에서 `assets/photoreal/trees/`와 `understory/`를 만든다. Python 쪽은 `numpy`, `numba`, `opencv-python`, `scipy`, `scikit-learn`, `pillow`가 필요하다(numba 때문에 numpy는 2.2). Blender는 5.2.

1. `scan_trees.py`: 잔가지 인스턴스를 되찾아 아틀라스와 카드 배열(`.npz`)을 만든다.
2. `assemble.py`(Blender): 줄기를 거리별로 줄이고 카드를 합쳐 나무 GLB를 낸다. 이어서 `tents.py <나무.glb>`로 가지가 갈라지는 곳에 생긴 넓은 삼각형을 접는다.
3. `fallen_leaves.py`(낙엽 아틀라스), `understory.py`·`litter.py`·`rocks.py`(Blender), `textures.py`: 하층 식생·낙엽·바위·조약돌과 그 텍스처.
4. `../hills_bake.py`: 침식 산줄기.

게임에서는 `maps/photoreal/ScanTrees.gd`(나무), `ScanCover.gd`(하층 식생·바위), `ScanHills.gd`(산줄기)가 깐다. 나무는 27 m와 92 m에서 가벼운 메시로 바뀌고, 그림자와 수면 반사에는 따로 가벼운 메시를 쓴다. 다른 장소로 넓힐 때는 이 세 파일을 그대로 부른다.

나무의 잎은 스캔에서 찍은 가지·잎 덩이를 원래 자리의 입체 카드로 세운 것이고, 줄기와 큰 가지는 입체 메시다. 나무 한 그루를 교차 평면 두세 장으로 대신하는 방식(금지)이 아니다.

바닥(`maps/photoreal/GroundPatch.gd`): 지형 메시는 1 m 간격이라 스캔 속 돌과 뿌리가 그림으로만 보인다. 그래서 눈 주위에 촘촘한 메시(10 m 폭 2 cm, 42 m 폭 12.5 cm)를 겹치고, 스캔의 실측 높이로 실제로 밀어 올린다. 지형 메시보다 아래로는 내려가지 않으므로 충돌과 `drawn_height()` 배치는 그대로다. 낱돌(`GroundStone`)과 낙엽(`GroundLeaf`)도 같은 높이 함수를 읽어 그 표면에 놓인다. 낙엽 밑의 그림자는 `LeafShade`가 잎을 땅에 눕혀 해 반대쪽으로 밀어 그린다(그림자 지도로는 이만큼 작은 틈이 안 나온다). 다른 장소에서는 `lay()`에 두 스캔의 `_height.webp`와 높이(m)를 주면 된다.

땅에 서는 것(`GroundPatch.foot()`): 건물, 기둥, 나무, 바위의 자리를 접지 지도에 찍으면 그 둘레로 흙이 쌓이고(최대 16 cm) 그늘이 진다. `stain()`은 벽과 기둥 밑동에 흙탕물 얼룩과 이끼를 덧그린다. 건물을 새로 놓을 때는 `foot()`과 `stain()`을 부르고, 밑동에 기초석과 잡초(`Reservoir.gd`의 `_plant_feet`, `_scatter_stones`)를 함께 둔다. 지형에 상자만 올려 두지 않는다.

잡초와 이끼(`weeds/`): WeedsJS(MIT)로 잎까지 모델링한 GLB를 굽는다. 버전은 `package.json`에 커밋으로 고정했다.

```powershell
cd tools/scenery/weeds; npm ci --ignore-scripts; npm run bake
```

생물(`maps/LakeLife.gd`): 치어떼, 잉어, 잠자리, 소금쟁이, 개구리, 낙엽, 수초, 부유물과 저수지 소리를 맡는다. 치어는 찌가 떨어지거나 누가 뛰면 달아나고, 가만히 서 있으면 모여든다. 소리는 게임의 시간대와 날씨를 따른다(`CALLS`, `BEDS`). 낚시 확률과 저장에는 영향이 없다. 모델은 `life/creatures.py`가 만든다.

```powershell
blender -b --python tools/scenery/life/creatures.py -- .
```

물속(`WaterReal.gdshader`): `refraction`은 물속 물체가 수면을 따라 일렁이는 정도, `silt`는 깊이 1 m마다 흐려지는 정도다(기본 0). 물속에 넣는 것은 렌더 층 2에 두어 거울 반사에서 빼고, 셰이더에서 깊이에 따라 물빛으로 묻히게 한다(`Shoal`, `Weed`의 `sunk`).

바람(`maps/Wind.gdshaderinc`의 `wind_sway`): 식물마다 자란 자리에서 뽑은 네 값으로 늦게 반응하는 정도, 흔들리는 속도, 휘는 정도, 기우는 방향이 달라진다. 시간에 돌풍 세기를 곱하지 않는다. 곱하면 플레이가 길어질수록 떨림이 빨라진다. `life/sway_check.py`가 이웃 포기의 상관과 30분 뒤의 속도를 검사한다.

날씨(`WeatherLook.gd`): 시간대와 날씨를 상태 하나로 합쳐 하늘, 해, 안개, 바람, 수면, 젖은 땅, 비가 함께 읽는다. 맑은 낮은 장소 명세 그대로다. 비에 젖는 재질은 전역 셰이더 값 `rain_wet`을 읽는다.

`Ground.gdshader`의 `steep`·`lift`·`near_patch`와 `WaterReal.gdshader`의 `lake`는 기본값 0이고, 켠 장소에만 적용된다(지금은 산빛 저수지뿐). 스캔 텍스처의 비등방 필터는 모든 장소에 적용된다.

### 관리소 통나무집 (`lodge/`)

`blender -b --python tools/scenery/lodge/make_lodge.py -- <fishing_3d>`가 `assets/photoreal/lodge/lodge.glb`를 만듭니다. 벽 자리와 충돌은 예전 관리소와 같습니다. 재질은 이름(`log`, `cut`, `timber`, `shake`, `paint`, `cloth` 등)만 모델에 있고 `Reservoir.gd`의 `_lodge_cabin()`이 스캔 재질을 입힙니다.

### 처음 한 번 튀는 프레임

물보라, 물고기, UI 재질처럼 플레이 중 처음 쓰는 것은 `scripts/Warmup.gd`가 장소에 도착할 때 땅속에서 한 번 그려 준비합니다. 물고기는 찌를 기다리는 동안 뒤에서 불러옵니다. 새 효과를 더하면 멈춘 화면의 중앙값만 보지 말고, 걷고 던지고 올리는 동안의 가장 느린 프레임도 잽니다.


### 수중 햇살 gobo 시험 (카심부 파일럿)

- `WeatherLook` 카심부 `gobo_alpha=.16`, `gobo_blur=.06` 기본, 다른 지도 alpha=0. `gobo_blur` 기본 범위 .05~.08, 화면 픽셀 및 수심에 따른 필터링 별도. 기존 바닥 `caustics`와 LiveWater·meniscus·반사·물리값에 손대지 않는 Forward+ 시각 파일럿이다.
- 2302b52c RTX 4070 1080p에서 실제 셰이더/동일 프레임 A/A2 0 확인. 하지만 alpha .26 기본 화면은 물 평균 +5.1/255 (82.5→87.6), peak25~26, 최소 채널 변화 −13, 마른땅 max1로 흐린 회색 막이 자갈 대비를 가렸다. alpha .35와 28° 하향 컷도 연기 같은 띠였으므로 기존 후보는 시각 HOLD.
- 개선: 화면에 비친 원래 바닥 밝기(기존 bed caustics 및 LiveWater 물마루 조정 전)를 한 번만 읽고, 실제 파도/태양 방향과 기존 caustic net의 월드 좌표·시간을 공유한다. net AA 진폭 정규화 후 .78 기준선을 뺀 양수 얇은 ridge와 독립 저주파 patch(.60→.80)로 잘게 끊고, 4개 샘플 중 가장 강한 좁은 광선 구간만 취한다. 전체 수중층에 빛을 누적하지 않으며 화면당 추가 radiance는 선형 .018 이하다. 수심 1.2m 이하 및 7m 이상 off, 2~4m 최대, 태양을 비스듬히 보는 때만으로 제한하고 약 28° 이상 하향·천정 태양·등진 시야에서 소멸. 탁수·급류·거품·먼 수면(8~24m)·밤·비·흐림 감쇠. 깊이와 각도 조건부 샘플링이므로 실제 섀도우맵 광선 추적은 아니다.
- CPU 수식 표본(4시각×45×45 world positions = 8,100/조건, 고정 40° 태양/평탄 수면, RGB 후처리 및 실제 RTX 화면 아닌 근사): 깊이2.7m, sunward/12.7° down, alpha .16/.26/.35 raw mask 점유 10.8%·근사 2단계 이상 lit 비율 5.27/6.25/6.72%, 평균 +.26/.33/.37/255, peak5.88/255. 깊이 .6/1.2m, 7m, away/side, 28° down, 천정, rain/night, blackwater, 24m far 및 alpha0은 0. 실제 결과는 카메라별로 별도 검증한다.
- 동일 프레임 A/B: `godot --rendering-method forward_plus --audio-driver Dummy --fixed-fps 60 --path fishing_3d --script res://tools/scenery/water_ab_probe.gd ++ casimbu_riffle builds/captures/casimbu-gobo.png gobo=0.16 period=day weather=clear from=0.4 to=1.0` 에 동일 실기 eye/yaw/pitch를 지정(C0/C1 **gobo_alpha만** 0/값). `gobo=.26`, `gobo=.35` 스트레스도 비교. `gobo` 생략 시 본래 bed caustic A/B 그대로. `gobo_changed`는 물 화소에서 RGB 어느 채널 1/255 이상 달라진 비율, `gobo_lit`는 밝기 2/255 이상 상승 비율, `gobo_dark_frac`은 음수 채널 2/255 이상 비율. 목표: 물 평균 +1/255 이하, peak20 이하, 변경 영역 15% 이하, 마른땅·night/rain 변화 0, A/A2 동일/어두워지는 띠 없음, 얕은 자갈 대비 및 원래 물 반사 유지. 태양 방향은 `WATER_GOBO direction` 로그로 고정, away/하향과 가까운 물선도 별도 비교. 기본 alpha0 산빛 p95 및 카심부 1080p p95/VRAM 회귀 확인. 실제 독립 블라인드 리뷰가 다시 미흡하면 카심부 기본 alpha도 0으로 내려 기본 게임 화면을 보존하며 범위 승인 전 머지하지 않는다.
