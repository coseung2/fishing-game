# 솔바람항 언덕 마을 배치 제안

기준: `scenery/breakwater`, PR #257, `770422b1`의
`fishing_3d/maps/EstuaryBreakwater.gd` 911~994행. 이 ZIP은
`EstuaryBreakwater.gd`를 덮어 쓰지 않는다. 로컬의 최신 브랜치에서 아래
작은 연결부를 확인해 적용한다. 새 모델을 넣어도 기존 지점·시장·앞줄
상가·위판장·솔바람 수협은 그대로여야 한다.

## 연결 순서

1. 맵의 const 선언에 다음 한 줄을 추가한다. 이 변경은 `scanned`의
   `_village_scan()` 안에만 사용한다. 웹/헤드리스용 대체 경로를 만들지 않는다.

   ```gdscript
   const HarbourVillage := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
   ```

2. `_village_scan()`에서 `sets`를 만든 다음, 5행 반복 전에 아래를 넣는다.
   임포트 실패나 누락이 있으면 원래 마을 전체를 유지한다.

   ```gdscript
   var hillside := HarbourVillage.new()
   var village_ok := hillside.prepare()
   ```

3. 기존 `_lots.append(...)`, `rng`, `gable`, `storeys`, `turn`,
   x·z 좌표를 그대로 둔다. `turn` 계산 다음에 실제 주택 바닥 높이만
   뒤쪽 지형 높이에 맞춘다. 기존 `_yard`와 `_steps` 호출을 아래와
   같이 교체한다. `last_end` 계산은 기존 그대로 유지한다.

   ```gdscript
   var house_at := at
   if village_ok and row > 0:
       house_at = hillside.pad_position(self, at, w, d)
   if row > 0:
       if not village_ok or not hillside.add_yard(self, house_at, w, d, row, n):
           _yard(masonry, at, w, d)
   if row > 0 and at.x-w*.5-last_end > 1.0 and at.x-w*.5-last_end < 9.0:
       var lane_x := (at.x-w*.5+last_end)*.5
       var lane_z := at.z-d*.5-2.4
       var lane_width := minf(at.x-w*.5-last_end-.35,1.7)
       if not village_ok or not hillside.add_steps(self,lane_x,lane_z,lane_width,row,n):
           _steps(lanes,lane_x,lane_z,lane_width)
   last_end = at.x+w*.5
   var house_xf := Transform3D(Basis(Vector3.UP,turn),house_at)
   var custom_house := false
   ```

   (원래와 같이 탭 들여쓰기로 맞춘다. `_lots`는 Rect2(x,z) 구조이며
   `_gardens()`와 `_woods()`가 이를 사용한다. 논리와 여유 폭을 유지한다.)

4. 기존 `if row==0 and not gable and not cooperative_done:` 및
   솔바람 수협·표지·개별 상가 분기는 **수정하지 않는다.**
   그 분기의 `else` 안에 있던 원래 `Harbour.house` 호출과 바로
   아래 `solid`만 다음 형태로 바꾼다. 원래 `x` 이동과 `n` 증가 유지.

   ```gdscript
   # 기존 수협 분기의 else:
   else:
       if village_ok and row > 0:
           custom_house = hillside.add_house(house_xf,Vector2(w,d),row,n,gable,storeys)
       if not custom_house:
           Harbour.house(sets[n%5],house_xf,Vector2(w,d),storeys,gable,200+n)
       if row==0 and n%2==0:
           _village_board(sets[n%5],house_xf,Vector2(w,d),n,turn)
   # if/else 바깥의 원래 집 충돌:
   if custom_house:
       var roof_y := house_at.y+hillside.house_height(row,n,gable,storeys)
       var body_h := maxf(.5,roof_y-at.y)
       solid(Vector3(at.x,at.y+body_h*.5,at.z),Vector3(w,body_h,d))
   else:
       solid(at+Vector3(0,storeys*1.5,0),Vector3(w,storeys*3.0+1.0,d))
   ```

   모델이 달라져도 집의 충돌 가로·깊이와 lot은 같으며, 기존 낮은 바닥부터
   올린 지붕까지 거친 직육면체 충돌만 둔다. 계단은 기존과 같이 장식이며
   새로운 층간 이동/상호작용을 추가하지 않는다. 실제 산책 경로와
   충돌은 로컬에서 확인한다.

5. 중첩 반복 끝에서 `hillside.finish(self)`를 1회 실행한다. 성공
   시 새 축대는 직접 배치되므로 기존 masonry/lanes는 비어 있을 수 있다.
   빈 SurfaceTool을 `Timber.put`에 넘기지 않게 확인한다.
   기존 `_house_put`은 앞줄에 남은 메시에만 그대로 적용한다.

   ```gdscript
   if village_ok:
       print("HARBOUR_VILLAGE ", hillside.finish(self))
   var yard_arrays: Array = masonry.commit_to_arrays()
   if not yard_arrays.is_empty() and yard_arrays[Mesh.ARRAY_VERTEX] != null and not yard_arrays[Mesh.ARRAY_VERTEX].is_empty():
       Timber.put(self,masonry,RockKitScan.stone_material(Color("8b877c"),-60.0,.0,.0,"concrete_wall_007",.8)).name="VillageYards"
   var lane_arrays: Array = lanes.commit_to_arrays()
   if not lane_arrays.is_empty() and lane_arrays[Mesh.ARRAY_VERTEX] != null and not lane_arrays[Mesh.ARRAY_VERTEX].is_empty():
       Timber.put(self,lanes,Harbour.wall(Color("8f8c84"),.75)).name="VillageLanes"
   # 기존 for i in 5: _house_put(...) 및 전신주/전선 반복은 그대로 둔다.
   ```

## 예상 성능과 모델 선택

- `row == 1`만 near, `row >= 2`는 far GLB. 카메라에 따라 두 모델을
  동시에 그리지 않는다. 즉 정적 거리 선택이지 동적 LOD는 아니다.
- 재질명 `wall`은 기존 `Harbour.plaster`의 5색으로 합치며, `roof`와
  `joinery`는 공유 마감 셰이더, `glass`는 기존 반투명 건물 유리
  셰이더다. 한 집의 슬롯 최대 4개. 메시를 집마다 생성하지 않고
  오프라인 위치로 정점을 바꿔 재질별 하나의 indexed ArrayMesh로 합친다.
- 모든 양지/그늘 위치가 같은 여덟 호출 이하(5색 plaster+roof+joinery+
  glass, 렌더 패스 이전의 메시 표면 수)로 묶이는 것이 목표다. 앞줄
  기존 표면은 남고 기존 뒷줄 표면·축대·계단은 제거된다.
  실제 엔진 draw calls, 1080p p95, GPU/CPU 시간은 Windows Forward+
  측정 전에는 보장하지 않는다.
- `prepare()`는 near <=15,000 tris, far <=2,000 tris, 최대 4슬롯,
  필수 속성과 파일을 검사한다. house width/depth는 nominal footprint
  오차 0.2m 이내, y 바닥 오차 <=0.15m. `finish` 결과는 map meta
  `harbour_village_batch_stats`에도 남는다.
- 원래 지형은 z 54m 이후 약 0.43m/m 상승한다. 뒤쪽을 흙 속에
  묻지 않으려고 base를 올리고 축대와 한 장의 마당 상부를 놓는다.
  높이 때문에 거대한 돌을 세로로 늘리지 않고 여러 축대 단을 쌓는다.
  기존 플레이 가능한 범위를 바꾸는 용도는 아니다.

## 로컬 검증 (PR 작성자가 실행)

```powershell
godot --path fishing_3d --headless --import
godot --path fishing_3d --headless --audio-driver Dummy --script res://tools/scenery/harbour_village/VillageBatchTrial.gd
godot --path fishing_3d --headless --audio-driver Dummy --script res://tests/Smoke.gd
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tools/BakePlaces.gd
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tests/PhotorealShot.gd ++ builds/captures/harbour-village
```

실제 사용자의 Windows 4.6.2 Forward+에서 동일 카메라, 기존 27ms
기준과 p95/draw calls를 비교하고, 낮/밤 A/B 및 집 뒤편/골목을 함께
확인한다. 실사 사진 참조는 기존 `docs/references/estuary_breakwater.md`
(A의 언덕 마을과 낮은 채색 지붕)이며 비교용일 뿐 에셋으로 복제하지 않는다.
블라인드 리뷰 7.0 이상 및 사용자 확인 전에는 화면 품질 승인으로
보고하지 않는다. 모델을 가져오며 생성된 `.import` 및 새 스크립트
`.uid`를 로컬에서 확인하고, 큰 GLB는 기존 `.gitattributes`의 별도
harbour_village LFS 패턴 추가가 필요한지 통합 담당자가 확인한다.

스크립트/셰이더의 `.uid`는 격리 Godot 4.8 임포트에서 생성한 값을
함께 보존했다. GLB `.import`에는 4.8에서 추가된 설정이 있으므로
배포 ZIP에는 넣지 않으며, 실제 프로젝트 4.6.2에서 생성/검토한다.

## 선택 사항: 기준 커밋용 연결 패치

`EstuaryBreakwater_770422b1.patch`는 위 1~5단계의 정확한 문맥 패치다.
기준 파일의 Git blob SHA-1 `52e239dcc1da115614d7ad1466a27ea63baf6c08`를
대조한 별도 사본에서 `git apply --check`에 통과했다. 게임 원본에는
적용하지 않았다. 로컬의 최신 브랜치에서 먼저 검사한다.

```powershell
git apply --check fishing_3d/tools/scenery/harbour_village/EstuaryBreakwater_770422b1.patch
# 문맥이 맞고 검토한 경우에만:
git apply fishing_3d/tools/scenery/harbour_village/EstuaryBreakwater_770422b1.patch
```

최신 head에서 충돌하면 맵 파일을 덮어쓰지 말고 위 설명을 따라
해당 부분만 조정한다. 변경된 맵의 구운 데이터도 다시 만들고
전체 테스트를 실행한다.

## 격리 검증 기록

Godot Linux 4.8 headless에서 최종 GLB 16개를 실제 임포트했다.
실제 기존 plaster/glass 셰이더와 새 마감 셰이더를 준비했으며,
전체 맵 의존성 대신 스캔 없는 테스트용 `Harbour.plaster` 래퍼와
간단한 경사 지형을 사용했다. 최종 `VillageBatchTrial.gd` 종료코드 0:

```
row0=4 lanes=11 lots=20 original_palette_groups=5 remaining_front_palette_groups=3 cooperative=true
houses=16 near=5 far=11 modules=248 surfaces=8 triangles=146074 failures=0
```

원래 seed의 lot 수와 row0 보존, 5→3 기존 palette group,
16개 새 집 near/far, 재질별 8개 indexed surface, 정상 법선·인덱스를
확인했다. 표면 수는 렌더러 실제 draw calls가 아니며, 전체 게임
Godot 4.6.2/Windows Forward+ 실행·텍스처 확인·p95·낮밤 A/B·최종
블라인드 리뷰는 아직 검증하지 못했다.
