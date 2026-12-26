# R50 흉벽 — 통합 게이트
기준 커밋 `f565a90bc8ddf42a5a2812ec66c5d8ae1e0c9087` (PR #293 이후). 
- `EstuaryBreakwater.gd` blob `a0b3418662f589aae45e96f760c79e09a63b987c`
- `HarbourParapet.gd` blob `e3db694e9c8e14b3ff8494db7ed0be20af604496`
- `HarbourConcreteWear.gd` blob `a624fe3de9ce2875cfa116545d06e5c7f7d6a803`
- `ParapetModelTrial.gd` blob `46484c0d875725481fe25bfeff33bce88affc980`
- 기존 12 GLB의 로컬 실체 SHA-256/크기를 원격 LFS 포인터와 대조 (12/12 정확 일치).

## 적용
1. 동일 경로·파일명의 GLB 12개를 교체한다. 원점, .92×1.52×7.5m 로컬 고정 외곽, 기존 태그, 기존 near/far 계약 그대로.
2. 저장소 루트에서 `git apply --check fishing_3d/tools/scenery/harbour_parapet/Parapet_R50_f565a90.patch` 후 아래 세 파일 문맥을 확인하고 실제 필요시 적용한다. 정확 기준에서 check 통과. ZIP은 기존 소스 파일을 덮어쓰지 않는다.
   - HarbourParapet.gd: 기존 원본 report/hash/order/nominal/z 중심은 그대로 두고 **렌더링 스킨만** x=-2.25m, center y=2.46m, 평행 basis로 정렬. 각 원래 nominal 길이에서 .018m만 빼 실제 18mm 틈. 기존 y=3.22m 윗선.
   - EstuaryBreakwater.gd: GLB 정상 로딩 분기에서만 기존 joint_fill에 .864×1.464m 입력 및 정렬된 시각 pose 사용. 기존 12+10mm setback을 합해 50mm 물리 리세스. 기존 원본 모듈 report, fallback, 바다 몸체, seed14 육측 턱, 등/부표·충돌·게임 로직·카메라 위치 변경 없음.
   - ParapetModelTrial.gd: 원래 시각 pose와 변경 의도 있게 정렬된 pose의 검증을 분리하고 원래 구조 report 불변을 확인.
   - **GLB만 교체하면** 균열 개선/끝 프로파일만 반영하고, 18mm 및 50mm 시각 홈과 수평 정렬은 적용되지 않는다. 완전 적용에는 패치 필요.
3. 기존 Windows Godot 4.6.2 프로젝트 native import 후 `godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/harbour_parapet/ParapetModelTrial.gd`, 추가 `... --script res://tools/scenery/harbour_parapet/ParapetR50JointTrial.gd` 실행. 기존 WalkDeck/ConcreteWear/지도 테스트도 재검증.
4. 기존 동일 플레이 카메라와 조명에서 전후 Forward+ 캡처, 1080p 프레임 시간, 보행/낚시/램프 및 물체 접점 확인. 실제 평가 카메라를 기준으로 배치/모델 선택하지 않는다.

## 독립 Linux Godot 4.8 Headless 기하 시험
- 정확한 pinned cast source(기하 부분), 실제 pinned/current GLB, 실제 helper, current joint_fill 사용. 스캔 텍스처 material factory와 전체 지도는 대용 fixture. 실제 Windows Forward+ 셰이더 GPU/시각 품질/실측 프레임 시간/물리 보행/낚시 성공을 의미하지 않는다.
- 본래 실제 GLB의 렌더 지터: |dx| 최대 15.954mm, |dy| 17.486mm, 기울기 최대 0.276953°. 12개 이음새 중앙 윗선 인접 차이 최대 22.180mm, 기존 물리 opening 15–17mm, recess 최소 윗면 22.036mm 및 측면 far 약 13.86mm. 정렬은 이 확인된 외관 문제만 해결한다.
- 최종 120개의 구조 기준 profile(12개 이음×2 LOD×중앙 윗면 3점 및 양측 2점): 열린 홈 17–19mm (1mm ray 샘플로 설계 18mm 확인), 실제 backing depth 49.99995–50.00019mm, 중앙 윗선 step 0.000mm. 의도된 다른 위치 sea edge 스폴은 기존 그대로.
- 120개 실제 균열 중심/어깨 ray pair: 6.206–16.957mm 깊이; 기존 배수관·피복 탈락/철근·해측 성장 geometry 접점 기존 시험 통과.
- 54개 기존 램프/구명부환 mount ray×2 LOD: 이전 실제 GLB 대비 최대 접촉면 차 17.405mm near/10.074mm far, 새 실제 면은 원래 고정 nominal x=-1.79m 대비 최대 1.368mm near 및 사실상 0 far.
- 변형 해시 순서 [2,3,5,0,4,1,3,5,1,3,0,4,3], 13개 모듈×near/far, LOD 경계 34m / margin 0, 기존 lamp layer, 재질 surface 21씩 유지. 구조 원본 poses/nominal 등 report exact equality, 생성 collision 객체 0.
- 실제 신규 총 55,875 near/19,109 far 삼각형(원래 54,536/18,498; +2.46/+3.30%). 각 파일 old×1.3와 기존 hard 6000 상한 통과. 전체 런타임 draw/프레임 수치 아님.
- 수정 기존 시험 14,472 checks 실패 0. R50JointTrial 1,009 checks/11,520 ray calls 실패 0. 로그 동봉; 실제 이전 GLB fixture 비교용 legacy_mounts.json은 시험 환경에만 있고 일반 사용자 실행에는 없어도 된다(선택적인 기존 ray 비교 검사는 생략).
