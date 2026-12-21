# 산빛 저수지 개발 규칙

저장소 공통 규칙(브랜치·워크트리·산출물 폴더)은 [루트 AGENTS.md](../AGENTS.md)를 따른다.

먼저 [인수인계](DEVELOPMENT_HANDOFF.md)를 읽는다. 이 폴더가 독립 Godot 프로젝트다. 기존 2D판과 서버는 `archive/2d-final` 브랜치에 보존한다.

- 게임 로직·씬은 하나다. 실사 환경 설정(SSAO·SSIL·SSR·볼류메트릭 안개·그림자)과 스캔 재질은 `maps/Fidelity.gd`와 `assets/photoreal`에 모은다. 새 효과는 Forward+를 전제로 만든다.
- 기본 음소거를 유지한다. 자동 테스트는 `--audio-driver Dummy`를 사용한다.
- 마우스 이동 자체로 시점을 바꾼다. 플레이 중 안내 문단 대신 그래픽과 짧은 키 표시를 사용한다.
- 세이브 형식과 과거 수족관 기록을 보존한다. 테스트는 실제 세이브를 덮어쓰지 않는다.
- 대형 원본은 저장소 밖에 둔다. 출처와 라이선스를 기록하고 게임이 실제로 불러오는 변환본만 추적한다. Git LFS가 실제 파일을 내려받았는지 확인한다.
- 어종을 추가하거나 바꿀 때는 [어종 제작 기본 틀](FISH_GUIDE.md)을 따른다. 이미지 생성이 되는 환경인지 먼저 확인한다.
- 화면 확인은 사용자의 포커스와 마우스를 가져가지 않게 `tools/hidden.ps1`로 실행한다.
- 변경 후 관련 테스트와 Forward+ 실행 화면을 확인한다. Steam 등 외부 출시는 별도 승인이 필요하다.

## 플랫폼: Windows 데스크톱 하나

출시 대상은 Windows 데스크톱 하나다. `Windows Photoreal` 내보내기 프리셋과 Forward+ 렌더러를 기준으로 만든다. 웹 버전은 2026-12-21에 폐기했다. Web 내보내기, Compatibility 렌더러 화면, 웹 상점·지갑·보호 포트·저장 세션, WASM·PCK 도구가 모두 여기에 해당한다.

- 새 작업에서 웹을 고려하지 않는다. 웹 대체 경로, Compatibility 비교 화면, 웹 내보내기 확인, 웹 전용 기능을 만들지 않는다. 문서나 코드에 "웹 우선"·"브라우저"·"Compatibility 유지"라고 적혀 있으면 폐기된 내용으로 본다.
- 저장소에 남은 웹 코드·프리셋·테스트·문서·CI 단계는 제거 대상 레거시다. 제거는 별도 작업에서 한꺼번에 한다. 다른 작업 중에 지우거나 고치지 않는다.
- 제거가 끝나기 전까지 CI(`.github/workflows/godot-web.yml`)는 웹 내보내기와 Compatibility 셰이더 검사를 계속 돌린다. 새 셰이더는 첫 줄에 `// renderer: forward_plus`를 넣어 Compatibility 검사에서 빠지게 한다. CI의 웹 단계가 실패해도 웹 기능을 새로 만들어 맞추지 않는다. 실패 원인만 적어 사용자에게 알린다.

## 만들기 전에 확인: 쓰지 않는 방식

소품·가구·재질·유리·나무·조명·낚시 장비를 만들거나 고치는 작업은, **시작하기 전에** 이 표를 읽고 오른쪽 방식으로 처음부터 만든다. 왼쪽 방식은 임시라도 만들지 않는다. "일단 상자로 두고 나중에 바꾸기"를 하지 않는다. 오른쪽 방식으로 만들 수 없으면 만들기 전에 사용자에게 알린다. 기존에 남은 왼쪽 방식은 그 파일을 고칠 때 함께 전환한다.

| 만들지 않는 방식 | 처음부터 이렇게 만든다 |
|---|---|
| 근접 소품·가구(의자·양동이·바구니·태클박스·아이스박스·화분·상자류)를 `BoxMesh`/`CylinderMesh` 단순 조합으로 | 스캔 GLB(`assets/models/*.glb`) 또는 둥근 단면·베벨 절차 메시(`assets/Props.gd`의 방식) |
| Forward+에서 노멀·AO·거칠기 변화·텍스처 없는 단색 `StandardMaterial3D`(기본 roughness .83) | `Fidelity.scan_material`, 장소 명세의 `look.paint`/`surface`, `maps/photoreal/`의 전용 마감 셰이더 |
| 창유리를 발광하는 불투명 판이나 벽면 상자로 | 투명·굴절·프레넬 반사가 있는 유리 셰이더. 실내 뒤판은 유리 두께 밖에 |
| 나무를 교차 평면 이미지(빌보드·임포스터)로 | 입체 줄기·가지·잎(자연물 키트의 입체 모델) |
| 태양 고도가 낮거나 그림자 거리가 멀어 바닥 접촉 그림자가 사라지는 Forward+ 조명 | 태양 고도 약 26° 이상, `directional_shadow_max_distance` 72m 근처. 소품 그림자를 화면으로 확인 |
| 낚싯대·릴·찌를 원통·구·판 조합과 단색 재질로 | `assets/SpinningReel.gd`·`Tackle.gd`의 부품 메시와 전용 셰이더(`RodFinish`, `ReelBraid`, `StrikeFloat` 등) |
| 화면 없이 "실사 도달"·시각 개선 완료 보고 | 실제 플레이 카메라의 Forward+ 변경 전후 같은 시점 캡처를 `builds/captures/`에 남긴 뒤 보고 |
| 2D판·서버(`archive/2d-final`), 폐기된 웹 우선 전제, `ocx-*` 도구 재사용 | 현재 `fishing_3d`의 경로와 도구 |

수치 테스트 통과만으로 시각 품질을 완료로 보지 않는다. 쓰지 않는 방식을 새로 정하면 이 표에만 추가한다.

## 에셋 제작 규칙

분야별 절차는 상세 문서를 따른다. 이 절은 모든 에셋에 공통인 기준이다.

| 분야 | 상세 문서 |
|---|---|
| 어종(모델·텍스처·카탈로그) | [FISH_GUIDE.md](FISH_GUIDE.md), [tools/fish/README.md](tools/fish/README.md) |
| 장소 실사화(스캔·나무·자연물 키트) | [tools/scenery/README.md](tools/scenery/README.md), [assets/photoreal/SOURCES.md](assets/photoreal/SOURCES.md) |
| 원본 복원·변환 | [ASSET_PIPELINE.md](ASSET_PIPELINE.md) |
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
| `assets/models/`, `assets/materials/` | 공용 GLB와 PBR 재질 |
| `assets/*.gd`, `assets/*.gdshader` | 낚시 장비·소품 절차 메시와 전용 셰이더 |
| `assets/photoreal/` | 2K 스캔·자연물 키트 등 고해상도 실사 에셋 |
| `maps/photoreal/` | 실사 티어 셰이더·키트 스크립트·장소 명세 JSON |
| `catch/`, `tools/fish/` | 어종 텍스처·모델과 제작 도구 |
| `maps/audio/`, `nature/` | 장소 음향과 공용 자연 텍스처·음향 |

### 예산
- 공용 모델(`assets/models`): 기존 것은 약 5,200 삼각형, 색 텍스처 512px·나머지 256px로 가공돼 있다(gltfpack `-si -sa -noq`). 가까이서 보는 사물은 이 기준에 묶이지 말고 `assets/photoreal`에 고해상도로 둔다.
- 실사 스캔: 2K WebP, 장소당 스캔 3~4종. Godot 임포트에서 밉맵과 VRAM 압축을 켠다.
- 어종: GLB와 WebP 3장 합계 1MB 목표, 1.5MB 상한(넘으면 `--size-exception-reason`).
- 성능은 Windows에서 Forward+로 실행해 프레임 시간(1080p 기준)으로 확인한다. 웹 대체 경로는 만들지 않는다.

### 품질과 검수
- 근접 사물은 실제 크기로 만들고 땅·손·장비와 닿는 면을 먼저 확인한다. 상자·원통 조합, 단색 재질, 평면 나무 같은 임시 방식은 쓰지 않는다(위 "만들기 전에 확인" 표).
- 새 에셋은 Forward+로 변경 전후 같은 시점을 찍어 비교한다(`tests/PhotorealShot.gd`를 `--rendering-method forward_plus`로, `tools/hidden.ps1`로 실행). 수치 테스트 통과만으로 시각 품질을 승인하지 않는다.
- 셰이더를 더하면 `tools/ShaderCheck.gd`를 Forward+로 돌린다. 새 셰이더 첫 줄에는 `// renderer: forward_plus`를 넣는다. 장소 에셋은 지도 목록 시험과 장소 시험, 어종은 `FISH_GUIDE.md`의 검수를 통과해야 한다.
- 카탈로그(`catalog.json`)의 행 순서는 저장 ID다. 새 행은 맨 끝에만 더하고 기존 행을 옮기거나 지우지 않는다.
