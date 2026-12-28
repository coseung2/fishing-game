# Godot 데스크톱 검증

`fishing_3d`의 **현재 커밋**만 검사한다. 작업 폴더의 미커밋 변경은 검사하지 않으며, `.gitattributes` 또는 `fishing_3d/` 추적 파일에 변경이 있으면 중단한다. 깨끗한 Linux x86-64 체크아웃에서 실행한다. Python 3.11 이상, Git, Git LFS, curl 필요.

```sh
# 저장소 루트. 이미 인증된 원격 저장소에서 현재 커밋의 게임 에셋만 받는다.
git lfs pull --include="fishing_3d/**"
python3 -I ci/godot_gate.py
```

에디터와 템플릿을 다시 받지 않으려면 [공식 4.8 배포본](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable)의 `Godot_v4.8-stable_linux.x86_64.zip`과 `Godot_v4.8-stable_export_templates.tpz`를 같은 폴더에 두고 `--archives /절대/폴더`를 붙인다. 두 경우 모두 고정한 SHA-512와 비교한다. LFS 객체가 부족하면 다운로드 전에 실패한다.

## 엔진 기준과 롤백

개발 기준은 Godot 4.8 stable이다. Windows 에디터와 Linux CI 에디터는 같은 공식 빌드를 사용하고, 두 OS의 템플릿은 같은 표준판 TPZ에 들어 있다. 게임의 배포 대상은 바뀌지 않는다. CI는 TPZ의 버전이 `4.8.stable`인지 검사한 뒤 Windows x86-64 템플릿만 사용한다. Linux 게임 프리셋이나 자동 배포는 추가하지 않는다.

4.6 비교나 롤백은 기존 작업 폴더를 덮지 말고 전환 직전 커밋 `457d54fcfd1abbfe39dc482029628cc2f6ecfedd`의 별도 워크트리에서 한다. 그 커밋의 CI는 4.6.1 에디터/템플릿/SHA-512를 사용하며, 로컬 4.6.2 비교 시에도 같은 버전의 표준 에디터와 템플릿을 짝지어 쓴다. 각 엔진의 `.godot`, Mesa 캐시, 내보내기 폴더 및 시험 사용자 데이터를 분리한다. 기존 세이브를 덮거나 4.8 생성물을 4.6 작업 폴더에 복사하지 않는다. 4.8 게이트의 `--import-cache`는 빈 전용 폴더 또는 같은 공식 빌드 표식이 있는 게이트 캐시만 받는다. 기존 캐시를 지우지 말고 새 폴더를 지정한다.

전환은 로딩 3초 달성 판정이 아니다. 실제 Windows Forward+ 시작·왕복 입력 및 화면·수면·낚시·저장 재진입과 선택적 Rust DLL은 별도로 확인한다. Rust의 기존 4.6 API 최소 버전은 에디터 버전 고정값이 아니므로 바꾸지 않는다.

## 실행 범위

1. 현재 커밋의 게임 파일만 임시 폴더에 복사한다. LFS 포인터마다 크기와 SHA-256을 실제 내용과 대조한다. 대체 에셋은 쓰지 않는다. 과거 `.godot` 캐시도 기본으로는 쓰지 않으며, `--import-cache <폴더>`로 이름을 준 폴더만 작업 사본에 복사해 이어 쓰고, 실행이 끝나면 그 폴더로 새 `.godot`을 되돌려 둔다. Godot은 임포트한 파일마다 원본 해시를 대조하므로 다른 커밋의 캐시는 바뀐 것만 다시 임포트하는 데 그친다.
2. 바다 너울(`SWELL_*`)과 물선(`SWASH_*`) 상수가 셰이더와 GDScript에서 같은지 본다.
3. Godot 표준판 `4.8.stable.official.6b1d9928d`로 임포트하고 기본 장면을 기동한다. 임시 사용자 폴더를 써서 기존 세이브와 분리한다.
4. `fishing_3d/tests`에서 `## CI: <정규식>` 줄이 있는 테스트를 모두 헤드리스로 실행한다. 각 종료 코드, 그 정규식에 맞는 성공 문구, 엔진 오류(`ERROR:` 포함)를 함께 검사한다. 헤드리스에서는 `Fidelity.photoreal()`이 거짓이라 평범한 모습으로 돈다.
5. `--shaders`를 붙이면(CI는 붙인다) 가상 화면(`xvfb-run`)과 Mesa 소프트웨어 렌더러(lavapipe)로 `fishing_3d/tools/ShaderCheck.gd`를 Forward+에서 돌린다. 프로젝트의 `.gdshader`를 모두 컴파일해 그려 보고, 게이트가 직접 센 파일 수와 그린 수가 같은지 확인한다. 헤드리스 시험은 셰이더를 컴파일하지 않으므로 셰이더 오류는 이 단계에서만 잡힌다. 로컬에서는 `xvfb`, `xauth`, `mesa-vulkan-drivers`, `libvulkan1`, `libgl1-mesa-dri`, `libgl1`, `libegl1`, `libglx-mesa0`이 필요하다. `--look <폴더>`를 함께 주면 어종·자연물 키트·장소 키트·UI 검수 시트를 PNG로 남긴다(CI의 `look` 아티팩트).
   - ShaderCheck는 프로젝트 기본 창(1280x720, 16:9) 대신 `--resolution 640x360`으로 돌린다. 이 스크립트는 창 크기를 스스로 정하지 않고, 카메라는 세로 화각만으로 쿼드를 화면에 맞추므로 같은 16:9 화면의 모든 쿼드와 캔버스 타일이 그대로 화면에 남고 채우는 픽셀만 1/4이 된다(2D 캔버스는 `canvas_items` 스트레치라 창 크기와 무관하게 1280x720 단위 그대로). 미리보기 시트들은 PNG 규격을 위해 각자 뷰포트 크기를 정하므로(2000x1000 등) 이 옵션을 붙이지 않는다.
6. `Windows Photoreal` 프리셋으로 내보내고 `EveningAngler.exe`(PE)와 옆의 `EveningAngler.pck`가 생겼는지 검사한다. 임시 폴더는 종료 시 지운다. 배포 및 외부 업로드 없음.

## 나눠 돌리기와 캐시

- `--only tests`는 버전 확인·임포트·기본 장면 기동·게이트 시험·수족관 안내 시험만, `--only shaders-export`는 버전 확인·임포트·셰이더 검사·검수 시트·해안 물선 검사·Windows 내보내기만 돌린다(`--shaders`를 함께 준다). 옵션을 주지 않으면 예전처럼 전부 돌린다.
- CI(`.github/workflows/godot-desktop.yml`)는 `trials`와 `shaders-look-export` 두 작업을 나란히 돌리고, 둘 다 `needs`로 기다리는 초경량 `verify` 작업이 초록이어야 전체 `verify` 체크가 통과한다.
- `--import-cache <폴더>`: 그 폴더의 `.godot`을 작업 사본에 복사해 시작하고, 끝나면 새 `.godot`을 그 폴더로 되돌린다. CI는 `fishing_3d/.godot`을 `actions/cache`로 이어 쓰며, 키에는 Godot 버전과 `git ls-tree -r HEAD -- fishing_3d` 전체(에셋 LFS 포인터 해시·`.import`·메타·셰이더·`project.godot` 포함)의 해시, `restore-keys`가 들어간다.
- `MESA_SHADER_CACHE_DIR`을 정해 두면 게이트가 모든 Godot 실행에 그대로 넘긴다(게이트는 `HOME`을 임시 폴더로 바꿔 실행하므로 기본 위치라면 캐시가 함께 지워진다). CI는 `.cache/mesa_shader_cache`를 셰이더 원본·`project.godot` 해시 키로 `actions/cache`에 보관한다.

## 테스트를 검사에 넣는 방법

테스트 파일 둘째 줄에 성공을 증명하는 출력을 정규식으로 적는다. 여러 줄이면 모두 맞아야 한다.

```gdscript
extends SceneTree
## CI: (?m)^Cast depth: 35 checks, 0 failures$
```

이 스크립트는 고치지 않는다. 여러 PR이 같은 목록 한 줄을 고치며 충돌하던 문제를 없애기 위해서다. 게이트는 이 줄이 있는 테스트가 `MIN_TRIALS`보다 적으면 실패한다. 테스트를 지울 때만 이 값을 함께 줄인다.

같은 저장소에서 `main`으로 보내는 관련 변경 PR의 기본 병합 결과를 검사한다. 초안 PR도 포함한다. 워크플로 파일이 기본 브랜치에 들어간 뒤에만 수동 실행할 수 있다.

초록 체크는 Windows 실기에서의 플레이, 화면 품질, 기기별 프레임 성능을 보증하지 않는다. 이 항목은 Windows에서 Forward+로 따로 확인한다.
