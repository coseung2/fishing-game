# 맵 실사화 인계서: 산빛 저수지에서 다음 맵으로

산빛 저수지([PR #232](https://github.com/coseung2/fishing-game/pull/232))에서 실제로 한 순서와 막혔던 곳을 다음 맵 담당자가 그대로 쓰도록 정리했다. 규칙은 [AGENTS.md](../AGENTS.md)와 [fishing_3d/AGENTS.md](../fishing_3d/AGENTS.md)가 우선하고, 이 문서는 방법이다. 명령은 따로 적지 않으면 `fishing_3d/`에서 실행한다.

**산빛은 아직 완성 판정을 받지 않았다.** 사진 기준 블라인드 심사 3회의 결과는 모두 불통과이고, 마지막은 상용 수준 1장, 거의 6장, 데모 1장이다. 남은 지적은 [심사 기록](references/sanbit_reservoir.md)에 있다. "산빛만큼"이 아니라 그 지적까지 넘는 것을 목표로 잡는다.

## 1. 제작 순서

### 도구

| 도구 | 쓴 버전 | 용도 |
|---|---|---|
| Godot | 4.8 stable (로컬·CI) | 실행·캡처·장소 굽기 |
| Blender | 5.2 | 나무 조립, 하층 식생, 바위, 관리소, 낙엽 |
| Python | 3.12: numpy 2.2.6, numba 0.68.1, opencv-python-headless 5.1.0, scipy 1.18.1, scikit-learn 1.10.0, pillow 13.0.0 | 아틀라스, 산줄기, 비교 |
| Node | 24 | 자연물 키트와 잡초 굽기 |
| PowerShell | 7 | `tools/hidden.ps1`, `look.ps1` |

numpy는 numba 때문에 2.2대를 쓴다. 원본은 저장소 밖 `~/Sanbit-originals/{trees,plants,rocks,leaves}`에 둔다.

### 순서

1. **레퍼런스.** 계절·시간·날씨를 먼저 하나로 정하고 사진 3~5장을 고른 뒤 사용자 확인을 받는다. 사진마다 무엇을 볼지 나눈다(색은 이 사진, 산 모양은 저 사진). 계절이 섞인 사진을 한꺼번에 기준으로 삼으면 색이 갈피를 잃는다. 사진은 `builds/references/<장소>/`, 출처는 `docs/references/<장소>.md`.
2. **시점 고정.** `tools/scenery/look/views/<장소>.json`에 8~11개 시점을 적고 변경 전 캡처를 남긴다(4절).
3. **빛.** 장소 JSON의 `air`에서 해 높이, 노출, 안개, 대비를 맞춘다. 아래 "막히는 곳" 1번을 먼저 확인한다. 순서를 바꾸면 뒤의 색을 전부 다시 만진다.
4. **나무.** 스캔에서 거리별 4단계를 굽는다.
   ```powershell
   python tools/scenery/trees/scan_trees.py <원본>/trees <작업 폴더>
   blender -b --python tools/scenery/trees/assemble.py -- <작업 폴더> assets/photoreal/trees
   python tools/scenery/trees/tents.py assets/photoreal/trees/<나무>.glb
   ```
   `scan_trees.py`는 잔가지 인스턴스를 되찾아 색·알파·노멀 아틀라스와 카드 배열을 만든다. `assemble.py`는 줄기를 줄이고 카드를 합쳐 `l0`~`l3`를 낸다. `tents.py`는 가지가 갈라지는 곳에 생긴 넓은 삼각형을 접는다. 게임에서는 `ScanTrees.plant(world, 위치들, 물든 비율)`로 심는다.
5. **지면.** `GroundPatch.lay()`에 스캔 두 장과 높이를 준다. 눈 주위 10 m는 2 cm, 42 m는 12.5 cm 격자로 실제로 솟는다.
6. **접지.** 건물·기둥·나무·바위마다 `foot()`(흙이 쌓이고 그늘진다)과 `stain()`(흙탕물·이끼)을 부른다. 밑동에 기초석과 잡초를 함께 둔다.
7. **하층 식생과 낙엽.**
   ```powershell
   blender -b --python tools/scenery/trees/understory.py -- <원본>/plants assets/photoreal/understory
   python tools/scenery/trees/fallen_leaves.py <원본>/leaves .
   blender -b --python tools/scenery/trees/litter.py -- .
   blender -b --python tools/scenery/trees/rocks.py -- <원본>/rocks assets/photoreal/understory
   cd tools/scenery/weeds; npm ci --ignore-scripts; npm run bake
   ```
   배치는 `ScanCover.spread()`. 낙엽은 `LeafShade`가 잎마다 접지 그림자를 그린다.
8. **먼 산.** `python tools/scenery/hills_bake.py assets/photoreal <이름>_hills <시드>` 뒤 `ScanHills.build()`.
9. **건물.** `lodge/make_lodge.py`처럼 통나무 한 개, 널 한 장을 따로 만들어 쌓는다. 상자에 나무 사진을 입히지 않는다.
10. **블라인드 심사** 최대 3회, 그다음 사용자 확인.
11. **굽기와 시험.** 장소 코드나 JSON을 고치면 반드시 다시 굽는다.
    ```powershell
    pwsh tools/hidden.ps1 80 bake.log <godot> --path . --audio-driver Dummy --rendering-method forward_plus --script res://tools/BakePlaces.gd
    ```
    끝줄이 `BAKE done, 0 different`여야 한다. 안 구우면 CI의 `BakedPlacesTrial`이 실패한다.

### 막히는 곳

1. **셰이더에 `SPECULAR`를 적지 않으면 기본값 0.5다.** 낮은 해에서 잎은 분홍과 민트, 흙은 회보라 막을 쓴다. 산빛에서 가장 늦게 찾은 원인이고 고친 효과가 가장 컸다. 잎은 0, 마른 흙은 `sheen` 0.12로 둔다. 막이 있는 상태에서 대비나 채도로 색을 맞추지 않는다.
2. **지형 색은 1 m 간격 정점 색이다.** 가파른 둑에서는 물속 바닥 색이 땅 위로 번져 검은 띠가 된다. 물속 색은 물가에서 이어지다가 깊어지며 어두워져야 한다.
3. **그림자 지도에는 낙엽만 한 틈이 안 나온다.** 작은 것은 접지 그림자를 따로 그린다.
4. **새 `.webp`의 `.import`는 압축과 밉맵이 꺼진 채 생긴다.** `compress/mode=2`, `mipmaps/generate=true`, `detect_3d/compress_to=0`, 노멀은 `compress/normal_map=1`로 고치고 다시 임포트한다.
5. **활엽수 근접 메시는 줄기 예산이 11,000이면 가지가 납작해진다.** 지금은 36,000이다. 산책로 옆 나무는 눈앞에 온다.
6. **원인을 모르면 색 요소를 하나씩 `EMISSION`으로 띄워 본다.** 추측으로 값을 돌리는 것보다 빨랐다.
7. **Godot은 앞면이 시계 방향이다.** 절차 메시의 면이 뒤집히면 그림자만 이상해 보일 수 있다.
8. `git status`에 뜨는 `.import` 수십 개는 줄바꿈이나 `uid`만 바뀐 것이다. 커밋하지 않는다.

## 2. 그대로 쓸 것과 새로 만들 것

| 구분 | 내용 |
|---|---|
| **그대로** | `maps/photoreal/ScanDress.gd`(아래 "맵 제작 틀"), `maps/photoreal/`의 `ScanTrees`·`ScanCover`·`ScanHills`·`GroundPatch`·`WeatherLook`과 셰이더, `maps/Baked.gd`, `trees/`의 나무 6그루, `understory/`의 풀·고사리·관목·그루터기·낙엽·바위·조약돌, `weed_*`, `forest_ground_04`·`forest_leaves_03` 흙, `tools/scenery/look/` |
| **값만 새로** | 장소 JSON(`dress`, `air`, `ground`, `paint`, `kit`), 물든 비율과 `season`, 나무·식생을 까는 밀도와 띠, 시점 JSON |
| **맵마다 새로** | 레퍼런스, 지형 높이와 `ground_color()`, 발자국(`foot`) 목록, 산줄기 DEM, 그 맵의 건물과 구조물, 물의 흐름, 소리 |
| **확인하고 쓸 것** | `maps/LakeLife.gd`는 고인 물을 전제로 한다. 흐르는 물이면 물고기 길과 소금쟁이 자리를 다시 잡는다. |

### 맵 제작 틀: `ScanDress.gd`

산빛의 숲, 하층 식생, 낙엽, 돌, 접지를 까는 코드를 어느 장소나 쓰도록 옮긴 것이다. 산빛도 이 틀로 깔린다. 장소가 할 일은 세 가지다.

1. **`build()`에서 부른다.** 지형을 만들기 전에 `dress=preload('res://maps/photoreal/ScanDress.gd').new(self)`.
   - 지형: `dress.lay(칸 수, 'forest_leaves_03', 'forest_ground_04', .43, .32)`. `ground_color()`는 `dress.colour(x,z)`를 돌려준다.
   - 배치: `dress.wood(나무 자리)` → `waterside_kit()` → `dress.cover()` → `dress.turn(물풀이 마른 정도)`.
   - 나무 자리는 종류 4개(소나무, 활엽수, 전나무, 갈라진 활엽수)별 `Transform3D` 목록이고 y 배율이 키(m)다. 충돌용 줄기는 장소가 같은 자리에 세운다.
2. **물음에 답한다.** `MapBase.gd`의 `kit_tree_ok()` 아래에 모여 있고, 답하지 않으면 길도 건물도 없는 곳으로 본다.

   | 물음 | 답하는 것 |
   |---|---|
   | `trail` `kit_path` | 길 가운데서 떨어진 거리, 길 위인가 |
   | `kit_clear` `paved` | 비워 둘 곳, 널빤지처럼 아무것도 놓지 않을 곳 |
   | `yard` `doorway` `walls` | 건물 벽까지 거리, 문 앞, 벽 줄(기초석과 잡초가 붙는다) |
   | `feet` | 기둥·건물 자리를 `_soil.foot()`과 `dress.posts`에 알린다 |
   | `across` `keeps_view` `near_stance` | 물 건너 숲, 시야를 비울 곳, 낚시하는 쪽 |
   | `landmarks` `set_stones` `stone_ok` | 큰 바위 자리(물 가운데서 본 각도), 손으로 놓는 돌, 돌을 두지 않을 곳 |

3. **장소 JSON에 `dress`를 적는다.** `middle`(물 가운데), `span`(까는 폭, 지형보다 넓으면 안 된다), `wood.turning`(단풍 비율), `wood.slope`(물 건너 비탈), `hills`. 항목 설명은 `ScanDress.gd` 머리말에 있다.

틀을 고쳤으면 산빛이 그대로인지 확인한다. 배치·재질·흙 자국을 한 줄씩 적어 앞뒤를 `diff`로 비교한다.

```powershell
pwsh tools/hidden.ps1 60 sig.log <godot> --path . --audio-driver Dummy --rendering-method forward_plus --script res://tools/scenery/look/signature.gd ++ <출력.txt> sanbit_reservoir
```

공용 셰이더에 새 값을 더할 때는 기본값이 지금 모습과 같게 한다(`Ground.gdshader`의 `sheen` 0.5처럼). 다른 10개 장소가 함께 쓴다.

**출처.** 나무·식물·바위·흙은 Poly Haven(CC0), 낙엽은 ambientCG LeafSet008·012·028(CC0), 잡초는 WeedsJS(MIT), 자연물 키트는 `@threenative/procedural-environment`(MIT)다. 파일별 바이트와 SHA-256은 [SOURCES.md](../fishing_3d/assets/photoreal/SOURCES.md), 표기는 [Credits.txt](../fishing_3d/Credits.txt). 새로 들이면 그 자리에서 두 곳에 적는다.

## 3. 통과 기준

리뷰에서 하나라도 걸리면 되돌아온다. 화면으로 확인하고, 숫자 시험 통과로 대신하지 않는다.

- [ ] **접지**: 건물·기둥·나무·바위 밑에 흙이 쌓이고 그늘과 얼룩이 있다. 기초석과 잡초가 붙어 있다. 떠 있거나 칼로 자른 경계가 없다.
- [ ] **낱돌**: 그림이 아니라 솟아 있고, 물가 돌은 흙에 반쯤 묻혀 있다.
- [ ] **낙엽**: 잎마다 그림자가 있고 한쪽은 땅에 닿고 끝은 들린다. 모양이 서로 다르다. 길 가운데는 적고 가장자리에 모인다.
- [ ] **나무**: 4단계 모두 있고 27 m, 92 m에서 바뀌는 순간이 눈에 띄지 않는다. 눈앞 가지가 둥글고 끝으로 가늘다. 납작한 삼각형이 없다.
- [ ] **나무 그림자**: 잎 사이로 빛이 새어(`gaps`) 땅에 얼룩이 진다. 통짜 그늘이 아니다.
- [ ] **물가**: 젖은 띠가 불규칙하고 마른 흙과 이어진다. 회색이나 검은 띠가 없다.
- [ ] **수면**: 큰 윤곽은 남고 잔 부분만 풀린다. 화면을 가로지르는 긴 띠나 계단이 없다.
- [ ] **맞은편 비탈**: 나무 사이가 회색 민둥이나 검은 구멍이 아니다. 앞뒤 능선이 밝기로 갈린다. *(산빛이 아직 못 넘은 항목)*
- [ ] **가까운 잎**: 층층이 납작하지 않고 사이로 뒤가 보인다. *(산빛이 아직 못 넘은 항목)*
- [ ] **색**: 사진과 같은 부위의 밝기와 채도가 사진 범위 안이다(`compare.py tone`).
- [ ] **날씨와 시간**: 비와 밤에도 같은 시점이 깨지지 않는다.
- [ ] **성능**: 1080p에서 변경 전보다 크게 느려지지 않는다. 산빛은 RTX 4070에서 19~28 ms다. 가장 무거운 시점이 28 ms이니 더 늘리지 않는다.
- [ ] `ShaderCheck`, `BakedPlacesTrial`, 장소 시험, CI가 통과한다.

## 4. 캡처와 비교

```powershell
pwsh tools/scenery/look/look.ps1 <godot.exe> <장소 id> before all
pwsh tools/scenery/look/look.ps1 <godot.exe> <장소 id> rain front,shore day:rain
```

결과는 `builds/captures/<날짜>-<장소>-<태그>/`에 PNG와 프레임 시간으로 남는다. 창이 보이지 않는 데스크톱에서 돌아 포커스를 뺏지 않는다. 시점 10개에 약 100초다.

**시점.** 1920×1080, 시야 70도, 눈높이 1.62 m. 낚시 자리에서 정면·좌·우, 물가, 산책로를 내려다본 것, 건물 앞, 숲속, 맞은편 둑, 얕은 물을 넣는다. 잘 나오는 곳이 아니라 플레이어가 실제로 서는 곳을 고르고, 한 번 정하면 끝까지 바꾸지 않는다.

**비교 시트.**

```powershell
python tools/scenery/look/compare.py sheet <출력.png> <사진> <캡처> <변경 전> <변경 후>
python tools/scenery/look/compare.py tone <사진> 0,.1,1,.42 <캡처> 0,.1,1,.42
```

- 사진과 캡처, 변경 전과 후를 같은 크기로 나란히 놓는다. 보정하지 않는다.
- 축소본만 보고 판단하지 않는다. 문제 자리는 원본 크기로 잘라 본다. 산빛의 납작한 가지와 검은 띠는 축소본에서 안 보였다.
- 심사자에게는 사진과 새 캡처만 준다. 무엇을 고쳤는지 알리지 않는다. 파일 이름도 `shot_1.png`처럼 바꾼다.

**RTX가 없는 환경**이면 소프트웨어 렌더러 화면으로 시각 판정을 하지 않는다. 시점 JSON까지 커밋하고, 이 PC의 로컬 세션에 캡처를 맡긴다.

## 5. 다음 맵 추천: 솔개 강굽이

| 순위 | 장소 | 이유 | 새로 필요한 것과 걸림돌 |
|---|---|---|---|
| **1** | **솔개 강굽이** `solgae_bend` | 같은 강원 산간 숲이라 나무·흙·낙엽·산을 거의 그대로 쓴다. 물이 느려 산빛의 수면을 이어받기 쉽다. 356줄로 짧다 | 강변 절벽이나 자갈톱, 잔교(지금은 `BoxMesh` 널이라 근접 금지 방식에 걸린다), 느린 물살과 거품 줄, 강 건너 산줄기 DEM |
| 2 | 물안개 계곡 `mist_valley` | 숲 자산이 같다 | 폭포, 여울, 정자. 흐르는 물이 어려워 두 번째로 미룬다 |
| 3 | 후지산 호숫가 `fuji_lake` | 고인 물과 단풍 | 일본 단풍·흑송, 석등, 신사. 산빛 활엽수의 색만 바꾸면 단풍나무로 보이지 않는다 |

바다와 아마존 계열은 자산을 처음부터 다시 모아야 하므로 뒤로 둔다.

**솔개에서 주의할 것**
- 새 틀을 끼운 시험본이 `trial/solgae-scan-dress` 브랜치에 있다. 빛, 물색, 잔교는 손대지 않았고 정면 프레임 시간이 8.8 ms에서 35 ms로 늘었다. 출발점으로만 쓴다. 레퍼런스 확정과 심사는 거치지 않았다.
- 지금 나무는 임포스터(`crowns()`)다. `ScanTrees`로 바꾸면 충돌용 줄기 위치도 함께 맞춘다.
- 강은 한 방향으로 흐른다. 물결, 떠내려가는 낙엽, 거품의 방향을 하나로 맞춘다.
- 계절을 먼저 정한다. 산빛은 10월 하순이다. 같은 계절이면 자산을 그대로 쓰고, 여름이면 `season`과 `turning`을 0으로 두고 낙엽을 걷어 낸다.
- 지형 높이를 고치면 낚시 가능 판정과 보행 시험이 흔들린다. 플레이 구역은 두고 물 건너편만 올린다.
- 닷츠의 [PR #230](https://github.com/coseung2/fishing-game/pull/230)이 `SolgaeBend.gd`를 포함한 9개 장소를 고친다. 솔개 부분을 어느 PR에서 이어 갈지 먼저 정한다. 두 곳에서 같은 파일을 고치지 않는다.

## 6. 어디서 시작할까

**의견: `scenery/sanbit-commercial-nature` 위에 쌓아서 시작한다.** `ScanTrees`, `GroundPatch`, 나무와 흙, 캡처 도구가 모두 #232에만 있고 `main`에는 없다. `main`에서 시작하면 같은 것을 다시 만들게 된다.

- 브랜치 `scenery/solgae-commercial`을 #232의 **CI가 통과한 커밋 하나**에서 따고, PR의 대상 브랜치도 #232로 둔다. 커밋 번호를 PR 본문에 적는다.
- 처음에는 #232와 겹치지 않는 일부터 한다. 레퍼런스, 시점 JSON, 변경 전 캡처, 차이 목록, 산줄기, 잔교 모델이다.
- 고치는 파일은 `maps/SolgaeBend.gd`, `maps/photoreal/solgae_bend.json`, 새 자산으로 한정한다. 공용 파일을 바꿔야 하면 #232 쪽에 먼저 알린다.
- 베이크 지문은 `maps/baked/<장소 id>.key`에 따로 둔다. 장소를 고치면 그 장소의 `.bin`과 `.key`만 다시 굽는다. 예전 `keys.json`을 되살리거나 다른 장소의 키를 덮어쓰지 않는다.
- #232가 스쿼시로 머지되면 `git rebase --onto main <시작 커밋>`으로 옮긴다.
- #232는 Draft이고 머지 보류다. 솔개 PR도 #232보다 먼저 머지할 수 없다. 머지는 사용자가 정한다.
