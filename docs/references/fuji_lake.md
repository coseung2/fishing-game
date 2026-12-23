# 후지산 호숫가 (`fuji_lake`) 실사화 기준

- 2026-12-22 보승 님 확정: 가와구치코의 **늦가을, 맑은 오전**. 사진은 항목별 시각 비교에만 쓰며 텍스처로 가공하거나 저장소에 복사하지 않는다.
- 최초 레퍼런스 고정은 #233 (부모 `c8d8525`)에서 했다. 2026-12-23 로컬 총괄 배정으로 완성 작업의 고정 시작점은 `f2c7cbc7d4fbf94d4209e329c990455319949be9` (`scenery/every-sky`), 작업 브랜치는 `scenery/fuji-complete`, Draft PR의 대상은 `scenery/every-sky`이다. 기존 #230 후보를 별도로 흡수하지 않는다.
- 확정 레퍼런스는 변경하지 않으며, 이전 #233은 레퍼런스 문서만 반영된 단계였다. 이번 작업에서 실기 기준 컷을 먼저 고정한다.

## 사진과 보는 항목

| 항목 | 사진 | 출처·라이선스 |
| --- | --- | --- |
| 산과 단풍 색 | [Autumn leaf color and Mount Fuji from Lake Kawaguchi](https://commons.wikimedia.org/wiki/File:Autumn_leaf_color_and_Mount_Fuji_from_Lake_Kawaguchi.jpg) | Alpsdake, CC BY-SA 4.0 |
| 산·숲의 수면 반사 | [Kawaguchiko6782](https://commons.wikimedia.org/wiki/File:Kawaguchiko,_Part_III_-_Kawaguchiko6782.jpg) | lumoplank, CC0 |
| 산책로와 수관의 밀도 | [Maple Corridor](https://commons.wikimedia.org/wiki/File:Maple_Corridor_(16191466966).jpg) | redlegsfan21, CC BY-SA 2.0 |
| 일본단풍 잎의 형태 | [Kaede 07d4617c](https://commons.wikimedia.org/wiki/File:Kaede_07d4617c.jpg) | Cory, CC BY 2.1 JP |
| 호안 풀 군락의 경계와 빈 공간 | [Kawaguchiko6814](https://commons.wikimedia.org/wiki/File:Kawaguchiko,_Part_I_-_Kawaguchiko6814.jpg) | lumoplank, CC0. 사진 속 분홍 풀은 스스키의 형태·색 기준이 아니다. |

## 캡처 후보

`look.gd` 형식: `[[x,y,z], [pitch,yaw,roll], "stand"?]`. 1920×1080, FOV 70. `stand`는 지면 기준 눈높이 1.62m. 아래는 코드에서 뽑은 후보로, 고정 시작점의 실제 보행·바닥·프레이밍을 먼저 확인한 뒤 시점 파일에 채택한다. 잔교 높이는 지형 대신 데크를 기준으로 잡는다. 사진을 보기 좋게 만들려고 이후 A/B의 시점이나 조명을 바꾸지 않는다.

```json
{
  "spawn_front": [[-3,2.62,12.5],[-5.73,6.88,0]],
  "spawn_left": [[-3,2.62,12.5],[-7,46,0]],
  "spawn_right": [[-3,2.62,12.5],[-7,-39,0]],
  "gravel_down": [[-11,0,16],[-53,5,0],"stand"],
  "maple_root": [[-17.5,0,20.2],[-22,-34,0],"stand"],
  "pine_root": [[-29,0,17.75],[-22,34,0],"stand"],
  "stone_lantern": [[-36.7,0,10.4],[-19,27,0],"stand"],
  "jetty_shallows": [[-24,2.34,2],[-25,35,0]],
  "bridge_approach": [[28,0,12],[-5,-28,0],"stand"],
  "ridge_reflection": [[-38,0,8.6],[-5,0,0],"stand"]
}
```

## 자산·검수

- [Forest Leaves 02](https://polyhaven.com/a/forest_leaves_02)와 [Bicolour Gravel](https://polyhaven.com/a/bicolour_gravel): 기존 색을 기준으로 같은 스캔의 displacement 확인. 지면 LOD와 접지를 보강하되 기존 보행·스폰·캐스트는 유지한다.
- [Poly Haven Moss 01](https://polyhaven.com/a/moss_01)과 [흑송 스캔 후보](https://sketchfab.com/3d-models/cc0-japanese-black-pine-p-thunbergii-bc50344848b64ed0b66fe9095d91c197): 채택 전 원본·토폴로지·수종·라이선스 확인. 일본단풍·스스키는 수종 형태가 맞는 3D로 베이크한다. 교차 평면으로 나무를 대체하지 않는다.
- 지면·접지 → 수관·식생 → 동일 시점 보행과 반사 A/B로 검증. 건너편 숲의 검은 구멍, 눈앞의 납작한 가지·잎, 크게 뒤틀리는 반사를 별도로 판정한다.
- 산빛, #230, 공용 수면, 맵 이름·카드·날씨·UI 변경 없음. RTX 프레임 시간·VRAM, CI, 블라인드 시각 리뷰는 미실행.
