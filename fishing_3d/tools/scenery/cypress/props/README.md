# 낙우송 호수의 잔교·수상 보트하우스·미끼 가게

**기준:** Godot 4.6.1, `24d748d6dfda0b67d95583bdf52b91348a51d975`. 카메라 눈높이에서 검은 선으로 그려진 널판, 단색 직사각 창문, 거친 큐브 지붕, 선체와 떨어진 계류봉을 대체한다. UI·날씨·낚시·물 셰이더를 덮지 않는다. 상용 품질 판정이나 측정된 RTX 성능을 뜻하지 않는다.

## 소재와 조립

- [캐도 호수 사진 H](../../../../../docs/references/cypress_bayou.md): 수상 건물·수로·숲의 상대 규모를 참고했다. 실제 가게를 복제하지 않았으며, 이 사진에서 목재 폭이나 금속 골의 치수를 읽지 않았다. 사진 원본·텍스처 전재 없음. 무상표, 보존한 표지는 **BAIT & TACKLE**뿐이다.
- 구조·UV·셰이더는 이 프로젝트의 오리지널이다. `bake.py` 외부 입력·네트워크·난수 없이 미터 단위로 재생성한다. OBJ/MTL은 숨긴 바이너리가 아닌 편집 가능한 원문이다. Godot가 접선·거리별 LOD·그림자 메시를 생성한다. 새 이미지·외부 런타임은 없다.
- 기존 Poly Haven CC0 2K 스캔: [풍화 목재](https://polyhaven.com/a/weathered_brown_planks), [목재 외장](https://polyhaven.com/a/weathered_plank_siding), [낡은 골판](https://polyhaven.com/a/worn_corrugated_iron), [녹슨 금속](https://polyhaven.com/a/green_metal_rust). 원본 JPG 12개의 SHA-256과 크기는 [공용 출처표](../../../../assets/photoreal/SOURCES.md)에 이미 있다. 기존 WebP를 그대로 사용하며 별도 이미지 중복이나 재라이선스 없음.
- **잔교·T자 데크:** 2.4 m 통로, 9×9 m 머리판, 이음이 엇갈리는 짧은 목재·실제 간격·끝베벨·장선·가로보·말뚝·못·난간·계류 클리트. 길이 37 m 원본 콜라이더와 9×9 m가 겹치는 구간에는 두 겹의 가시 바닥을 놓지 않는다. 수면 y=0 부근에만 비균일한 흡수·습윤, 별도 판 없음.
- **보트하우스:** 목재 기둥 6개, 대각 버팀대·도리·왕대공, 처마 홈통과 접힌 용마루, 각 골 간격 118 mm의 실체 지붕 시트·겹침선·나사. 줄에 달린 12개 전구는 소켓·유리·개별 발광 필라멘트로 분리. 동쪽 구명환에는 기둥 사이의 목재 받침과 고리.
- **미끼 가게:** 기둥 위 0.215~0.255 m 목재, 7.6×7.0 m 포치, 4개 계단·계단옆판. 벽체에 실제 두 창과 문을 비워 놓고 덧댄 외장판·창틀·위아래 창살·6 mm 유리·투명 망문·실내 선반·용기를 따로 조립했다. 유리는 화면 굴절·각도에 따른 반사, 문망은 픽셀 폭 필터. 먼 모서리·배경 반사·모아레 품질은 실기 사항.
- **존보트:** 평저 알루미늄 선체, 경사 선수·상하차이·리벳·측골·좌석·스턴 브래킷·무상표 선외기. 원래 부상/흔들림을 그대로 사용한다. 실제 데크 클리트와 선수 눈 사이 10개 닫힌 로프 링크가 처진 곡선을 따라 변환만 갱신한다(최대 10Hz, 미동 4 mm 이하 생략).
- **소품:** 기존 스툴·제리캔·구명환·상자·구명조끼·포치 의자/쿨러를 유지한다. 일반 `scenery()`가 맵의 흙 높이로 스캔을 내리므로, 발판 소품만 원래 XZ에 서 있는 실제 나무 표면으로 복귀시킨다. 구명조끼는 세워 두지 않고 상자 뚜껑 위에 눕히고, 구명환은 원래 위치에 수직 걸었다. 쓰레기통·가로등은 원래 지면 규칙 유지.

## map 통합

맵 인스턴스별 `var _marina := preload('res://maps/photoreal/CypressProps.gd').new()` 하나. 원본 `build()`의 세 호출 위치·순서를 유지하고, 각 메서드의 **본문 전체**만 다음으로 대체한다. 구형 가시 메시나 콜라이더 helper를 이중 호출하지 않는다.

```gdscript
func pier(): _marina.pier(self)
func boathouse(): _marina.boathouse(self)
func bait_shop(): _marina.bait_shop(self)
```

- 공통 진입 경로 `Props.bind_place(self) → _seed_construction(1849) → noise(seed=4417, freq=.05) → ground(...) → pier() → boathouse() → bait_shop() → cypresses() ... → Props.release()` 유지. 공용 Props/MapBase에서 읽기만 한다. 나무·서식처나 기타 맵을 새 코드에 연결하지 않는다.
- 원래 잔교 기둥 30개의 `_build_randf_range(-.03,.03)` 쌍 순서 및 원본 미스캔 티어의 `PLANKS[2,5,4,7,3]` 최초 호출 순서 유지. float 등록은 한 번, `(6.2,0,1.2), yaw .08, amount .7`. 로프·셰이더는 낚시/맵 RNG를 전혀 호출하지 않는다.
- 기존 물리 20개를 치수·좌표·자세·레이어 그대로 생성. 전용 몸체 중 길 잔교 1, T자 데크 1, 포치 1, 계단 4개만 `footstep_surface = &"wood"`. 선실 벽·6기둥·가게 하부 4기둥·난간 2개는 밟는 바닥이 아니다. 원래 비충돌지붕·보트·소품에 콜라이더 추가 없음. 포치가 있는 건물 벽체는 기존처럼 통과 불가다.

## 재현·검사

```sh
# fishing_3d/ 기준. Python 3 + NumPy. 원본을 건드리지 않고 재베이크/바이트 비교:
mkdir -p /tmp/caddo-waterfront-rebake
python tools/scenery/cypress/props/bake.py --out /tmp/caddo-waterfront-rebake
sha256sum /tmp/caddo-waterfront-rebake/*.obj
godot --headless --audio-driver Dummy --path . --import
godot --headless --audio-driver Dummy --path . --script res://tools/scenery/cypress/props/Trial.gd
godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://tools/scenery/cypress/props/InputRoute.gd
```

| 메시 | 닫힌 부품 수 | LOD0 삼각형 | SHA-256 앞 16자리 |
|---|---:|---:|---|
| catwalk | 356 | 19,328 | 30c32bfa24d68b78 |
| pile | 1 | 240 | f1641df97b888628 |
| landing | 177 | 10,752 | e9787d3a38e7dbe2 |
| boathouse | 168 | 19,324 | 3e0786a9b2a233bc |
| bait_shop | 458 | 42,562 | e03e30a91403a1b3 |
| jon | 76 | 5,282 | 517aaa17979dff52 |
| painter_link | 1 | 216 | 306f7ac89ec75a65 |
| **고유 메시 합** | **1,237** | **97,704** | 인스턴스 재사용 전 |

부품별 반대 방향 모서리 쌍과 부호 있는 양의 체적, 반출 정밀도에서 무면적 삼각형을 검사한다. 의도적으로 맞물리는 서로 다른 못·판재를 전체 한 덩어리로 용접하지 않는다. `Trial.gd`는 Godot import 후 모든 실제 면의 방향·비퇴화·UV/법선/접선, 2K 재질의 세 채널, 캐싱, 치수, 접지, 바닥 7/20, 계류 이동, 원본 RNG를 검사한다.

원본/후보: 미스캔 건설 상태 `3799426286101438904`, 스캔 `1267223913345366553`; 양쪽 부상 RNG `7876114888984157585`, jon track `328.216791152954`. 원본을 의존성으로 복사한 채 시험을 통과시키지 않는다. `InputRoute.gd`는 테스트 전용 맵 서브클래스만 게임의 기존 사전로딩 슬롯에 주입한다. **실제** Lake 씬 S/A/W/D 270/90/120/90 물리프레임, R, 좌클릭 캐스팅: 기준과 4개 위치 및 접지 여부 동일. 마지막 D가 데크 가장자리를 지나 물 위에서 접지를 잃는 것도 원본과 같은 결과이지 모든 낙하 복구에 대한 보증은 아니다. 초기화 뒤 발 (0.4,0.89,−1.6), 찌 (−1.251677,0,−10.67666), `flight → wait`, 차단 없음. 양쪽 전체 씬 종료에서 동일한 CanvasItem/ObjectDB 정리 경고가 관찰됐다. 전용 단위 시험은 이 경고 없이 끝난다.

**실기 승인 보류:** 주요 카메라 `back`, `pier_boards`, `bait_stilts`, `jon_edge`와 접근/후퇴 시점. 골판·망문 모아레, 전구와 목재 노출, 금속 반영, 포치 발접지, 선체와 계류선의 수면 접점을 RTX에서 확인. 스크린 공간 유리·거울 반사·멀리 난간이 깨끗하다는 주장은 headless로 하지 않는다. FPS·PresentMon p95·VRAM 미측정.
