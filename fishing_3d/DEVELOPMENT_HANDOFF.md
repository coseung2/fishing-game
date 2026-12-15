# 다른 PC에서 시작하기

저장소 루트 기준. Windows라면 짧은 경로에 설치하고 Git, Git LFS, Godot 4.6.1 표준판과 같은 버전의 내보내기 템플릿을 준비한다. 원본 2.16 GB는 실행이나 일반 코드 수정에 필요 없다.

```powershell
git lfs install
```
```powershell
git clone --config core.longpaths=true --branch main --single-branch --depth 1 --filter=blob:none --sparse https://github.com/coseung2/fishing-game.git
```
```powershell
cd fishing-game
```
```powershell
git sparse-checkout set fishing_3d
```
```powershell
git lfs pull --include="fishing_3d/**"
```

Godot에서 `fishing_3d/project.godot`을 가져온 뒤 F5. 전체 이력이나 2D판이 필요하면 일반 클론을 쓴다. 서버 접속 없이 싱글플레이로 실행한다. 기존 PC의 브라우저 저장 데이터는 자동 이전되지 않는다.

## 테스트와 배포

이하는 `fishing_3d`에서 `godot`을 PATH에 등록한 뒤 실행한다. 먼저 `godot --headless --import`, 이후 `godot --headless --audio-driver Dummy --script tests/Smoke.gd`를 실행한다. 같은 방식으로 `TechniqueTrial.gd`는 난이도 비교, `CatchTrial.gd`는 방생·보관·수족관 복원을 검사한다. `GalleryShot.gd`는 실제 그래픽 출력이 필요하다. `Shot.gd`는 연출 확인용이며 실제 전체 플레이 성공을 증명하지 않는다.

관리소 서쪽 문에서 선착장까지의 시각 장식과 실제 보행 회귀를 검사한다. 원본 에셋을 복원하고 가져오기를 마친 뒤 아래 명령을 실행한다.

    godot --headless --audio-driver Dummy --script tests/HeroApproachTrial.gd

성공 표식은 Hero approach: 5 round trips, 5 casts, 0 failures 이다. 실제 플레이어 캡슐로 문을 나가 선착장까지 왕복하고 첫 캐스팅의 목표가 물 위인지를 다섯 번 검사한다. 자갈길이 모든 이동 궤적을 덮는 것, 이미지의 픽셀 일치, 모바일 깊이 정밀도나 실기기 프레임 성능은 검사하지 않는다. 고정 카메라 전후 스크린샷의 시각 판독은 별도다.

빈 출력 폴더를 프로젝트 밖에 만든 다음 Web 프리셋으로 내보낸다. 예: `godot --headless --export-release Web ../web/index.html`. `python -m http.server 8097 --bind 127.0.0.1 --directory ../web` 실행 후 http://127.0.0.1:8097/ 에서 검사한다. itch.io에는 index.html이 최상단에 오도록 웹 산출물과 Credits.txt, OFL.txt를 압축한다. 개발 자료를 함께 넣지 않는다.

## 지점 찾기

- Lake.gd: 입력·화면·저장·음향. Walker.gd: 캐릭터. Reservoir.gd와 assets/SetDressing.gd: 지형과 소품.
- Angling.gd → Technique.gd → scripts/fishing/FightModel.gd: 조작·대응·원본 계산. Tackle.gd와 Hud.gd: 장비 및 계기판.
- Landing.gd → CatchCard.gd → Lake.decide: 연출과 처분. Specimen.gd와 Scales.gdshader: 물고기 몸체와 움직임.
- [게임 기획](GAME_DESIGN.md) · [미술과 음향](ART_DIRECTION.md) · [에셋 복원](ASSET_PIPELINE.md) · [다음 작업](ROADMAP.md)
