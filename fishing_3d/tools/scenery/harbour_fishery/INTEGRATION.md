# 솔바람항 위판장과 수협 — 통합 메모 (#353)

기준: `scenery/breakwater` PR #257, 커밋 `770422b1`의
`HarbourFisheryArchitecture.gd` 및 `EstuaryBreakwater.gd`. 실제 저장소에
직접 적용하거나 푸시하지 않았다. #326 언덕 마을, 마당·계단, 색감 및
밤 불빛 관련 로컬 변경은 이 패치 범위 밖이다.

## 기존 좌표·동선 유지

| 항목 | 위판장 | 솔바람 수협 |
|---|---|---|
| 모델 경로 | `assets/photoreal/harbour_fishery/auction_hall.glb` | `assets/photoreal/harbour_fishery/cooperative.glb` |
| 기본 벽면 폭×깊이 | 18.4 × 7.2m | 9.558293343 × 7.519270420m |
| 높이/층 | 3.5m 기둥 위 2.918232679m 사무동 | 2층, 층고 2.768672466m |
| 기준점 | `Vector3(17.4,1.28,ROOT_Z+7.4)`, 회전 PI | 첫 non-gable lot, `x=-2.220853329,z=48.918476105`, 기존 높이/회전 3.128453991 |
| 간판 정면 | 위판장 사무층 로컬 `Vector3(0,storey-.425,3.735)`, 9.2×.82m | 수협 로컬 `Vector3(0,storey-.425,d*.5+.12)`, 6.4×.82m |
| 표식 | 기존 작은 게임용 표식 | 기존 작은 표식 및 옥상 크레스트 |

GLB 기준점은 바닥, Godot Y-up, +Z 앞면이다. 위판장의 기둥 10개는
x=-8.4/-4.2/0/4.2/8.4m, z=±2.9m, 속기둥 반경 .24m의 기존 위치다.
정면·중앙 하부 작업장 통로와 뒤쪽 sorting table/live tank의 위치를
유지했다. 기존 기둥 `solid()` 10개와 수협의 기존 거친 충돌 상자는
패치에서 **한 줄도 바꾸지 않는다**. 외부 계단은 시각 요소이며, 새로운
충돌이나 실제 등반 기능을 도입하지 않는다. 앞쪽 글자, 게임에서
만든 표식, 정렬장 옆의 파란 지붕은 그대로 남긴다. GLB에는 글자/표식
중복 복제 없이 물리적 간판판과 크레스트 상자만 들어 있다.

기존 주 건물 벽면/지붕 치수는 그대로이며, 요청한 차양·실외 계단·배관
등은 국지적인 돌출부다. 즉 **부속품 포함 전체 AABB는 기존 벽체 치수와
다르다**. 재생산·AABB는 모델 manifest를 참조한다.

## 선택적 패치 — 실제 최신 head에서는 먼저 확인

다음 두 패치는 모두 새 ZIP의 `tools/scenery/harbour_fishery/` 아래다.

1. `EstuaryBreakwater_Fishery_770422b1.patch`: 새
   `HarbourFisheryModel.gd` 연결만 추가한다. 위판장/수협만
   `FisheryModel.place(...)`로 배치하며, 누락 또는 기준 치수 불일치
   시 기존 `Fishery.shell/workfloor/lathe`로 원래 동작한다.
   기존 `_channel_sign`/ `_coop_mark`와 collision 호출 그대로.
2. `FisheryArchitectureTrial_770422b1.patch`: 기존 테스트의
   frame/seal/interior semantic 표면 이름을 새 실제 `metal/finish`
   배치 메시로 읽게 한다. 기존 깊이/동선/충돌/RNG/그리드 검사를
   수정하거나 완화하지 않으며, 추가로 새 모델의 다른 불투명 표면이
   유리 시야를 막지 않는지와 25k/5재질 예산을 검사한다.

두 패치 모두 GitHub에서 얻은 정확한 기준 Git blob
(`EstuaryBreakwater.gd`: `52e239dcc1da115614d7ad1466a27ea63baf6c08`,
`FisheryArchitectureTrial.gd`: `cacb1a9eadc8046101ecc30bbb844b847ecfef4f`)
별도 사본에서 `git apply --check` 성공했다. 앞선 #326 제공 패치를
별도 기준 사본에 먼저 적용한 뒤 새 맵 패치의 문맥 검사도 성공했다.
현재 실제 로컬 브랜치에 추가 변경이 있을 수 있으니 아래 검사 후
필요한 작은 부분만 손으로 맞춘다. 통째로 덮어쓰거나 강제 적용하지 않는다.

```powershell
git apply --check fishing_3d/tools/scenery/harbour_fishery/EstuaryBreakwater_Fishery_770422b1.patch
git apply --check fishing_3d/tools/scenery/harbour_fishery/FisheryArchitectureTrial_770422b1.patch
# 문맥을 검토한 뒤 선택적으로:
git apply fishing_3d/tools/scenery/harbour_fishery/EstuaryBreakwater_Fishery_770422b1.patch
git apply fishing_3d/tools/scenery/harbour_fishery/FisheryArchitectureTrial_770422b1.patch
```

## 화면/재질 및 검증 방법

GLB별 다섯 장의 재질 표면 `wall/finish/metal/glass/lit` 각각을
월드 좌표 indexed mesh 1개로 배치한다. 기존 유리 셰이더 유지,
나머지에는 새 `HarbourFisheryFinish.gdshader`와 재질 역할을 준다.
요청대로 모델의 정점색 자체가 이미 낮은 밝기로 베이크되었으므로
배치에서 다시 절반으로 곱하지 않는다. 윤곽 및 깊은 유리 뒤편의
실제 발광 패널을 표현하지만, #326 전체 어두운 언덕 조명 문제를
바꾸거나 해결했다고 주장하지 않는다.

메시의 five surfaces는 실제 GPU draw calls/패스 수의 뜻이 아니다.
새 GLB는 기존 글자/표식 오버레이를 제외한 에셋 자체로 25k tris 이하,
다섯 재질이다. 기존 표시물과 파란 지붕을 합친 전체 장면의
삼각형 수/재질 수와 혼동하면 안 된다.

`FisheryModelTrial.gd`는 기존 임포트한 실제 GLB의 모든 표면,
유효 정점·인덱스, 원래의 44개 유리/틀/실내 뒤판 깊이, 벽면 위치,
기둥과 하부 통로, 뒤쪽 설비, 기존 글자/표식의 앞쪽 가림과 뒤쪽
물리적 판을 검사한다. 전면 글자와 표식은 기존 리소스를 재사용하므로
새 이미지나 실제 상표가 들어 있지 않다.

### 실행 순서 (Windows 실제 프로젝트)

#326 등이 반영된 **현재 작업 head를 기준**으로 비교한다. #353 적용
전에, 기존 FisheryArchitectureTrial의 baseline snapshot을 만들고
그 뒤 패치/에셋을 적용한다. 이전 770422b1 자체의 snapshot을 비교
대상으로 삼으면 #326 등의 이미 승인된 변경까지 달라질 수 있다.

```powershell
# #353 연결 적용 전:
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour/FisheryArchitectureTrial.gd ++ base C:/temp/fishery353_before.json

# 패치 및 새 파일 적용 후:
godot --path fishing_3d --headless --import
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour_fishery/FisheryModelTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour/FisheryArchitectureTrial.gd ++ compare C:/temp/fishery353_before.json
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour/FisheryChannelSignTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tests/Smoke.gd
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tools/BakePlaces.gd
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tests/PhotorealShot.gd ++ builds/captures/harbour-fishery
```

마지막 실행 후 동일 카메라에서 주/야간 간판 가림, 계단 및 차양 외관,
실제 하부 접근·충돌과 구운 맵, 1080p 중앙값·p95·draw calls를
비교한다. 현재 로컬 기준 #326 반영 후 22.2ms / 3740 draw calls는
참조이며, 이 ZIP의 실제 Windows 수치는 아직 모른다.

스크립트 및 셰이더의 새 `.uid`는 격리 Godot 임포트 산출물을 포함하며
GLB `.import`는 4.8에서 나온 설정을 그대로 넣지 않고 실제
4.6.2 프로젝트에서 생성/검토한다. 새 모델 경로의 LFS 추적은 로컬
통합에서 기존 `.gitattributes` 정책에 맞게 확인한다.

## 최종 격리 검증 결과

Godot Linux 4.8 headless 실제 임포트, 최종 수정본 SHA-256 대조 성공:

- 위판장 GLB `084e0e51a2913677fe7295c8c964f61ac4e9f38fdd689a5b9f47896c2630347a` — **19,282 tris**, 5재질/표면.
- 수협 GLB `97e5ed37b5a132ce238b31e3b183dcd20c4a6dc5156a0a55c63107b6e2e348e5` — **18,932 tris**, 5재질/표면.

```
FISHERY_MODEL_OPENINGS AuctionHall count=18 lit=5 pane_recess=0.143999..0.144003 backing_min=0.748901
FISHERY_MODEL_OPENINGS Cooperative count=26 lit=6 pane_recess=0.143960..0.144026 backing_min=0.748848
FISHERY_MODEL_SIGN AuctionHall front_samples=152 audience_rays=760
FISHERY_MODEL_SIGN Cooperative front_samples=98 audience_rays=490
FISHERY_MODEL_ORIGINAL_MARK triangles=1548 copies hall=1 cooperative=2
FISHERY_MODEL_TRIAL checks=39865 failures=0
```

종료 코드 0. 위판장 기둥 10개·하부 통로 15방향 및 뒤쪽 설비,
44개 원래 창구의 물리적 틀·유리·뒤판, 원래 주 벽면, 기존 글자
1,250개 관객 방향 ray, 작은/옥상 표식의 실제 판 접촉 및 앞쪽
가림까지 검증했다. 치수 불일치 시 원래 모델로 되돌아가고
새 노드/충돌을 만들지 않는 실패 경로도 검사했다(의도적인 warning 1개).

기존 유지 **문자 오버레이**는 위판장 13,664tris, 수협 8,504tris,
기존 **가상 표식**은 개당 1,548tris (위판장 1개, 수협 2개)로
별도다. 예를 들어 새 GLB+글자+표식만 합치면 위판장 34,494tris 및
수협 30,532tris다; 이는 새 GLB 자체의 25k 제한과 별개이며
기존 바깥 파란 지붕/주변 소품은 이 계산에 넣지 않았다. 동일
가상 표식 및 정확한 글자를 낮은 폴리로 재생성하지 않았다.

독립 스튜디오 미리보기 확인: 필로티가 실제로 비어 있고 외부계단,
차양, 옥상 난간/물탱크와 수협 셔터/깊은 틀이 보인다. 간판 글자가
없는 미리보기는 게임 내부 기존 오버레이를 따로 그리기 때문이다.
Blender 미리보기는 게임 Forward+의 마감, 그림자, 햇빛/야간 발광
판정이 아니며, 실제 Windows 4.6.2 전체 맵 실행과 성능·블라인드
승인, 기존 baseline snapshot은 로컬 검증 대상이다.
