# 언덕 주택 창호 키트 — 통합 및 독립 검증
기준: scenery/breakwater-2 `cae150cde4bcef0521b7d246551e22ef9df87689`
- `HarbourVillage.gd` Git blob `eeacff809aeacaf77800726dd6ecc338ebbe0e2a`.
- `EstuaryBreakwater.gd` Git blob `231dd0518774fc871e2b1932711a2f66565bcad4`. 변경 없음.
- 기존 10개 주택 및 6개 옹벽/계단 GLB는 Git LFS 포인터의 SHA-256과 길이가 전부 기존 로컬 산출물 실체와 일치(16/16).

## 적용
1. 새 `assets/photoreal/harbour_village_windows/` 폴더를 복사한다. 기존 `harbour_village/` 파일은 그대로 둔다.
2. 저장소 루트에서 `git apply --check fishing_3d/tools/scenery/harbour_village/HarbourVillage_Windows_cae150cd.patch` 후 실제 소스 문맥을 확인하고 적용한다. 위 정확한 기준 파일에서 check 통과. 이 패치는 별도 파일로 제공되며 기존 소스 파일을 ZIP으로 덮어쓰지 않는다.
3. Windows Godot 4.6.2 프로젝트에서 실제 import 후 `godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/harbour_village/VillageWindowTrial.gd -- --require-windows`를 실행한다.
4. 같은 플레이 카메라에서 조명 틀을 유지한 Forward+ 주/야간 A/B, 프레임 시간, 실제 걸음/낚시를 현지 검증한다. 실제 평가 카메라 위치로 자산/배치를 달리하지 않는다.

열 개가 완전히 로드되고 명시적인 UV2 방 마커가 올바른 경우에만 새 키트를 사용한다. 한 개라도 없거나 유효하지 않으면 기존 열 개로 되돌아간다. 옹벽·계단 및 row0는 변경하지 않는다. 방 뒤판 UV2의 U=(id+1)/256, V=.375(.625 GLTF 반전 허용)를 읽고 opaque joinery 전용으로 검증한다. 기존 배치의 alpha .25/.75 점등 계약, roof alpha=0, 위치별 팔레트/해시를 그대로 유지한다. 창호 셰이더 재질은 기존 투명 유리/마감 사용.

## 독립 시험 (Linux Godot 4.8 headless, 실제 GLB)
- 원본 fallback 161 checks / 실패 0, 신규 키트 248 checks / 실패 0.
- 474 광면 glass 삼각형 중심에서 opaque backing 확인. 수직 및 ±0.40 오블리크 경로 2370 rays, 실내차폐 실패 0. 82개 near/far 방의 명시 마커/실제 프레임 전후 면을 확인. 실제 사용 lot 축척(미사용 모델은 nominal) 프레임 깊이 8.40–13.90cm, 유리→뒤판 최소 68.09cm.
- 동일 deterministic lot RNG, row0 4채 유지, row1~4 16채(near5/far11), 옹벽/계단 모듈 248, 기존 synthetic-terrain fixture의 yard collision 좌표 일치, roof/collision 높이 일치. 실제 batch roof vertices/indices/paint 색상 배열 완전 일치. 기존 방 그룹 수와 lot별 light state 모두 일치, warm18/cool13. 4개 재질 batch surfaces 유지, 전체 배치 삼각형 146074→149692 (지오메트리 수치, 성능 측정 아님).
- GLB 10개 실제 SHA-256과 길이는 패키지 manifest 참조. 방/프레임 검증에는 authored window_contract.json의 probe 위치를 쓰되 교차는 실제 Godot import의 삼각형으로 계산.
- 저층 창호와 야간 효과의 보이는 품질/Forward+ shader GPU 실행, 전체 지형·충돌 및 Windows 성능은 미검증이다. 본 시험 terrain은 원형의 기본 기울기 fixture이지 전체 지도 height/noise 실행이 아니다. 사용자 로컬 프로젝트에서 최종 승인 필요.
