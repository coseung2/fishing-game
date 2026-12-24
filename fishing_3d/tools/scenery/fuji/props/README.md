# 후지 호안 목구조·석등 (Windows Forward+)

원본 절차 메시다. 실사 사진을 복사하거나 브랜드·신사 문장을 그려 넣지 않았다. Python 3 + numpy에서 **오프라인**으로 개별 부재를 깎고, Godot가 ASCII OBJ를 임포트해 ArrayMesh·거리별 LOD·그림자 메시로 만든다. 플레이 중에 굽거나 난수를 소비하지 않는다. 배치된 석등 다섯과 배 네 척은 각기 한 메시와 재질 인스턴스를 공유한다.

|대상|제작한 부재|완성 메시의 실제 너비 × 높이 × 길이 (m)*|
|---|---|---|
|석등|자연석 다각 받침·깎아낸 마디·창살과 열린 화실·기름잔과 작은 심지·처마와 보주|0.97 × 2.25 × 0.97|
|도리이|살짝 기운 홍칠 기둥·수변 검은 씌우개·띠쇠·가로보 쐐기·연속 곡면 가사기와 덮개|7.68 × 7.28 × 0.72|
|섬 신사|하부 돌 쌓기·툇마루·기둥·널벽·창호살·작은 경첩·공포·노출 서까래·거멀접기 녹청 지붕|3.48 × 3.56 × 3.03|
|아치교|곡선에 접한 널 70장·장선·중/하/상부 난간·기둥 머리 쇠장식·젖은 지주와 가새|2.65 × 5.35 × 20.06|
|잔교|독립 널 47장·장선·대들보·수면 아래까지 이어지는 지주 8개·띠쇠·매입 볼트|2.22 × 2.63 × 11.99|
|나룻배|양쪽 5단 겹치기 외판과 내부 마감·굽힌 늑재·용골·널바닥·벤치·손잡이와 주걱 형상을 따로 깎은 노|1.63 × 0.82 × 3.70|

\*토리이·잔교·다리 높이는 물에 잠긴 기초까지 포함한다. 모두 미터 단위, Godot +Y 위, 배 선수는 –Z. 매 부재는 폐곡면이며 창과 뱃전 내부는 열린 공간이다. 수면선은 후지의 y=0으로, 젖음은 노출면 전체에 어두운 띠를 그리지 않고 물에 닿는 지주·선체에만 생긴다.

## 굽기와 시험

저장소 루트에서:

```sh
python fishing_3d/tools/scenery/fuji/props/make_waterfront.py
godot --headless --path fishing_3d --import
godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/fuji/props/verify.gd
```

`--out DIRECTORY`와 `--only [torii|lantern|shrine|bridge|pier|rowboat]`를 지원한다. 생성 중 각 부재의 닫힌 모서리 연결과 양의 부피, 퇴화 삼각형을 검사한다. 장면 시험은 미터 치수·원점·방향·서로 공유하는 메시/재질·실제 해상도를 가진 3종 PBR 채널·UV/노멀/탄젠트 배열·임포트 후 감기와 퇴화를 검사한다. 이것은 미술 승인이나 실제 GPU 성능 측정이 아니다.

## 맵 연결: 시각만 교체

맵별 `FujiWaterfront.new()` 하나에서 `place(parent, kind, at, yaw=0)`를 부른다. 반환은 **물리·소리가 없는** MeshInstance3D로, 설치할 때 입력·플로팅·스폰·높이·캐스트 판정은 바꾸지 않는다.

- `lantern`: 원래 `toro(at)`의 `at`. 새 충돌을 추가하지 않고 기존 `solid(at + (0,.9,0), (.6,1.8,.6))`만 유지한다.
- `torii`: `TORII=(27,0,-25)`, yaw = `PI*.15`, 별도 충돌 없음.
- `shrine`: `(36,height(36,-21),-21)`. 원래 3.2×.6×2.8 기초(+.3), 2.2×2×1.8 본체(+1.6) 충돌과 양옆 스캔 등 2개는 유지한다.
- `bridge`: `(30,WALK,-1)`. 원래 데크 18개 각 `t=(i+.5)/18`, `z=lerp(9,-11,t)`, `y=WALK-.1+1.6*sin(t*PI)`, X 회전 `cos(t*PI)*1.6*PI/20`, size `(2.4,.14,20/18+.05)`. 물리쪽엔 `solid_at(xf,size)`만 쓰고 양쪽 난간 박스 `(30±1.25,WALK+1.4,-1)`, size `(.15,1.6,20)`를 유지한다. 발소리 태그는 데크 몸체만 `wood`.
- `pier`: 원점 `FujiLake.JETTY`(육지 쪽 끝이 호안 돌에 얹힘). 같은 원점에 size (2.2,.14,12) → `solid_at(...).set_meta(&"footstep_surface",&"wood")`. 지주는 충돌을 만들지 않는다.
- `rowboat`: 세 자리 `(-27.20,0,-4),(-20.80,0,-.8),(-27.20,0,2.4)`로 잔교와 선체를 이격(기존 자리에서 물 방향 .60m), 같은 yaw 난수 3회, `float_on_water(b,.6)`. 네 번째도 반환된 메시를 원래 `sail(…, .9,.3)`에 그대로 넣는다. 침수 판단·물보라·진행 순서를 바꾸지 않는다.

## 출처와 라이선스

원본 형상과 스크립트는 이 프로젝트 직접 제작. 재질은 이미 저장소에 있는 [rough_wood](https://polyhaven.com/a/rough_wood), [mossy_rock](https://polyhaven.com/a/mossy_rock), [green_metal_rust](https://polyhaven.com/a/green_metal_rust) 2K 스캔 3종(Poly Haven, [CC0](https://polyhaven.com/license)). 원본 JPG 바이트·SHA-256은 `assets/photoreal/SOURCES.md`에, 개별 출처는 `Credits.txt`에 이미 있다. 새 텍스처·LFS 객체·외부 런타임 의존성은 없다. `fuji_slots.mtl`은 오프라인 편집용 슬롯 이름이다. MTL 자체도 기존 스캔의 색·법선·거칠기 경로를 가리키며, 게임에서는 모든 슬롯에 FujiJoinery의 도막·수면 접촉 마감을 입힌다.

### 후지 산책로 벤치: `gravel_down` 왼쪽

원본 [painted_wooden_bench](https://polyhaven.com/a/painted_wooden_bench) 스캔 형상에 후지에서만 [weathered_brown_planks](https://polyhaven.com/a/weathered_brown_planks)의 2K 나뭇결·노멀·ARM을 사용한다(둘 다 Poly Haven CC0, 이미 Credits에 기록). 원본 색 아틀라스에는 짙은 적색이 프레임 전체에 들어 있었다. 옛 색은 결합부와 마모의 밝기 기준으로만 소량 남기고, 좌판·등받이에 가로 결, 다리에는 세로 결을 입힌다. 원본 노멀과 금속·거칠기 마스크의 작은 고정물은 그대로 읽는다. 목재 2K WebP SHA 앞 16자리(색/노멀/ARM): `85946452cc89eaf9` / `b6b861ce47021c45` / `226851b17645bc1d`. 원본 GLB `bcd5d644b10ca078` (630 삼각형). 새 바이너리 없음.

`_waterfront.bench(self, Vector3(x,WALK,_shore_z(x)+3.6))`를 x=−14/+14에서 각각 한 번 호출한다. 내부에서 원래의 `scenery(...,1.6,PI,90)`를 그대로 사용하며 공용 모델·재질의 원본을 변경하지 않는다. 실제 밑면의 네 위치만 기존 GroundPatch에 작은 자국을 남긴다. 벤치 전체 아래에 검은 판이나 추가 충돌을 넣지 않는다. Godot 4.6.1 `--headless --audio-driver Dummy --script res://tools/scenery/fuji/props/BenchTrial.gd`: 두 티어 90/90, 대표 발바닥과 기존 지면의 차이 0.00~1.14 mm, 원본 배치·충돌·RNG 일치. 이는 실제 렌더 프레임·조명·그림자 품질 판정이 아니다. 정확한 눈 `(-11,2.62,16)`, 회전 `(-53°,5°,0°)`의 `gravel_down` RTX 원본과 동일 조명으로 전후 대조한다.

- v3: 잔교/교각 아래를 바닥까지 연장한 새 생성 메시, 물 아래 반사 패스 클리핑 및 젖은 목재 정반사 억제. 실제 RTX 동일 시점 승인 대기.
- v3 충돌/캐스트: 기존 `cast_blocked()`는 섬·다리·도리이·잔교(|x+24|<3, z>−1)만 검사하고 세 계류선/원경 배는 검사하지 않는다. 이번에도 배는 렌더 전용 float이며 기존 제한이 바뀌지 않는다. 원래와 동일한 ±.10rad yaw·난수 호출 수를 유지했다. 실제 rowboat.obj AABB를 2,001개 허용 각도로 회전시켰을 때 잔교 시각 바깥선(중심에서 1.11m)에 대한 최소 이격 0.148717m.
