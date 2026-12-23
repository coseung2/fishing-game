# 후지산 호숫가: 늦가을의 귀와 얕은 물

두 번 들리던 합성 부두 물소리를 한 개의 현장 녹음으로 바꾼다. 물가와 내륙의 볼륨은 원래의 `Lake` 거리/날씨 곡선에 맡긴다. 바람은 공용 녹음, 나뭇잎·마른 줄기가 살짝 스치는 소리는 기존 `reeds.ogg`를 쓴다. 상시 재생하는 새 노래와 봄 휘파람새는 쓰지 않는다. 사가미하라에서 녹음한 작은 새가 나무들 사이에 간헐적으로 들리고 물 건너 왜가리는 그보다 훨씬 드물다. 비·밤에는 이 두 새소리가 없다. 절 종은 기존 후지 소리를 그대로 둔다. 현장 녹음을 편집한 풍경이지, 가와구치코 현장 전체를 직접 채록한 것은 아니다.

## 배치와 게임 경계

- `FujiShoreLife.gd`: `LakeLife`의 실제 치어 `fry.glb`와 두 거리 메시, 떼 헤엄·놀람·거리별 표시를 재사용한다. 빙어 `bingeo_body/fins` 텍스처를 입힌 장식용 작은 무리 9마리와 13마리. 홈 x/z = (−18.4, 4.0), (6.5, 4.1). 수심 약 0.28~0.42 m 안에서 헤엄치며 각 경로 40개 점에서 중심과 주변(.8 m)까지 바닥·물가·구조물 여유를 검사한다. 지형이 바뀌어 길이 막히면 그 무리는 만들지 않는다. 잔교 아래의 산빛 경로, 연못 개구리, 여름 곤충, 낚시 미끼처럼 보이는 가짜 물살은 복제하지 않는다.
- 수중 모델은 물 반사용 레이어에 들어가지 않는다. 가까이서 착수하면 `world.splashed`를 **듣기만** 하고 군영이 잠깐 흩어진다. 추가 `last_rise` 기록·낚시 RNG·어종 등록은 없다. 기존 `fish_rises(scan_rise_spots(100,3.0,-.8),11.0,.22,...)` 값은 그대로여야 한다. 이 값은 장식뿐 아니라 `Spots` 입질 모델에도 사용된다.
- `FujiSoles`는 다른 타이머로 발소리를 덧씌우지 않는다. 원래 `SurfaceFootsteps.travel`의 보폭·접지·차단·메뉴/M 정지를 그대로 쓰고, 후지 전용 지면의 실제 보행 광선이 맞았을 때만 `ground_color().a`의 자갈/낙엽을 판별한다. 실제로 발을 딛는 데크만 `wood` 메타데이터를 사용한다. 조명 기둥·난간·지형 밖을 나무나 자갈로 추정하지 않는다. 실제 Walker가 플레이 중인 후지에서만 잠시 이 발소리를 사용하고, 맵이 빠지면 이전 플레이어와 현재 음소거 상태를 돌려준다. 세이브·월드 물리·보행 형태·공용 코드 변경 없음.

## FujiLake.gd에 연결

1. `const FujiLife = preload("res://assets/photoreal/fuji/audio_life/FujiShoreLife.gd")`, `var shore_life: FujiLife`. `ambience()`는 `FujiLife.beds()`를 돌려준다.
2. `life()`의 예전 `uguisu.ogg` 상시 emitter, 스폰의 중복 `lapping.ogg` emitter를 제거한다. 기존 flock/드리프트/실제 어신 발생기/멀리서 울리는 bell은 유지하고 마지막에 `shore_life = FujiLife.new(); shore_life.setup(self)`.
3. `hear(period,weather_id,rod_tip)`에서 `super.hear(period,weather_id,rod_tip)` 뒤에 `shore_life.hear(period,weather_id)`; `heard(period,weather_id)`에서는 `FujiLife.heard_here(period,weather_id)` 반환. `set_audible(on)`에서 `super.set_audible(on)` 뒤에 초기화된 경우 `shore_life.power(on)`.
4. 부두/아치교의 **보행 데크** `solid_at`을 만들 때 그 반환 `StaticBody3D`에만 `set_meta(&"footstep_surface", &"wood")`. 경사, 크기, 좌표나 충돌 레이어는 변경할 필요가 없다. 후지 지면 태그는 프로필이 처리한다.

## 재현·라이선스

외부 원본은 저장소에 넣지 않는다. Python/NumPy/SciPy/FFmpeg가 필요하다. `bake_audio.py`는 HTTPS로 내려받는 원본 두 개와 게임에 이미 있는 `nature/shore.mp3`의 SHA-256을 확인한다. 현장 녹음 9개 배포 파일(OGG 1, PCM WAV 8)은 306,599바이트. 생성형 AI나 음성 복제는 사용하지 않았다.

| 배포 내용 | 원본·제작자 | 가공 |
| --- | --- | --- |
| `shore.ogg` | [Restless Lake Sounds](https://www.freesoundslibrary.com/restless-lake-sounds/), Free Sounds Library, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). 원 녹음은 Palić 호수. 게임에 포함된 기존 편집본: 616,772 B, SHA-256 `e9df0eb6c166935492bffdaae826655087493ed7b3bdfe9cdccf843b537cad7b`. | 잔물결 부분을 32 kHz 모노로 자르고 대역/레벨 보정, 2.4초 등전력 교차, 자연스러운 골에서 루프가 만나도록 회전, 26.4초 Vorbis. |
| `gravel_1…4.wav` | [Footsteps on gravels #1, no.510](https://bigsoundbank.com/steps-on-gravels-s0510.html), Joseph SARDIN / La Sonothèque, [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). 원본 `0510.wav` 957,522 B, SHA-256 `346f52d1529a960a849d480aba5de9fb0819936aeb85238c58cdb90a504bdbb8`. | 야외 녹음에서 네 번의 서로 다른 뒤꿈치·낱돌 구름을 분리. 대역 필터, 전후 페이드, 짧은 과도음 정리, 32 kHz PCM. |
| `leaves_1…4.wav` | [Feet in Leaves #1, no.137](https://bigsoundbank.com/feet-in-leaves-s0137.html), Joseph SARDIN / La Sonothèque, [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). 원본 `0137.wav` 5,610,480 B, SHA-256 `80e56e24128744538e5c5ab2b9365d517e3a9c916f8ae8475276d35248334dff`. | 야외의 마른 잎을 밟는 네 번의 다른 접촉음. 자갈보다 1.2 dB 낮게. 두 종류 모두 205~217 ms로 달릴 때 다음 발이 닿기 전에 사그라든다. |
| 기존 작은 새·왜가리 | 사가미하라 관찰 [367885458](https://www.inaturalist.org/observations/367885458), 기존 `tit_4/5.ogg`; 왜가리 [238128532](https://www.inaturalist.org/observations/238128532), 기존 `heron_2.ogg`. 두 원본은 프로젝트 `tools/field_recordings.py`, `Credits.txt`의 CC0 녹음. | 이미 가공된 파일을 직접 재사용. 나무 3자리/물가 2자리에서 시간·날씨에 맞춰 간헐 재생. 가와구치코 실녹음으로 표기하지 않는다. |

9개 결과물의 해시는 옆의 `SHA256SUMS`, 크기(바이트)와 레벨은 `check_audio.py`가 출력한다. 새 크레디트에는 위 첫 세 항목의 이름, 제작자, 출처·허가 주소, 편집 내용을 남긴다. WAV 임포트는 PCM을 그대로 쓰고 녹음별 자연스러운 시작/끝을 유지한다.

```sh
python tools/scenery/fuji/audio_life/bake_audio.py
python tools/scenery/fuji/audio_life/check_audio.py
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/audio_life/FujiLifeTrial.gd
# 실제 Lake/보행 경로 시험: 빈 임시 HOME/fishing_3d 프로젝트, XDG_DATA_HOME=HOME/data에서만
godot --headless --audio-driver Dummy --script res://tools/scenery/fuji/audio_life/FujiGameAudioTrial.gd
```

26.4초 물소리 루프(디코딩 후 RMS −24.14 dBFS)는 이음새 샘플 차이 −54.25 dBFS, 앞뒤 0.5초 RMS 차이 0.32 dB. 배포 음원 모두 4배 오버샘플링에서 −2.71 dBTP 이하. 재현 검사는 음원별 값과 해시를 직접 계산한다. Dummy/수치 검사는 귀로 들은 음량·공간감이나 RTX 화면 통과를 뜻하지 않는다. 플레이 카메라로 잔교와 둑 사이를 걸으며 젖은 자갈에서 낙엽으로 넘어갈 때의 차이, 물소리 거리, 새의 위치, 늦가을 저녁과 비의 정숙도를 실제 스피커/헤드폰에서 별도 확인한다.

기능 검증: Godot 4.6.1 Dummy의 실 GLB·PCM·공용 보행 코드 검사 57/57. 핀 `f2c7cbc7`에 위 호출부만 붙인 별도 임시 전체 게임으로 11/11. 실제 `Lake.tscn`에서 산빛 → 후지 → S키 270 물리 틱으로 (−3.0,12.5)에서 (−1.366,26.015)까지 걷고 산빛으로 돌아왔다. 자갈 발소리 8회, 낙엽 5회, 실제 지면 위의 두 장식 수로도 유효. 다른 아트 변경을 포함한 통합본과 실기 검증은 별개다.
전체 게임 종료 시의 CanvasItem 1개 경고도 대조했다. 변경 없는 같은 핀에서 동일한 산빛→후지→산빛 경로를 실행해 같은 Node3D / VBoxContainer / Object 3개를 재현했으며, 새 소리 플레이어·재생 리소스 누수는 나타나지 않았다.
