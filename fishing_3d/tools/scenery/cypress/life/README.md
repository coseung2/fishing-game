# 낙우송 호수: 한여름 저녁 소리와 생물

목표는 텍사스·루이지애나 캐도 호수의 **조용한 수로, 잔교, 젖은 둑**이다. 녹음을 캐도에서 했다고 주장하지 않는다. 먼 물 위 잔물결과 말뚝 근처 물이 서로 다른 간격으로 들리고, 늪 안쪽의 여치와 동쪽/서쪽 물가 황소개구리가 공간을 나눈다. 대백로 소리는 계속 깔린 트랙이 아니다. 낮이나 저녁에 실제 비행하는 세 마리 가운데 하나가 있는 자리에서만 가끔 들리고, 밤이나 비에는 멎는다. 상단의 풍경 소리 표시는 그 시간대에 들을 **수 있는** 소리이지 재생 중이라는 뜻이 아니다.

## 출처, 권리, 변환

CC0 및 공공 영역 자료는 출처를 남기되 허가받지 않은 표본은 쓰지 않았다. 백로만 CC BY 4.0. 원본 주소/크기/SHA-256은 [bake_audio.py](bake_audio.py)의 `SOURCES`, 런타임 파일의 전체 해시는 [SHA256SUMS](SHA256SUMS)에 있다. 6개 파일 중 2개는 Freesound가 공개 제공하는 HQ MP3 미리듣기 바이트를 이용한다. 현장/생물별로 원음의 지역·계절 한계도 기록한다.

| 런타임 파일 | 녹음·라이선스 | 실제 출처와 편집 |
|---|---|---|
| `katydids.ogg` | JPBILLINGSLEYJR, [Katydid1.mp3, Freesound 475261](https://freesound.org/people/JPBILLINGSLEYJR/sounds/475261/), [CC0](https://creativecommons.org/publicdomain/zero/1.0/) | 미국 앨라배마 Gallant, 밤 여치류. 2019-06-24는 **게시일**이다. 종·채집일을 확정하지 않는다. 저역 제거, 32.2초 루프. |
| `open_water.ogg`, `piles.ogg` | TRP, [Gentle lapping lake water waves cottage 24 96 180721, Freesound 573163](https://freesound.org/people/TRP/sounds/573163/), [CC0](https://creativecommons.org/publicdomain/zero/1.0/) | 캐나다 온타리오주의 작은 호수 물결. 서로 겹치지 않는 두 구간을 편집했다. 말뚝 소리 레이어는 잔교 밑에 놓는 **물소리**이며 목재 타격을 녹음한 소리는 아니다. |
| `bullfrog_1.ogg`, `bullfrog_2.ogg` | [U.S. Geological Survey, Forest and Rangeland Ecosystem Science Center, American Bullfrogs](https://www.usgs.gov/media/videos/american-bullfrogs-lithobates-catebeianus), **Public Domain**, USGS 2022 | 원본 8초 MP4의 **오디오만** 사용. 단일 울음/연속 울음 두 구간, 원래 음색 유지. USGS에 채집 지점은 명시돼 있지 않다. |
| `egret_pass.ogg` | Stanislas Wroza, [XC779171](https://xeno-canto.org/779171), [Commons 원본/라이선스](https://commons.wikimedia.org/wiki/File:Great_Egret_(Ardea_alba_alba)_call.ogg), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 2023-02-04 프랑스 Somme의 비행하는 대백로(*Ardea alba alba*). 같은 종의 유럽 아종 프록시이며 미국 아종이나 캐도 현지 녹음이 아니다. mono/high-pass/level trim과 약 2.14초 발췌. |
| `plank_1..4.wav` | Joseph SARDIN, [Walk on Pontoon, BigSoundBank 1845](https://bigsoundbank.com/walk-on-pontoon-s1845.html), [CC0](https://creativecommons.org/publicdomain/zero/1.0/) | 실제 나무 부잔교 위 걷기에서 4개 독립 보행 접촉, 필터/레벨 조정. |
| `mud_1..4.wav` | Joseph SARDIN, [Steps in the Mud, BigSoundBank 0495](https://bigsoundbank.com/steps-in-the-mud-s0495.html), [CC0](https://creativecommons.org/publicdomain/zero/1.0/) | 실제 묽은 진흙 발걸음에서 4개 독립 접촉. 흙 가까운 조용한 부분을 사용. 마른 육지에서는 기존 soil, 젖은 물가는 이 음색, 데크에서만 목재. |

CC BY 음원의 필수 배포 표기: **“Great Egret (Ardea alba alba) call” by Stanislas Wroza, XC779171, https://xeno-canto.org/779171 , CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ ; edited, filtered, trimmed, level adjusted and re-encoded.** 다른 5개도 위 출처 묶음을 함께 표기한다. Cornell·Texas 자료는 설계 근거일 뿐 사진/오디오를 복제하지 않았다.

## 생물과 동작 근거

- [Texas Parks and Wildlife: Caddo Lake Loop](https://tpwd.texas.gov/huntwild/wildlife/wildlife-trails/ppwe/caddo-lake-loop/)가 Sawmill Pond 잔교에서 백로·왜가리를 보라고 안내한다. 대백로 모양은 [Cornell Lab 식별 자료](https://www.allaboutbirds.org/guide/Great_Egret/id): 접은 S자 목, 밝은 긴 부리, 짧은 꼬리 뒤로 뻗는 검은 다리. 직접 설계한 몸·목·머리·부리·발과 닫힌 깃 14장은 평면 교차판이나 흰색 구 두 개가 아니다. 각 면은 색·노멀·거칠기·필터링된 깃결이 있으며 실제 날개 폭은 약 1.42m이다. 기존 세 마리의 비행 경로와 동작 난수를 유지하고 깃과 팔만 움직인다. 빈번한 군집음은 넣지 않았다.
- [Herps of Texas: American bullfrog](https://working.herpsoftexas.org/publication/rana-catesbeiana/)의 물가 식생·느린 물·긴 번식철 및 [University of Georgia](https://srelherp.uga.edu/frogs-and-toads/bullfrog/)의 늦봄~여름 번식에 맞춰 저녁과 밤에 흐린 굵은 울음을 배치했다. 기존 합성 봄청개구리 코러스는 대체했다. **이 설계는 녹음 장면의 종 단위 현장 조사 결과가 아니다.**
- [Texas A&M](https://stories.tamu.edu/news/2011/07/19/texas-fireflies-doing-a-disappearing-act-say-researchers/), [UT Austin Biodiversity Center](https://biodiversity.utexas.edu/news/features/backyard-biodiversity-fireflies)는 동부 텍사스와 늦봄/초여름 어스름을 뒷받침한다. 이 캐도 수초 군락 특정 종을 확인하지 않았으므로 종 이름·정확한 개체 수를 주장하지 않는다. 플레이 날짜 기준 해가 높은 18:00 및 19:45에는 없음. 약 20:18~20:40 서서히 나타나서 22시 이후 줄며 23:20 뒤, 비에는 사라진다. 실제 젖은 둑 2곳, 많아도 9+6개체, 호수 가운데 상시 100개 광점이 아니다.
- [TPWD Caddo Lake 낚시 자료](https://tpwd.texas.gov/fishboat/fish/recreational/lakes/caddo/)가 선피시 서식·따뜻한 계절을 뒷받침한다. 장식 치어 7+5마리는 기존 `life/fry.glb` 두 LOD 및 등록되어 있던 블루길 피부를 쓴다. **정확한 종 식별이나 신규 포획 어종으로 표시하지 않는다.** 두 길 각각 36개 점+주변 여유를 실제 지형/캐스트 차단과 대조한다. 공유몰이의 물에 닿은 splash 신호를 **받기만** 한다. 게임 상승점·입질·종 목록·캐스트·월드 RNG를 건드리지 않는다.

## 연결과 재현

- 게임이 `CypressBayou.ambience()`에서 읽는 Cypress 전용 두 녹음과 기존 풀/바람을 쓰며, 잠금·음소거·게임 시간은 기존 `Lake`/Walker가 소유한다. 울음 간격은 독립 RNG로 바꾸고 발디딤은 재질별 네 녹음을 순환하며, 실제 목재 바닥 7곳(부두·잔교·포치·계단)만 `footstep_surface=wood`이다. 지형 실제 히트 시만 물가와 육지를 구별한다. 원래 보행 물리·경사·속도·메뉴/점프/차단/재스폰 처리는 바꾸지 않는다. 다른 맵으로 가면 원래 발소리 객체 및 M 상태를 복원한다.
- `CypressBayou.gd`는 `BayouLife.beds()`, 기존 flock/firefly/firefly 반환값으로 `BayouLife.new().install(self,eg,[fw,fe])`, 기존 fish_rises 뒤 `emitter(BayouLife.PILE, Vector3(0,.2,2),3.6,-15,23)`, `hear`·`heard_here`·`power`를 연결한다. 호출 수·순서는 유지한다.
- 원본 받을 때: `python tools/scenery/cypress/life/bake_audio.py`; 외부 원본 기본 저장은 `~/Sanbit-originals/audio/cypress`. 다운로드 뒤 매번 SHA/크기를 확인하고 FFmpeg·NumPy·SciPy로 모노 PCM 32 kHz를 편집한다. `--sources`와 `--output`으로 비공개 원본/독립 비교 경로 지정 가능. `python tools/scenery/cypress/life/check_audio.py`는 출고 파일을 다시 디코딩해 4× true peak, RMS, 루프 랩과 인접 반초 에너지, one-shot·import 설정을 확인한다. 실제 재생 프레임의 믹서/스피커 음량을 뜻하지 않는다.
- Godot **4.6.1** + `--headless --audio-driver Dummy --script res://tools/scenery/cypress/life/CypressNatureTrial.gd`: 실제 맵 형상, 어군 여유·놀람, 백로 앞면/삼각형, 시간·비.
- `CypressGameLifeTrial.gd`: **격리된 전체 프로젝트 사본**을 `$HOME/fishing_3d`에 놓고 `XDG_DATA_HOME=$HOME/data` 및 임시 config/cache 사용. `--headless --audio-driver Dummy --fixed-fps 60 --path <사본> --script res://tools/scenery/cypress/life/CypressGameLifeTrial.gd`로 실제 Lake.tscn 여행/M/S·A·W·복귀를 확인. 실제 플레이어 저장을 건드리지 않도록 조건이 다르면 스스로 중단한다.
- `CypressBirdShaderTrial.gd`: 숨겨진 Forward+로 백로를 양쪽에서 그려 실제 프레임에 남는지 확인하는 **셰이더 스모크**다. RTX 인게임 카메라 판정, 라이브 스피커 청취 및 PresentMon은 별도다.

### 이 후보에서 확인한 범위

| 검사 | 결과 |
|---|---|
| 6개 원본에서 독립적으로 다시 편집 | 14개 출력물 SHA-256 모두 동일, 합계 987,651바이트. 파일 최대 −2.50 dBTP(4×), RMS −25.61~−21.50 dBFS. |
| 루프 접합 전후 0.5초 RMS 차 | 여치 0.26 dB / 먼 물 0.19 dB / 말뚝 아래 물 0.06 dB. 소리 정지·반복 클릭의 수치 검사이지 청취 판정은 아님. |
| Godot 4.6.1 생물 조건 | 27/27. 대백로 1,208삼각형/마리, 날개폭 1.421m, 역방향·퇴화 면 0; 치어 12마리의 두 경로 차단 0. |
| 실제 Lake.tscn에서 음소거/여행/보행 | 22/22. 스폰 (0.40,0.89,−1.60)→남측 땅 (0.40,0.65,38.04)→습한 둑 (−8.55,0.00,34.00). 목재 네 소리 각각 9회, 마른 흙 10회, 진흙 3회. 일시정지 중 A로 이동·발소리 없음. 음소거와 소리 켠 상태에서 각기 낙우송→산빛 복귀 시 이전 발소리 객체·음소거 상태 복구, 낙우송 객체 제거. |
| 종료 경고 | 후보와 24d748d6 기준판 모두 같은 CanvasItem RID 1, Node3D·VBoxContainer·Object 종료 경고. 대조군에서도 재현되어 후보의 오디오 누수로 해석하지 않는다. |

수치 시험은 스피커 청취·RTX 인게임 합격이 아니다. 소프트웨어 전용 X 디스플레이가 이 검증 환경에서 시작하지 않아, 백로의 두 시점 실제 렌더 시험도 여기서는 판정하지 않았다.
