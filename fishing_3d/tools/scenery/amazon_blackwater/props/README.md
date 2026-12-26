# 네그루강 부두, 가옥과 배

8417d71b9700e7118fba417e4c8d9a53323111e6의 저수기 맵. **낚시 준비, 수몰림 접근, 본류 여객·화물 운송**의 목적이 서로 다르게 보이도록 구조를 새로 만들었다. 카누나 강배에 타는 기능, 채비 교체 UI, 목줄의 능력치·피해 규칙은 이 모듈에 없다.

## 걸으면서 볼 것

* 잔교의 보와 개별 판재 아래에 통나무 4개가 뜬다. 떠 있는 통나무를 강바닥까지 늘리지 않는다. 두 계류 말뚝·경사판 지지대 8개·가옥 기초 12개는 각 받침부터 자기 밑 지형의 가장 낮은 곳보다 18cm 아래까지 이어진다. 둘레와 마모가 다른 목재·못·매듭·모서리를 옆에서도 볼 수 있다.
* 접이식 낚시의자와 기존 태클상자 **(1.2, .35, 12.4)** 옆의 작은 작업 받침은 **(.96, .35, 13.07)**에 있다. 스풀의 가운데는 실제로 뚫려 있고, 목줄은 돌돌 감겨 있다. 옆에는 클립과 축이 박힌 압착 펜치가 있다. 발길을 막거나 낚시 통계를 바꾸지 않는다.
* 팔라피타의 열린 덧문·두꺼운 창틀·베란다 마루, 접힌 야자잎을 세 단으로 포갠 처마, 매듭에서 낮게 늘어지는 해먹을 만들었다. 실제 화면에서는 이엉의 안팎, 마루 밑의 기초와 수위선, 접지 그림자를 확인한다.
* 5.2m급 카누는 오목한 선체 내부와 실제 두께의 현측, 노, 고리가 있다. 부두 고정 말뚝과 선수 고리 사이의 계류줄이 원래 배의 움직임을 따른다. 2층 강배는 하갑판 선수 쪽을 화물 작업 공간으로 열어 두고, 난간·사다리·상갑판에 걸린 해먹 12개·유리 뒤에 비치는 선실과 조타륜을 모델링했다. 이름은 기존 가상의 N/M BOTO ROSA 그대로다.

## 출처와 권리

[확정된 현지 경관 사진 5장](../../../../../docs/references/amazon_blackwater.md)은 바꾸지 않았다. 그중에는 기둥집과 2층 여객선의 상세 사진이 없어 아래 자료로 **형태만** 확인했다. 사진 픽셀이나 로고를 메시/재질로 쓰지 않았다.

* [Rio Negro 현장 가옥 Fig. 3, Beatriz Oliveira](https://vitruvius.com.br/index.php/revistas/read/arquitextos/16.189/594). 지역 전시장 기록인 [Casa do Caboclo](https://omeka.cultura.am.gov.br/files/original/ec4f9f720123f3c9ed885ca712b3f5a80830318f.pdf)는 별도 사례다. [USP 현장 조사](https://teses.usp.br/teses/disponiveis/16/16134/tde-30032010-154115/pt-br.html)에서 뜨는 나무 기초와 고정 말뚝집을 구분했다.
* [Novo Airão 촬영 카누, José Luiz Filho, 2004](https://commons.wikimedia.org/wiki/File:Canoa_-_Novo_Airao_-AM.JPG). 좁은 선체와 사람 대비 크기만 참고했고 사진의 세부 수로를 단정하지 않는다.
* [Manaus recreio 외부·해먹 구획 Fig. 2a–c](https://www.mdpi.com/2673-8112/3/8/77#fig_body_display_covid-03-00077-f002), [별도 선단 Fig. 4](https://www.mdpi.com/2071-1050/15/1/328#fig_body_display_sustainability-15-00328-f004). 게임은 기존 22×5.6m급의 새 모델이며, 실선의 실측 복사본이 아니다.
* [거친 목재](https://polyhaven.com/a/rough_wood), [낡은 판재](https://polyhaven.com/a/weathered_brown_planks), [벗겨진 도장](https://polyhaven.com/a/wood_peeling_paint_weathered), [산화 금속](https://polyhaven.com/a/rusty_metal_02)은 기존 [Poly Haven CC0](https://polyhaven.com/license)의 2K diffuse, GL normal, ARM 총 12장이다. [기록](pbr-sources.json)에 채널별 원본 주소와 실제 저장소 파일의 길이·SHA-256이 있다. 초가 섬유와 해먹 조직은 촬영 스캔이 아니라 자체 제작 재질이다.
* 새 메시의 각 판재·공구·선체는 부피가 있으며 뒷면 컬링은 켜져 있다. 수면 미러에서 수면 아래 조각만 잘라내고, 플레이 카메라에는 잠긴 기둥과 뱃바닥을 남긴다. 조타실은 화면 굴절, 프레넬 반사, 실제 선실 깊이가 있는 유리다.

## 연결과 행동 계약

지도마다 maps/photoreal/AmazonProps.gd 인스턴스를 하나 만들고 원본의 dock, palafita, riverboat 함수에서 각 동명의 메서드를 같은 순서로 호출한다. 두 티어 모두 호출한다. 기존 임시 모델을 이중으로 놓지 않는다.

| 대상 | 검증 계약 |
|---|---|
| 구조 | 잔교·기둥집 29개 상자(전체 지도 31개 충돌)의 위치·회전·폭·레이어·마스크 불변. 목재 발소리는 잔교 상면 1개, 경사판 8개, 베란다 1개에만 태그. 배·벽·기둥·난간은 제외. |
| 배 | 카누 (5.4, 0, 15), yaw .05, 부력 .5. 강배 (−46, 0, 4), yaw π/2+.06, 부력 .12. 움직이는 계류줄은 콜라이더가 아니며 낚시 차단/위치를 바꾸지 않는다. |
| 갑판 위 스캔 | 연료통/상자/양동이/접이의자는 메시 바닥 y=.350m, 베란다 의자/냄비는 y=2.700m. 스캔 원본은 같은 순서로 실제 갑판 아래 1.955 / 1.717 / 1.997 / 2.926 / 1.722 / 1.559m에 놓여 있었다. 데크나 지형을 움직이지 않고 고쳤다. |
| 결정성 | 초가의 388개 가장자리 위치 각각이 쓰던 두 sampler와 일반 티어의 첫 PLANKS 재질 캐시 순서를 그대로 소비한다. draw_mesh는 원래 난수를 쓰지 않는다. 두 배의 부력 생성·무트 해제 순서 불변. |
| 원래 단차 | S만 길게 누르면 원래처럼 z≈23.55에서 세 번째 경사판을 만나 멈춘다. S+점프로 베란다 y≈2.691m에 올라가고 돌아와 R 복구·실제 캐스트가 가능하다. 이 작업은 그 단차를 고친 것이 아니다. |

## 재현

Python 3 + NumPy. 소품 생성 결과는 새 디렉터리에서 바이트 단위로 비교할 수 있다. Godot 4.6.1로 다음 시험을 실행한다.

~~~sh
python3 fishing_3d/tools/scenery/amazon_blackwater/props/bake.py --out /tmp/rio-negro-rebake
python3 fishing_3d/tools/scenery/amazon_blackwater/props/verify_mesh.py --dir /tmp/rio-negro-rebake
godot --headless --audio-driver Dummy --path fishing_3d --import
godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/amazon_blackwater/props/PropsTrial.gd
godot --headless --audio-driver Dummy --fixed-fps 60 --path fishing_3d --script res://tools/scenery/amazon_blackwater/props/InputRoute.gd
godot --headless --audio-driver Dummy --fixed-fps 60 --path fishing_3d --script res://tools/scenery/amazon_blackwater/props/InputRoute.gd -- --scanned
~~~

* 고유 모델 7개, 삼각형 142,034개, 개별 폐곡면 1,760개. 각각 양의 부피, 모든 변에 방향이 반대인 두 면. 퇴화·역감기·역방향 노멀 0. [파일별 SHA](mesh-inventory.txt). 반복 배치되는 말뚝과 계류줄이 있어 이것이 프레임당 삼각형 수는 아니다.
* Godot 임포트 기준 470/470: 실제 사용된 면 방향(C×B)·스캔/노멀, 22개 기초, 6개 스캔 소품, 카누의 계류줄, 스풀 구멍과 펜치 축의 실제 입체를 확인한다.
* 소품만 연결한 사본에서 일반·강제 스캔 각각 같은 티어 원본과 비교: 충돌 31개, 18,942지점 지형·서기·캐스트, 70개 수몰목, 두 배, 건설/모션/무트 해제 RNG 모두 동일. 실제 Lake 입력으로 베란다 왕복·리셋·좌클릭 투척 → 비행 → 대기, 같은 착수 (.046789, 0, 3.390884).
* 소품만 연결한 사본에서 스캔 강제 CPU 기록으로 ground_0을 2회 독립 생성했다. 사전 전체 4,257,920B / SHA-256 f5e86fbd91e881095124c9b2d601a0c5d7176f3bda3d03d5ee070e878dd71425, 원본 지도 파일 안의 같은 part와 일치. **Forward+ 공식 맵 베이크를 마친 것은 아니다.** 이 환경에서 공식 실행은 화면이 없어 «BAKE needs Forward+»로 중지한다.
* 실기 1080p 11개 고정 시점, 특히 canoe_edge, palafita_front, veranda, west_recreio의 물선·접지·이엉·해먹·계류줄과 목줄 작업대 가독성, 실제 FPS·PresentMon p95·VRAM은 미검증이다. 헤드리스 수치 통과는 시각 승인이 아니다.

> 2026-12-26: 위 표와 문장은 이 소품을 처음 넣을 때의 기록이다. 그 뒤 다리 발판을 서로 이어 붙이고 모래톱 계단(`Negro_bank_steps`, 비탈 충돌 1개)을 더해 단차를 없앴다. 지금 상태는 `tests/NegroWalkTrial.gd`와 `docs/references/amazon_blackwater.md` 마지막 절을 본다.
