# 후지산 호숫가 완성 작업

고정 base: `f2c7cbc7d4fbf94d4209e329c990455319949be9` (scenery/every-sky).
레퍼런스: [docs/references/fuji_lake.md](../../../../docs/references/fuji_lake.md).
늦가을 맑은 오전, 동일 플레이 시점 1920×1080; 비/안개/노을/밤 별도 검증.
목표 RTX 4070 최대 28 ms, 가능하면 20 ms. 소프트웨어 캡처는 판정용 실기가 아니다.

## 첫 단계: 진단 대상 (로컬 관찰; 기준 캡처 대조 전)

1. 일본단풍·흑송의 수형과 수관: 굵은 막대+둥근 수관 인상을 종별 구조, 가지/잎의 입체와 4 LOD로 해소.
2. 산책로·숲 바닥: 맨흙에 실제 작은 돌, 솟은 스캔 높이, 낙엽, 흙 접지, 대지와 이어지는 하층.
3. 능선: 매끈한 녹색 덩어리가 아닌 거리별 명암·수목 실루엣과 자연스러운 산줄기.
4. 얕은 수면: 큰 굵은 그물무늬 제거, 젖은 경계와 반사·투과 비교. 물 셰이더 자체는 변경하지 않고 장소 값만 조정.
5. 근접 구조물: 도리이, 신사, 석등, 붉은 교량, 잔교/보트의 상자·원통 시각 메시를 상세 입체 모델로 교체하고 기존 충돌 유지.

## 작업 배정과 경계

| 축 | 독립 소유 영역 | 결과 |
|---|---|---|
| 기준 컷 | look/views/fuji_lake.json, builds 캡처 | 동일 카메라 8~11개, 변경 전 화면·프레임 로그 |
| 나무 | fuji/trees (에셋·도구) | 일본단풍·흑송 4단계 실제 입체 메시, 출처·시드 |
| 지면·하층 | fuji/ground (에셋·도구) | 스캔 변위·낱돌/낙엽·스스키·이끼 |
| 건물·소품 | fuji/props (에셋·도구) | 비단순 메시, 기존 치수·충돌 보존 |
| 산·능선 | fuji/ridges (에셋·도구) | 계층별 DEM/입체 숲, 거리·반사 A/B |
| 소리·생물 | fuji/audio_life (에셋·도구) | 환경 음향·생물 배치, 기본 음소거 유지 |
| 통합 | maps/FujiLake.gd, maps/photoreal/fuji_lake.json | 조명→지형/물→식생/소품 순으로 통합, 기존 보행/캐스트/스폰 유지 |

공용 MapBase/WeatherLook/WaterReal/Props/낚시/저장/UI는 로컬 소유. 공용 baked keys는 커밋하지 않고 로컬이 통합 시 재생성. Credits/SOURCES에는 출처 추가만. 기존 카탈로그 행 변경/신규 어종 등록/머지 금지.
각 워커의 실행 결과, 라이선스·시드, SHA, 모델 예산, LFS 원격 객체 보장, RTX 비교 및 최대 3회 독립 블라인드 리뷰 결과를 단계별로 기록한다. 진행 상태는 아직 기준 캡처 준비 중이며 시각 승인은 없다.

## 기준 캡처 준비 및 1차 작업자 독립 검증

- 원본 기준 f2c7cbc7: LFS 실체 1,209/1,209, 원본 Godot 4.6.1 import 오류 0. 11개 고정된 실제 Walker 발판 11/11 및 잔교 점프 착지 성공. 카메라 파일 SHA-256 `f4c46bdfee1e6d56a6b18ae6fe17ab3b3adc0f81fbdd5b4cce568a32b430710b`. 원격 기준 카메라 커밋 `9df3e3d19e95ae07a82a2bb9cc17449904743284` (#251 Draft).
- 클라우드 X 디스플레이 소켓 권한 제한으로 Forward+ 1080p 캡처 불가. **원본 프레임타임/VRAM은 미측정**, 로컬 RTX 촬영 요청. 기준 시점 파일은 변경 전후 공통.
- 일본단풍과 흑송: 4단계 GLB, 292/292 검사. 8방향 기하 투영 인접 LOD 면적 최대차 4.2%/6.0%; 실제 화면 전환 확인 필요.
- 지면: 스캔 기반 2.08cm 격자, 낱돌 331개(수중 100개), 낙엽군락 38개, 이끼 34개, 억새 41개. 395/395 검사, coarse collision 1→1.
- 소품: 여섯 종류, 총 47,004 고유 삼각형, 180/180 검사 및 격리 PCK 재로딩 180/180.
- 능선: 실측 12개 지형 타일, 45,056 지형 삼각형 + 입체 숲 802그루, 기존 DEM 정상 보존. 독립 Godot 검증 3회 성공.
- 음향: 9개 실제 녹음 변환본, 57/57 독립 시험, 임시 전체 게임 연동 11/11. 실제 귀로 들은 승인 아님.
- 위 결과는 각각 독립 시험이며, 통합 head·실기 테스트와 별개이다. 실제 1080p/PresentMon, 밤/노을/안개/비 및 블라인드 시각 검토는 아직 통과하지 않았다.

Windows 기준 촬영 명령(프로젝트 fishing_3d):
```powershell
pwsh tools/scenery/look/look.ps1 <Godot-exe> fuji_lake before all day:clear
pwsh tools/scenery/look/look.ps1 <Godot-exe> fuji_lake candidate all day:clear
```
원본은 #251의 카메라 전용 커밋에서 촬영. 통합본은 이후 candidate head에서 촬영하며 같은 시점·조명 시각·해상도를 유지한다.

## 통합 후보 구조/성능 사전 검증

- 원본 29개 기본/48개 스캔 충돌체의 모양·월드 위치·레이어 동일, 지면/해안/캐스트 차단 18,942점, 입수 후보 1,906개, 배 3+1 및 생성·음소거 해제 RNG 동일. 실제 Lake의 S/A/W/D 570틱 네 체크포인트와 리셋 후 찌 착수 위치 동일. 기존 거래/저장/어종 등록 파일 불변.
- MapCatalog 385+4, CastDepth 35, CastLine 53, CastGesture, Smoke 실제 catch 50, Spots 86, FujiGameAudio 11/11, 통합 조립 15/15 통과. 석등 5개의 낮/새벽/밤 등불 상태와 낚시·스폰/보행 보존을 확인. 최종 6인자 TreeTrial 403/403 및 기본/스캔 구조 재검사 성공.
- 1,387그루 수목을 6그루 근경 표본(4 LOD) + 1,381그루 경량 입체 숲으로 분리. 독립 카메라 가시 범위 산정(실제 배치·AABB·LOD, 프래그먼트 discard 전 제출 후보): 가장 무거운 maple_crown 64.057M→2.537M(−96.0%, 원래 맵 2.259M), 나머지 10개 0.164–0.767M. 반사 0.075–0.802M, 72m 단일 그림자 후보 0.886–1.088M. 실제 GPU 프레임시간을 뜻하지 않는다.
- BakedPlacesTrial 24/25, 변경된 후지 캐시 키만 만료. 로컬 통합 담당자가 실제 Forward+로 후지 재베이크하고 공용 키 갱신해야 한다. 후보에는 공용 baked 키를 포함하지 않는다.
- RTX 4070, 1080p 28ms 목표와 블라인드 리뷰/사용자 승인 미검증. 원본과 동일 11개 시점·카메라로 요청 중이다.

최종 수목 메인 패스 카메라별 제출 상한(백만 tris, 개별 모델 차폐 전 추정): spawn_front .198; spawn_left .767; spawn_right .578; gravel_down .164; maple_root .677; pine_root .702; stone_lantern .709; jetty_shallows .384; bridge_approach .628; ridge_reflection .389; maple_crown 2.537. RTX에서는 frame_post_draw 뒤 Viewport의 VISIBLE/SHADOW RENDER_INFO_PRIMITIVES_IN_FRAME와 반사 SubViewport를 분리해 실제 측정한다.
