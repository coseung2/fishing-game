# 제주 해안: 사진 기반 현무암 재질 (#209)

## 출처와 한계

- 원천: Charlotte Baglioni, [Volcanic Rock Tiles](https://polyhaven.com/a/volcanic_rock_tiles). 제공자가 현무암으로 명시한 돌 **표면**이다. 1.8 m 폭의 시공 모자이크를 촬영한 자료이지 제주 절벽에서 채취한 스캔이 아니다. 전체 시공 패턴·줄눈은 사용하지 않았다.
- [Poly Haven 자산 라이선스](https://polyhaven.com/license): **CC0 1.0**. [제작 방식 FAQ](https://docs.polyhaven.com/en/faq)에서 재질은 사진 기반이라고 명시한다. 이 특정 세트가 photogrammetry 또는 photometric stereo 중 무엇으로 찍혔는지, 표면 거칠기를 계기로 측정했는지는 공개하지 않는다. 웹사이트의 예시 렌더·설명·맥락 사진은 자산으로 재배포하지 않는다.
- [공식 파일 목록과 공급자 MD5](https://api.polyhaven.com/files/volcanic_rock_tiles). 아래 JPEG 원본 4개를 별도 보관하고 실제 바이트와 MD5를 확인했다. 산출 도구가 각 SHA-256까지 검사한다. Normal/Roughness/AO는 색상에서 다시 그린 지도가 아니라 공급자가 각각 제공한 지도다.

|8K 원본|바이트|공급자 MD5|
|---|---:|---|
|[Albedo (Diffuse)](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/8k/volcanic_rock_tiles/volcanic_rock_tiles_diff_8k.jpg)|45,335,464|`13f3625e26313b3c8824d7e71fcb4e3c`|
|[OpenGL Normal](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/8k/volcanic_rock_tiles/volcanic_rock_tiles_nor_gl_8k.jpg)|60,210,634|`03dc5ddd104ba3b3272850327e360380`|
|[Roughness](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/8k/volcanic_rock_tiles/volcanic_rock_tiles_rough_8k.jpg)|11,501,864|`bdbd533b6b314697efae85b18d2e317a`|
|[AO](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/8k/volcanic_rock_tiles/volcanic_rock_tiles_ao_8k.jpg)|20,837,609|`265f875b7fe6de3740d0abfc801ddb7d`|

## 재생성

`fishing_3d/`에서 `python -I tools/scenery/bake_jeju_basalt.py /path/to/official-jpegs` 실행. 작업 환경은 Pillow 13.0.0, NumPy 2.3.5. 49개 돌 내부의 동일 좌표(각 240×240 네이티브 텍셀)를 네 채널에 공통 적용한다. 줄눈·사각 포장 경계는 제외하고, 주기적 경계·비정형 패치·90° 회전·동일한 이음 가중치로 2048²를 조립한다. 자산의 타일 배치만 합성한다. 영상 생성 모델·절차적 가짜 노멀은 쓰지 않는다. 알베도만 패치 간 색의 중간값 차이를 선형 공간에서 완화한다. 노멀은 회전과 함께 XY 방향을 돌리고, 축소 때 벡터를 다시 정규화한다. 웹은 이 타일의 선형 색과 스칼라 지도를 각각 2×2 평균해 1024²로 만든다.

각 티어는 **3장**이다.

|지도|Web 1K 원본 바이트|데스크톱 2K 원본 바이트|해석|
|---|---:|---:|---|
|`jeju_basalt_albedo_{1,2}k.webp`|216,676|733,570|알베도, sRGB; WebP quality 90|
|`jeju_basalt_normal_{1,2}k.webp`|1,379,698|4,793,456|OpenGL 노멀. 무손실 WebP, Y 반전 없음|
|`jeju_basalt_aor_{1,2}k.webp`|552,342|1,733,056|R = AO, G = roughness, B = 0. 무손실 WebP, 선형|
|합계|2,148,716|7,260,082|소스 파일 크기이며 PCK/GPU 메모리가 아님|

## 런타임

- `maps/RockTriplanar.gdshader`는 공유 가능한 셰이더지만 이번 적용처는 제주 해안뿐이다. 월드 위치와 역전치 노멀 변환을 사용하며 UV와 기존 `COLOR_0`에 구워 넣은 띠를 읽지 않는다. 면 방향·앞뒤·회전·비균일 스케일에 맞춰 세 평면의 탄젠트 방향을 월드 공간에 합친다. `source_color`는 알베도에만 적용한다.
- 데스크톱 Forward+: `maps/photoreal/JejuBasaltPbr.tres`와 `assets/photoreal/jeju/` 2K. 0.54 m 미세·3.7 m 큰 스케일을 서로 다른 직교 좌표계에서 71:29로 혼합한다. VRAM 압축과 mipmap 사용. 3지도 × 3면 × 2스케일 = 18개 텍스처 샘플 호출(필터 탭·실측 ms가 아님).
- Web Compatibility: `assets/materials/jeju/JejuBasaltWeb.tres`와 같은 폴더의 1K 3장. 전처리에서 큰 스케일과 인스턴스 uniform을 제거해 단일 스케일 / 9개 샘플 호출. 1K 임포트는 **플랫폼 독립 무손실 CTEX + mipmap**, 자동 VRAM 변환 꺼짐. S3TC 전용 단말 가정이나 공통 Web 프리셋 변경이 필요 없다.
- 젖음은 실제 수면 높이와 최대 0.25 m 안에서 AO 기공을 따라 국소적으로 나타난다. 젖은 부분만 알베도·거칠기·반사 반응을 바꾸며, 마른 면에 높이 기반의 밝은 무늬를 추가하지 않는다. `NatureRock`과 `RockKit`은 이 재질에서 수정하지 않는다.

## 판정

세 Web 프리셋에서 `python -I tools/scenery/check_web_pck.py index.pck`로 실제 PCK 인덱스·remap·CTEX 1024² 헤더를 검사한다. 2K 데스크톱 페이로드가 하나라도 들어가거나, 1K 셋 중 하나가 없거나, 특정 GPU 포맷만 들어가면 실패한다. 1K 세 CTEX 실제 합계는 **4,038,846 B** (mipmap 포함; 전체 PCK 순증은 별도 비교).

구조·임포트 성공은 실기 미술 합격이 아니다. 동일 RTX 카메라·라이팅의 동쪽 측면과 와이드에서 마른 암면의 연속 밝은 띠·검은 단면·규칙적인 타일이 없어야 한다. 물에 닿은 기단의 국소 반사, 보행 및 캐스트 차단은 별도로 확인한다. 실측 전 성능/FPS를 보장하지 않는다.
