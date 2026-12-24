# 후지산 호숫가 수목


## 선택한 RTX A/B 후보 — 시각 승인 HOLD

Source tree baseline 294144c3b3062e7091676f60295be6058a37bb80; 통합 부모 fc84eea003faad27807900702dae5e91316cc519 (다른 작업 통합 후).
선택은 첫 3M 통과 숲의 실제 6k/2k 모델(단풍 570/126잎,
흑송 759/211침엽), 추가 hero L2/L3 실제 잎, 동일 actual mid
잎과 잔가지의 sparse atlas, 실제 dense source atlas 결합이다.
새로운 per-leaf 4면 최적화 실험은 동일 실제 잎 크기/소켓 검사
통과에도 수관 mask 면적과 위치 겹침이 전체적으로 악화되어 채택하지
않았다. 현재 선택본은 기존 실물 잎·가지 shape를 우선 보존한다.

실제 raw GLB SHA-256:
- 단풍 880add5ed5a77a89027aac5b7618fad8e017affc87afeb4306b2ce45f239e41d (71,939,896 bytes)
- 흑송 94f8a745aa82648a5a62c1e8e4baa8b2164021388b35252d795d9ecc93712265 (12,072,020 bytes)

생성 재현 순서: `grow.py --out DIR` → `grove.py --assets DIR`
→ `hero_refine.py --assets DIR` → `grove_transition.py --assets DIR`.
원래 원격 시드와 두 CC0 bark 원본 사용; 추가 atlas는 이 GLB의
실제 geometry와 vertex pigment, 기존 bark diffuse 평균으로 자체
생성한 RGBA WebP이다. 외부 입력, 모델 서비스, 신규 라이선스 자산 없음.
`grove_bake.json`에 exact dense-source SHA, 면별 atlas 좌표/alpha
및 최종 SHA를 남겼다. 네 atlas + Godot .import는 실제 파일이다.

산책로 hero L0/L1은 바꾸지 않았다. L2/L3 추가 잎(단풍 14,280/
11,220, 흑송 3,000/2,200)은 35m 실제 LOD 전환 보완이다.
CPU 8-yaw 기준: 14m 첫 전환 단풍/흑송 면적오차 2.61/5.40%,
IoU .958/.898; 35m 둘째는 단풍 11.23%, IoU .845, 흑송 3.94%,
IoU .789로 여전히 실패; 75m 셋째 1.63/5.18%, IoU .978/.905.
이 결과는 플레이 카메라 시각 합격으로 해석하지 않는다.


선택본 실제 Godot 4.6.1 TreeTrial 504/504, shader 오류 0,
full map StandBudget 11/11, peak crown 2,828,378 (gate 3M),
mirror 최대 653,096, single shadow bound 최대 871,672. 배치 1,387그루,
3,838 batches. `stand_budget_hybrid.json`은 실제 final SHA에 해당한다.
CPU submission 상계이지 RTX FPS/p95/VRAM이 아니다.
중경 단풍 126개 실제 색 22/36/52/16(암적/적/주황/녹),
G/R median .1825는 hero .1020 대비 기존 .025 허용 편차를 초과하여
색 균형 HOLD로 기록한다. 네 실제 색과 5–7cm 잎·소켓은 보존했다.

선택본 최종 숲 8-yaw CPU mask는 18개 수종/크기/거리 조합 모두
HOLD. 단풍 close→near 면적오차 20.6–27.4%·최저 IoU .692,
near→mid 20.5–26.9%·.722, mid→far −8.46~+8.50%·.447.
흑송은 20.6–32.1%·.663, 21.0–32.9%·.640,
mid→far −18.6~+14.3%·.354. Dual 실제 twig atlas 덕에
기존 far의 큰 면적 증가가 줄었으나 위치 겹침이 아직 부족하다.
75–135m 15m step 정규화 mask 최대 변화 단풍44.7%·IoU .523,
흑송38.2%·.562. `grove_coverage_hybrid.json` exact 보고서.
RTX 동일 11 카메라/이동으로 나무 실루엣·수관 밀도·실제 p95를
검증하기 전에는 머지/시각 합격 주장 금지.

## 고밀도 표본과 숲 렌더링 후보의 별도 판정

원본 배치 861 흑송 + 520 단풍 + 산책로 표본 6그루는 모두 그대로다.
앞선 실제 GLB의 정확한 실패/통과 기록을 지우지 않았다.

| 후보 | 실제 11-view CPU 제출 상계 | 시각/커버리지 |
| --- | ---: | --- |
| 고밀도 모두 사용 (faaff153…/f94bd838…) | 16,631,952, 7/11 초과 | 실제 잎·소켓·폐합·당시 LOD mask 통과, **예산 HOLD** |
| 실물 6k/2k + 65m 이후 3D 가지별 atlas (6d805897…/0b564f40…) | 2,828,378, 11/11 통과 | 모든 숲 LOD 전환의 8-yaw 목표 실패, **시각 HOLD** |
| 4면 실제 잎+같은 원 source 이중 atlas (903cf0be…/0c3ada45…) | 2,810,010, 11/11 통과 | 중경 실제 잎 연결/크기/색 통과, 절대 수관 커버리지 부족, **시각 HOLD** |

원경 atlas는 실제 3D 잎과 침엽의 34/32개 가지 단위 6방향을 굽고
실제 입체 외곽 12면과 별도 목재로 구성한다. 전체 나무 billboard,
교차판, 근/중경 알파 plane은 없다. 원경 첫 디더는 실제 root 거리
65m부터, 75–135m에는 같은 실제 mid source와 dense source 두 atlas를
world-stable UV texel hash로 연속 샘플링한다. 근경/중경은 실제 닫힌
잎/needle mesh를 사용하며 표본의 실제 가지 그림자는 유지한다.

실제 예산·시각 기록: `stand_budget_dense_hold.json`,
`geometry_checks_dense_hold.json`, `stand_budget_grove_budget_pass_visual_hold.json`,
`grove_coverage_budget_pass_visual_hold.json`,
`stand_budget_cluster_budget_pass_visual_hold.json`,
`grove_coverage_cluster_budget_pass_visual_hold.json`.
`terrain_occlusion_diagnostic.json`은 실제 main 11컷에서 AABB 지형 차폐
잠재량 0으로 기재한다. 가시성이나 3M 기준에 이 진단을 적용하지 않았다.

## 세 번째 심사용 준비 후보 (시각 HOLD)

고정 기준 head 294144c3. 아래 과거 수치와 구분한다. 모델 생성기는
grow.py 4.0, 기존 동일 seed 43191/17437이다. 본 후보는 다른 맵, 배치,
보행·캐스트 충돌, LOD 거리 설정, 공용 재질을 변경하지 않는다.

- 단풍: 실제 단풍잎 폭을 5–7cm로 제한하고, L0 16,320개·L1 16,320개·
  L2 11,220개·L3 7,140개를 가지의 마디에서 직접 연결한다.
  원래 큰 잎을 축소하는 데 그치지 않고 근경 잎 수를 8배 증가시켰다. 기존 말단 510개에
  별도 결정적 미세가지 1,020개를 추가했으며 원 배치 RNG를 소비하지 않는다.
  4개 단계 모두 닫힌 개별 잎이며 원경에는 6면 접힌 잎과 가느다란
  목재 줄기를 쓴다. 암적·적·주황·제한된 녹색 네 계열을 쓴다. 숲 520그루에는 같은
  GLB 안 별도 grove_l2/l3(잎 3,060/2,040개)를 사용하여 표본의
  높은 비용을 곱하지 않는다.
  정점의 잎자루 변위 기록 범위는 ±8cm(기존 ±56cm)로 좁혔다.
- 흑송: 근경 줄기 64각 단면/세분 링, 중경 36각 단면에 수직으로
  깊은 불규칙한 수피 홈을 조각한다. 둥글고 굽은 6개 연결 단면의
  뿌리 끝은 지면 아래에서 끝난다. 전 거리 실제 잔가지와 솔잎 연결을 남긴다. 기존 CC0 knotted_pine_bark
  자료와 단풍의 jolcham_oak_bark_01(대체 자료) 출처는 그대로다.
- 잎 개수와 삼각형은 별개다. 실기 RTX 기준 p95 20ms는 미검증이며
  기존 8방향 LOD 마스크 게이트를 적용한다. 절대 수관 밀도와
  자연스러운 잎·잔가지 층은 최종 RTX 캡처에서 판단한다.

| 수종 | L0 목재 + 잎 | L1 | L2 | L3 |
| --- | ---: | ---: | ---: | ---: |
| 단풍 표본 | 30,568 + 396,144 | 27,094 + 295,840 | 15,344 + 67,320 | 15,106 + 42,840 |
| 단풍 숲 | — | — | 7,184 + 18,360 | 6,946 + 12,240 |
| 흑송 | 21,632 + 63,360 | 16,320 + 40,320 | 6,944 + 7,800 | 6,120 + 5,680 |

실제 GLB SHA-256: 단풍 faaff153f654ba5ced44b58cef13d6050b035bd40e7f1c3d5f5188fd81871fb0,
흑송 f94bd838b631b61952a024809e8614fecede215db3651ed84e24d5c72fd1a08f.
캡 감소 이전 동일 잎 배열 검증: 단풍 실제 5.02–5.92cm, 잎자루
56,100개 모두 목재에서 포착, 암적/적/주황/녹 L0 3,396/5,520/5,670/1,734.
6m 표본 메인 줄기 실제 1.3m 높이에서 8방향 최소폭 0.29569m,
잎 최대 직경 0.0591m 대비 비율 0.1999. 절대 L0/L1/L2 점유율은
기존 과대 잎 GLB 대비 89.7–91.4/89.4–90.7/85.5–88.1%.
최종 캡만 변경한 바이트의 종합 검사 및 실제 GPU 시각 검증은 별개다.
이 후보의 시각 승인·머지는 하지 않는다. 아래는 이전 후보의
검증·측정 기록이며 새로운 GLB 수치로 해석하지 않는다.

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
