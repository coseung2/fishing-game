# 후지 호숫가: 걸어서 보는 바닥과 억새

가와구치코의 늦가을 오전 기준이다. 카메라 아래의 자갈이 단순 무늬로 남지 않고, 발밑을 지나갈 때 그림자가 있는 낱돌과 말린 잎을 볼 수 있게 했다. 무릎 높이 이상의 억새는 낚싯자리와 산책로가 아닌 둑 어깨·자연 호안의 불규칙한 군락에만 심는다. [후지 사진 5장](../../../../../docs/references/fuji_lake.md)은 **보는 기준**이지 텍스처 원본이 아니다.

## 들어간 것

- 기존 220 × 220셀, 1.1m 격자·삼각형·물리 바디를 그대로 두고 **공용 GroundPatch**가 시각용 격자에 같은 자갈 및 낙엽 스캔의 실제 displacement를 얹는다. 눈 둘레 10m 폭 480셀(약 20.83mm); 바깥 42m 폭 336셀(125mm). 편집한 기복 폭은 자갈 32mm, 낙엽 48mm이고 **현장 고저차를 실측한 숫자는 아니다.** 데크·교량·낚시 장비·신사 앞의 들뜸은 억제한다.
- 돌은 Poly Haven Namaqualand 스캔 2종에서 가공한 기존 `understory/cobbles.glb`와 색·노멀·ARM을 그대로 쓴다. 다져진 가운데는 작고 듬성듬성, 가장자리와 배수 자국은 조금 크고 조밀하게 땅에 묻는다. 잔교 양옆과 호안 석축 아래에는 수면 무늬 대신 실제 수심·바닥을 따라 낱돌이 놓인다. 낱돌은 미러 카메라에 비치지 않는다.
- 낙엽은 기존 ambientCG LeafSet008/012/028(CC0)의 말린 단풍·참나무·톱니잎 `understory/litter.glb`/아틀라스를 재사용한다. 접힌 잎·구부러진 가장자리와 별도 투영된 바닥 그림자가 같은 높이를 읽는다. 이끼는 기존 WeedsJS(MIT) 기반 `understory/weed_moss.glb`의 작은 입체 잎 귀퉁이가 등롱과 수간 아래의 스캔 표면을 따른다.
- **새 억새**: 개방된 원추꽃차례·잔가지·까락 달린 이삭, 마디줄기, 중앙맥을 따라 접히고 비틀린 날잎의 닫힌 단면으로 3가지 포기를 구웠다. 버텍스 안료·종방향 잎맥·부위별 거칠기·약한 투과광을 쓴다. 투명 텍스처, 교차 판, 원통 소품을 쓰지 않는다. 0–7m / 7–22m / 22–64m가 같은 개체의 세 LOD이고, 뒤로 갈수록 흩어진 이삭 몇 개를 실제 두께가 있는 가벼운 마름모로 바꾼다. 3포기 각각 15,624/3,216/1,572, 18,228/3,752/1,834, 13,020/2,680/1,310 삼각형. 근·중경 억새는 그림자를 드리우고 물가 군락은 실제 미러 카메라에도 보이게 했다.
- 시드 `3776412`는 배치 전용이다(기존 게임 RNG 비사용). 걷기·낚싯대·투척·스폰·섬/잔교 진입 판정은 바꾸지 않는다. `MapBase._soil`에도 대입하지 않는다. 바닥 스캔의 색/노멀/ARM, 조약돌 및 낙엽·이끼 자산은 복제하지 않는다. Fuji의 지면 재질과 작은 소품용 ShaderMaterial만 개별 생성하므로 타 장소의 이끼·낙엽 셰이더에 Fuji의 높이 지도가 남지 않는다.

## 원본과 제작

두 높이 원본은 Poly Haven의 Displacement 1K PNG(16-bit)다. [CC0](https://polyhaven.com/license). 기존 `forest_leaves_02_height.webp`는 노멀 적분에서 유도된 공용 파일로, 후지는 **같은 재질의 직접 측정 displacement**를 별도로 사용한다. 흑백 JPG 보간·인공 노이즈나 색 밝기는 높이로 쓰지 않았다.

| 원본 (저장소 밖) | 제작자 / URL | 바이트 / SHA-256 | 이 폴더의 1024² L8 lossless WebP (바이트 / SHA-256) |
|---|---|---|---|
| bicolour_gravel_disp_1k.png | Dimitrios Savva, [CC0 Bicolour Gravel](https://polyhaven.com/a/bicolour_gravel), [원본](https://dl.polyhaven.org/file/ph-assets/Textures/png/1k/bicolour_gravel/bicolour_gravel_disp_1k.png) | 1851052 / `e53124a4cbdd527d07815fdd39c8a2b1885bf2387a7da30657b7ef7e157de4f0` | 908494 / `893cbf34ea41df7c958620ee42b52b0ccbfe2a1ab47863fe2fd7af7fb8f6bb7f` |
| forest_leaves_02_disp_1k.png | Rob Tuytel, [CC0 Forest Leaves 02](https://polyhaven.com/a/forest_leaves_02), [원본](https://dl.polyhaven.org/file/ph-assets/Textures/png/1k/forest_leaves_02/forest_leaves_02_disp_1k.png) | 1706571 / `c5d626de38deda9fcbdb00f53f1898698bef11d264b8a2bdeb4fdcd42d399e90` | 418260 / `b0c21a17917e22a10df98e6338dd4f86b0db5eac62596d0ed21a25948c088af6` |

프로젝트 자체 제작 `susuki.glb`: 원본 사진·모델 없이 `bake_susuki.py`의 매개변수와 시드 (377611, 377624, 377646)로 구운 glTF 2.0. 1,677,024바이트, SHA-256 `3d5650da5bcfe77a0efff31c375fd70121d021120351ccf5e823898808c62f7d`. 이 폴더에만 적용되는 LFS 규칙이 있다. 이미 게임에 들어 있던 스캔·이끼 자산의 제작 원본·라이선스는 [SOURCES.md](../../../../assets/photoreal/SOURCES.md).

```sh
# fishing_3d에서; 원본은 위 링크로 받아 <원본>/에 그대로 둔다.
python tools/scenery/fuji/ground/bake_relief.py <원본> assets/photoreal/fuji/ground
python tools/scenery/fuji/ground/bake_susuki.py assets/photoreal/fuji/ground/susuki.glb
godot --headless --audio-driver Dummy --import
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/ground/GroundTrial.gd
```

실행 계약: Fuji의 기존 `terrain()` 안에서 `ground(220,1.1,...)`의 반환값을 받아 `if scanned: FujiGround.apply(self,land)`. `FujiGround`는 `assets/photoreal/fuji/ground/FujiGround.gd`다. 기존 wild-shore 군락 정의의 `reeds_b` 행은 중복을 피하고, 저층 `tussock`과 기존 회수 순서는 보존한다. 다른 맵은 이 코드를 호출하지 않는다.

395개 기능 단언(Godot 4.6.1, 실제 고정 Fuji 지형/임포트)에는 시드 결정성, 세 LOD 실재, 스캔 2장, 비어야 할 길과 수심, 원 지형 메시와 충돌 개수 1→1, 6지점의 height/drawn_height/cast_blocked/spawn 동일성이 들어 있다. **GPU 화면·FPS·VRAM이나 실사 승인 시험이 아니다.** RTX에서 갈림을 볼 곳은 gravel_down(개별 울퉁불퉁함), maple_root(낙엽의 끝과 저면), stone_lantern(밑동과 이끼), jetty_shallows(물 아래 실제 돌)이다.


## #251 후지 호안·등롱·숲 바닥 RTX 지적 후속

고정 스캔 티어의 남쪽 호안 72m를 따르던 18쌍 슬랩을, 실제 수면을 가로지르는 여섯 단 석축과 서로 엇갈린 덮개로 바꿨다. 424개 쌓기돌, 줄눈에 끼운 쐐기돌 83개, 발치의 부스러기 82개가 8개 공간 묶음으로 나뉜다. 마모된 모서리 폭과 깨어진 어깨를 돌마다 달리하고, 뒤채움이 줄눈 뒤 경관이 비치던 틈을 막는다. 물밑 조각만 미러 카메라에서 자르므로 수면을 가로지르는 돌의 마른 윗부분은 반사를 유지한다. 마른 돌의 specular는 0.07, 물가의 젖음만 최대 0.29다. 실제 물·반사 경계와 조명은 **아직 RTX 재판정 전**이다.

소나무 뿌리·교량 입구의 낙엽 경계는 보행/발소리용 원래 마스크를 그대로 두고 해당 맵의 시각용 마스크만 바꿨다. 267개 흩어진 낱잎은 기존 스캔 아틀라스 실루엣을 따라 두께를 갖고 각각 말린다. 이끼는 사진 평면이 아니다. 세 종류 × 세 거리 단계, 서로 다른 크기의 5~6개 쿠션마다 실제 잎이 난 줄기와 일부 포자삭으로 만들었다. 등롱·단풍 뿌리 등에 배치되는 기존 접지 좌표 34곳을 재사용한다.

### 출처와 재현

[Japanese Stone Wall](https://polyhaven.com/a/japanese_stone_wall): Charlotte Baglioni 촬영, Dario Barresi 처리, Rico Cilliers 타일링. 원본 스캔은 약 1.9 × 1.9m. 2K 높이 맵으로 줄눈을 피한 서로 다른 돌 내부 4곳을 확인하고 약 18cm 단위로 반복되는 색·GL 노멀·ARM 입자 512² 세 장을 구웠다. 돌 윤곽과 이음은 텍스처가 아니라 개별 석재 메시다. [Moss 01](https://polyhaven.com/a/moss_01): Rob Tuytel. 원본의 줄기·잎 색만 선형 팔레트로 샘플했다. 원본 모델·카드·텍스처를 출력에 복사하지 않았다. 두 자산은 [Poly Haven CC0](https://polyhaven.com/license)다. 낙엽 실루엣은 이미 프로젝트에 있는 ambientCG LeafSet008/012/028 아틀라스를 사용한다.

| 오프라인 입력 (공식 원본) | 바이트 | SHA-256 |
|---|---:|---|
| [japanese_stone_wall_diff_2k.png](https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/japanese_stone_wall/japanese_stone_wall_diff_2k.png) | 24265119 | `c3955e60decab93f14214e9e3da6cac32166294bdc6590fa66927756637f30e9` |
| [japanese_stone_wall_nor_gl_2k.png](https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/japanese_stone_wall/japanese_stone_wall_nor_gl_2k.png) | 26005940 | `c43f175a648b38cda0fe532df4dc4c20fdd30a153e3a5d8e82c2763972e874ab` |
| [japanese_stone_wall_arm_2k.png](https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/japanese_stone_wall/japanese_stone_wall_arm_2k.png) | 17634906 | `32ff7890b9c2185c19c606246fd591e0b865b150dcf1ab039595312b5596da0c` |
| [japanese_stone_wall_disp_2k.png](https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/japanese_stone_wall/japanese_stone_wall_disp_2k.png) | 6092902 | `e2ec410281ef1f96e320f16946f5bd5a3bce8e45ee7a2c66a4350f04a87b0cf1` |
| [moss_01_diff_1k.png](https://dl.polyhaven.org/file/ph-assets/Models/png/1k/moss_01/moss_01_diff_1k.png) | 658744 | `0187a95ffa21593db65c9b420b8ae0d2e02db2df47ccf65c9138126fc73b772f` |

공식 크기 및 MD5 목록: [Japanese Stone Wall](https://api.polyhaven.com/files/japanese_stone_wall), [Moss 01](https://api.polyhaven.com/files/moss_01).

| 새 빌드 입력 자산 | 바이트 | SHA-256 |
|---|---:|---|
| `bank_granite_color.webp` | 248680 | `48d61f6504a822ceb0eb7d95c02973d74225b298c7f413b202631b3603038067` |
| `bank_granite_normal.webp` | 312636 | `d78bff40b2d172e42f67bf4ec924670081f1760e1d682d6bd51bc39681e08d52` |
| `bank_granite_arm.webp` | 168566 | `694920ecd621f97ca1a6a11169e069d6965d0c554aad5c4b8c59cab2e0e126d6` |
| `foot_nature.glb` | 2035076 | `0e050ac1e31ec6cb8375e7ca459ed2c92a311891bcaa54f8bc6fbac6530f027c` |

~~~sh
# fishing_3d에서. 입력 PNG는 위 표의 원본을 사용.
python -B tools/scenery/fuji/ground/bake_granite.py /path/to/stone-2k-pngs assets/photoreal/fuji/ground
python -B tools/scenery/fuji/ground/bake_contact_cover.py /path/to/moss_01_diff_1k.png assets/photoreal/understory/fallen_color.webp assets/photoreal/fuji/ground/foot_nature.glb
godot --headless --audio-driver Dummy --import
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/ground/BankTrial.gd
~~~

통합: `FujiLake.embankment()`에서 스캔 티어만 `FujiGround.embankment(self)`를 호출한다. 기존 `terrain()`의 `FujiGround.apply(self,land)`는 그대로다. 무작위 배치 전용 시드만 쓰고 지형·충돌·투척·스폰에는 쓰지 않는다.

Godot 4.6.1 headless: 기존 지면 395/395, 새 호안 2,900/2,900. 0.25m 간격에서 수평 6단 및 덮개 수직 3열, 총 2,592개 레이가 전부 호안 메시와 만났다. 석재 61,548삼각형 기준 뒤집힌 면 0, 산책로·투척·스폰·콜라이더·기본 지면/색/RNG 불변. 고정 pine_root 6m 내 낱잎 35, bridge_approach 7m 내 23개. 이 검사는 CPU 구조 검증일 뿐 RTX 화면이나 p95·VRAM 측정이 아니다. 다음 고정 RTX 시점: `spawn_right`, `ridge_reflection`, `maple_root`, `stone_lantern`, `pine_root`, `bridge_approach`.

### v3 호안 및 낙엽
- 실제 1.1m 삼각면의 `drawn_height()`를 0.5m 간격 호안별로 샘플하여 돌 앞에 자갈 등고면이 튀어나오는 문제를 수정했다. 물쪽 toe가 원래의 양자화된 `_shore_z()` 기준 최대 1.250318m 이동하며 넓힌 돌·뒷채움은 기존 지면에 시각적으로 이어진다. 독립 Godot 4.6.1 수식 검사(원본 높이·해안·삼각 보간 함수, 수정된 Bank 디자인) 실제 렌더 지면의 전면 288점 최대 높이 −0.516064m, 589개 폐쇄 컴포넌트의 용접 정점 edge pairing·양의 체적 전부 통과. 실제 전체 프로젝트 시험과 RTX 캡처는 별도로 필요하다.
- 반복 미세 노멀 간격은 18cm에서 34–54cm로 분산해 격자감을 낮추고 노멀 깊이를 줄였다. 숲 경계는 폭·위상이 달라진 가로로 부서지는 침엽수/활엽수 숲 바닥 띠. 낙엽은 기존 MomijiBlade의 실제 5/7갈래 닫힌 3D 몸체와 후지 전용 재질·접지 그림자를 쓴다(기존 참나무 공용 낙엽 카드 대신).
- 기존 보행/높이/캐스트/충돌/RNG는 변경하지 않는다. 시각 승인은 로컬 RTX 동일 시점 블라인드 재검토 대기.

### v4 마지막 독립 심사 전 지면 재작업
- `ridge_reflection`의 1920x1080 밝은 파편 ROI (395,838), (413,856), (432,875)를 원본 수식과 실제 bank face 삼각 교차로 역추적했다. 세 픽셀 모두 x −37.8688..−36.5194 최상단 돌(seed 1576886443), y1.017–1.021에 처음 닿았다. 중앙/오른쪽 원래 바닥 교차점은 그 뒤 5.7/4.6cm, 바닥 y≈1.0으로 릴리프와 흙 쌓임이 돌을 침범할 위험이 있었다. RTX 픽셀 오브젝트 ID 검증은 별도 필요하다.
- 물가 돌을 더 앞으로 밀지 않는다. 정확히 x −46..26, bank edge 상대 z −1.4..2.2m에 한해 원래 land/near-ring의 **시각 면만** 자르고 8개 공간 분할, 0.10m 격자의 아프론으로 대체. 원본 land mesh, 보행·캐스트·충돌, 높이, 난수는 그대로 유지한다. 기존 자연 바닥과 같은 수치로 이어지는 양쪽 경계, 낮춘 돌 뒤쪽 흙, 새 입체 작은 돌 156개. 잔교가 바뀐 fc84eea0에 맞춰 x−25.1..−22.9 coping만 7.5cm 낮춘 연결 홈과 landward deck의 보호영역 확대.
- 독립 Godot 4.6.1 실제 지형 수식/메시 생성 검사 면적 259.1999994㎡(기댓값 259.2㎡), 삼각형 51,840, 반대 감기/퇴화 xz 투영 0, 7개 공간 경계 접합 오차 0m, grade의 양끝 높이 오차 0m. CPU 실제 지형 노멀 최솟값 Y 0.358, saddle row6 최대 y0.97572m(덱 y1.04 아래). 별도 GPU 결과가 아니다.
- 원본 두 색 자갈 PBR 2048px 알베도 선형 휘도 5–95% 구간을 .499→.378, 24.18% 축소(원본 샘플+재질 수식만으로 계산). 높이 스캔은 22mm, 흙은 36mm, actual cobble과 wetness 유지. 네 granite atlas 타일 휘도 중앙값 편차도 실측 보정하여 흰 돌 튐 완화.
- 기존 coarse land와 near-ring의 동일 768px 지면 색 텍스처를 fragment에서 함께 사용. 예전 coplanar `FujiForestTread` 오버레이 제거하여 반원형 전환/섬광 가능성 원천 제거. 낙엽/이끼는 조정된 접지면을 가리던 인스턴스만 제외하고 실제 닫힌 3D 잎, 얕고 작아진 비정형 이끼 군락, 등롱 밑동 실제 접촉 유지.
- 전체 프로젝트/동일 카메라 RTX 비교 및 세 번째 블라인드 시각 심사 전에 완료를 선언하지 않는다.
- 실제 저장소 Godot 4.6.1 BankTrial (headless) 58,224 checks / 0 failures, 745개 폐쇄·외향 컴포넌트, 기존 2,592개 벽 ray, 62,796개 석재 삼각형, 지면 전면 최고 y−0.516064m. 기존 물리/height/cast/RNG fingerprint 동일. RTX 미측정.

### v5 보승 님 정량 보강
- Coping 전체 길이가 끝까지 침범되지 않게 x 범위 양끝 .8m씩 연장하여 기존 시각 지면만 절단. 실제 row5 상면 정점/삼각 중심과 원래 지면의 최악 relief +60mm까지 비교: **12,556개 중 피복 0 (0%)**, 최소 여유 28.724mm. 이는 실제 메시/수식 검증으로 화면 ROI의 픽셀 0% 판정은 다음 RTX 캡처에서 별도로 수행한다. 52,992 tris, 면적 264.959994㎡, 지면 접합 오차 0m.
- 건조한 산책로의 실제 loose gravel 3,654개는 기존 스캔 9종(420/90/20–22 tris)을 실물 길이 5.001694–49.999531mm로 정규화. 2cm 이상 522개(14.2857%). 각 footprint 장축 1.18배인 24삼각형 AO/접촉 그림자와 지면 실제 relief에 맞춘 40.0053–61.99995% 매립. 실제 11개 고정 시점 타일 LOD 범위의 보수적 최대 추가 376,708+40,896=417,604 triangles. GPU 시간/VRAM 미측정. 건조 tread의 기존 큰 자갈은 이 정량 field로 교체하며 수중/호안/숲 큰 돌은 기존 위치 유지.
- 실제 상단 돌 조인트와 배면 mortar를 ray로 조회한 이끼 26개 모두 지면/돌 안에 접착, 최대 절대 root 오차 2.627mm(목표 10mm 이내), 실제 소형 3D tuft. 낙엽은 비주기 2D noise 숲 경계와 서로 다른 windrow로 재산포; 숲 바닥 검정은 실제 재질의 낮은 diffuse 반사율 픽셀만 소량 보강하고 기존 조명/그림자는 유지한다. 숲 PBR 2스케일 macro는 숲 바닥 픽셀에만 추가 샘플링.
- BankTrial 실제 59,397/0 failures, 기존 2,592 bank ray 및 745 closed-outward masonry. GroundTrial 실제 7,798/0 failures(각 gravel size, AO, burial 및 모든 시점 예산 포함). 두 시험 모두 기존 physics/height/cast/source fingerprint 유지, RTX 시각 승인 아님.
