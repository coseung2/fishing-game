# 솔바람항 위판장·수산협동조합 건축 모델 r26
기준: scenery/breakwater ab6309599bb6762d62112f735c6065a76cb0c50e.
## 실제 항구 기능·형태 근거(참고용, 이미지/도면 재배포 안 함)
- 경주시 공식 자료 「감포항 수산물 위판장시설 착공식」: 2층 규모 2개 동, 1층 활·선어 위판, 2층 시식·판매, 안정적 해수 공급 시설. https://search.gyeongju.go.kr/mayor/page.do?mnu_uid=1413&parm_bod_uid=86428&step=258
- 경주시 2012 공약사업 추진 자료, 128쪽: 실제 항구 수산물 위판장 전경(청백색 건물과 항내 작업 공간). https://www.gyeongju.go.kr/mayor_new/open_content/download/promise_5.pdf#page=128
- 주문진항 수협 엘리베이터 공사 승인, 강원특별자치도 고시: 실제 항만 수협 사무·어업인 접근 시설 근거. https://state.gwd.go.kr/portal/bulletin/notification?articleSeq=261634
- 기존 레퍼런스 docs/references/estuary_breakwater.md C/D: 기둥으로 들어 올린 2층 위판장과 지붕 덮인 공판장; 사진은 형상 참고만, 에셋 가공/복사 없음.
- 이 게임의 건물 크기는 원래 맵 footprint(18.4×7.2m 위판장 상부, 기존 6–10.5m 폭 마을 상업동)에 맞춘 축소 독창 모델이며 실제 건물 측량치가 아니다. 한국 항구의 기능을 반영하되 특정 실존 수협 로고나 지역 사업장 복제 아님.
## 모델 규칙
벽체 두께24cm에서 실제 창 개구부를 구성하고 15cm 뒤의 투명 유리, 두께9.5cm 프레임/별도 개스킷, 깊이68cm 실제 실내 블라인드·조명 패널. 기존 건물의 opaque window backing은 arch_glass일 때만 제거(어선 기존 backing 유지).
위판장 필로티 10개 원래 구조·충돌 유지, 상부 실제 슬래브/하부 보/형광등, 후면 서비스 strip의 스테인리스 작업대와 실제 open-top 수조/용수관; 기존 전방 및 중앙 통로 보존. 수협은 기존 첫 전면 flat-roof 건물의 footprint/층수/solid collider 보존, 별도 사무동 shell와 실제 출입구. 옥상 지지 구조·탱크·편심 설비, 배수/AC 배관, 입체 간판. 화면 좌표 없음, 기존 RNG 무변경.
## 자산 출처 및 사용권
외부 신규 파일/텍스처/바이너리 없음. 기존 Poly Haven CC0 스캔 concrete_wall_006/007, rusty_metal_02, green_metal_rust 사용(SOURCES.md). 기존 corrugated_iron_02 roof material 재활용. 공식 자료는 기능/비례 참고만, 사진/도면/현행 브랜드 에셋 복제 없음. 
