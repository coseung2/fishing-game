# 일본 연안 후보 2종 · 게임 비활성 에셋 보관본

두 묶음은 카탈로그·맵·저장과 연결하지 않습니다. 이 폴더의 `.gdignore`는 Godot 자동 임포트를 막습니다. 검토자는 저장소 밖 검수 폴더에 압축을 풀어 주세요. 각 묶음에 GLB, 몸통·법선·지느러미 WebP, 원본 출처와 실측 JSON, 모델/밉맵 검사 기록이 있습니다.

| 어종 | 묶음 | 런타임 크기(GLB + WebP 3개) | ZIP SHA-256 |
| --- | --- | ---: | --- |
| 줄자돔 · Blackspot Sergeant (*Abudefduf sordidus*) | [blackspot_sergeant.zip](blackspot_sergeant.zip) | 777,634 B | `bb635cfcd62ad20dd950bf00f8a48d1a483afde3186ea3d1fee03dc2312a0256` |
| Blotcheye Soldierfish (*Myripristis berndti*) | [blotcheye_soldierfish.zip](blotcheye_soldierfish.zip) | 679,824 B | `5f29ad04e315ddc132232678a4e79598792e19dc1135b3f738d4cf08b7fb0387` |

## 출처와 적용 범위

- 줄자돔: [Susan Prior, 원본 사진 118498177](https://www.inaturalist.org/observations/72656250), [원본 파일](https://inaturalist-open-data.s3.amazonaws.com/photos/118498177/original.jpg), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). 호주 노퍽섬 촬영.
- Blotcheye Soldierfish: [Debra Baker (quokka2), 원본 사진 730140470](https://www.inaturalist.org/observations/398048350), [원본 파일](https://inaturalist-open-data.s3.amazonaws.com/photos/730140470/original.jpg), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). 뉴칼레도니아 리푸섬 촬영.
- 두 사진 모두 배경을 분리하고 자세와 방향을 맞춘 후, 실제 윤곽과 부위를 실측해 3D 모델·텍스처 제작에 사용했습니다. 일본에서 촬영된 사진이라는 뜻은 아닙니다.

각 후보는 Blender 4.5.16에서 리그 13개 관절, Swim/Hover, 편집 원본 재열기를 확인했습니다. 묶음 속 정확한 런타임 바이트는 Godot 4.6.1 모델 검사 229/229, 텍스처 3장의 10단계 밉맵을 통과했습니다. 실제 게임 조명에서의 외형과 맵별 조과는 미검증입니다. 이후 정식 게임 적용 시 개별 WebP는 기존 Git LFS 흐름으로 등록해야 합니다.
