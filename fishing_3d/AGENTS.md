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

## 에셋 제작 규칙

분야별 절차는 상세 문서를 따른다. 이 절은 모든 에셋에 공통인 기준이다.

| 분야 | 상세 문서 |
|---|---|
| 어종(모델·텍스처·카탈로그) | [FISH_GUIDE.md](FISH_GUIDE.md), [tools/fish/README.md](tools/fish/README.md) |
| 장소 실사화(스캔·나무·자연물 키트) | [tools/scenery/README.md](tools/scenery/README.md), [assets/photoreal/SOURCES.md](assets/photoreal/SOURCES.md) |
| 원본 복원·웹 변환 | [ASSET_PIPELINE.md](ASSET_PIPELINE.md) |
| 미술·음향 방향 | [ART_DIRECTION.md](ART_DIRECTION.md) |

### 출처와 라이선스
- 재사용 조건이 분명한 것만 쓴다(CC0 우선, CC BY는 표기). 출처를 모르는 이미지·모델, 실존 브랜드 로고와 상표는 쓰지 않는다.
- 들인 즉시 `Credits.txt`에 출처 주소와 라이선스를 적는다. 스캔·원본은 파일명, 바이트, SHA-256을 `SOURCES.md` 또는 `tools/originals.json`에 남긴다.
- 생성 이미지·음향은 도구, 모델, 날짜, 프롬프트를 기록한다. 직접 합성한 음향은 생성 스크립트를 커밋한다(예: 루트 `tools/synth_map_audio.py`).

### 원본과 저장소
- 원본(고해상도 JPG·EXR, 원본 GLB·FBX, 스캔 묶음)은 저장소 밖 `~/Sanbit-originals/<분야>/`에 둔다. 저장소에는 게임이 실제로 불러오는 변환본만 추적한다.
- 다시 만들 수 있는 것은 결과만 커밋하지 않는다. 절차 메시·생성기·변환 스크립트를 `tools/<분야>/`에 함께 커밋하고, 무작위 요소는 시드를 고정한다. 저장소 루트에 별도 도구 폴더를 새로 만들지 않는다.
- 새 바이너리 형식(`.bin`, `.sbpine`, 새 모델·오디오 확장자 등)은 커밋 전에 `.gitattributes`의 LFS 대상에 먼저 등록한다. 기존 비LFS `.glb`는 그대로 두되, 큰 새 모델은 LFS 경로(`assets/photoreal/nature/` 등)에 둔다.
- 검수 시트·미리보기(`tools/*/review/`)와 캡처는 추적하지 않는다. 남길 화면은 루트 규칙대로 `builds/captures/`에 둔다.

### 배치 위치
| 경로 | 내용 |
|---|---|
| `assets/models/`, `assets/materials/` | 웹·데스크톱 공통 GLB와 PBR 재질 |
| `assets/*.gd`, `assets/*.gdshader` | 낚시 장비·소품 절차 메시와 전용 셰이더 |
| `assets/photoreal/` | Forward+ 전용 2K 스캔·키트. 웹 프리셋에서 제외 |
| `maps/photoreal/` | 실사 티어 셰이더·키트 스크립트·장소 명세 JSON |
| `catch/`, `tools/fish/` | 어종 텍스처·모델과 제작 도구 |
| `maps/audio/`, `nature/` | 장소 음향과 공용 자연 텍스처·음향 |

### 예산
- 웹 공통 모델: 약 5,200 삼각형, 색 텍스처 최대 512px, 나머지 256px(gltfpack `-si -sa -noq`).
- 실사 스캔: 2K WebP, 장소당 스캔 3~4종. Godot 임포트에서 밉맵과 VRAM 압축을 켠다.
- 어종: GLB와 WebP 3장 합계 1MB 목표, 1.5MB 상한(넘으면 `--size-exception-reason`).
- 데스크톱 전용 고비용 표현은 `maps/Fidelity.gd` 분기 안에만 두고, 웹(Compatibility) 대체 경로를 함께 만든다.

### 품질과 검수
- 근접 사물은 실제 크기로 만들고 땅·손·장비와 닿는 면을 먼저 확인한다. 상자·원통 조합, 단색 재질, 평면 나무 같은 임시 방식은 쓰지 않는다(아래 "금지 규칙").
- 새 에셋은 Forward+와 Compatibility 두 렌더러로 같은 시점을 찍어 비교한다(`tests/PhotorealShot.gd`, `tools/hidden.ps1`). 수치 테스트 통과만으로 시각 품질을 승인하지 않는다.
- 셰이더를 더하면 `tools/ShaderCheck.gd`를 두 렌더러로 돌린다. 장소 에셋은 지도 목록 시험과 장소 시험, 어종은 `FISH_GUIDE.md`의 검수를 통과해야 한다.
- 카탈로그(`catalog.json`)의 행 순서는 저장 ID다. 새 행은 맨 끝에만 더하고 기존 행을 옮기거나 지우지 않는다.

## 금지 규칙

아래는 "임시 땜빵"으로 판정되어 금지한 방식이다(2026-12-21 확정). 새 작업에서 쓰지 않고, 리뷰에서 발견하면 막는다. 기존에 남아 있는 것은 전환 대상이다. 수치 테스트 통과만으로 시각 품질을 승인하지 않는다.

1. **상자·원통 소품.** 근접 사물·가구(의자·양동이·바구니·태클박스·아이스박스·화분·상자류)를 `BoxMesh`/`CylinderMesh` 단순 조합으로 만들지 않는다. 스캔 GLB(`assets/models/*.glb`)나 둥근 단면·베벨 절차 메시(`assets/Props.gd`)를 쓴다.
2. **단색 재질.** Forward+ 티어에서 노멀·AO·거칠기 변화·텍스처가 없는 단색 `StandardMaterial3D`(기본 roughness .83)를 남기지 않는다. `Fidelity.scan_material`, 장소 명세의 `look.paint`/`surface`, `maps/photoreal/`의 전용 마감 셰이더를 쓴다.
3. **가짜 창유리.** 창유리를 발광하는 불투명 판이나 벽면 상자로 대신하지 않는다. 투명·굴절·프레넬 반사가 있는 유리 셰이더를 쓰고, 실내 뒤판은 유리 두께 밖에 둔다.
4. **평면 나무.** 나무를 교차 평면 이미지(빌보드·임포스터)로 새로 만들지 않는다. 입체 줄기·가지·잎(자연물 키트의 입체 모델)을 쓴다.
5. **접촉 그림자 소실.** Forward+에서 태양 고도가 너무 낮거나 그림자 거리가 멀어 바닥 접촉 그림자가 사라지는 구성을 두지 않는다. 태양 고도는 약 26° 이상, `directional_shadow_max_distance`는 72m 근처로 두고 소품 그림자를 실제 화면으로 확인한다.
6. **단순 낚시 장비.** 낚싯대·릴·찌를 원통·구·판 조합과 단색 재질로 두지 않는다. `assets/SpinningReel.gd`·`Tackle.gd`의 부품 메시와 전용 셰이더(`RodFinish`, `ReelBraid`, `StrikeFloat` 등)를 쓴다.
7. **화면 없는 완료 보고.** 실제 플레이 카메라의 Forward+ 캡처 없이 "실사 도달"이나 시각 개선 완료를 보고하지 않는다. 변경 전후 같은 시점의 비교 화면을 `builds/captures/`에 남긴다.
8. **이전 세대 경로.** 2D판·서버(`archive/2d-final`), 폐기된 웹 우선 전제, `ocx-*` 도구를 새 데스크톱 작업에 다시 끌어오지 않는다.

새 금지 규칙은 이 절에만 추가한다. 다른 문서나 PR 설명에 따로 적지 않는다.
