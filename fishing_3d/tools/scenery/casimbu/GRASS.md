# 카심부 여울 v2 — 실제 풀잎 군락

기존 `forest()`의 edge/bank/meadow 포즈와 모든 시드 및 RNG 호출을 그대로 사용한다.
기존 3잎(포즈당 66 삼각형) 모델은 넓은 창처럼 드문드문 서 보인다는 로컬 RTX
피드백 때문에 교체했다. 근경과 중경 모두 실제로 굽은 개별 풀잎이며 교차 판,
풀 전체 한 장의 임포스터, 단색 원뿔은 사용하지 않는다.

재사용 자산은 `assets/photoreal/understory/grass.glb` (세 가지 11-clump 형식 및
두 LOD), `grass_medium_02_color.webp`와 `grass_medium_02_normal.webp`이다.
출처 [Poly Haven grass_medium_02](https://polyhaven.com/a/grass_medium_02), CC0;
원본 파일명/해시는 기존 `assets/photoreal/SOURCES.md`와 제작기
`tools/scenery/trees/understory.py`에 기록돼 있다. 새 바이너리·LFS 추가 없음.

- L0 형태당 3,627~3,630 tris, L1 917~920 tris. 두 LOD를 동일한 명목 높이에
  맞춘다. 실제 잎 UV/스캔, 알파 경계와 노멀을 보존하며 풀 전체를 한 면에 굽지 않았다.
  데이터 검토: 1µm 정점 weld 후 각 연결 조각 PCA 비평면 RMS 중앙값
  L0 2.45~3.21mm, L1 1.61~2.22mm (연결 조각 수와 잎의 개수는 동일하지 않다).
- 기존 .25~.95m 명목 높이에 맞추고 원래 중심에서 실제 뿌리 XZ를 복원한다.
  작은 군락의 최대 수평 반지름 .56m, 지형의 2축 경사와 실제 낮은 정점으로
  접지한다. 뿌리 XZ와 RNG 보존, 선반으로부터 최소 5.8m, 물가 kit 공간 침범 금지.
  실제 뿌리 접지·키트 검사에서 부적합한 포즈만 계수하여 생략한다.
- 10m 셀+형식 배치, 16m 전환 중심/6m 디더 중첩, 90/70/55m 각 밴드 거리 제한.
  alpha-scissor+alpha-to-coverage로 촬영 잎의 가장자리를 유지한다.
  공유 바람 include 사용, 셀마다 광원 그림자 비용 추가 없음.
- 지오메트리 예산 검사는 11 고정 시점의 main+mirror 합산, 실제 배치 및 셀 패딩
  기준 프러스텀 제외 상계이며 GPU 실측이 아니다. 2M tris 미만을 목표로 한다.

```sh
godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/casimbu/GrassTrial.gd
```

전체 actual scanned map을 구성한 뒤 실제 배치 수·전체 포즈 외접 반경의 선반 여유 및 일정 간격 실제 잎 정점 kit 진입 여부,
전체 root gap 계산과 독립 표본 대조, RNG 상태, 11개 기준 촬영 시점의 두 LOD 제출 상계를 검사한다.
시각 승인 및 RTX 시간은 동일 시점 전후 시험에서 별도 판정한다.

## 2026-12-24 actual source test

Godot 4.6.1 scanned source 장면 구성 성공, exit=0, ERROR=0,
GrassTrial **344,020/344,020 통과**. 기존 세 밴드 136/367/206=709 중
136/364/206=706 포즈 유지(99.58%; 실제 접지·키트 여유가 부적합한 3개 제외).
construction/motion RNG 상태 동일. 독립 root 표본 gap -104.64~-7.00mm
(땅 아래쪽으로만 접지, 떠 있는 뿌리 없음). 디더 겹침·셀 padding 포함,
프러스텀을 무시한 main+mirror 상계가 11 시점 모두 2M 이하:
1.244M(pedral)~1.796M(downstream_islands), spawn 1.500M.
이 수치는 화면에 그려지는 픽셀·실제 GPU 시간·시각 품질 승인이 아니다.
로그 `builds/captures/2026-12-24-casimbu-v2-grass/GrassTrial.log`.
