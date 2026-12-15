# 산빛 저수지

Godot 4.6 기반의 싱글플레이 3D 낚시 게임입니다. 서버 없이 실행하며 웹 내보내기를 지원합니다.

## 시작하기

1. Git LFS를 설치하고 저장소 루트에서 `git lfs pull`을 실행합니다.
2. Godot 표준판에서 [fishing_3d/project.godot](fishing_3d/project.godot)을 가져옵니다.
3. 에셋 가져오기가 끝나면 F5로 실행합니다. 웹 빌드에는 에디터와 같은 버전의 내보내기 템플릿이 필요합니다.

[개발 환경과 테스트](fishing_3d/DEVELOPMENT_HANDOFF.md) · [게임 기획](fishing_3d/GAME_DESIGN.md) · [에셋 복원](fishing_3d/ASSET_PIPELINE.md) · [로드맵](fishing_3d/ROADMAP.md)

관리소에서 선착장까지 왕복하고 첫 캐스팅을 검사하려면 저장소 루트에서 아래 명령을 실행합니다. 먼저 원본 에셋을 복원하고 Godot 가져오기를 마쳐 주세요.

    godot --headless --path fishing_3d --audio-driver Dummy --script tests/HeroApproachTrial.gd

## 이전 버전

기존 2D 게임과 서버, 제작 도구는 `archive/2d-final` 브랜치에 보존했습니다. 루트의 `comfyui_workflows/`와 `docs/`는 이전 제작 과정의 참고 자료이며 3D 실행에는 필요하지 않습니다.
