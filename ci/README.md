# Godot Web 검증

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
3. `Smoke`, `TechniqueTrial`, `CatchTrial`을 실행한다. 기록 복구, 리깅 어종, 포인터 입력, 관리소 접근로가 포함된 커밋은 각각 `CatchJournalTrial`, `SpecimenTrial`, `PointerInputTrial`, `HeroApproachTrial`까지 통과해야 한다. 각 종료 코드, 성공 문구, 엔진 오류(`ERROR:` 포함)를 함께 검사한다.
4. 실제 Web 릴리스 프리셋으로 내보내고 단일 스레드 설정과 HTML, JS, PCK, WASM 산출물을 검사한다. PCK 점검 도구가 포함되면 전용 단위 테스트와 익스포트한 `index.pck` 전체 페이로드 MD5를 검사하고 `res://tools/`가 하나라도 들어 있으면 실패한다. 누락·미해석 리맵 수는 진단 정보로만 기록한다. 임시 폴더는 종료 시 지운다. 배포 및 외부 업로드 없음.

## 통합할 기능 고정

기능과 전용 테스트 중 하나만 있으면 실패한다. 둘 다 없는 미통합 기능은 건너뛴다. 예를 들어 저장·리그·입력을 함께 검증할 때는 아래처럼 지정해 **둘 다 삭제해도** 실패하도록 한다. 접근로와 PCK 도구까지 포함하는 후보라면 `--require hero --require pck`도 붙인다.

```sh
python3 -I ci/godot_web_gate.py --require journal --require rigs --require pointer
```

`--require`는 해당 실행에서만 추가된다. 기본 워크플로는 얕은 체크아웃이라 과거 커밋을 추정하지 않는다. 기능이 `main`의 필수 조건이 되는 병합 PR에서 해당 이름을 `ci/godot_web_gate.py`의 `REQUIRED`에 함께 추가한다. 현재 journal, rigs, pointer, hero, pck를 모두 필수로 검사한다. PointerUxTrial과 AudioToggleTrial도 실행하며 Actions에서는 Node로 PointerBridgeTrial과 SaveSessionTrial을 검사한다.

같은 저장소에서 `main` 또는 `develop`으로 보내는 관련 변경 PR의 기본 병합 결과를 검사한다. 초안 PR도 포함한다. 워크플로 파일이 기본 브랜치에 들어간 뒤에만 수동 실행할 수 있다. 서로 다른 PR을 한꺼번에 검사하려면 검증할 커밋들과 이 워크플로를 함께 담은 별도 통합 브랜치에서 초안 PR을 연다. 다른 PR을 자동으로 합치지 않는다. 버전이 바뀌면 해당 통합 커밋도 갱신해야 한다.

초록 체크는 실제 브라우저에서의 플레이, IndexedDB 재시작 복원, 화면 품질, 기기별 프레임 성능을 보증하지 않는다. 이 항목은 별도 실기기 검증이 필요하다.
