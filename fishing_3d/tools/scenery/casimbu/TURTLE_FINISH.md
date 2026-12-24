# 카심부 강거북 재질 개선 (후보, 시각 승인 보류)

## 범위·진단

기준 SHA `134e59b74b30a693d0a2543afc09df064e605140` (이전 fb0947d와 TurtleBody 바이트 동일). 최신 여울·공용 수면 변경은 그대로 보존했다. 검수 컷에 두 마리가 보이더라도 실제 `CasimbuRiffle.gd::turtles()`는 **세 마리**를 생성한다. 세 마리의 스캔 티어에만 적용. 기존 메시의 구형 녹색 장난감 인상은 정점 색·고정 거칠기의 기존 StandardMaterial에서 비롯될 수 있다. 기존 재질도 투과를 명시한 것은 아니므로 실제 투과 여부는 단정하지 않는다. 새 셰이더는 배경 읽기, 알파/투과, 발광, 변위가 없으며 깊이를 정상 기록하는 불투명 재질이다.

기존 메시·자세·동작·접지·랜덤·공용 파일·설정·LFS 변경 없음. 셸은 실제 36×24.8×12.6cm. 기존 카라페이스 UV는 둘레와 높이 링, 사지 UV는 둘레와 길이다. 셰이더는 로컬 미터 좌표를 써 UV 늘어남을 피하고 하나의 shader에 역할 0(등딱지), 1(배딱지), 2(사지/머리/꼬리 피부), 3(기존 노란 머리 점)을 구분한다.

- 등딱지: 갈색·회올리브색의 어두운 케라틴, 5 중앙+4쌍 측면 각판 및 가장자리 테로 해부학적 영역을 나눔. 개별 각판 안 성장륜, 얇은 홈 AO와 실제 fragment normal bump, 진흙 얼룩, 둔한 황색 하단 테, roughness 0.76~0.99, metal 0/specular .12.
- 배딱지: 황갈색/흙 얼룩·판 경계, 무광.
- 피부: 회갈색·미세 3~5mm 비늘을 local triplanar 방향 가중치로 적용. 노란 점은 기존 머리 점 메시만.
- 이 홈·성장륜은 셰이더 미세 표면 요철이며 기존 실루엣을 바꾸는 기하 변형은 하지 않는다.

형태·색 참고(사진/자산 복제 없음, 절차 셰이더만 직접 작성):
- Naturalis Biodiversity Center, Turtles of the World, *Podocnemis unifilis*: <https://turtles.linnaeus.naturalis.nl/linnaeus_ng/app/views/species/taxon.php?epi=11&id=7921>. 성체 갈색/올리브/어두운 회색, 어린 개체 좁은 황색 테, 머리 반점.
- Dallas World Aquarium: <https://dwazoo.com/animal/yellow-spotted-amazon-turtle/>. 어두운 갈색 셸, 황색 배딱지, 중앙 각판의 낮은 용골.
- Honolulu Zoo: <https://www.honoluluzoo.org/yellow-spotted-amazon-turtle/>. 어두운 갈색/검정 셸 및 회색 피부.
- University of the West Indies: <https://sta.uwi.edu/fst/lifesciences/sites/default/files/lifesciences/documents/ogatt/Podocnemis_unifilis%20-%20Yellow-headed%20Sideneck%20Turtle.pdf>. 분할 각판, 성체 크기, 머리의 황색 점.

## 실제 확인

Godot 4.6.1 고정, 실제 전체 카심부 스캔맵에서 원본 GDScript A/B `TurtleFinishTrial.gd` **150/150** 통과. 3마리×10부품(30개) 메시 전체 배열 SHA 동일(위치/인덱스/노멀/UV/탄젠트/색), 각 부품 및 루트 transform, 1248 바위 삼각형 접지 fit, 기존 9개 slide 상태·시간, 두 RNG 상태 모두 동일. 자세한 수치는 `turtle_finish_checks.json`. 소스 범위 검토·GDScript 구문, shader 리소스 로드와 role 할당 통과. 단 headless dummy는 shader GPU 컴파일을 보장하지 않는다. Mesa lavapipe + Xvfb 임시 준비는 완료했으나 격리 환경 local X11 listener 생성이 불가하여 실제 Forward+ draw, shader GPU compile 및 RTX 화면 **미검증**.

원본 기준 재검증:

```powershell
git show 134e59b:fishing_3d/maps/photoreal/CasimbuTurtleBody.gd > original.gd
godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/casimbu/TurtleFinishTrial.gd -- (Resolve-Path original.gd)
```

실제 화면 검증(Local):
```powershell
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --resolution 1000x700 --script res://tools/scenery/casimbu/TurtleFinishRender.gd -- "C:/path/to/isolated-captures"
godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tools/ShaderCheck.gd
```

첫 시험은 기존/신규 실제 메시 고정 구도에 day/dim × red/blue 배경 4장을 남긴다(격리 재질 시험이지 맵 화면은 아님). 왼쪽 기존, 오른쪽 신규. 배경 변경에 몸통 내부 픽셀이 영향을 받지 않는지 확인하고 실제 맵의 기존 거북 검수 구도/조명 A/B도 촬영한다. 리뷰 시 어두운 갈색·각판·노멀 디테일·피부/황색 테가 분명하고, 녹색 플라스틱 광택과 투과 인상이 없으며 물과 바위 주변 조명이 달라져도 성립하는지 별도 판단. RTX 1080p 시각/성능 확인 전 승인 보류.
