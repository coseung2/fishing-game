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

Godot에서 `fishing_3d/project.godot`을 가져온 뒤 F5. 전체 이력이나 2D판이 필요하면 일반 클론을 쓴다. 서버 접속 없이 싱글플레이로 실행한다.

## 테스트와 배포

이하는 `fishing_3d`에서 `godot`을 PATH에 등록한 뒤 실행한다. 먼저 `godot --headless --import`, 이후 `godot --headless --audio-driver Dummy --script tests/Smoke.gd`를 실행한다. 같은 방식으로 `TechniqueTrial.gd`는 난이도 비교, `CatchTrial.gd`는 방생·보관·수족관 복원을 검사한다. `GalleryShot.gd`는 실제 그래픽 출력이 필요하다. `Shot.gd`는 연출 확인용이며 실제 전체 플레이 성공을 증명하지 않는다.

배포 빌드는 `Windows Photoreal` 프리셋 하나다. 빈 출력 폴더(저장소 안이면 `builds/exports/<커밋>/`)에 내보낸다. 예: `godot --headless --export-release "Windows Photoreal" ../builds/exports/<커밋>/Sanbit.exe`. 웹 프리셋과 웹 내보내기는 2026-12-21에 폐기해 지웠다.

### 시작 화면과 장소 굽기

게임은 `Boot.tscn`에서 시작한다. 표지 그림(`ui/art/arrival_sanbit_reservoir.webp`, 제목 화면을 그대로 찍은 것)을 보여 주는 동안 `Lake.tscn`을 읽고 첫 장소를 다른 스레드에서 짓는다. 제목 화면의 모습이 바뀌면 표지도 다시 찍는다. 헤드리스 시험은 표지 없이 바로 시작한다.

장소의 `build()`는 장면 트리 밖, 다른 스레드에서 돌 수 있다. 그 안에서 `get_viewport()`, `global_transform`, 전역 `randf()`를 쓰지 않는다(`MapBase.within()`, `_build_randf()`를 쓴다).

늘 같은 값이 나오는 무거운 계산(땅 모양, 먼 산, 낱돌 자리)은 `maps/baked/<id>.bin`에 구워 둔다(`maps/Baked.gd`). `MapBase.gd`, 장소 스크립트, 장소 JSON, `GroundPatch.gd`, `ScanHills.gd`, `ScanTrees.gd` 가운데 하나라도 고쳤거나 산줄기·조약돌 원본을 바꿨으면 다시 굽는다. 1분이 안 걸리고, 구운 결과로 다시 지어 원래와 같은지도 확인한다.

`godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --script res://tools/BakePlaces.gd`

굽지 않고 실행하면 개발 중에는 그 자리에서 계산하므로 화면은 맞고 조금 느릴 뿐이다. 내보낸 게임은 파일을 그대로 믿으므로 `BakedPlacesTrial.gd`가 오래된 파일을 걸러 낸다.

### 낚싯대 세 대, 의자, 입질 장비

`Camp.gd`가 맡는다. 1·2·3은 낚싯대, 4는 의자, 5는 손전등이다. 손에 든 낚싯대의 번호를 누르면 줄이 나가 있을 때는 거치대에 내려놓고, 아니면 집어넣는다. 손에 든 줄은 지금처럼 `Angling`이, 내려놓은 줄은 `scripts/fishing/LaidCast.gd`가 돌린다. 옮길 값은 `Camp.OF_THE_ROD`에 있으니 `Angling`에 낚싯대마다 달라야 하는 값을 더하면 여기에도 적는다. 저장하지 않는다.

입질은 문구로 알리지 않는다. 당기는 세기(`LaidCast.tug_at`) 하나에서 초릿대 끄덕임, 줄의 팽팽함, 방울, 경보기가 모두 나온다. 끄는 입질은 줄을 당기고, 떠오르는 입질(`drops_back`, 약 셋에 하나)은 줄을 늘어뜨린다. X 키로 바꾸는 장비는 `assets/BiteAlarm.gd`에 있고 지금은 무료다. 상점에서 사는 방식은 나중에 정한다.

### 데스크톱 실사화 티어

`Windows Photoreal` 프리셋은 `photoreal` 기능 태그로 Forward+를 켠다. 렌더러가 Forward+이면 `maps/Fidelity.gd`가 SSAO·SSIL·SSR·볼류메트릭 안개·부드러운 그림자와 `assets/photoreal`의 Poly Haven 2K 스캔을 켠다. 지금은 `jeju_rocks`와 `mist_valley`가 스캔을 쓰는 파일럿 맵이다. 화면 비교는 `godot --path fishing_3d --rendering-method forward_plus --audio-driver Dummy --resolution 1920x1080 --script res://tests/PhotorealShot.gd ++ <출력 폴더>`이고, 실행은 `tools/hidden.ps1`로 한다. 스캔 원본과 해시는 `assets/photoreal/SOURCES.md`.

## 지점 찾기

- Lake.gd: 입력·화면·저장·음향. Walker.gd: 캐릭터. Reservoir.gd와 assets/SetDressing.gd: 지형과 소품.
- Angling.gd → Technique.gd → scripts/fishing/FightModel.gd: 조작·대응·원본 계산. Tackle.gd와 Hud.gd: 장비 및 계기판.
- Landing.gd → CatchCard.gd → Lake.decide: 연출과 처분. Specimen.gd와 Skin.gdshader: 물고기 몸체와 움직임. scripts/data/SizeClass.gd: 크기군과 트로피. 새 어종은 FISH_GUIDE.md.
- scripts/records/HomeWater.gd: 산빛에서 놓아준 물고기의 기록·성장·다시 만남. scripts/fishing/HomeLife.gd: 식구가 늘 때 물가의 변화.
- [게임 기획](GAME_DESIGN.md) · [미술과 음향](ART_DIRECTION.md) · [에셋 복원](ASSET_PIPELINE.md) · [다음 작업](ROADMAP.md)
