# 산빛 저수지 개발 규칙

저장소 공통 규칙(브랜치·워크트리·산출물 폴더)은 [루트 AGENTS.md](../AGENTS.md)를 따른다.

먼저 [인수인계](DEVELOPMENT_HANDOFF.md)를 읽는다. 이 폴더가 독립 Godot 프로젝트다. 기존 2D판과 서버는 `archive/2d-final` 브랜치에 보존한다.

- 브라우저 우선. Compatibility / Web 단일 스레드를 유지하고 고사양 전용 효과는 대체 경로를 둔다.
- 데스크톱 실사화 티어는 `maps/Fidelity.gd`로만 분기한다. 게임 로직·씬은 하나로 두고, 렌더러(`Windows Photoreal` 프리셋의 Forward+)·환경·`assets/photoreal` 2K 스캔만 갈라진다. 웹 프리셋은 `assets/photoreal/*`을 내보내지 않는다.
- 기본 음소거를 유지한다. 자동 테스트는 `--audio-driver Dummy`를 사용한다.
- 마우스 이동 자체로 시점을 바꾼다. 플레이 중 안내 문단 대신 그래픽과 짧은 키 표시를 사용한다.
- 세이브 형식과 과거 수족관 기록을 보존한다. 테스트는 실제 세이브를 덮어쓰지 않는다.
- 대형 원본은 저장소 밖에 둔다. 출처와 라이선스를 기록하고 웹용 파일만 추적한다. Git LFS가 실제 파일을 내려받았는지 확인한다.
- 어종을 추가하거나 바꿀 때는 [어종 제작 기본 틀](FISH_GUIDE.md)을 따른다. 이미지 생성이 되는 환경인지 먼저 확인한다.
- 화면 확인은 사용자의 포커스와 마우스를 가져가지 않게 `tools/hidden.ps1`로 실행한다.
- 변경 후 관련 테스트와 실제 웹 내보내기를 확인한다. itch.io 공개와 Steam 출시는 별도 승인이 필요하다.

## 레거시 금지 규칙 (2026-12-21)

아래 방식은 "임시 땜빵"으로 판정되어 금지한다. Forward+ 데스크톱 실사화와 공통 사물에서 새로 들어오면 리뷰에서 막는다. 수치 테스트 통과만으로 시각 품질을 승인하지 않는다.

- 근접 사물·가구(의자·양동이·바구니·태클박스·아이스박스·화분·상자류)를 `BoxMesh`/`CylinderMesh` 단순 조합으로 만들지 않는다. 스캔 GLB(`assets/models/*.glb`) 또는 둥근 단면·베벨 절차 메시를 쓴다.
- Forward+ 티어에서 노멀·AO·거칠기 변화·텍스처가 없는 단색 `StandardMaterial3D`(기본 roughness .83)를 남기지 않는다. `Fidelity.scan_material`, 맵 `look.paint`/`surface` 스펙, `maps/photoreal/FinishWear.gdshader` 같은 전용 마감 셰이더를 쓴다.
- 창유리를 발광 있는 불투명 판이나 벽면 상자로 대신하지 않는다. 투명·굴절·프레넬 반사(`maps/photoreal/LodgeGlass.gdshader`)를 쓰고, 실내 뒤판은 유리 두께 밖에 둔다.
- 나무를 교차 평면 이미지(빌보드·임포스터)로 새로 만들지 않는다. 입체 줄기·가지·잎(`maps/photoreal/BankTrunks.gd`, `SolidCrown.gdshader`)을 쓴다. 기존 평면 잔존분은 전환 대상이다.
- Forward+에서 태양 고도가 너무 낮거나 그림자 거리가 멀어 바닥 접촉 그림자가 사라지는 구성을 두지 않는다. 태양 고도는 약 26° 이상, `directional_shadow_max_distance`는 72m 근처로 두고, 소품 그림자를 실제 화면으로 확인한다.
- 낚싯대·릴·찌를 단순 원통·구·판 조합과 단색 재질로 두지 않는다. `SpinningReel.gd`·`Tackle.gd`의 부품 메시와 전용 셰이더(`RodFinish`, `ReelBraid`, `ReelFinish`, `StrikeFloat`)를 쓴다.
- 실제 플레이 카메라 Forward+ 캡처 없이 "실사 도달"을 보고하지 않는다. 변경 전후 같은 시점의 비교 화면을 남긴다.
- 기존 2D판·서버(`archive/2d-final`), 폐기된 웹 우선 전제, `ocx-*` 도구 등 이전 세대 경로를 새 데스크톱 작업에 다시 끌어오지 않는다.
