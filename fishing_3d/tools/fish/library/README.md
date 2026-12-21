# 맵별 어종 보관함

맵이 아직 없어 게임 목록(`catalog.json`)에 넣지 않은 검수 통과 후보다. 폴더마다 `.gdignore`가 있어 Godot가 가져오지 않는다. 맵을 만들 때 `row.json`을 목록 맨 끝에 붙이고 네 런타임 파일을 `catch/models/`로 옮긴 뒤 FISH_GUIDE 4장 시험을 돌린다.

- 그림: 모두 생성 이미지(2026-12-18). 프롬프트 전문은 각 `measurements.json`의 `sources[0].use`.
- 해외 장소 종은 해당 장소 id를 서식지로 쓴다. 아마존 네그루강 종만 `region_key`가 `tropical`이다. 피라루쿠의 보호 안내는 CITES Species+에서 확인했다.
- 보호 안내: [야생생물법 시행규칙 별표 1](https://www.law.go.kr/법령별표서식/(야생생물보호및관리에관한법률시행규칙,별표1)) 2026-12-10 시행본으로 확인. 보호종도 게임 안에서 낚고 수족관에 둘 수 있다.
- 체중 계수는 대부분 FishBase 길이-체중식(일부 근연종 추정)이다.

## 계곡·하천 `valley_stream` (35종)

14종(버들개, 대륙종개, 돌고기, 둑중개, 어름치, 금강모치, 꺽지, 미유기, 참갈겨니, 버들치, 새코미꾸리, 산천어, 퉁가리, 열목어)을 물안개 계곡에 카탈로그 74~87번으로 등록했다. 런타임 파일 네 개는 `catch/models/`로 옮겼고 이 폴더에는 `row.json`·`qa.json`·`measurements.json`만 남는다. 꺽지·산천어·열목어는 게임 안 `baits`에 `lure`를 더했다. 이어서 12종(배가사리, 참종개, 돌마자, 동사리, 얼룩동사리, 긴몰개, 자가사리, 꾸구리, 밀어, 갈겨니, 수수미꾸리, 왜매치)을 솔개 강굽이에 카탈로그 88~99번으로 등록했다(얼룩동사리에 `lure`). 남은 보호종 9종은 카탈로그 132~140번으로 등록했다: 돌상어·가는돌고기·새미·연준모치는 물안개 계곡, 부안종개·꺽저기·꼬치동자개·묵납자루·감돌고기는 솔개 강굽이(모두 확률 1, 꺽저기에 `lure`). 이제 계곡 35종이 모두 게임에 있다.

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 배가사리 | `baegasari` | 10 |  |
| 버들개 | `beodeulgae` | 12 |  |
| 부안종개 | `buanjonggae` | 6 | 멸종위기 야생생물 Ⅱ급 |
| 참종개 | `chamjonggae` | 7 |  |
| 대륙종개 | `daeryukjonggae` | 9 |  |
| 돌고기 | `dolgogi` | 10 |  |
| 돌마자 | `dolmaja` | 8 |  |
| 돌상어 | `dolsangeo` | 11 | 멸종위기 야생생물 Ⅱ급 |
| 동사리 | `dongsari` | 13 |  |
| 둑중개 | `dukjunggae` | 7 | 멸종위기 야생생물 Ⅱ급 |
| 얼룩동사리 | `eolrukdongsari` | 12 |  |
| 어름치 | `eoreumchi` | 22 | 천연기념물 · 멸종위기 야생생물 Ⅱ급 |
| 가는돌고기 | `ganeundolgogi` | 9 | 멸종위기 야생생물 Ⅱ급 |
| 금강모치 | `geumgangmochi` | 7 |  |
| 긴몰개 | `ginmolgae` | 8 |  |
| 자가사리 | `jagasari` | 11 |  |
| 꺽저기 | `kkeokjeogi` | 10 | 멸종위기 야생생물 Ⅱ급 |
| 꺽지 | `kkeokji` | 11 |  |
| 꼬치동자개 | `kkochi_dongjagae` | 7 | 천연기념물 · 멸종위기 야생생물 Ⅰ급 |
| 꾸구리 | `kkuguri` | 9 | 멸종위기 야생생물 Ⅱ급 |
| 밀어 | `milleo` | 6 |  |
| 미유기 | `miyugi` | 18 |  |
| 묵납자루 | `muknapjaru` | 7 | 멸종위기 야생생물 Ⅱ급 |
| 참갈겨니 | `nipponocypris_koreanus` | 14 |  |
| 갈겨니 | `nipponocypris_temminckii` | 14 |  |
| 감돌고기 | `pseudopungtungia_nigra` | 9 | 멸종위기 야생생물 Ⅰ급 |
| 버들치 | `rhynchocypris_oxycephala` | 10 |  |
| 새코미꾸리 | `saekomi` | 10 |  |
| 새미 | `saemi` | 10 | 멸종위기 야생생물 Ⅱ급 |
| 산천어 | `sancheoneo` | 22 |  |
| 수수미꾸리 | `susumikkuri` | 10 |  |
| 퉁가리 | `tunggari` | 10 |  |
| 왜매치 | `waemaechi` | 8 |  |
| 열목어 | `yeolmogeo` | 26 | 멸종위기 야생생물 Ⅱ급 |
| 연준모치 | `yeonjunmochi` | 7 | 멸종위기 야생생물 Ⅱ급 |

## 바다(방파제·갯바위) `harbor_breakwater` (35종)

남은 19종(벤자리, 범돔, 보리멸, 붉바리, 참돔, 독가시치, 돌돔, 개볼락, 강담돔, 혹돔, 자바리, 자리돔, 말쥐치, 미역치, 능성어, 놀래기, 삼세기, 성대, 쏨뱅이)은 제주 검은여 갯바위(`jeju_rocks`)에 카탈로그 141~159번으로 등록했다. 이로써 계곡·바다 보관함은 모두 게임에 있다(후지산 호숫가 `fuji_lake` 9종은 닷츠 #92와 겹쳐 아직 보관함에만 있다).

16종(벵에돔, 복섬, 볼락, 붕장어, 도루묵, 감성돔, 고등어, 학공치, 임연수어, 전갱이, 조피볼락, 쥐치, 쥐노래미, 망상어, 노래미, 용치놀래기)을 솔바람항 방파제에 카탈로그 58~73번으로 등록했다. 런타임 파일 네 개는 `catch/models/`로 옮겼고 이 폴더에는 `row.json`·`qa.json`·`measurements.json`만 남는다. 조피볼락·볼락·고등어·전갱이·임연수어는 게임 안 `baits`에 `lure`를 더했다. 나머지 19종은 뒤에 제주 검은여 갯바위에 등록했다(위 참고).

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 벵에돔 | `bengedom` | 25 |  |
| 벤자리 | `benjari` | 24 |  |
| 범돔 | `beomdom` | 12 |  |
| 복섬 | `bokseom` | 12 |  |
| 볼락 | `bollak` | 20 |  |
| 보리멸 | `borimyeol` | 18 |  |
| 붉바리 | `bulkbari` | 28 |  |
| 붕장어 | `bungjangeo` | 45 |  |
| 참돔 | `chamdom` | 32 |  |
| 독가시치 | `dokgasichi` | 22 |  |
| 돌돔 | `doldom` | 26 |  |
| 도루묵 | `dorumuk` | 16 |  |
| 개볼락 | `gaebollak` | 20 |  |
| 감성돔 | `gamseongdom` | 28 |  |
| 강담돔 | `gangdamdom` | 32 |  |
| 고등어 | `godeungeo` | 30 |  |
| 학공치 | `hakgongchi` | 25 |  |
| 혹돔 | `hokdom` | 35 |  |
| 임연수어 | `imyeonsueo` | 35 |  |
| 자바리 | `jabari` | 50 |  |
| 자리돔 | `jaridom` | 10 |  |
| 전갱이 | `jeongaengi` | 25 |  |
| 조피볼락 | `jopibollak` | 28 |  |
| 쥐치 | `jwichi` | 16 |  |
| 쥐노래미 | `jwinoraemi` | 30 |  |
| 말쥐치 | `maljwichi` | 20 |  |
| 망상어 | `mangsangeo` | 17 |  |
| 미역치 | `miyeokchi` | 7 |  |
| 능성어 | `neungseongeo` | 42 |  |
| 놀래기 | `nollaegi` | 12 |  |
| 노래미 | `noraemi` | 20 |  |
| 삼세기 | `samsegi` | 22 |  |
| 성대 | `seongdae` | 22 |  |
| 쏨뱅이 | `sseombaengi` | 18 |  |
| 용치놀래기 | `yongchinollaegi` | 18 |  |

## 기수역·갯벌 `estuary_flat` (16종, 등록됨)

노을 갯골(`tidal_flat`)에 카탈로그 100~115번으로 등록했다. 런타임 파일 네 개는 `catch/models/`로 옮겼고 이 폴더에는 `row.json`·`qa.json`·`measurements.json`만 남는다.

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 뱀장어 | `baemjangeo` | 60 |  |
| 밴댕이 | `baendaengi` | 12 |  |
| 은어 | `euneo` | 15 |  |
| 가숭어 | `gasungeo` | 40 |  |
| 황복 | `hwangbok` | 25 |  |
| 황어 | `hwangeo` | 25 |  |
| 전어 | `jeoneo` | 15 |  |
| 짱뚱어 | `jjangttungeo` | 12 |  |
| 큰가시고기 | `keungasigogi` | 6 |  |
| 꾹저구 | `kkukjeogu` | 8 |  |
| 말뚝망둥어 | `malttukmangdungeo` | 7 |  |
| 문절망둑 | `munjeolmangduk` | 15 |  |
| 날망둑 | `nalmangduk` | 5 |  |
| 풀망둑 | `pulmangduk` | 25 |  |
| 숭어 | `sungeo` | 45 |  |
| 웅어 | `ungeo` | 20 |  |

## 먼바다(선상) `open_sea` (16종, 등록됨)

푸른여 먼바다(`open_sea`)에 카탈로그 116~131번으로 등록했다. 런타임 파일 네 개는 `catch/models/`로 옮겼고 이 폴더에는 `row.json`·`qa.json`·`measurements.json`만 남는다. 회유성 9종(방어·부시리·잿방어·참다랑어·가다랑어·만새기·돛새치·삼치·갈치)은 게임 안 `baits`에 `lure`를 더했다.

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 방어 | `bangeo` | 70 |  |
| 불볼락 | `bulbollak` | 18 |  |
| 부시리 | `busiri` | 80 |  |
| 참다랑어 | `chamdarangeo` | 150 |  |
| 참조기 | `chamjogi` | 18 |  |
| 대구 | `daegu` | 50 |  |
| 돛새치 | `dotsaechi` | 200 |  |
| 가다랑어 | `gadarangeo` | 55 |  |
| 갈치 | `galchi` | 70 |  |
| 잿방어 | `jaetbangeo` | 80 |  |
| 만새기 | `mansaegi` | 80 |  |
| 민어 | `mineo` | 45 |  |
| 명태 | `myeongtae` | 40 |  |
| 눈볼대 | `nunbolde` | 25 |  |
| 옥돔 | `okdom` | 25 |  |
| 삼치 | `samchi` | 70 |  |

## 아마존 네그루강(아마존 흑수 강) `amazon_blackwater` (12종, 등록됨)

카탈로그 34~45번으로 등록했다. 런타임 파일 네 개는 `catch/models/`로 옮겼고, 이 폴더에는 `row.json`·`qa.json`·`measurements.json`만 남는다. 게임 안의 `baits`는 육식종 6종에 `lure`를 더한 값이라 여기 `row.json`과 다르다. 레드피라냐의 `qa.json`은 재압축 전 크기(1,070,774바이트)를 적고 있지만 옮긴 네 파일의 합은 980,868바이트로 1MB 목표 안이다.

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 아이마라 | `aimara` | 60 |  |
| 블랙피라냐 | `black_piranha` | 25 |  |
| 자라키 | `jaraqui` | 24 |  |
| 오스카 | `oscar` | 24 |  |
| 파야라 | `payara` | 60 |  |
| 피코크배스 | `peacock_bass` | 45 |  |
| 피라루쿠 | `pirarucu` | 180 | CITES 부속서 Ⅱ (국제거래 규제) |
| 레드피라냐 | `red_piranha` | 20 |  |
| 레드테일캣피시 | `redtail_catfish` | 60 |  |
| 실버아로와나 | `silver_arowana` | 60 |  |
| 탐바키 | `tambaqui` | 60 |  |
| 타이거쇼벨노즈 | `tiger_shovelnose` | 60 |  |

## 낙우송 호수(미국 남부 늪지) `cypress_bayou` (12종, 등록됨)

카탈로그 46~57번으로 등록했다. 런타임 파일 네 개는 `catch/models/`로 옮겼고, 이 폴더에는 `row.json`·`qa.json`·`measurements.json`만 남는다. 게임 안의 `baits`는 육식종 7종(가아 두 종, 보우핀, 체인피커럴, 워마우스, 크래피 두 종)에 `lure`를 더한 값이라 여기 `row.json`과 다르다. 12종 모두 네 파일 합이 1MB 목표 안이다.

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 앨리게이터가아 | `alligator_gar` | 120 |  |
| 블랙크래피 | `black_crappie` | 27 |  |
| 블루메기 | `blue_catfish` | 55 |  |
| 보우핀 | `bowfin` | 50 |  |
| 체인피커럴 | `chain_pickerel` | 40 |  |
| 채널메기 | `channel_catfish` | 45 |  |
| 플랫헤드메기 | `flathead_catfish` | 50 |  |
| 민물드럼 | `freshwater_drum` | 45 |  |
| 레드이어선피시 | `redear_sunfish` | 19 |  |
| 점박이가아 | `spotted_gar` | 50 |  |
| 워마우스 | `warmouth` | 15 |  |
| 화이트크래피 | `white_crappie` | 25 |  |

## 후지산 호숫가(일본) `fuji_lake` (9종)

| 이름 | 모델 | 기준 cm | 보호 안내 |
|---|---|---:|---|
| 아마고 | `amago` | 20 |  |
| 브라운송어 | `brown_trout` | 35 |  |
| 떡붕어 | `ddeokbungeo` | 25 |  |
| 돈코 | `donko` | 13 |  |
| 곤들매기 | `gondeulmaegi` | 25 |  |
| 혼모로코 | `honmoroko` | 10 |  |
| 코카니 | `kokanee` | 25 |  |
| 니고이 | `nigoi` | 30 |  |
| 스몰마우스배스 | `smallmouth_bass` | 28 |  |

## 알려진 작은 문제

- 일부 종은 배 아래 시점에서 가슴·배지느러미 뿌리 그늘이나 지운 자국이 조금 보인다(방어, 부시리, 잿방어, 용치놀래기, 혹돔, 자리돔, 성대). 옆과 위 시점에는 없다.
- 학공치 뒷지느러미 가장자리가 조금 구겨져 보인다. 웅어의 실 모양 가슴지느러미 연조는 몸 무늬로 남았다. 도루묵 지느러미는 원화처럼 흰 반투명이다. 미유기는 꼬리 직전에서 옆구리 색이 급하게 끝난다.
- 블랙피라냐와 탐바키는 둘 다 어두운 고체고형이라 멀리서 비슷하다(붉은 눈과 머리 모양으로 구분).
- 광어·가자미·가오리처럼 좌우가 다른 종은 현재 빌더(좌우 대칭 몸통)로 만들 수 없어 제외했다.
