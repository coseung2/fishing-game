# Godot Web 검증

> 출시 대상은 Windows 데스크톱(Forward+) 하나이며 웹 버전은 폐기했다. 아래의 Web 내보내기·Compatibility 단계는 제거 예정 레거시다. 새 작업은 이 단계를 맞추려고 웹 기능을 만들지 않는다.

`fishing_3d`의 **현재 커밋**만 검사한다. 작업 폴더의 미커밋 변경은 검사하지 않으며, `.gitattributes` 또는 `fishing_3d/` 추적 파일에 변경이 있으면 중단한다. 깨끗한 Linux x86-64 체크아웃에서 실행한다. Python 3.11 이상, Git, Git LFS, curl 필요.

```sh
# 저장소 루트. 이미 인증된 원격 저장소에서 현재 커밋의 게임 에셋만 받는다.
git lfs pull --include="fishing_3d/**"
python3 -I ci/godot_web_gate.py
```

에디터와 템플릿을 다시 받지 않으려면 [공식 4.6.1 배포본](https://github.com/godotengine/godot-builds/releases/tag/4.6.1-stable)의 `Godot_v4.6.1-stable_linux.x86_64.zip`과 `Godot_v4.6.1-stable_export_templates.tpz`를 같은 폴더에 두고 `--archives /절대/폴더`를 붙인다. 두 경우 모두 고정한 SHA-512와 비교한다. LFS 객체가 부족하면 다운로드 전에 실패한다.

## 실행 범위

1. 현재 커밋의 게임 파일만 임시 폴더에 복사한다. LFS 포인터마다 크기와 SHA-256을 실제 내용과 대조한다. 대체 에셋이나 과거 `.godot` 캐시를 쓰지 않는다.
2. Godot 표준판 `4.6.1.stable.official.14d19694e`로 임포트하고 기본 장면을 기동한다. 임시 사용자 폴더를 써서 기존 세이브와 분리한다.
3. `fishing_3d/tests`에서 `## CI: <정규식>` 줄이 있는 테스트를 모두 실행한다. 각 종료 코드, 그 정규식에 맞는 성공 문구, 엔진 오류(`ERROR:` 포함)를 함께 검사한다.
4. `--shaders`를 붙이면(CI는 붙인다) 가상 화면(`xvfb-run`)과 Mesa 소프트웨어 렌더러(lavapipe, llvmpipe)로 `fishing_3d/tools/ShaderCheck.gd`를 Forward+와 Compatibility에서 한 번씩 돌린다. 프로젝트의 `.gdshader`를 모두 컴파일해 그려 보고, 첫 줄 근처에 `// renderer: forward_plus`가 있는 파일은 Forward+에서만 그린다. 헤드리스 시험은 셰이더를 컴파일하지 않으므로 셰이더 오류는 이 단계에서만 잡힌다. 로컬에서는 `xvfb`, `xauth`, `mesa-vulkan-drivers`, `libvulkan1`, `libgl1-mesa-dri`, `libgl1`, `libegl1`, `libglx-mesa0`이 필요하다. 게이트는 셰이더 파일 수를 직접 세어, Forward+는 모두 그리고 Compatibility는 Forward+ 전용 파일만 건너뛰었는지 확인한다.
5. 실제 Web 릴리스 프리셋으로 내보내고 단일 스레드 설정과 HTML, JS, PCK, WASM 산출물을 검사한다. PCK 점검 도구가 포함되면 전용 단위 테스트와 익스포트한 `index.pck` 전체 페이로드 MD5를 검사하고 `res://tools/`, `res://maps/photoreal/`, `res://assets/photoreal/` 중 하나라도 들어 있으면 실패한다(데스크톱 실사 티어 파일이 웹으로 새지 않게). 누락·미해석 리맵 수는 진단 정보로만 기록한다. 임시 폴더는 종료 시 지운다. 배포 및 외부 업로드 없음.

## 테스트를 검사에 넣는 방법

테스트 파일 둘째 줄에 성공을 증명하는 출력을 정규식으로 적는다. 여러 줄이면 모두 맞아야 한다.

```gdscript
extends SceneTree
## CI: (?m)^Cast depth: 35 checks, 0 failures$
```

이 스크립트는 고치지 않는다. 여러 PR이 같은 목록 한 줄을 고치며 충돌하던 문제를 없애기 위해서다. 게이트는 이 줄이 있는 테스트가 `MIN_TRIALS`보다 적으면 실패한다. 테스트를 지울 때만 이 값을 함께 줄인다.

같은 저장소에서 `main`으로 보내는 관련 변경 PR의 기본 병합 결과를 검사한다. 초안 PR도 포함한다. 워크플로 파일이 기본 브랜치에 들어간 뒤에만 수동 실행할 수 있다. 서로 다른 PR을 한꺼번에 검사하려면 검증할 커밋들과 이 워크플로를 함께 담은 별도 통합 브랜치에서 초안 PR을 연다. 다른 PR을 자동으로 합치지 않는다. 버전이 바뀌면 해당 통합 커밋도 갱신해야 한다.

초록 체크는 실제 브라우저에서의 플레이, IndexedDB 재시작 복원, 화면 품질, 기기별 프레임 성능을 보증하지 않는다. 이 항목은 별도 실기기 검증이 필요하다.
