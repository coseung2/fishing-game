# 노을 갯골 개막이·갑문·선외기 증분

기준 scenery/tidal-flat 91381bea. 지도 전용 TidalWorks 연결과 새 독립 모듈만 변경했다.
원래 갑문의 apron/deck/pier/rail 모든 충돌, 좌표, 보행 및 캐스팅 코드를 유지한다.
선외기는 원래 두 선박의 고정 좌표와 선미판에 결합하고, 기존 배 충돌과 계류 위치를 보존한다.

말뚝 생성식과 난수 호출은 기존 순서를 보존한다. Godot 4.6.1에서 원래 및 신규
배치 수식을 동일 TidalShape로 독립 실행: 216개 pose 정확히 동일, 80개 net span
동일, 최종 RNG state 동일. 실제 그물 접점은 Timber.pole이 사용하는 휘어진 ring
center 및 radius에서 얻는다. 기존 평면 그물과 잘못 변환된 선외기는 미사용 제거.

- TidalSluiceTrial: 실제 기존 6 스캔 임포트, 28,024 triangles/4 groups;
  역감기·퇴화·열린 edge·nonmanifold·실패 모두 0.
- NetMotorTrial: 실제 기존 9 스캔 임포트, 수정된 전선의 전체 시험
  266,788 checks/0 failures, 265,892 triangles/0 reverse/0 degenerate.
  독립 전선 수식 곡률 반경 최소 60.09mm, 전선 반경 8mm.
- 실제 전체 맵 임포트, RTX 1080p/p95/VRAM, 시각 평가 전에는 HOLD.
  신규 바이너리/LFS/공용 파일 없음. 키 재굽기와 최신 main 통합은 로컬 담당.
