# 실제 낚시 기술 자료

2026-12-23 듀엣이 조사해 수합했다. 값은 출처가 말한 것과 듀엣이 단위를 바꾼 것("환산")이 섞여 있고, 근거가 약한 값은 "불확실"로 적혀 있다. 출처의 내용은 로컬에서 하나씩 다시 확인하지 않았다.

## 게임에 옮긴 것

| 자료 | 게임 | 파일 |
|---|---|---|
| 붕어는 찌가 올라 느려지거나 멈칫할 때 챔질 | 올림 입질은 0.45초 전에 채면 헛챔질 | `FloatBite.ENDS` |
| 잔챙이는 까불다 미끼만 따 간다 | 쪼는 입질의 34%는 미끼만 가져간다 | `FloatBite.ENDS` |
| 데드슬로는 바닥을 스치고, 빨리 감는 톱워터는 물을 튀긴다. 크랭크베이트는 너무 느려도 빨라도 얕게 뜬다 | 감는 속도가 유영 수심을 정하고, 빠르면 수면을 가른다. 한 가지 루어로 줄인 게임의 해석이다 | `Spinning.runs_at` |
| 워킹·포핑은 짧게 톡톡 | 수면 가까이서 대를 톡 치면 `pop` | `Spinning._see` |
| 데드슬로, 바닥 끌기 | 조금 감고 놓기를 되풀이하면 `crawl` | `Spinning._see` |
| 스윙 끝에서 입질이 가장 많다 | 줄이 팽팽하면 루어가 호를 그리고, 느려질 때 더 잘 문다 | `Spinning._tether` |
| 민물고기 20초 이상 유지 속도 1~2.5 m/s, 릴 회수 0.64~0.89 m/s | 걸린 물고기는 0.6~1.9 m/s, 감기는 약 1 m/s | `Angling._pace` |
| 목줄 1호 약 1.8 kg, 매듭에서 약해지고 몸부림에 끊어진다 | 목줄 강도의 30%까지만 대로 들어 올린다. 배율은 자료에 없어 정한 값이다 | `Angling.needs_net` |
| 지친 물고기도 마지막에 차고 나간다 | 발밑에서 쉬다가 차고, 그때 뜰채를 대면 놓친다 | `Angling._at_bank` |

아직 옮기지 않은 것: 루어 무게별 침강 속도, 수온에 따른 멈춤 길이, 잉어가 당기는 힘과 꼬리 주기 식.

## 1. 루어 운용

| 동작 | 조작 | 물속 움직임 | 수치 | 잘 무는 어종 | 출처 주소 |
|---|---|---|---|---|---|
| 무게별 가라앉기 (지그헤드·텍사스) | 착수 후 줄만 정리하고 기다림 | 무게가 클수록 빨리 바닥까지 떨어짐. 텅스텐은 납보다 15~20% 빠름, 합사는 나일론보다 15~20% 빠름 | 1/16oz 6~10초/ft(환산 약 0.03~0.05 m/s), 1/8oz 4~6초/ft(0.05~0.08), 1/4oz 2~4초/ft(0.08~0.15), 3/8oz 1~3초/ft(0.10~0.30), 1/2oz 0.5~2초/ft(0.15~0.61). 불확실(계산기 사이트의 대략값) | 배스·쏘가리·꺽지 | https://lure-tools-website.pages.dev/tools/lure-fall-rate-calculator/ |
| 폴링 중 입질 | 같은 무게라도 몸통이 큰 웜은 느리게 떨어짐 | 따뜻한 물은 빠른 폴링, 찬물은 느린 폴링이 잘 먹힘. 리프트앤폴은 바닥에 닿는 순간 입질이 잦음 | 수치 없음 | 배스·월아이 | https://www.outdoorcanada.ca/how-to-catch-more-fish-by-paying-attention-to-your-lures-rate-of-fall/ |
| 수면·중층·바닥 (감는 속도) | 일정 속도로 감기 | 크랭크베이트 최대 수심은 감는 속도보다 던진 거리·줄 굵기가 좌우. 너무 느리거나 빠르면 얕게 뜸 | 70ft 투척 대비 40ft는 약 25% 얕고 100ft는 약 15% 깊음. 8lb줄은 14lb보다 약 20% 깊음, 20lb는 약 10% 얕음. 대 끝을 물에 1ft 넣으면 약 1ft 깊어짐 | 배스 | https://www.bassmaster.com/tips/guide-precision-cranking , https://www.bassmaster.com/news/how-crankbait-running-depth-works |
| 톱워터 워킹(독워킹) | 대 끝을 수면 쪽으로 두고 12~18인치(30~45cm) 폭으로 리듬 있게 툭툭, 매번 늘어진 줄을 감음 | 좌우로 지그재그, 물을 튀김. 활성 높으면 빠르고 작게, 낮으면 느리고 크게 | 착수 후 파문이 가라앉을 때까지 3~6초 기다림(이때도 입질) | 배스(따뜻한 수온) | https://www.tacklewarehouse.com/bass-fishing/how-to/how-to-walk-a-topwater-for-bass-fishing.html |
| 톱워터 포핑 | 짧게 당겨 컵 입으로 물을 앞·옆으로 뱉게 함 / 빠르게 감기 / 거의 안 움직이고 떨기 | 팝 후 멈춤. 빠르게 감으면 도망치는 베이트 물결 | 멈춤 시간 수치 없음(불확실). 떨기 때는 살짝 쪼거나 루어가 사라짐 | 배스 | https://www.outdoorlife.com/fishing/how-to-fish-topwater-popper.md |
| 프로그(수초 위) | 짧고 빠른 홉 + 긴 멈춤, 수초 끝에서 멈춤 | 멈춘 뒤 첫 트위치에 무는 경우가 많고 착수 즉시 물기도 함 | 문 뒤 1~2초 기다렸다 챔질. 헛치면 더 오래 기다림 | 가물치·배스 | https://sportfishin.asia/snakehead-fishing/how-to-fish-artificial-frogs-toads-and-soft-baits/ |
| 스톱앤고·트위칭 | 짧고 빠른 대 끝 움직임 몇 번 + 멈춤 | 짧게 튀는 다트. 멈춤 동안 물고기가 따라붙어 무는 비율이 높음 | 멈춤 초 수치 없음(불확실) | 배스·송어 | https://1source.basspro.com/news-tips/fishing-information/5071/4-basic-lure-retrieves-and-when-use-them |
| 저킹(서스펜딩 미노우) | 대를 9시→6시 방향으로 길게 쓸고, 돌아오며 줄 감기 | 쓸 때마다 살짝 잠기거나 옆으로 튐, 멈추면 그 자리에 뜸 | 여름 멈춤 1~2초, 찬물 최대 약 30초(29초 멈춤에 입질 사례). 국내 배스: 바닥 긁은 뒤 4~5초 멈춤, 수온 낮을수록 길게 | 배스(초봄·찬물) | https://www.wired2fish.com/bass-fishing/suspended-bass-key-role-of-the-stall , https://www.seoul.co.kr/news/2007/03/15/20070315309001 |
| 데드슬로(스피너베이트 바닥 긁기) | 블레이드가 겨우 돌 정도로 아주 천천히 | 바닥을 스치며 블레이드 회전. 폴링 중에도 블레이드 돎 | 리듬이 깨지는 순간이 입질. 3/8oz 이하. 속도 수치 불확실 | 배스 | https://www.seoul.co.kr/news/2007/05/24/20070524021002 |
| 바닥 끌기(캐롤라이나) | 줄을 팽팽히 한 뒤 대를 옆으로 천천히 쓸어 끌기, 걸리면 대를 들어 톡 튕김 | 봉돌이 바닥을 긁고 흙을 일으키며 웜이 뒤따라 흔들림 | 봉돌 1/2~3/4oz, 걸림 탈출 "10번 중 9번" | 배스 | https://www.wired2fish.com/fishing-rigs/the-carolina-rig-how-to-rig-and-fish |
| 리프트앤폴 | 대 끝을 12~16인치(30~40cm) 들어 자유낙하, 몇 초 멈춤, 4번 반복 후 30~60초 정지 | 바닥 위 1~3ft(0.3~0.9m)에서 오르내림 | 바닥 튕기기: 3~6인치 들고 멈춤, 바닥 4~8번 찍기. 바닥을 떠나는 순간 입질 | 월아이·배스·쏘가리 | https://www.in-fisherman.com/editorial/swimming-strokes-for-walleye-folks/153338 |
| 작은 리프트앤폴(꺽지) | 바위·돌틈 근처에 오래 머물게 작게 반복 | 돌틈 앞에서 짧게 오르내림 | 1/32oz 지그헤드 + 1~2인치 웜 | 꺽지 | https://www.seoul.co.kr/news/2007/07/26/20070726021002 |

## 2. 어종별 반응

| 동작 | 조작 | 물속 움직임 | 수치 | 잘 무는 어종 | 출처 주소 |
|---|---|---|---|---|---|
| 배스: 멈춤형 하드베이트 | 저킹·스톱앤고 후 정지 | 2~4m 중층에 뜬 미노우 | 입질은 동작보다 정지 순간. 수심 2~4m, 정지 4~5초 | 배스(초봄) | https://www.seoul.co.kr/news/2007/03/15/20070315309001 |
| 배스: 스피너베이트·톱워터 | 아침에 스피너베이트, 잔잔한 날 톱워터 | 수면~중층 | 시간대: 해 뜬 뒤 아침 | 배스 | https://www.seoul.co.kr/news/2007/05/24/20070524021002 |
| 쏘가리: 여울 매복 | 미노우(강), 지그헤드+그럽(호수) | 바위 그늘에서 튀어나와 삼키고 제자리로 | 야행성(밤에 사냥). 산란 수온 약 20℃, 산란 3~7월, 금어기 보통 5/1부터 약 한 달. 18cm 미만 방류 | 쏘가리 | https://v.daum.net/v/pOBzDxsd2l |
| 꺽지: 돌틈 | 가벼운 스피너, 작은 리프트앤폴 | 돌틈 앞에 오래 머무는 루어만 쫓음 | 이른 아침 활성 좋음. 15~20cm. 한번 물면 잘 안 놓아 랜딩 "십중팔구" | 꺽지 | https://www.seoul.co.kr/news/2007/07/26/20070726021002 |
| 강준치 | 서식·먹이만 확인됨 | 중층~바닥 근처 3~20m | 보통 47~50cm, 최대 102~125cm, 최대 9kg. 먹이: 곤충·갑각류·작은 물고기. 산란 5~7월. 수면 보일링·빠른 감기는 불확실(출처 못 찾음) | 강준치 | https://encykorea.aks.ac.kr/Article/E0001395 , https://fishbase.org/summary/4635 |
| 가물치: 수초 매복 | 프로그·스윔지그·플루크, 놓치면 다른 모양으로 같은 자리 재투척 | 얕고 흐름 없는 수초 가장자리 | 낮에 먹이활동(00:30~07:30 위에 새 먹이 없음). 흐린 날·저조도 톱워터. 챔질 전 몇 초, 수면 기포가 터진 뒤 위로 챔질 | 가물치 | https://www.usgs.gov/publications/diel-feeding-and-movement-activity-northern-snakehead-channa-argus , https://www.outdoorlife.com/fishing/snakehead-fishing-tips.md |
| 송어/산천어: 스피너 | 상류·비스듬히 던져 흘리다 일정하게 감기 | 흐름 타고 내려오다 상류로 감길 때 바위 근처에서 입질 | "빠를수록 좋다". 큰 송어는 몇 ft 이상 안 움직임. 블레이드 1/32~1/4oz | 송어 | https://1source.basspro.com/news-tips/trout/5314/inline-spinner-trout-fishing-tactics |
| 송어/산천어: 싱킹 미노우 | 수심 절반 아래를 통과, 손목으로 트위칭 | 깊은 소는 헤비싱킹, 얕은 곳은 슬로싱킹 | 침강 초 수치 없음(불확실) | 산천어·곤들매기 | https://fish.shimano.com/ja-JP/content/special_contents/buenavista_combo/Aim_at_deep_water_with_sinking_minnows/index.html |
| 피라미: 견지·플라이 | 하류 비스듬히 던져 부채꼴로 흘림, 같은 줄 반복하면 안 먹힘 | 얕은 여울 30~40cm, 수면에서 먹는 개체 | 무리 생활, 돌바닥 선호. 대회 기록 1시간 200마리 | 피라미 | https://www.honda.co.jp/fishing/picture-book/oikawa/trap01/index.html , https://www.daiwa.com/jp/column/fish_field_guide/river_lake/058 |
| 농어 | 어두울 때 수면 미노우 천천히, 밝을 때 가라앉혀 카운트다운 | 어두울 때 1.5m~수면 바로 아래, 밝을 때 3m 아래 | 35cm 미만 세이고, 35~60cm 훗코, 60cm 이상 스즈키. 스윙 끝에서 루어가 위로 떠오를 때 입질 | 농어 | https://tokyoflyfishing.com/fish/lateolabracidae-seabass/japanese-sea-perch-suzuki/ |

## 3. 강에서 줄 (U자 스윙, 멘딩)

| 동작 | 조작 | 물속 움직임 | 수치 | 잘 무는 어종 | 출처 주소 |
|---|---|---|---|---|---|
| 스윙 | 하류 비스듬히 던지고 줄이 팽팽해지면 대 끝을 루어 쪽으로 따라감(릴은 안 감음) | 줄이 하류로 배를 만들며 루어가 옆으로 호를 그려 바로 아래까지 옴 | 90도로 던질수록 빠른 물에 줄이 많이 걸려 스윙 빨라짐 | 송어·농어 | https://midcurrent.com/techniques/ask-midcurrent-how-do-you-control-the-speed-of-the-swing/ |
| 상류 멘딩 | 줄을 상류로 뒤집어 놓음 | 장력이 줄어 루어가 느려지고 가라앉음 | 던진 직후에 해야 효과 큼 | 찬물 바닥 어종 | 같은 주소 |
| 하류 멘딩·대 끝 낮추기 | 줄을 하류로 놓거나 대 끝을 하류 강가 쪽으로 | 배가 커져 스윙이 빨라지고 루어가 떠오름 | 빠른 스윙=얕음, 느린 스윙=깊음 | 활성 높은 어종 | 같은 주소 |
| 스윙 끝(행다운) | 루어가 바로 아래로 와 줄이 일직선이 될 때 몇 초 세워 둠, 몇 ft 당겨 보기 | 루어가 흐름에 떠서 위로 올라감 | 입질은 스윙이 끝나 줄이 펴질 때 가장 많음. 행다운에서 몇 초 흔들기 | 송어·연어류 | https://howtoflyfish.orvis.com/video-lessons/the-basics-of-fly-fishing/308-quartering-downstream , https://www.ginkandgasoline.com/fly-fishing/fly-fishing-swinging-streamers-for-trout-in-deep-water/ |
| 줄이 물에 들어가는 곳 | 눈으로 줄이 수면에 닿는 지점 확인 | 미세한 입질은 찌·대 끝에 안 나오고 줄이 물에 들어가는 지점만 움직임 | 수치 없음 | 잉어(바닥) | https://kordatackle.com/knowledge/the-complete-guide-to-bite-indication-for-carp-fishing |

## 4. 찌낚시 챔질

| 동작 | 조작 | 물속 움직임 | 수치 | 잘 무는 어종 | 출처 주소 |
|---|---|---|---|---|---|
| 붕어 예신 | 기다림 | 찌가 깜빡 솟거나 움찔, 살짝 내려감, 옆으로 끌림 | 예신 뒤 올리다 내려가면 바로 걷지 말고 한 번 더 기다리면 다시 오는 경우 많음 | 붕어 | https://m.fishingseasons.co.kr/news_Detail.asp?b_no=4745 |
| 붕어 본신 챔질 | 찌가 오르다 느려지는 순간, 정점, 또는 멈칫 후 2차 상승에 챔질 | 찌가 천천히 솟아 정점 | 무거운 찌맞춤: 1~2마디에서 챔질. 가벼운 찌맞춤: 2차 상승. 얕은 1m 이하: 2~3마디 올린 뒤 멈칫할 때. 원줄 5호 이상 상승 중, 3호 이하 정점 | 붕어 | https://m.fishingseasons.co.kr/news_Detail.asp?b_no=1698 |
| 대물 꿈뻑 입질 | 멈춘 뒤 미세하게 흔들리면 챔질, 탈탈거리면 참기 | 1~2마디 올랐다 멈춤 | 대물은 느리고 체공 김 | 큰 붕어 | 같은 주소 |
| 잔챙이·잡어 | 빠르고 강하게 채서 확인 | 단번에 솟구치거나 순식간에 끌려들어감, 예신 반복, 찌가 넘어짐 | 같은 바늘로 헛챔질 3번 이상이면 붕어 아님 | 잔챙이·징거미·참게 | https://m.fishingseasons.co.kr/news_Detail.asp?b_no=4745 |
| 잉어 | 찌가 빨려 들어갈 때 챔질 | 찌올림 약하고 슬그머니 빨려 들어감 | 수치 없음 | 잉어 | https://m.fishingseasons.co.kr/news_Detail.asp?b_no=1698 |
| 메기 | 열린 베일이나 프리스풀로 기다림 | 찌가 까딱거리다 확 끌려 들어감 | 기다리는 초 수치 없음(불확실) | 메기 | https://www.in-fisherman.com/editorial/bobber-fishing-catfish/154066 |
| 헛챔질 원인 | - | 무거운 찌맞춤·긴 목줄 이물감으로 뱉음, 잡어, 떡밥 부수기 오인 | 바늘 7→5호, 지렁이 바늘 밖 1cm 이내로 줄이면 개선 | 붕어 | https://m.fishingseasons.co.kr/news_Detail.asp?b_no=1698 |
| 입질까지·삼킴 시간 | - | 블루길·펌킨시드가 찌 미끼를 문 뒤 | 반응 대부분 15초 이내, 깊게 삼킨 최단 3.2초, 18초 물고 있어도 얕게 걸린 사례. 바닥낚시 평균 대기 시간은 불확실 | 블루길류 | https://www.fecpl.ca/wp-content/uploads/2016/05/Gutowsky-et-al.-2016-.pdf |

## 5. 랜딩

| 동작 | 조작 | 물속 움직임 | 수치 | 잘 무는 어종 | 출처 주소 |
|---|---|---|---|---|---|
| 목줄 호수와 강도 | - | - | 나일론·카본 1호≈4lb(1.8kg), 1.5호 6lb(2.7kg), 2호 8lb(3.6kg), 3호 12lb(5.4kg), 4호 16lb(7.3kg), 5호 20lb(9.1kg). PE 1호≈20lb | 전 어종 | https://tsurihack.com/2746 |
| 매듭 강도 | - | - | 10lb 나일론, 직선 대비 클린치 26%, 개량 클린치 36%, 유니 68%, 팔로마 82%, 더블 클린치 84~88%, 최대 96% | 전 어종 | https://www.honda.co.jp/fishing/labo/vol02/ |
| 들어뽕 | 드랙 적당히, 끌어올리듯 들기 | 공중에서 몸부림치면 바늘 빠짐·끊김 위험 커짐 | 에스테르 0.3호로 높이 4m에서 450g "아슬아슬", 0.25호로 30cm 감성돔 "아슬아슬", PE 0.3호는 발판 2m 이내 가능. 무게 대비 안전 배율은 불확실 | 볼락·감성돔 | https://www.excite.co.jp/news/article/Tsurinews_tsurinews237879/ |
| 뜰채 쓰는 기준 | 수평으로 휘둘러 올리지 말고 테를 두 손으로 잡아 수직으로 | - | 약 20파운드(9kg) 이상은 수평으로 들면 위험 | 큰 물고기 | https://www.outdoorlife.com/fishing/how-to-net-trophy-fish.md |
| 뜰채 순서 | 뜰채를 미리 물에 담가 두고, 대로 머리를 끌어 유도, 머리부터 넣기, 뒤에서 쫓아 뜨지 않기 | 뒤에서 오는 뜰채를 느끼면 도망침. 강에서는 하류로 흘려 넣음 | 뜰채 32x44인치 예시 | 전 어종 | https://www.lake-link.com/articles/netem-when-you-can/289/ , https://www.flyfisherman.com/editorial/10-tips-fighting-trout/505304 |
| 발밑 재돌진 | 달리면 대를 낮추고 드랙에 맡김, 멈추면 대를 세움 | 지친 물고기도 마지막에 갑자기 차고 나감 | 송어는 대부분 처음 또는 마지막 10초에 놓침. 대 각도 약 45도. 보통 1분 안, 큰 송어도 5분 이하 | 송어 | https://www.flyfisherman.com/editorial/10-tips-fighting-trout/505304 |
| 가물치 랜딩 | 립그립 필수, 깊은 뜰채 | 얕은 뜰채에서 튀어나감, 느슨하면 바늘 빠짐 | 합사 최소 30lb | 가물치 | https://www.outdoorlife.com/fishing/quick-strike-podcast-common-snakehead-mistakes/ |

## 6. 걸린 물고기 속도와 릴 회수

| 동작 | 조작 | 물속 움직임 | 수치 | 잘 무는 어종 | 출처 주소 |
|---|---|---|---|---|---|
| 지속·순간 구분 | - | 지속 / 중간 / 순간 | 지속 200분 이상, 중간 20초~200분, 순간 20~30초 이내. 순간 ≈ 지속의 약 10배 | 전 어종 | https://pmc.ncbi.nlm.nih.gov/articles/PMC7609642 , https://fishbase.se/manual/FishBaseThe_SWIMMING_and_SPEED_Tables.htm |
| 크기별 최고 속도 | - | 작을수록 체장/초가 큼 | 10cm 최대 약 25 체장/초, 1m 약 4 체장/초 | 전 어종 | https://www.nature.com/articles/255725a0 |
| 송어 질주 | - | 빠른 물살을 거슬러 질주 | 브룩·브라운 송어 25 체장/초 이상 | 송어 | https://www.usgs.gov/publications/breaking-speed-limit-comparative-sprinting-performance-brook-trout-salvelinus |
| 민물고기 순간 속도 | - | 20초 이상 버티는 최고 속도 | 바벨 1.5~2.5 m/s, 그레일링 1.0~2.0, 브림 1.0~1.5, 뱀장어 1.0~1.5. 예: 15cm 1.31 m/s = 8.7 체장/초 | 잉어과·연어과 | https://assets.publishing.service.gov.uk/media/5a7c35eae5274a1f5cc76886/scho0404bipv-e-e.pdf |
| 잉어 당기는 힘·꼬리 주기 | - | 꼬리 칠 때마다 당김이 주기적으로 옴 | F=3.23W+105 g, T=0.000385W+0.193초(W=체중 g). 환산: 500g → 약 1.7kg·0.39초, 1kg → 약 3.3kg·0.58초. 지치면 당김이 지수로 감소 | 잉어 | https://koreascience.kr/article/JAKO198222105691838.page?lang=ko |
| 스피닝 릴 한 바퀴 | - | - | 시마노 뱅포드 1000: 5.5:1, 64cm / 2500HG·C3000HG: 6.0:1, 89cm / 4000: 6.2:1, 101cm. 스풀이 덜 차면 덜 감김 | - | https://bcf.com.au/p/shimano-vanford-2500-hg-spinning-reel/600811.html , https://www.bassmaster.com/news/how-crankbait-running-depth-works |
| 실제 감는 속도 | - | - | 초당 1바퀴 가정 시 0.64~0.89 m/s(환산). 사람이 초당 몇 바퀴 감는지는 불확실 | - | 위 두 주소에서 환산 |

## 게임에 먼저 반영할 것 5개

1. 무게별 침강 속도(1/16oz 0.03~0.05 m/s ~ 1/2oz 0.15~0.6 m/s)와 폴링·바닥 착지 순간 입질 보너스.
2. 멈춤 길이를 수온에 묶기: 따뜻하면 1~2초, 찬물이면 4~5초에서 최대 30초.
3. 붕어 찌 입질 단계: 예신 → 본신 → 정점·2차 상승이 챔질 구간. 잔챙이는 과장되게 솟구치고, 같은 바늘 헛챔질 3번이면 잡어.
4. 싸움 모델: 순간 질주 20~30초 이내, 순간 ≈ 지속 x10, 작은 고기일수록 체장/초 높음, 잉어 F=3.23W+105 g, T=0.000385W+0.193초.
5. 랜딩: 목줄 강도(1호≈1.8kg) x 매듭 효율(26~96%)로 들어뽕 한계, 큰 고기는 뜰채를 머리부터, 처음·마지막 10초 바늘 빠짐 위험을 높게.
