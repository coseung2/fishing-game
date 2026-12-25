# 낙우송 호수 통합 후보 — Caddo Lake

기준 SHA `2639c65a1668be523aa444bf47d000682fd5d3f7` (`main`, #280·#281·#282 병합), 6월 하순~7월 맑은 저녁. 실사 기준 B/C/D/E/H와 동일 11개 카메라: [reference](../../../../docs/references/cypress_bayou.md). 원본 사진은 저장소에 넣지 않았다.

## 작업 범위

- [수목](trees/README.md): 원본 낙우송 110·육지 994그루의 위치 유지, 비대칭 부푼 밑동·크기가 다른 무릎뿌리 뭉치·가지 및 잎·가지에 붙은 모스의 4단계 LOD.
- [지면](ground/README.md): 원본 지형 물리 유지, 두 실제 스캔의 20.83mm 시각 미세 격자, 자갈·접지·수련·개구리밥·부들·사초를 물길을 비워 배치.
- [소품](props/README.md): 목재 잔교와 수상 보트하우스·미끼 가게·존보트, 닫힌 입체 부품 1,237개, 실제 물성 스캔. 발판 7개 wood 표시.
- [원경·하늘·물](ridges/README.md): USGS 3DEP 실측 낮은 범람원과 4종 538그루, 29.09도 실제 HDR 태양을 게임 태양과 정렬. 물 아래 바닥 반사 클립, 지역 물색.
- [생물과 음향](life/README.md): 대백로 모델·장식 어군, 저녁/밤/비에 따른 실제 녹음, 나무·진흙·마른 흙 보행음, 기본 음소거 유지.

## 검증

Godot 4.6.1 구조·단위 시험: 수목 2,219/2,219 (원천과 독립 PCK), 지면 1,413/1,413, 소품 353/353, 생물 27/27. 실제 Lake.tscn 보행·음소거·맵 왕복 22/22. 통합 전후 원본과 일반/스캔 분기 각각 5,041개 지면·물가·캐스트 좌표, 장애목 110개, 상자 충돌체 20개, 생성 및 모션 RNG, 스폰과 수면 반응 좌표가 동일. 독립 대조에서 37,249점 및 모든 충돌체 21개(바닥 포함), S/A/W/D, R, 실제 찌 발사→대기 위치 동일. 목재 음향 표지만 의도적으로 7개 추가.

## 남은 출시 게이트

- Windows RTX 4070 실제 플레이 카메라와 동일 11 시점 기준 `pwsh tools/scenery/look/look.ps1 <godot.exe> cypress_bayou after all dusk:clear`. 같은 카메라 맑음·비·밤·안개, 물 아래 오브젝트의 미러 검은 자국·주황 빛·안개 발광·밝기 확인, p95 및 VRAM. 현재 수치 테스트와 제출량 추정은 실기 프레임이나 시각 승인으로 부르지 않는다.
- `mirror_width` 및 야간 `air.night`는 로컬 총괄의 공용 코드 지원 여부 확인 뒤 함께 조정한다. 건조암석 공용 SPECULAR 조정도 분리; 현재 기준 SHA의 `MapBase.reflect_lake`가 거울 너비를 강제한다. 공용 파일 중 `Ground.gdshader`에는 낙우송이 쓰는 `wet_shine`(기본 .4)과 기본값이 기존 결과를 보존하는 `foot_gain`·`alt_saturation`·`main_saturation`(기본 1) uniform이 있다. 낙우송 잎·모스는 `CypressSprayLeaf.gdshader`를 따로 써서 공용 `SprayLeaf.gdshader`(카심부 포함)는 기준 SHA와 같다. 스패니시 모스는 `tools/scenery/cypress/trees/moss_curtain.py`(고정 시드 17612025)가 만든 `moss_curtain_color/nt.webp` 아틀라스와 `maps/photoreal/CypressMossCurtain.gd`의 휜 카드 커튼이며, 한 가지 굵은 가지를 따라 5~9개씩 줄지어 87~109무리로 50~80% 길이를 채우며, 가까운 LOD는 폭 .4~1.8배 카드를 앞뒤 두 겹으로 어긋나게 놓고 안쪽 겹 정점 색을 .55배로 어둡게 하며 먼 LOD는 무리·카드를 절반으로 줄인다. 나무별 share 밀도 .45~1을 쓴다. `MossDirectTrial`·`MossCurtainTrial`·`TreeTrial`이 통과한다.
- 현재 후보(r21, 2026-12-25 14차 리뷰 반영, 조명·물안개는 b3f7077b, main 9816314e 병합 8577b084) 소스로 다시 구운 `maps/baked/cypress_bayou.bin`과 `maps/baked/keys.json`의 cypress 키는 `b84bb52037bca31b228a5059aa30751b5d9f19c5c3321500b3e47797f70271ef`이며 `Baked.key_of()`와 일치한다. `tools/BakePlaces.gd ++ cypress_bayou` 실행은 0 different, `ShaderCheck` Forward+ 107/107다. r21 낮 11시점과 밤 11시점 캡처는 `builds/captures/2026-12-25-cypress_bayou-r21{,n}`에 있고 실기 RTX·CI 통과는 아니다. r21은 공용 `Ground.gdshader`의 hollow 식을 원래 `.5/.1`로 되돌리고 낙우송 전용 `foot_gain`(기본 1)·`alt_saturation`/`main_saturation`(기본 1) uniform으로 접지 그늘과 주황 지면 잎을 조절했다. 외벽은 저주파 흙번짐·처마 구름·드문 흘러내림으로 바꿨고 bait(1140–1390,170–560) 밝기 표준편차는 40.65→51.08(1.26배)로 1.8배 목표에는 못 미쳤다. jon 선체 띠는 배 로컬 바닥 기준으로 바꿔 원본 배율에서 초록 우세 행이 83→97(약 14화소) 늘었다. 밧줄은 한 중심선(최대 이웃 간격 3 cm 이하, 끝점 2개)으로 이어 `Trial`에서 검사했고, 모스 가장자리 실·뿌리 .55 어둡게, 잎 뭉치 안쪽 .55, 구명환 걸이와 낡은 낙엽 갈색(주황 화소 2874→835)을 반영했다. 전체 시험 90/94(기존 Windows 4건 실패)다. main 또는 공용 지형 코드 변경 뒤 Local이 `BakePlaces.gd ++ cypress_bayou`와 전체 `BakedPlacesTrial`/desktop gate를 재확인하고, 공용 `keys.json`·`SOURCES.md`·`Credits.txt` 변경은 #268과 병합 순서에 맞춰 양쪽 절을 남기며 조율한다.
- 구현과 별도 리뷰어에게 레퍼런스 및 새 화면만 주어 독립 블라인드 리뷰. 최종 사용자 확인 전까지 Draft/HOLD.

독립 감기 감사 후속(2026-12-24): 낙우송 대백로 S자 목의 한 비볼록 사각형에서 이웃 삼각형 방향 불일치를 재현, 대각선만 재삼각분할해 28 개별 loft 모두 양의 체적/edge 정상, 1,208면 열린/역방향 edge 0. AABB·정점 위치·노멀·포즈는 원본과 같고 2면만 변경. 독립 Godot 4.6.1 확인 통과. 낙우송 고정 모델 전체 26,201개 닫힌 shell 양의 체적; 방충망의 의도적 양면 이외 cull 우회 없음. 비스캔 map의 기존 lathe 정방향 호출은 추후 Local 공용 패치 적용 대상이다. RTX 미판정 유지.
