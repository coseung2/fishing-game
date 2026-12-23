# 후지산 호숫가 수목

**후지 전용, RTX 재심사 전 HOLD.** 가와구치코 늦가을의 일본단풍과 흑송이다.
이 후보는 기존 실행본 `c792c61c`의 네 시점에서 관찰된 문제를 고친다.
`maple_crown` 오른쪽 뒤의 별 모양 큰 잎, `spawn_left`·`stone_lantern`의
한 가지 황토색 비늘 같은 수관, `bridge_approach` 오른쪽 위의 평평한
녹색 덩어리가 대상이다. 실제 GPU에서 이 문제가 없어졌다는 판정은 아직 없다.

## 무엇을 바꿨나

- **일본단풍** (*Acer palmatum*, seed 43191): 4단계 모두 같은 가지 골격과
  잎자루를 쓴다. 근경에는 상대 마디마다 깊은 열편이 있는 입체 잎을, 먼
  곳에는 같은 잎의 윤곽·골·비대칭 접힘을 단순화한 닫힌 잎몸을 둔다.
  여러 잎을 모은 별 모양 덩어리는 없다. 잎마다 원래 색을 유지하고
  짙은 적색, 주홍, 옅은 주황을 섞는다. 따뜻한 개체색은 원래 색에 더하며
  모든 잎을 같은 노란색으로 덮지 않는다. 먼 단풍에도 네 주지가 남는다.
- **흑송** (*Pinus thunbergii*, seed 17437): 비틀린 줄기와 휘어지는
  가지에 짧은 바늘쌍과 가느다란 속 침엽 다발을 나선형으로 낸다.
  높은 단계부터 먼 단계까지 넓은 솔잎 판이나 카메라를 바라보는 면은 없다.
  가지가 줄어드는 단계에서는 잎이 남은 가지 분기를 실제 메시로 지지한다.
- 일반 숲의 나무 높이는 기존 자리마다 7~13m이고 산책로 표본은 6~8m다.
  수관과 뿌리의 크기는 예전대로 두되, 잎의 정점에 자기 잎자루로부터의
  3축 변위를 기록한다(`TEXCOORD_1.xy`·`COLOR_0.a`). 셰이더가 이 점을
  기준으로 **개별 잎만** 6m 표본 크기에 맞게 제한한다. 줄기·가지·그루의
  위치에는 적용하지 않는다. 낮은 단계의 잎 ID는 모두 바로 높은 단계의
  부분집합이라 잎이 다른 가지로 순간 이동하지 않는다.
- 6개 산책로 표본의 상태 전환 중심은 38/104/165m(전 27/92/165m),
  디더 반폭은 3.5/8/12m다. 일반 숲 흑송 861·단풍 520그루는 근중경과
  원경에 같은 수종의 실제 입체 L2/L3만 쓰며 44±5m에서 바뀐다(전 34±5m).
  근중경/원경 MultiMesh 타일은 7/12m. 일반 숲은 뿌리별 거리 디더를
  쓰고 거울과 눈 카메라가 같은 한 세트를 본다. 각 타일은 실제 변환된
  메시 경계에 바람 여유 18cm를 더한다. 일반 숲 그림자는 72m 안 L3
  한 벌, 표본 그림자는 78m까지 L2, 표본 반사용 L2/L3 구간은 65±7m다.
  충돌·캐스팅·배치·맵 RNG·공용 수면·다른 장소에는 변경이 없다.

| 수종 | L0 삼각형 | L1 | L2 | L3 | 정점이 분리된 잎/침엽 단위: L0→L3 | GLB 크기 |
| --- | ---: | ---: | ---: | ---: | --- | ---: |
| 일본단풍 | 75,448 | 39,334 | 10,922 | 7,748 | 2,040 / 1,530 / 1,200 / 1,010 | 7,631,580 B |
| 흑송 | 80,474 | 48,428 | 10,400 | 6,744 | 10,560 / 6,720 / 1,950 / 1,420 | 7,391,960 B |

## 검증 결과와 남은 판정

실제 GLB의 모든 잎/침엽 단위에 대해 13m 나무의 각 단계 대 6m 앞쪽
L0의 **같은 잎 ID**의 최대 월드 직경 비를 계산했다. 단풍 최대 **1.4423배**,
흑송 **1.4766배**로 목표 1.50배 안이다. 화면상 크기는 거리에 따라서도
달라진다. 이 값은 본체 크기이지 원근이 적용된 사진상의 픽셀 비가 아니다.
삼각형이 둘 이상의 잎을 잇는 곳은 없다. 두 수종 4단계의 총 16개
표면에서 퇴화·열린 모서리·비다양체·뒤집힌 감기·역방향 정점법선 모두 0.

[모델 원시값](geometry_checks.json). 1080p·수직 FOV 70°의 거리별 투영,
수평 8방향 표본 전환에서 면적 변화 최대 단풍 4.6%, 흑송 7.6%, 최소 실루엣
IoU는 각각 .891/.868이다. 셰이더의 크기 제한을 적용한 **일반 숲의 44m
전환**은 별도다. 높이 13m의 단풍은 면적 변화 최대 8.61%, 최소 IoU .698,
흑송은 6.27%/.758이다. 즉, 개별 잎이 커지지는 않아도 큰 일반 숲 나무의
잎 배치 변화가 보일 여지가 있다. 접근·후퇴 양방향 영상으로 확인해야 한다.

[11개 고정 시점 제출 예산](stand_budget.json). 기존 3M 수목 상한은
**완화하지 않았다.** `maple_crown`이 이를 넘으므로 예산 검사의 정상
종료 결과는 **1건 실패(HOLD)** 다. 다음은 실제 1,387개 배치와 각 타일
경계를 쓰는 CPU 추정으로, 셰이더 discard와 오클루전 전의 **수목만** 센다.

| 수목 후보 삼각형 | c792c61c | 이 후보 |
| --- | ---: | ---: |
| `maple_crown` 주 카메라 | 2,536,620 | 8,000,934 |
| 나머지 10컷 주 카메라 | 0.164~0.767M | 172,740~2,079,866 |
| `maple_crown` 거울 절두체 | — | 0 |
| `maple_crown` 72m 단일 그림자 상한 | — | 3,582,854 |
| 이 컷에서 세 값 단순 합 | — | 11,583,788 |
| 11컷 거울 범위 / 72m 단일 그림자 범위 | — | 0~2,229,184 / 3,238,058~4,022,066 |

여러 그림자 캐스케이드의 실제 GPU 제출량이나 전체 장면 비용이 아니다.
목표 20ms·상한 28ms와 실제 수면 반사·그림자·보행 중 LOD·색감은
동일 카메라의 새 1080p Windows RTX 4070 측정과 원본 캡처에서 판정한다.
이전 RTX 결과(전체 장면 7~9M, p95 10.43~15.38ms)를 이 후보 수치로
옮기거나 이 후보의 수목 CPU 추정에 더하지 않는다.

## 재현과 배치 계약

기준 Python 3.12.16, NumPy 2.3.5, Pillow 13.0.0, Godot
4.6.1.stable.official.14d19694e; Y-up, 미터. 오프라인 생성이므로 게임
실행 시 Python·Blender·네트워크는 필요 없다. `fishing_3d/`에서 실행:

```sh
python tools/scenery/fuji/trees/grow.py
python tools/scenery/fuji/trees/check.py --json tools/scenery/fuji/trees/geometry_checks.json
godot --headless --audio-driver Dummy --import
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/trees/TreeTrial.gd
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/trees/StandBudget.gd ++ --json=/tmp/fuji_stand_budget.json
```

`grow.py --out <임시 폴더>`에서 독립 재생성한 2개 GLB, 2개 WebP,
`bake.json` 5개 모두 바이트 일치. 출처와 [생성물 SHA-256](../../../../assets/photoreal/fuji/trees/bake.json).
Godot의 실제 GLB import를 거친 `TreeTrial.gd` **419/419**:
색·UV2 복원, 잎자루, 재질, 경계, 거울·그림자·수목 단계 분리를 검사했다.
`check.py --diagnostics <임시 폴더>`는 디버그용 정사영도를 낸다. 게임
카메라 캡처가 아니다. `StandBudget.gd` 기본값은 실제 후지 `make()`의
배치이고, 정확한 고정 배치 덤프는 `--poses=<파일>`로 검사할 수도 있다.

Forward+의 기존 `woods()`에서 아래를 1회 부른다. `Transform3D`의
원점은 땅의 높이, basis의 Y 배율은 실제 나무 높이다. 뒤 세 배열은 붉은
단풍 3·따뜻한 단풍 2·흑송 1의 표본이며 앞 두 일반 숲 배열에 중복하지
않는다. 게임 자산은 Windows 내보내기가 제외하는 `tools/`가 아닌
`assets/`에 둔다.

```gdscript
preload('res://assets/photoreal/fuji/trees/FujiTrees.gd').plant(self, pines, maples, autumn_red, autumn_gold, promenade_pines)
```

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

### 2026-12-24 단풍 L2/L3 앞·뒷면 교정

046a8828 원본의 단풍 6면 소엽(중경 1,062개, 원경 909개)은 일관되게 닫힌 경계라도 내부 위·아래 대각선이 서로 관통했다. 오목한 윤곽과 삼각형 색인 6개·잎 개수/색/UV는 유지하고, 한 쪽 부착점을 경계 기준면 위로, 반대쪽 어깨를 아래로 접어 교차하는 모든 내부 대각선에서 양의 두께를 확보했다. 인덱스 뒤집기나 양면 재질이 아니다. 7,631,580B 및 상기 GLB 해시. 단풍 L0/L1 전체 바이트, 전 단계 목질부/잎 식별자/색인/색조, 흑송 GLB는 그대로다.

`python3 shell_audit.py /경로/momiji.glb /경로/kuromatsu.glb`는 실제 파일을 읽어 목질부 연결 셸·개별 잎의 **양의 부피**, 면 내부 관통, 6면 잎의 상/하 대각선 내부 접촉을 각각 검사한다. 공유 외곽선은 정상이며 통과로 잘못 집계하면 안 된다. `check.py`에도 같은 게이트가 포함된다. 원래 크기·L0/L1이 실제 쓰이는 6표본·L2/L3의 수풀 최대 13m를 구분한다. **현재 배치하지 않는 13m 단풍의 L0/L1**에는 예전 8비트 부착점 오차가 남아 별도 진단 키로 명시했다. 이후 고해상 단계의 대상을 13m까지 넓히려면 먼저 고쳐야 한다. 이 수정으로 기존 11시점 누적 삼각수 제한이나 RTX 시각 보류를 해제하지 않는다.
