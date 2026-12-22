# 식생 후보 갤러리 (실험)

TreeGen(ProcThreeTree)으로 후지·산빛·제주·갯벌·하구에 어울릴 만한 식생 후보를 여러 종 뽑아, 같은 하늘·조명·카메라 거리에서 정면으로 찍은 비교 시트 한 장과 개별 GLB를 만든다. 사용자가 후보를 고르기 위한 자료다.

**게임에 넣지 않는다.** GLB와 시트는 CI 아티팩트로만 나오고 저장소에 커밋하지 않는다. 이 폴더는 내보내기 프리셋의 `exclude_filter`(`tools/*`)에 걸려 Windows 내보내기에 들어가지 않는다. 장소 명세·맵 코드는 이 후보를 참조하지 않는다.

## 도구와 버전

| 항목 | 값 |
|---|---|
| 도구 | TreeGen Studio = [ProcThreeTree](https://github.com/SamG-Coder/ProcThreeTree) (`threejs-tree-gen`), MIT |
| 고정 커밋 | `3f0e5cf63ac037567bad71b8d886efa21f92c377` (package.json 2.20.0, `v2.20.0` 태그 `a6f1d14`에서 4커밋 뒤) |
| three.js | TreeGen `package-lock.json`이 고정한 버전(실행 로그 `TREEGEN` 줄과 manifest에 기록) |
| Godot | 4.6.1 stable, Forward+ (`ci/godot_gate.py`와 같은 고정 엔진) |

커밋을 바꾸려면 `plants.json`의 `treegen.commit`·`version`과 워크플로의 `TREEGEN_COMMIT`을 함께 바꾼다. `generate.mjs`가 둘이 맞는지 확인한다.

## 파일

| 파일 | 하는 일 |
|---|---|
| `plants.json` | 후보 목록: id, 한국어·영어 이름, TreeGen 종(preset), 학명, 장소, 카드 방식, seed, detail, 대체 이유 |
| `page.js` | 헤드리스 Chrome 안에서 TreeGen으로 식물을 키우고 `standaloneGroup` + three `GLTFExporter`로 GLB를 만든다. 잎은 TreeGen의 cutout 내보내기(`setLeafOpacity(…, 1)`)로 alpha test(glTF `alphaMode: MASK`) |
| `generate.mjs` | `page.js`를 TreeGen의 esbuild로 묶고 Chrome을 띄워 GLB를 받는다. 커밋·종 확인, glTF 재질 alphaMode 검사(BLEND면 실패) |
| `render_sheet.gd` | 게임 밖 임시 Godot 프로젝트에서 Godot이 임포트한 GLB를 Forward+로 한 칸씩 찍어 비교 시트와 manifest를 쓴다. 임포트된 재질이 알파 블렌드면 실패 |
| `run.py` | 위 둘을 순서대로 돌린다(Godot 내려받기·SHA-512 확인·임포트·xvfb 렌더) |

## 실행

로컬에서 돌리지 않는다. `.github/workflows/vegetation-gallery.yml`이 `exp/vegetation-gallery` 브랜치 푸시와 수동 실행(workflow_dispatch)에서 돈다. PR에는 걸리지 않아 데스크톱 게이트 시간 예산에 영향이 없다.

1. TreeGen을 고정 커밋으로 체크아웃하고 `npm ci --ignore-scripts`
2. `python3 -I fishing_3d/tools/vegetation_gallery/run.py --treegen treegen --out veg-out`
3. 아티팩트
   - `vegetation-gallery-sheet`: `vegetation_sheet.png`, `manifest.json`, `manifest.csv`, `treegen_meta.json`
   - `vegetation-gallery-glb`: 후보별 GLB(`<id>_<off|single>.glb`)와 manifest

풀·꽃(갈대·억새·띠·용담·꿩의비름류)은 TreeGen 기본 detail(`balanced`)에서 교차 평면 그림 몇 장(삼각형 6개)으로 나온다. 게임 규칙상 쓰지 않는 방식이라 `plants.json`에서 `"detail": "closeup"`으로 입체 패치 메시를 뽑는다. `generate.mjs`는 교차 평면으로 나온 후보가 있으면 실패한다.

그림을 보지 않고도 빈 칸을 잡도록, `render_sheet.gd`는 같은 장면을 식물 없이 한 번 더 찍어 바뀐 화소 비율(`cell_cover`)을 manifest에 적고 0.5% 미만이면 실패한다. 수련처럼 납작한 식물은 이 값이 작다(약 4%).

로그 표식: 식물마다 `VEG_GLB …`, `VEG_PLANT …` 한 줄, 끝에 `VEG_GENERATE <n> GLBs OK`, `VEG_GALLERY <n> plants OK`. 카드 Single이 그 종에 적용되지 않으면 `VEG_SKIP` 줄을 남기고 그 칸을 뺀다.

## 촬영 조건 (모든 칸 같음)

- 하늘: 같은 ProceduralSky, 땅: 같은 단색 평면, 톤맵 Filmic
- 태양: 고도 35°, 왼쪽 앞에서(방위 -45°), 그림자 켬
- 카메라: FOV 30°, 거리 7.5 m, 10° 내려봄, 식물 중심을 정면으로
- 크기: 경계 상자가 높이 3.0 m·폭 3.2 m 안에 들도록 균일 비율로 맞춘다. 그래서 칸끼리 크기 비교는 안 된다. 실제 높이는 칸 아래에 적는다.

## 쓰지 않는 방식과의 관계

`fishing_3d/AGENTS.md` 표는 게임 안 나무를 교차 평면(빌보드·임포스터)으로 만드는 것을 금지한다. 여기의 Branch Cards **Single**은 비교용으로만 함께 뽑았다. 게임에 들일 후보를 고를 때는 Off(입체 가지·잎) 쪽을 기준으로 본다. 잎 재질은 alpha MASK(Godot에서 alpha scissor)만 통과하고 Alpha Blend는 불합격이다.

## 출처

ProcThreeTree © SamG-Coder, MIT License. 이 실험의 GLB는 그 도구로 만든 결과물이다. 게임에 들이게 되면 그때 `Credits.txt`에 출처·라이선스·커밋을 적는다.
