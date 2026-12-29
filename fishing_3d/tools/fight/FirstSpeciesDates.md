# 첫 입질에 배정된 어종: 날짜·위치 짝비교 (#4378)

산빛저수지 새 저장에서 기본 찌·지렁이·5호 바늘, 새벽·맑음·무밑밥을 고정한다. 물고기 착수 배정만 읽는 진단으로, 종·길이·확률을 지정하지 않는다. 원본 게임·저장과 배포 설정은 바꾸지 않는다.

독립 프로필, 실제 ABI3 Linux 확장, 임포트된 Godot 4.8 표준 프로젝트에서 실행한다. 기존 세이브를 쓰면 안 된다.

```bash
cd fishing_3d
p=$(mktemp -d /tmp/first-species-XXXXXX)
FIRST_SPECIES_PROFILE="$p/data" XDG_DATA_HOME="$p/data" \
 XDG_CONFIG_HOME="$p/config" XDG_CACHE_HOME="$p/cache" \
 godot --headless --audio-driver Dummy --fixed-fps 60 \
 --script tools/fight/FirstSpeciesDates.gd ++ 200 --rust-fight > panel.log
python3 tools/fight/first_species_dates.py panel.log /path/to/4366-results/rows.json results
```

- 각 자리는 별도의 Lake 새 저장·타이틀 시작 후 실제 키 이동(Walker)으로 간다. 도크 끝(79틱)과 양옆 물가 자리 모두 실제 충돌을 거쳐 발이 바닥에 닿아야 한다. 이동시간의 영향을 없애기 위해 캐스트 시작 분은 도크와 동일하게 맞춘다. 게임 시계·날씨를 합산하지 않는다.
- 날짜는 #4366 기록의 `1332224`에서 실제 날짜당 64씩 증가한다(Lake._day_out의 달력 날짜 표현; 게임 안에서 맞은 자정 +1과 다름). Schools.settle/turn 및 HomeWater.turn만 테스트에서 날짜를 가정한다. 도감·방류 이력은 비어 있다.
- 각 날짜·자리에서 시드 1~200을 짝지어 캐스트한다. 셀마다 전체 첫 캐스트 상태를 재현하는 데 필요한 시계, 날씨 경과, RNG, 캐스트 수 및 밑밥을 되돌린다. 배정을 읽고 캐스트를 취소하며 장소의 씬과 도보 결과는 재사용한다. 신규 저장 6,000개를 생성하거나 6,000마리를 포획한 것이 아니다.
- 실제 Angling.click → 52틱 차지 → 합법적 flight → wait에서 index를 읽는다. 착수점의 물 깊이·차단 여부·빈 밑밥·장비·튜토리얼·빈 기록·발 지지·날씨·시간을 검사하고, 같은 자리의 착수 좌표는 전체 시드에서 일치해야 한다. 실제 Angling._draw_species 난수와 Schools/Spots/BiteModel을 거친다.
- 비교표의 '기대 확률'은 5호 바늘의 가중 추첨 분기에서 실제 `_species_odds`를 정규화한 값이다. '어군만 제거 시'는 같은 가중치를 각 종의 자리 어군 배율로 나눈 뒤 다시 정규화한 참고 계산이다. 실제 시험 중 배율·종을 바꾸지 않는다.
- 동일한 200개 시드를 모든 조건에서 재사용한다. 셀 간 관찰은 서로 독립인 6,000회 표본이 아니다. 균등 배분 평균은 일반 플레이 인구의 평균이 아니다. 공략·시간대·다른 장비·계절 전체로 일반화하지 않는다. Windows/화면/사람 조작 미검증. 이 진단에서는 챔질·파이팅·포획·판매를 하지 않는다.
