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
