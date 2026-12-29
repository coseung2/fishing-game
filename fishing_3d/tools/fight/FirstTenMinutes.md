# 새 저장 첫 10분 계측 도구

제품의 카탈로그, 어군, 가격·시간·채비·저장 코드를 바꾸지 않는 테스트 도구다. **정식 게임 출시/사람의 실기 체험 시간 측정이 아니다.** Linux Godot 4.8 standard, 실제 ABI3 Rust extension, headless dummy에서 동일한 조작 정책으로 첫 600초를 재현한다.

## 실행

실제 제품 사용자 데이터에 접근하지 않도록 매 실행 전에 새 프로필을 만들고, 명시적으로 같은 `FIRST10_PROFILE`·`XDG_DATA_HOME`을 넘긴다. 이미 파일이 있는 프로필, 기존 seed 폴더, ABI3 없는 실행, 잘못된 시작 상태는 실패한다. Linux에서는 기존 Rust 확장을 빌드·임포트한 후 실행한다(Windows README의 ABI3와 같은 소스; Linux 라이브러리는 Git에 넣지 않는다).

```sh
profile=$(mktemp -d /tmp/first10-run-XXXXXX)
FIRST10_PROFILE="$profile/data" XDG_DATA_HOME="$profile/data" \
  XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
  godot --headless --audio-driver Dummy --fixed-fps 60 \
  --script tools/fight/FirstTenMinutes.gd ++ 1 200 --rust-fight > first10.log 2>&1
```

범위는 시작 seed와 개수(1~200), 각 seed마다 새 catch/decor/purse/log 파일. 큰 배치는 별개의 프로필로 1~25, 26~50 등 분할해도 된다. `--route-only`는 관리소 도보 게이트 단독 진단이며 통계에 넣지 않는다. 다음 가격을 더 비싸게 하거나 보상을 줄이는 재계산을 할 때에는 `--full-window`를 더해 600초 끝까지 낚시한다. 이 모드는 상점에 실제 가지 않고 어획/견적만 기록한다. 종료가 빠른 실제 상점 arm은 늦어지는 반대정책(미관측)을 성공으로 추정하지 않는다. 로그를 하나의 디렉터리에 모은 뒤:

```sh
python tools/fight/first_ten_summary.py path/to/logs path/to/results
```

재계산은 `python tools/fight/first_ten_policy_grid.py path/to/results/rows.json catalog.json path/to/results`. 이전 trace에 길이·금액이 없으면 실제 생성한 seed 저장 경로 맵을 `--profiles`로 준다. 기본 실측 길(641 tick)은 48/48 실제 성공의 동일값이다. 원래 조기 종료 행의 나중 결과를 모르면 미관측 범위를 명시한다.

정확히 200개의 고유 seed가 필요하며 스크립트 오류 또는 누락이 있으면 집계를 거부한다. `rows.json`, `seeds.csv`, `summary.json`, `report.md`를 생성한다. 실패/미관측 행을 제외하지 않으며 p90은 nearest-rank이고 미관측은 600초 내 관측되지 않은 것으로 남긴다.

## 동일한 조작 정책

- 실제 새 Lake 저장(산빛 05:20, 무료 지렁이·5호·찌, 기본 등급, 자동 장력 보조)에서 제목 → 플레이 이후부터 시간을 잰다.
- Walker로 부두 끝 접근, 같은 바라보기 방향과 52 tick 차지의 실제 투척. 제품 `Angling.click/tick`과 어군·날씨·시계·밑밥을 사용한다. 유효 입질(`phase=bite`) 시 정상 strike window 시작 +0.12초에 챔질.
- 장력 비율 85% 위에서 감기 해제, 65% 아래에서 재개; 짧은 들기, 실제 연안 접근/뜰채·들기. 랜딩 signal의 실제 결과 카드, 정상 `Lake.decide("bag")`와 기록·지갑 트랜잭션. 작은 생미끼 예외 그대로 둔다. 끊어진 부품은 실제 무료 정비로 교체(3초 가정), 결과 확인 1초 및 재투척 1.5초 가정.
- 입질 타임스탬프는 플레이·투척·착수 기준을 나눠 기록한다. 어종/길이/무게·카탈로그 bag 견적 및 어망에 실제 팔 수 있는 가격을 분리한다.
- 6,000원(기본 다음 3호 원줄)을 충족할 어망 견적+지갑 금액에 도달하면 실제 Walker로 관리소에 접근, `_can_open_shop`/상점 열기/기존 sell-all 거래와 해당 물품 버튼 활성 확인. 상점 조작 2초 가정. 구매하지 않고 최초 가능한 시간/마릿수만 잰다. 견적 시점과 실제 버튼 활성 시점을 별도로 저장한다.
- 전역 seed, 날씨/우연물/집물고기 stream 지정. 제품의 개별 물고기 외관 seed는 `Individual.new_seed()`가 독립 randomize하므로 **진단만** 동일 균등 분포의 독립 stream(씨앗 +700000)으로 고정한다. 해당 외관·연안 킥만 재현하며 어종/길이/가격/싸움 결과를 선정하지 않는다. 같은 날짜의 어군을 사용하며 행의 `opening.day`를 기록한다.
- 60Hz 실제 게임 로직의 수동 빠른 tick; 이동은 Walker의 물리 프레임, 그래픽/소리 표시를 빠르게 생략하는 구간에는 실제 화면 지연을 포함하지 않는다. 복잡한 실제 입력 습관, 탐색, 학습 시간, 첫 사용 멈춤과 렌더러 성능은 측정하지 않는다. 개별 seed의 10분 내 검열 결과를 전체 성공 분모에 유지한다.

공용 이동·투척·파이팅 입력 구동은 FishingRunDriver.gd에 한 번만 둔다. FirstSpeciesDates.gd와 SurpriseHour.gd도 같은 구동을 활용하고, 각 진단의 샘플링·60분/10분 종료·출력 형식만 구분한다. 기존 실행 명령과 레코드 형식은 유지한다.
