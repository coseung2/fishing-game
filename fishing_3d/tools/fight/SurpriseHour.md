# 뜻밖의 어획 빈도 진단 (#4406 / #4410)
제품이나 확률을 수정하지 않는 진단. #375 후보 tree(6,000원/미끼통 반값) 기준. 산빛 부두 찌, 갯골/먼바다 바닥 채비, 무료 지렁이/5호/초기 장비. 동일 시드 새벽 1–5, 낮 51–55씩 맵별 10회. 60분=216,000 조작 정책 틱; 메뉴는 실제 세션 시간에 포함하되 게임 시계와 신선도는 플레이 때만 진행. 새 XDG 및 ABI3 Godot 4.8 headless. 기존 튜토리얼 억제와 자연 부산물 규칙을 유지한다. 결과 카드가 실제 나타난 희귀종 OR 트로피 OR 자리 밖 어종 OR 건져 올린 부산물의 합집합, 대물은 별도. 산빛 STRANGER, 갯골 local residents outside, 먼바다 N/A. 시간당 실측 지갑과 종료 어망 신선도 견적 분리(원격 맵 매각 없음); 후보는 동일한 baseline 포획 처리량 가정의 조건부 계산으로 실측 아님.
```sh
p=$(mktemp -d /tmp/surprise-XXXX)
SURPRISE_PROFILE="$p/data" XDG_DATA_HOME="$p/data" XDG_CONFIG_HOME="$p/config" XDG_CACHE_HOME="$p/cache" godot --headless --audio-driver Dummy --fixed-fps 60 --path fishing_3d --script tools/fight/SurpriseHour.gd ++ sanbit_reservoir 1 5 --rust-fight >sanbit-dawn.log 2>&1
```
--odds-only는 각 셀마다 날짜와 시간대를 정하고 실제 합법적 착수에서 가중치/정수풀을 계산하고 종료하는 표 전용 모드; 1–10, 51–60, 101–110, 151–160은 10일×4시각. 실제 랜딩이 아니며 해상 생존률이나 경제를 예측했다고 간주하지 않는다.

결과 자료: 실제 10회/맵은 `surprise_hour.py logs output --each 5 --first10 ../first10-4366/builds/share/first10-4378-candidate/results/rows.json`. `surprise_odds.py odds_logs first10_rows.json odds_output --pilot-summary output/summary.json`는 120셀 완전성과 모든 합법적 착수의 baseline hook suitability 일치를 요구한다. 같은 날짜의 여러 맵/시간대 셀은 독립 플레이 표본이 아니다. 기준 200판 산빛의 시간당 어획 또는 캐스트 수를 다른 맵에 옮긴 것은 계산 가정이며 해상 실제 포획 성공률을 보장하지 않는다. 기준 플레이의 희귀/비희귀 배정→동일 범주 결과카드 비율, 실제 부산물, 관측 지갑/어망 견적을 적용한 보정 모델은 별도 표시한다. 후보 체감과 싸움 시간·신선도·매각은 직접 검증하지 않는다. 희귀 배정 분모가 없으면 생존률을 임의 가정하지 않고 0–1 범위로 표시한다.

추가 산빛 야간 민감도: 동일 밤 151~160 셀에 `--odds-only --extra-odds`를 붙이면 기존 결과를 유지하면서 gate 0.7와 희귀 가중치 2·4배 및 AWAY 0.20 조합의 조건부 표를 더한다. 이는 밤 시간대만 검토하는 별도 민감도이며 적용 정책이 아니다.

공용 입력/실제 이동·투척·파이팅은 #375의 FirstTenMinutes.gd, FirstSpeciesDates.gd와 함께 FishingRunDriver.gd로 통합했다. 기존 진단 실행 명령과 출력 포맷은 유지. 채택된 산빛 gate ≥0.7 이후 기본 모델은 새 제품과 일치하며 legacy_gt1은 이전 >1.0을 동일 조건에서 재현하는 비교 전용 후보다.
