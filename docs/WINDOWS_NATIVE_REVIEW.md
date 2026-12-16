# 산빛 저수지 Windows 네이티브 검수 인계

이 문서는 **나중에 별도 승인된 소유자 전용 Windows x64/GPU 테스트 환경**의 검수 담당자용이다. 사용자 PC를 연결하거나 프로그램을 설치·실행하도록 요청하지 않는다. 지금은 다운로드, 실행, 패키징, 업로드, 병합, 배포를 하지 않는다. 이 문서는 [#18의 브라우저 검수](https://github.com/coseung2/fishing-game/blob/76386f1b20828d6b81d6ffcfe2d2272983316837/docs/WINDOWS_WEB_REVIEW.md)를 변경하지 않는다.

## A. 이미 인계된 #21: 원본 확인만

[납품 기준 #21](https://github.com/coseung2/fishing-game/pull/21)의 읽기 전용 원본을 사용한다. 새로 내려받거나 재배포하는 작업은 아니다. 조각을 받은 경우 기존 파일 위가 아닌 새 비공개 임시 경로에만 결합한다.

| 증거 | 확인값 |
|---|---|
| Git 커밋 / 프로젝트 트리 | `6992d7fcb0159a3ac63035e4422350120cc5d6df` / `ffe7c202e1466c0008b71d9b47f93b33f6a4cd88` |
| `SanbitReservoir-Windows-x64.zip` | 106,978,313 바이트 / SHA-256 `22a28c855b9f37eb6ea6cdd56cc27ec4a0d4f7231bbc2e1d56611384ea7ec05d` |
| `SanbitReservoir.exe` | SHA-256 `6a0266cb7571aa4d437a32094acd353f020c77dcf7ff5a3305ae45d0609e5c20` |
| `SanbitReservoir.pck` | SHA-256 `9bbe2c1029efe59eb6dcf3da45c3c5eff63d77f267d20d321f1df5ac2f0f4471` |

`Get-FileHash -Algorithm SHA256` 등으로 ZIP 바이트를 먼저 확인한다. 일치해야만 [원본 검수 코드](https://github.com/coseung2/fishing-game/blob/6992d7fcb0159a3ac63035e4422350120cc5d6df/ci/release/windows_release.py)의 `RELEASE_PACKAGE`와 같은 12개 항목인지 점검하고, 링크·절대 경로·상위 경로·중복 항목 없이 비어 있는 개인 검수 폴더에 푼다. 두 파일의 실제 해시와 `BUILD.json`의 커밋·트리 및 `SHA256SUMS.txt`를 대조한다. 이 경로의 산출물은 확인 기록뿐이다. [#21의 과거 Windows 결과](https://github.com/coseung2/fishing-game/actions/runs/49706902297/job/153117650034)는 이 정확한 버전에만 해당하며, 자유 시점·수족관 꾸미기나 현재 빌드를 인증하지 않는다.

## B. #27 재빌드: 새로 만든 그 바이트를 검수

1. **소스·도구.** 승인된 로컬 원본이 모두 있는 별도 읽기 전용 기준에서 `c41fa3ecd9ebd761db873f991c7e0851a29c7103`을 고정한다. 루트 트리 `2164d438de0f5226dcbdcb818ef5bc5cae229be6`, `fishing_3d` 트리 `23017913858fe627d09884bd71cfd4f8c691c696`, `.gitattributes` 블롭 `051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45`을 확인한다. 기준은 #26과 승인된 #22 음소거·#25 송어 보정만 합친 버전이다. #23이나 상점 등 다른 PR은 섞지 않는다. 원본 318개 전부를 대조한다. 그중 LFS 252개는 각 포인터의 SHA-256·길이와 합계 9,777,434바이트, 나머지는 **GLB 60, BIN 5, TTF 1**의 #21 원본 Git 블롭과 일치해야 한다. 포인터, 대체 미디어, 누락을 허용하지 않는다.
2. **새 내보내기.** 이미 승인·준비된 공식 Godot Windows x64 `4.6.1.stable.official.14d19694e`와 같은 버전의 공식 release templates를 쓴다. 검증된 [공식 배포 아카이브](https://github.com/godotengine/godot-builds/releases/tag/4.6.1-stable)와 [고정 아카이브·멤버 해시](https://github.com/coseung2/fishing-game/blob/c41fa3ecd9ebd761db873f991c7e0851a29c7103/ci/release/windows_release.py)를 기준으로 삼는다. 원본 체크아웃을 열지 말고 아래 경로 안전 조건을 통과한 별도 빌드 프로필·사본에서만 import한다. [고정 `Windows Standalone` 프리셋](https://github.com/coseung2/fishing-game/blob/c41fa3ecd9ebd761db873f991c7e0851a29c7103/ci/release/windows-preset.cfg)을 **사본**에만 추가해 Release를 빈 출력 폴더로 내보낸다. 공식 x64 EXE와 별도 PCK를 같은 폴더에 두고 새 SHA-256·길이를 적는다. `copy_verified`, `godot_gate`, `media_inventory`는 검증 기준이다. `windows_release.py`와 [수족관 게이트](https://github.com/coseung2/fishing-game/blob/c41fa3ecd9ebd761db873f991c7e0851a29c7103/ci/qa/windows_aquarium_gate.py)의 호스팅용 진입점을 PC에서 실행하지 않는다. 리소스 오류, 활성 import/remap 누락, PCK 페이로드 검증 실패, 게임 훅이나 QA·저장 파일 혼입은 중단 사유다. 318개 모두 직접 또는 해석된 활성 import로 포함되어야 한다. 에디터 검사 `AQUARIUM_DECOR_TRIAL` 105/0, `AQUARIUM_FEATURE_TRIAL` 231/0은 별도 소스 증거다.
3. **같은 바이트를 끝까지 유지.** 실제 플레이와 두 번의 종료 전후에 그 EXE·PCK 해시를 확인한다. 기존 #21/이전 PCK 또는 다른 내보내기 바이트를 끼워 넣지 않는다. [c41의 호스팅 Windows 통과](https://github.com/coseung2/fishing-game/actions/runs/49736594829/job/153215058611)는 그 실행의 증거이며 보관 ZIP은 없다. [#34](https://github.com/coseung2/fishing-game/actions/runs/49745890956/job/153245316448)도 예열에서 멈춰 패키지를 내지 않았다. 새 빌드를 패키징하려면 새 바이트가 아래 검수를 전부 통과하고 별도 비공개 패키징 승인을 받아야 한다. 배포는 이 검수의 범위가 아니다.

### 부팅 전 경로 확인: 불명확하면 실행 금지

- 전용 비개인 검수 계정/격리 환경에서 **빌드와 플레이 각각 빈 일회용 경로**를 잡는다. 플레이 계정에서 이용자 저장 위치에 접근할 수 없어야 한다. 실행 전에 실제 자식 환경의 `APPDATA`, `LOCALAPPDATA`, `USERPROFILE`, `TEMP/TMP`, `HOME`을 이 검수 루트의 절대 경로로 고정한다. 경로의 각 부모와 대상에 심볼릭 링크·정션·재분석 지점, 외부 공유·동기화 경로가 없어야 한다. 전역 환경을 바꾸지 않는다. **사람의 평소 프로필에서 안전 여부를 시험하지 않는다.**
- 프로젝트 이름은 `Evening Angler`이며 예상 위치는 `<QA APPDATA>\Godot\app_userdata\Evening Angler`다. [Godot 4.6.1 Windows 경로 구현](https://github.com/godotengine/godot/blob/4.6.1-stable/platform/windows/os_windows.cpp#L2252-L2261)은 예상값의 근거일 뿐이다. [`user://` 폴더는 엔진이 자동 생성](https://docs.godotengine.org/en/4.6/tutorials/io/data_paths.html#accessing-persistent-user-data-user)하므로, 승인된 경로 전용 검증도 먼저 위 격리를 적용한 뒤에만 한다. 같은 버전·설정과 동일한 자식 환경에서 엔진이 실제로 해결한 `OS.get_user_data_dir()`와 `ProjectSettings.globalize_path("user://")`의 **정규화한 절대 경로**가 모두 예상값과 같고 검수 루트 안인지, 게임 씬·저장 I/O 전에 확인한다. 기존 호스팅 스크립트의 실행 후 디렉터리 확인이나 환경 변수 출력만으로는 대체할 수 없다. 이 증거를 승인된 읽기 전용 방법으로 확보할 수 없거나 경로가 다르면 **중단**한다. 개인 저장을 열거나, 경로·세션 소유권을 우회하는 플래그를 쓰지 않는다.
- 첫 플레이 전에 그 **검수 폴더만** 비어 있는지 확인한다. 정상 실행과 재실행은 같은 확인된 자식 환경·작업 폴더로 한 창씩 한다. Explorer에서 더블클릭하면 검수 환경을 잃을 수 있다. **P 사진 저장은 누르지 않는다.** Windows Pictures 경로는 `user://`와 다르다. 플레이와 경로 검수 중 다른 사람의 창, 저장, 로그, 사진을 열지 않는다.

### 모든 검수를 실제 키보드·마우스로

1. 정상 Release 창 한 개에서 제목 → **Enter**, **W 한 번**으로 선착장의 실제 이동을 본다. **R**로 조준을 복구해 왼쪽 버튼을 눌러 충전하고 놓아 던진다. 입질을 확인하고 눌러 챔질·감기, 결과 카드가 뜨면 **3 한 번**으로 입수한다. 카드의 어종·길이·무게와 새 검수 `reservoir_demo_v1.json`의 유일한 `id/cm/grams/place` 행 및 SHA-256을 대조한다.
2. **T**로 들어가 유영하는 물고기 한 마리를 본다. **W/D**와 마우스 오른쪽 버튼 드래그로 실제 카메라가 각각 바뀌며, 각 이동 후 **R**로 홈 구도로 돌아오는지 본다. **E → 3 → ← → ↑ → R → Enter**로 유목 한 개를 배치한다. `aquarium_decor_v1.json`의 유일한 항목이 `wood`, 셀 `(-1,-1)`, 회전 `1`이며 포획 파일이 그대로인지 확인한다. **Esc** 한 번은 편집만 닫고, 다시 **Esc**는 일시정지, **Enter**는 저수지로 돌아가야 한다.
3. 게임을 정상 종료하고 첫 프로세스가 끝난 뒤 동일한 격리 환경·EXE/PCK로 새 프로세스를 연다. **Enter → T**로 같은 유목과 실제 움직이는 물고기를 확인한다. 두 저장 파일의 SHA-256이 첫 기록과 같아야 한다. 수치·시각 증거·프로세스가 모두 일치해야 통과다. 게임 입력 자동 주입, 개발용 표시, 축소 렌더, 저장 시드, 다른 창/게임의 결과로 대체하지 않는다.

**중단표:** 승인/도구/유저 경로/원본 해시 미확인, 오류나 저장 경로 혼입, 포커스·소유권 불명, 실제 동작/유영/재시작 또는 저장 해시 불일치, EXE/PCK 변경 중 하나라도 발생하면 실패·미검수와 첫 사유만 기록한다. 통과 표시, ZIP 생성, 업로드를 하지 않는다. 보고서는 승인된 커밋·트리, 엔진·EXE/PCK 해시, 원본 수, 실제 렌더러·오디오 경로, 단계별 결과·새 검수 저장 해시만 담는다. 개인 경로, 원본 저장, 화면 원본은 공유하지 않는다. 호스팅의 Dummy 오디오는 스피커 재생 증거가 아니다. 물리 스피커·기기 FPS·다중 창 안전성은 별도 실기 검수 전 미확인이다. 한 창만 사용한다.

[#35 포인트 개발 검수](https://github.com/coseung2/fishing-game/blob/70993c1bd4388798948e22143b7f3d33a95cf3d4/ci/qa/points_native/README.md)는 별도의 소스/개발 경로다. 이 Windows 검수는 포인트 기능을 켜거나 브라우저 구매 흐름을 증명하지 않는다.
