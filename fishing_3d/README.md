# 산빛 저수지 · Godot 4.6.1

기존 2D 프로젝트와 별개로 실행하는 싱글플레이 체험판입니다. Git LFS 설치 후 `git lfs pull`을 실행하고 이 폴더의 `project.godot`을 엽니다. Web 내보내기 템플릿을 설치한 뒤 빈 출력 폴더에 `index.html`로 내보내고 HTTP 서버에서 실행하세요. itch.io에는 출력 폴더의 내용만 ZIP으로 올립니다. 스레드 및 확장은 꺼져 있습니다.

- 클릭 시작, WASD 이동, 마우스 시점, 왼쪽 버튼 캐스팅/챔질/감기, 오른쪽 확대. 파이팅 중 A/D 방향 대응, Space 들어올리기, Shift 줄 풀기. Q 회수, R 복귀, H 장력 모드, M 환경음(기본 무음).
- I 보관함, J 도감, O 조과 일지, T 수족관. 결과에서 1 보관, 2 방생, 3 수족관, P 사진. 저장은 현재 브라우저에만 남습니다.
- `assets/catalog.json`에서 web_bytes 필드가 있는 57종만 경량 GLB로 포함합니다. 나머지 6종은 고해상도 출처 정보만 있습니다. `assets/Props.gd`에 자체 소품 16종, `assets/SetDressing.gd`에 실제 배치와 시야 거리가 있습니다. `assets/materials`의 재질 11종과 모델 출처는 Credits.txt 참조. 원본 library 폴더는 필요 없습니다.
- Godot에서 `--headless --import` 후 각 `--headless --audio-driver Dummy --script tests/Smoke.gd`, `tests/TechniqueTrial.gd`, `tests/CatchTrial.gd`를 실행합니다. `--audio-driver Dummy --script tests/GalleryShot.gd`는 화면 출력 가능한 환경에서 user://에 갤러리 4장을 저장합니다.

[다른 PC에서 이어서 개발하기](DEVELOPMENT_HANDOFF.md) · [선택 사항: 원본 복원](ASSET_PIPELINE.md)
