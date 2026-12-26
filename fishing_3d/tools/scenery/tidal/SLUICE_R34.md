# 노을 갯골 갑문 R34 | 로컬 RTX 검증용 후보

대상: PR #294, `scenery/tidal-flat-2`의 **9173324648a66b010f9b80b0585518262f24a610**. 올리거나 머지하지 않았다. 나무배, 구동 로직, 주변 수문 설비, 공유 에셋은 이 후보 밖이다.

## 여기서 바뀌는 것
- 폭 **5.50 m**, 높이 **2.36 m** 철판의 중심선은 z **25.62**, 문턱 y **1.10**. 상단 연결발 끝 y **3.49**는 원본과 같다. 강판 실두께를 **36 → 60 mm**로 하고, 원래 붙어 있던 T형 리브·수직 격자 대신 앞·뒤 플랜지와 그 사이의 웹이 연결된 실제 **H단면 4줄**과 짧은 삼각 지지판을 제작했다. 최대 보강 깊이는 앞쪽으로 275 mm다. 판 그림/노멀로 빈 공간을 흉내내지 않는다.
- 각 용접 지점에는 양 끝이 닫힌 짧은 필릿. 원래 가이드 위치 안에서 열린 C홈, 폭이 달라지는 검사 구멍, 네 개의 턱 있는 롤러와 액슬·요크, 실물 육각 볼트·와셔, 눌린 고무의 둥근 단면과 고정띠. 원래 롤러 중심 **x±2.59 / y1.44·3.14 / z25.57**, 권양축 z**25.60**은 그대로다. 검사 구멍은 원래 볼트 밑의 강철이 남게 냈다.
- 녹이 생길 위치(끊어낸 모서리, 용접의 발과 그 아래 짧은 흘러내림, 고무 위 아래쪽 물때)를 먼저 정하고, 그 안에서만 기존 스캔이 마스크를 불규칙하게 만든다. 순수한 중앙 도막은 녹 마스크가 0이다. 롤러 접촉면·고무는 다른 거칠기와 금속성을 갖는다. 현재 평균 수면은 물받이보다 낮아 문 중간에 가상의 수면 띠를 긋지 않는다.
- 롤러와 문짝은 움직이는 물리 기계가 아니라 원래와 동일한 **경관용 정적 소품**이다. 새 충돌체 0. `TidalWorks.gd` 및 콘크리트·상판·난간·부두·기존 충돌·산포·수면·TidalMud/Shape/Near는 변경하지 않는다.

## 삼각형 (실제 임포트 메시, 단계마다 한 벌만 그려짐)

| 범위 | 변경 부분 | 변경하지 않은 상부 구동계 | 한 단계의 전체 갑문 |
|---|---:|---:|---:|
| 종전 | 16,892 | 11,132 | 28,024 |
| 새 근경, 0~18m | **8,712** | 11,132 | **19,844** |
| 새 중경, 18~42m | 5,184 | 11,132 | 16,316 |
| 새 원경, 42m~ | 1,228 | 11,132 | 12,360 |

각 그룹은 같은 bounds와 **0.45 m**의 전환 히스테리시스를 공유한다. 상부에는 기존 케이싱·권양축·핸드휠·데크 위 베어링이 들어 있다. 상부 9,288 + 1,844개 삼각형의 위치/노멀/UV를 원본과 각각 전수 대조해 동일했다. 실제 Windows 드라이버에서 LOD 전환의 시각적 튐은 아직 모른다.

## 검증 구분

- Godot **4.6.1** 정식 Linux: 실제 GLB/기존 WebP 임포트. `TidalSluiceTrial.gd` 원본 검사를 수정하지 않고 통과. 추가 LOD 검사에서 세 단계의 모든 면 방향·폐쇄 모서리·UV/노멀, H플랜지·웹/빈 공간, 가이드 홈과 검사 구멍, 각 볼트 뒷받침을 실제로 읽고 레이로 대조했다.
- 원본 및 후보를 각각 `MapCatalog.create('tidal_flat').make()`로 생성: 충돌 도형 **20**개 해시, 지형·캐스트 **6,204**점 해시, 스폰/리셋/보행/건설·모션 RNG 동일. 문짝 이외 단일 메시 **140**, MultiMesh **1,772**, 인스턴스 슬롯 **134,611**의 구성/외곽도 일치. **헤드리스 dummy는 개별 MultiMesh transform을 실제와 같이 돌려주지 않아, 그 134,611개 좌표의 GPU readback을 확인했다는 뜻은 아니다.**
- 원래 `TidalFlatTrial.gd` **29/0**. 새 3단계 형상·재질 검사 **38,016건/실패 0**. 별도로 **Boot → Lake.travel('tidal_flat') → 플레이어 스폰과 실제 Camera3D 연결**을 실행했다. 빌드는 실제 프리페치 경로, headless 시에만 스캔 티어를 명시적으로 선택했다. 사용자의 저장 데이터가 들어갈 수 있는 위치는 부팅 시험이 사전 거절한다. 원본·후보 모두 종료 단계에서 같은 Canvas 1/CanvasItem 2 및 ObjectDB 잔류 경고가 있었다. 새로 발생한 경고는 아니다.
- `evidence/geometry_compare.jpg`는 **실제 메시를 내보내 동일한 중립 조명/재질에서 만든 Blender CPU 스튜디오** 비교다. 인게임 셰이더/조명/주변 콘크리트는 아니다. 별도 격리한 가상 화면이 화면 소켓을 열지 못해 Forward+ 색·그림자 렌더, Windows RTX 실기, 1080p PresentMon p95/VRAM은 **미검증**, 시각 승인 **보류**다. 8개 셰이더 유니폼은 실제 Godot 프론트엔드에 노출됐지만 GPU 파이프라인 성공을 뜻하지 않는다.

## 재현

1. ZIP의 `README.md`에 따라 정확한 SHA의 전용 워크트리에만 적용. `python fishing_3d/tools/scenery/tidal/make_sluice_leaf.py` (표준 라이브러리만, 결정적, 외부 입력·네트워크·게임 RNG 없음). 원본 PBR은 기존 Git LFS에 있어야 한다. 추가 GLB는 ZIP에 포인터가 아니라 **실제 바이트**가 들어 있다. 폴더 전용 `.gitattributes`를 포함한다.
2. `godot --headless --audio-driver Dummy --path fishing_3d --import`
3. `godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/scenery/tidal/SluiceLodTrial.gd` 및 `TidalSluiceTrial.gd`를 같은 방식으로 실행. 전체 맵 비교는 `SluiceMapTrial.gd -- --signature=<절대 JSON 경로>`. 동일 엔진/환경에서 출력 통째로 대조.
4. 부팅 시험 전 격리 세이브 위치를 반드시 설정한다. Linux 예: `XDG_DATA_HOME="$PWD/builds/share/sluice-r34-qa/data" godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/tidal/SluiceTravelTrial.gd`. 다른 OS에서는 실제 `OS.get_user_data_dir()`에 `/sluice-r34-qa/`가 들어가는 전용 프로필만 허용한다.
5. Windows Forward+ 동일 1080p 사진: `Godot.exe --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tools/scenery/tidal/SluiceLook.gd -- --out=C:/TidalGateQA --label=after`. 기준 SHA에도 같은 촬영 스크립트 **한 파일만** 복사하여 `--label=before`로 실행한다(두 워크트리). 두 입력에 같은 해상도·날씨·시간대·노출을 유지한다. 기본 스폰을 뒤돌아본 컷, 오른쪽 비스듬한 근접, 위쪽 롤러 홈을 모두 확인한다. 추가로 실제 플레이에서 18/42m 왕복, 건조/젖은 날의 넓은 문 중앙과 고무/볼트 경계, 타이드 미러·밤 반응을 확인한다. 진짜 프레임 지표는 이 스크립트 시간 대신 Windows PresentMon/전용 VRAM 계측을 사용한다.

## 출처

모델·직접 작성한 생성기/셰이더에는 외부 모델·로고·신규 텍스처 없음. 기존 프로젝트 자산 [Poly Haven rusty_metal_02 (CC0)](https://polyhaven.com/a/rusty_metal_02) 2K Albedo/Normal GL/ARM을 재사용한다. 다운스트림 3개 WebP의 SHA는 `evidence/asset_hashes.txt`에 있다. 원본 확인: `fishing_3d/assets/photoreal/SOURCES.md`와 `fishing_3d/Credits.txt`. 형태 참고(사진 미동봉): 기존 [울진 연호지 배수문](https://www.gwanghee.co.kr/4010), [롤러게이트](https://www.gwanghee.co.kr/301050), 남양 방조제·여의도 권양기 사진 링크는 `tools/scenery/tidal/SLUICE.md` 참고. 기하 스터디는 원본 도면 복제가 아니다.

