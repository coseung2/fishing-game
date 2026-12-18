# 실사화 데스크톱 전용 스캔

Poly Haven CC0 2K 원본(JPG)을 저장소 밖 `~/Sanbit-originals/photoreal`에 두고, 이 폴더에는 같은 해상도 WebP만 추적한다. 웹 프리셋 세 개는 `assets/photoreal/*`을 내보내지 않는다. 런타임에서는 `maps/Fidelity.gd`가 Forward+일 때만 불러온다.

원본 URL은 `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/<id>/<파일>`이다. `<id>`는 파일 이름에서 `_diff`·`_diffuse`·`_nor_gl`·`_arm` 앞부분이다.

| 원본 파일 | 바이트 | SHA-256 |
|---|---|---|
| dark_rock_arm_2k.jpg | 2750758 | d3a26098ea5329f78a42e223e57c10f00af2a72854982197cc37cc151aa2fd5f |
| dark_rock_diff_2k.jpg | 2159653 | 0f01bfec36ec4546e23576a10c52ef073f9eb815826c5fce2a1cdb08cd8188b8 |
| dark_rock_nor_gl_2k.jpg | 3811444 | abb3c5f1f932693537333a6d467c3e79bb810afa84416d0deaa10ead9fb4f628 |
| dry_river_pebbles_arm_2k.jpg | 2885568 | 6a8bda9f85511b20427d86eab51cf27ccf5f3c28613668f21bc3bf3c518d8872 |
| dry_river_pebbles_diff_2k.jpg | 3251744 | f3d3b581bffc78be28b1eb4b73101bff574841944fb6867be901b3bc03d1bda7 |
| dry_river_pebbles_nor_gl_2k.jpg | 4113113 | d92c80789c6bfc07a5139832a1c4c26014bbb4754b579a1559b3e04efdfd8ad2 |
| forest_leaves_02_arm_2k.jpg | 1066850 | d8423b522d86285e26036d27fc51f4db7b8c6716b1558deb4575b288e14c28b7 |
| forest_leaves_02_diffuse_2k.jpg | 1668009 | 9c38b2b151a0415457a6914966422cfca5a546c94674442e5395e0b1e908a196 |
| forest_leaves_02_nor_gl_2k.jpg | 2323898 | af0346114834c347a8d6a138f6ea16a97b0bec8d6e4db32c24f1c7e482163235 |
| mossy_rock_arm_2k.jpg | 3799947 | fa508677559b4848a514a91428917a1545ef16d303fba2931e0c0abbbb32309d |
| mossy_rock_diff_2k.jpg | 4535360 | 98ecbd1d19953433f5909b79958992b1da2b45addbee772d1d4c27287f368499 |
| mossy_rock_nor_gl_2k.jpg | 4033031 | 78c05b52eb78617fcce4fde7a9ac4872a9725fb2d13aff33248cbdb9c6330563 |
| seaside_rock_arm_2k.jpg | 2590567 | 1ea4852f5c0744839d97e2c20f307e9c48ee791812659ca8a131b6dc189199b7 |
| seaside_rock_diff_2k.jpg | 3883057 | a0e01ad03110a84046c0e7ee611cd6d20bf11a9001e96dfa6e92ac6b59989d83 |
| seaside_rock_nor_gl_2k.jpg | 4527854 | 4e067c8f418bb9f2fd5b6fd4bb018ad00a99e70076cf302c1a5581787e2ab8df |
| sparse_grass_arm_2k.jpg | 3835537 | f498dcdbfd1c29b6c36232fc56e69d467be7d6d1d180d2a294138d9c725d6b66 |
| sparse_grass_diff_2k.jpg | 3733797 | 3b655de96161164bf2324e136b3409ad8417c9f94750bc008e9c93ee507c2fac |
| sparse_grass_nor_gl_2k.jpg | 5892473 | 5539a5913653a106a4e8a699a1d288f0b41907775b5fb36156ef5be2e937718b |
| forest_leaves_03_diff_2k.jpg | 3404048 | 638aa3006c508566fae0b78bb0f87ab8a3e7c89dd37d7a25966a4b8dd288c651 |
| forest_leaves_03_nor_gl_2k.jpg | 5277984 | d2d3194cacf1b7cc424304626bbf7d05d556633dae92cfeadd73c1f6b8c3d73f |
| forest_leaves_03_arm_2k.jpg | 3600385 | 0a9141b7cad8a46ad7f56dcdfd351e06ab2f475af44abdd1311c913cff0bc2c3 |
| sandy_gravel_diff_2k.jpg | 3591270 | 4cc3886a5c346201a0b13ac70d556cb9eba58e4b8a1c7f169940808cca245ec9 |
| sandy_gravel_nor_gl_2k.jpg | 5102712 | 5440c7681aca746d8b952c972b1daaef1b0a1c78c1ea6522d53ece26bf058cbe |
| sandy_gravel_arm_2k.jpg | 3261332 | b1f78113ab0d98c81ea9c7f782cb4ea62c30b543727725f89dc471327a72d4f4 |

## 나무 임포스터

`trees_impostor_color.webp`·`trees_impostor_normal.webp`는 Poly Haven CC0 나무 모델(1k glTF)을 Blender 5.2로 정면 정사영 렌더해 만든 4칸 아틀라스다. 칸 순서는 `nature/trees.webp`와 같다: 소나무 `pine_sapling_medium`(셋 중 가장 큰 그루), 활엽수 `island_tree_02`, 가문비 `fir_tree_01`(셋 중 가장 큰 그루), 활엽수 `island_tree_01`. 원본과 MD5는 `~/Sanbit-originals/trees`에 있다. 다시 만들 때:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/blender/bake_tree_impostors.py -- "$HOME\Sanbit-originals\trees" "$HOME\Sanbit-originals\trees\impostors"
```
```powershell
python -I tools/blender/pack_tree_atlas.py "$HOME\Sanbit-originals\trees\impostors" assets/photoreal
```

`trees_tropics_color.webp`·`trees_tropics_normal.webp`는 같은 방식으로 구운 열대 활엽수 세트다(아마존 흑수강·카심부 여울 공용). 칸 순서: `island_tree_01`, `island_tree_02`, `searsia_lucida`, `jacaranda_tree`. 다시 만들 때:

```powershell
python -I tools/scenery/produce.py amazon_blackwater --rebake
```
