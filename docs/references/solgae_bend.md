# 솔개 강굽이 (`solgae_bend`)

- 방향(2026-12-22 사용자): 굽이치는 개울. 돌아다닐 이유가 있어야 하고 스피닝 낚시 쪽으로 간다.
- **계절: 초가을, 9월 하순~10월 초**(사용자 확정, 2026-12-22). 숲은 아직 초록이고 드문드문 물든다. 풀은 푸르고 낙엽은 조금만 진다. 산빛 저수지는 10월 하순이다.
- 상태: 사진 A~F를 기준으로 쓴다(바꾸자는 말이 없으면 그대로 쓴다고 사용자에게 알리고 진행).
- 파일: `builds/references/solgae_bend/후보.jpg`(Git 제외). 사진은 눈으로 견주는 데만 쓰고 게임 에셋으로 가공하지 않는다.
- 시점: `tools/scenery/look/views/solgae_bend.json`

| | 보는 것 | 사진 | 찍은 이 | 라이선스 |
|---|---|---|---|---|
| A | 전체 모습, 자갈톱, 맑은 물 | [Wutachtal 1](<https://commons.wikimedia.org/wiki/File:Wutachtal_1.jpg>), 독일, 2013-10-04 | Furfur | CC BY-SA 3.0 |
| B | 파인 둑, 드러난 뿌리 | [Nedvězí, PR Mýto, Velký meandr (04)](<https://commons.wikimedia.org/wiki/File:Nedv%C4%9Bz%C3%AD,_PR_M%C3%BDto,_Velk%C3%BD_meandr_(04).jpg>), 체코, 4월 | ŠJů | CC BY-SA 3.0 |
| C | 물결, 물가 돌, 낮은 햇빛 | [Utsjoki river at Väyläkoski](<https://commons.wikimedia.org/wiki/File:Utsjoki_river_at_V%C3%A4yl%C3%A4koski_in_Utsjoki,_Lapland,_Finland,_2021_September.jpg>), 핀란드, 2021-09-18 | Ximonic (Simo Räsänen) | CC BY-SA 3.0 |
| D | 여울의 흰 물살 | [Karakyzsay 9](<https://commons.wikimedia.org/wiki/File:Karakyzsay_9.jpg>), 2025-09-20 | Marat Nadjibaev | CC BY-SA 4.0 |
| E | 초가을 나무 색 | [Charlotte River Michigan](<https://commons.wikimedia.org/wiki/File:Charlotte_River_Michigan.jpg>), 미국, 9월 30일 | Tim Kiser | CC BY 4.0 |
| F | 바위 벼랑, 깊은 소 | [Toll de l'Esqueix](<https://commons.wikimedia.org/wiki/File:Toll_de_l%27Esqueix.jpg>), 스페인, 2020-07-22 | AlbertRA | CC BY-SA 4.0 |

한국 개울 사진은 재사용 허가가 분명하고 굽이와 자갈톱이 보이는 것을 찾지 못했다. 나무 종류와 산 모양은 산빛 저수지의 한국 사진을 따른다.

## 차이 목록 (뼈대 `s3` 캡처 기준)

1. 벼랑: 사진 F는 바위다. 게임은 흙벽에 낙엽이 붙어 있다.
2. 여울: 사진 D는 희게 부서진다. 게임은 가는 줄 몇 개다.
3. 파인 둑: 사진 B는 뿌리가 드러나고 밑이 비어 있다. 게임은 흙 비탈이다.
4. 물색: 사진 A는 바닥이 갈색으로 비친다. 게임은 깊은 곳이 에메랄드색에 가깝다.
5. 프레임 시간: 18~37 ms. 여울에서 보는 숲이 가장 무겁다.

## 고친 것 (2026-12-22)

| 차이 | 한 일 |
|---|---|
| 벼랑 | 기울어진 층과 수직 절리로 갈라진 암반 한 덩어리(`maps/photoreal/BankFace.gd`의 `_bedded`)에 `mossy_rock` 스캔을 입혔다. 3라운드까지 쓰던 스캔 바위 더미는 둥근 돌을 쌓은 것처럼 보여 걷어 냈고, 발치에 떨어진 바위만 스캔이다. |
| 여울 | 바위마다 앞의 물마루, 옆 줄기, 뒤 꼬리를 그린 지도(`_breaks`)를 물 셰이더가 읽는다. 여울에 돌 267개. |
| 파인 둑 | 밑이 파인 흙 둑, 드러난 뿌리 150가닥, 턱의 풀. |
| 바닥 | 자갈톱은 자갈 스캔을 실제로 밀어 올린 바닥이다. 숲은 흙. |
| 프레임 시간 | 그림자 지도 4096, MSAA 2배, SSR 끔(산빛과 같음). 1080p에서 14~25 ms(전에는 18~37 ms). |

## 블라인드 심사 (2026-12-22, `gpt-6-2-sol` high, 구현에 참여하지 않음)

심사자는 사진 A~F와 화면 8장만 봤다. 다섯 번 모두 불통과다. 3라운드에서 멈추고 알린 뒤, 사용자가 개발을 더 진행하자고 해서 두 번 더 했다. 라운드마다 심사자의 눈높이가 달라 "거의 실사"의 수를 라운드끼리 견줄 수는 없다.

| 라운드 | 캡처 | 거의 실사 | 큰 지적 |
|---|---|---|---|
| 1 | `2026-12-22-solgae_bend-r1` | 없음 | 반사와 평행한 물살, 돌더미 같은 암벽과 판 같은 둑, 뜬 나무와 선 낙엽 |
| 2 | `2026-12-22-solgae_bend-r2` | 여울 | 물가의 누런 띠와 햇빛 반점, 같은 방향의 판석, 둑 발치의 띠, 낙엽 카펫 |
| 3 | `2026-12-22-solgae_bend-r3` | 여울, 옹달샘 | 물가의 누런 띠와 세로로 번지는 반사, 암벽의 굵은 검은 금, 둑 밑의 이어진 틈과 오른쪽 끝의 구멍 |
| 4 | `2026-12-22-solgae_bend-v4b` | 첫 자리, 상류 | 번지는 반사, 둥근 돌을 포갠 듯한 암벽, 흙덩이 같은 둑과 매끈한 물가 |
| 5 | `2026-12-22-solgae_bend-v5h` | 2장 | 아직 긴 반사와 붓자국 같은 흰 물살, 암벽의 고른 수평 턱과 둑의 둥근 혹, 고르게 뿌린 듯한 낙엽과 비슷한 나무 간격 |

남은 것: 5라운드의 지적과 먼 산의 매끈한 윤곽.
프레임 시간(1080p, RTX 4070): 14~27 ms. 여울과 숲길이 가장 무겁다.
