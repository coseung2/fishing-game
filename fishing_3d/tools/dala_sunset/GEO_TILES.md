# 달아항 시범: 좌표·인접 타일 (HOLD)
기존 독립 시범 진입점 `res://maps/dala_sunset/DalaLake.tscn` 그대로다. 새 장소, 지도 메뉴, 공개 저장 형식, 수역 이동, 어군, UI는 추가하지 않는다. 사진 기준점·방향·날짜·하늘·재질·산 능선은 원래 후보 그대로다. 시각 승인/실기/배포가 아니다.

## 기록과 격자
- `DalaMap.geo_coordinate(local_point)`: {map_id, geo_version, east_m, north_m, water_body_id}. map_id=dala_sunset, geo_version=1. 게임 X=동쪽, Z=남쪽, 1 단위=1m, 원점 EPSG:32652 E445406/N3847522. X/Z를 정수 타일에 맞춰 반올림하지 않는다. 타일 폭이 바뀌어도 좌표 자체는 기준점의 미터 오프셋이다.
- `read_geo_coordinate(record)`는 기록만 조회한다. 다른 맵/버전, 비유한 수, 범위 밖, 물/육지와 맞지 않는 ID는 빈 사전으로 거부한다. 육지는 빈 문자열, 실제 이 시범의 해안거리와 바닥높이가 모두 음수인 곳은 로컬 식별자 `dala_sunset/sea`이다. Y는 보존/재현된 원래 바닥이다. 목표 바닥의 Y는 어부나 찌의 Y, 실제 조석 또는 측심 수심이 아니다. 절대 UTM은 double 두 개로 취급한다. 입력 기록은 이동·낚시·순간이동 권한을 주지 않는다.
- 동일한 900×900m 표본 격자(91×91, 10m)만 사용한다. 12셀=120m, 내측 half-open, 외곽 ±450m에서 잘라 각 축에 타일 8개(-4..3). 정점 출처는 전체 북→남 행 우선 단일 인덱스. 정점 높이·법선·색과 기존 삼각형 인덱스를 그대로 사용한다. 타일당 표면 하나와 같은 삼각형의 물리 충돌체 하나. 새 물, 추가 지형, 별도 심도 측량, LOD/스트리밍은 없다.
- GLO-30 원본은 1각초 DSM이고 10m는 재표본 간격이다. 해안과 파생 자료는 © OpenStreetMap contributors, ODbL 1.0. 해저는 합성 gameplay로만 이용한다. 반드시 기존 지도 안 Credits.txt, data/coast-source.json과 원본 README의 라이선스·도메인·오차 설명을 동반한다.

## 재현
원본 전체 콘텐츠와 LFS를 준비한 뒤 버전별 **서로 다른 빈** 프로필과 .godot 캐시에서:
```sh
godot --headless --audio-driver Dummy --path fishing_3d --editor --import
godot --headless --fixed-fps 60 --audio-driver Dummy --path fishing_3d --script res://tools/dala_sunset/TiledRouteTrial.gd
godot --headless --fixed-fps 60 --audio-driver Dummy --path fishing_3d --script res://tools/dala_sunset/Verify.gd
```
경로 시험은 원래 씬에서 Enter를 눌러 시작한다. 방향키 및 W만으로 걷고, V로 베일을 열고 마우스 왼쪽 버튼을 눌렀다 떼어 캐스팅하며 Q로 감아 들인다. 원래 해안 판정·AOI·걷기 반경·충돌을 그대로 거치고 위치나 장비 상태를 강제로 대입하지 않는다. 순회 중 30 물리 틱마다 임시 프로필의 dala_sunset/route.csv에 기록한다. 정확한 측정과 미검증 항목은 제출 ZIP의 로그 참조.

실제 게임에서는 젖은 지형에 공용 WaterBlocks의 낚싯줄·루어 전용 표면이 걷는 지면과 겹친다. 시험은 전체 충돌층과 걷는 지면층 각각에서 원래 높이를 대조한다. 이를 이유로 게임 충돌층이나 물 차단 조건을 바꾸지 않는다. 기하(정점·노멀·색·삼각형)의 보존과 실제 Windows Forward+ 프레임/픽셀 동등성은 다른 판정이다. 단일 표면에서 64개 표면으로 분할했으므로 드로콜·GPU 비용은 Windows 실측 전까지 미확정이다.
