# 후지산 호숫가 수목

**대상:** 가와구치코 늦가을의 일본단풍과 흑송. 다른 장소의 나무, 난수 순서,
줄기 충돌 및 캐스트 판정은 변경하지 않는다.

- **일본단풍** `momiji` (*Acer palmatum*, seed 43191): 뿌리목의 부피와 낮은
  분기에서 시작하는 다주형 수관, 서로 마주 나는 잎, 열편이 깊은 접힌 잎몸.
  녹음·붉은빛을 단순히 서로 바꾸지 않고 잎별 적동·주홍·황갈색과 아랫면을
  따로 표현한다. 노란 단풍 개체도 같은 몸체에 별도 색이 입혀진다.
- **흑송** `kuromatsu` (*Pinus thunbergii*, seed 17437): 굽은 줄기의 갈라진
  수피, 처졌다 올라오는 좌우 비대칭 가지, 턱을 단단히 잡고 두 가닥씩
  뻗는 바늘잎. 자잘한 솜털이나 계절에 맞지 않는 하얀 봄 신초는 넣지 않았다.
- 근·중경은 끝까지 가늘어지는 둥근 가지와 실제로 두께가 있는 잎·바늘·
  침엽군이다. L2/L3는 같은 잔가지별 실측 정점 분포에 맞춘 오목하고 닫힌
  3차원 잎군으로 줄인다. 화면 쪽으로 도는 판이나 알파 이미지 수관은 없다.
  잎의 가는 맥·표피 굴곡·거칠기는 고정 시드의 별도 512×256 아틀라스다.

## 재현과 검사

`fishing_3d/`에서 실행. 기준 도구는 Python 3.12.16, NumPy 2.3.5, Pillow
13.0.0, Godot 4.6.1.stable.official.14d19694e다. 외부 네트워크, 블렌더
애드온, 게임 실행 시 메시 생성은 필요하지 않다. 모델은 Y-up, 미터 단위다.

```sh
python tools/scenery/fuji/trees/grow.py
python tools/scenery/fuji/trees/check.py --json tools/scenery/fuji/trees/geometry_checks.json
godot --headless --audio-driver Dummy --import
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/trees/TreeTrial.gd
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/trees/StandBudget.gd
```

`grow.py --out <임시 폴더>`로 독립 재생성해 GLB 2개, WebP 2개와
`bake.json`의 바이트까지 비교할 수 있다. 생성물별 바이트·SHA-256 및
시드는 [bake.json](../../../../assets/photoreal/fuji/trees/bake.json)에 있다.
`check.py --diagnostics ../builds/captures/<일자>-fuji-tree-engineering`은
디버그용 지오메트리 정사영도 내보낸다. 게임 플레이 캡처는 아니다.

| 수종 | L0 ≤27 m | L1 ≤92 m | L2 ≤165 m | L3 그 이후 | 건조 GLB |
| --- | ---: | ---: | ---: | ---: | ---: |
| 일본단풍 | 75,448 | 39,334 | 6,464 | 1,818 | 5,050,332 B |
| 흑송 | 78,554 | 33,068 | 5,960 | 1,640 | 4,556,832 B |

2026-12-23 검사: 독립 재생성 바이트 일치. 16개 목질/잎 표면 전체에서
퇴화 삼각형·경계·비다양체 모서리·뒤집힌 모서리·역방향 정점법선 검출 0.
1080p/수직 FOV 70°의 전환 거리 투영 크기를 기준으로 수평 8방향에서
인접 LOD 피복 면적 최악 차이는 단풍 4.2%, 흑송 6.0%; 최소 실루엣 IoU는
각각 0.825, 0.847이다. [원시값](geometry_checks.json). 동적 디더는
27±3.5/92±8/165±12m의 양쪽 모델이 같은 픽셀을 두 번 덮지 않게 한다.
이는 렌더된 화면에서 전환이 눈에 띄지 않는다는 실기 판정이 아니다.

Godot 4.6.1 실제 GLB import 및 `TreeTrial.gd` 403/403: 수종별 PBR,
셰이더 uniform, 배치 경계, 표본의 눈/그림자/반사 및 일반 숲에 중복
고비용 패스가 없음을 확인했다. [11개 시점 제출 예산](stand_budget.json):
실제 1,387개 자리와 메시별 MultiMesh AABB로 눈/거울 카메라 각각의
거리·절두체를 검사한다. 정점 셰이더 discard **이전**의 인덱스 삼각형
수이며, GPU 시간·오클루전 결과가 아니다.

| 동일 시점 후보 | 이전 전체 4 LOD 시안 | 표본·일반 숲 분리 후 |
| --- | ---: | ---: |
| 단풍을 올려다보는 `maple_crown`의 주 카메라 수목 | 64.057M | 2,536,620 (−96.0%) |
| 나머지 10컷 주 카메라 수목 | 1.334–16.260M | 0.164–0.767M |
| 11컷 거울 카메라 수목 | — | 0.075–0.802M |
| 72m 단일 그림자 후보 상한(캐스케이드당 실측 아님) | 3.777–4.947M | 0.886–1.088M |

`StandBudget.gd`는 실제 후지 `make()`의 배치를 검사하고, `maple_crown`
포함 11컷 중 수목 제출 추정 3M 초과 시 실패한다. 경량화 전 게임의
`maple_crown` 수목은 2.259M였으므로 **게임 본판보다 빨라졌다는 뜻은
아니다.** **1080p Windows RTX
플레이 카메라, 비·밤, 수면 반사, FPS/p95·VRAM과 블라인드 심사는 별도다.**
실기에서는 `maple_root`, `pine_root`, `ridge_reflection`, 보행 중 27m와
92m 전환, 물에 비친 나무와 가지 사이 햇빛을 본다.

## 배치 계약

Forward+인 후지 `woods()`에서 기존 수목 배열을 만들어 둔 후 한 번만 호출:

```gdscript
preload('res://assets/photoreal/fuji/trees/FujiTrees.gd').plant(self, pines, maples, autumn_red, autumn_gold, promenade_pines)
```

앞 두 배열은 일반 숲 흑송 861·단풍 520그루만 포함한다. 뒤의 세 배열은
산책로 표본 붉은 단풍 3·황색 단풍 2·흑송 1그루로, 일반 숲 배열에 같은
변환을 다시 넣지 않는다. 표본은 1그루씩 실제 거리에서 4 LOD를 전환한다.
일반 숲에는 L0/L1을 어느 패스에도 제출하지 않는다. 12m 타일 내 가까운 나무는
같은 수종의 입체 L2, 먼 나무는 20m 타일 입체 L3를 34±5m에서 디더 전환한다.
주 카메라·거울이 같은 한 벌을 직접 본다. 타일마다 사용 메시 AABB를 각
나무 변환으로 계산해 합한 뒤 바람 여유 18cm만 준다. 기준점은 이 경계의
중심이고, 거리 컷에는 중심~가장 먼 뿌리의 실제 거리와 16cm만 보정한다.

배열 원소는 원래 자리/회전의 `Transform3D`. basis의 Y 배율은 수관 높이(m),
원점 Y=실제 흙 표면이다. 새 굵은 뿌리의 끝은 땅속에 이미 묻혀 있다. 예전
수관 보정 `height-.3` 대신 새 모델의 흙 표면 높이에 맞춘다. 가파른 지형만
수종 몸체가 아니라 개별 땅의 경사에 따라 보정한다. 표본의 L2 그림자는 78m,
반사는 65±7m에서 L2/L3가 전환한다. 일반 숲 그림자는 72m 범위 내 L3
한 벌뿐이고 L2는 그림자 atlas에 넣지 않는다. 공용 수면 셰이더는 그대로다.
게임 리소스를 `assets/` 아래에 둔 이유는 Windows 프리셋이 `tools/*`를
내보내지 않기 때문이다.

## 출처와 권리

- 형상·가지 레시피·잎 조직 아틀라스: **이 프로젝트에서 직접 절차 생성**.
  타사 소스 코드·사진·완성 나무 메시를 복제하지 않았다. 프로젝트가 정하는
  배포 정책을 따르며, 이 모델 자체가 공개된 제3자 CC0 스캔이라는 뜻은
  아니다. 나무마다 독립 형상 하나를 배치 회전·키·색으로 변주한다.
- 수종 확인(형태 문헌만): NC State Extension,
  [Acer palmatum](https://plants.ces.ncsu.edu/plants/acer-palmatum/),
  [Pinus thunbergii](https://plants.ces.ncsu.edu/plants/pinus-thunbergii/).
  프로젝트 [후지 레퍼런스](../../../../../docs/references/fuji_lake.md)의 사진은
  비교만 하며 재배포·텍스처 가공하지 않는다.
- 수피 PBR: 기존 Poly Haven [Knotted Pine Bark](https://polyhaven.com/a/knotted_pine_bark)
  (Dimitrios Savva)와 [Jolcham Oak Bark 01](https://polyhaven.com/a/jolcham_oak_bark_01)
  (Charlotte Baglioni), 모두 [CC0](https://polyhaven.com/license).
  후자는 **일본단풍 수피 스캔이 아니라** 요철과 색을 낮춘 실제 활엽수 수피
  대용이다. 두 스캔 모두 기존 프로젝트 변환 원본을 재사용하고 복제하지
  않는다. upstream 원본과 변환 내역은 [공용 SOURCES.md](../../../../assets/photoreal/SOURCES.md).
- 인계서의 [흑송 스캔 후보](https://api.sketchfab.com/v3/models/bc50344848b64ed0b66fe9095d91c197)는
  CC0이지만 원저작자 설명이 'Pinecone. 松ぼっくり.'인 **솔방울**이다.
  수목 전체 스캔으로 오인하지 않도록 제외했다.

사용하는 기존 배포용 PBR 6장(아래 해시는 실제 WebP 바이트):

| 파일 | Bytes | SHA-256 |
| --- | ---: | --- |
| `knotted_pine_bark_diff.webp` | 875,288 | `da626172b6d5793c9b800764f0135e155f2b08e79367c4b8b6a4d504d2972e0d` |
| `knotted_pine_bark_nor.webp` | 2,361,014 | `412441dbe1b5cd710452210ea68a4f579ef6623a68f5d9308c8fe850f45706e6` |
| `knotted_pine_bark_arm.webp` | 778,508 | `42a9450fb74f0f2c9a4055bb01f282d5014f9a6accd3c69d825c05682e9d9c23` |
| `jolcham_oak_bark_01_diff.webp` | 2,540,582 | `22b4e454132349b67b1692ef827c9ce7b217e2be556533b43dea785f0dc2353a` |
| `jolcham_oak_bark_01_nor.webp` | 4,430,698 | `4e80c305251b58bf20d6f773effe6dd8e2e274ba4cf12148f3a65fe72e0f7c14` |
| `jolcham_oak_bark_01_arm.webp` | 1,746,596 | `a828bdd7ee6b095f917427d3c534b2489b980afae9dffeb0f1b855a3ec5c3f69` |
