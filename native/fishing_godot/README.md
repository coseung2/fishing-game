# Windows용 Rust 낚시 연결

Godot 4.6 표준판 x86_64, Rust stable MSVC와 C++ 빌드 도구가 필요하다. Godot을 닫고 저장소 루트에서 다음을 실행한다. `godot`은 로컬 Godot 콘솔 실행 파일로 대체할 수 있다.

```powershell
pwsh -NoProfile -File native/fishing_godot/build.ps1
godot --headless --audio-driver Dummy --path fishing_3d --import
godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/RustFightTrial.gd ++ --rust-fight
godot --path fishing_3d --rendering-method forward_plus
```

DLL과 확장 등록 파일은 빌드 후 `fishing_3d/native`에 생성되며 Git에는 넣지 않는다. 새 체크아웃에서는 빌드와 임포트를 먼저 한다. 내보내기도 빌드·임포트 이후에 진행한다. 확장 없는 체크아웃에서는 기존 게임 경로를 사용한다. Windows 실행 시 산빛에서 찌(기본·얕게·깊게)로 붕어·중위도 잉어·큰입배스를 챔질하면 자동으로 Rust를 사용한다. `++ --classic-fight`는 기존 기본 모드, `++ --tug-fight`는 기존 실험 모드다. 헤드리스에서는 `++ --rust-fight`가 있어야 활성화된다.

왼쪽 버튼 감기, 오른쪽 또는 Space 들기, 휠 위/아래 드래그 강화/완화, [ / ] 기본 감기 속도 조절(50~150%, 10% 단위), Shift+감기 1.8배, 좌우 동시 입력으로 들면서 감기, V 베일 전환. 소리는 첫 실행에 켜지고 M으로 끄고 켠다. 왼쪽 세로 장력계와 휠 조작 때 나타나는 드래그 값으로 구분할 수 있다.

물리는 60Hz다. 투척 기준 우측·전방 좌표를 +X·−Z로 변환하고 물고기 위치와 수심을 반대로 변환한다. 기존 장비 한계와 추진력은 kgf에서 N으로 한 번만 바꾼다. 수심은 착수 지점 고정이며 유속은 0이다. 16구간 굽힘을 12구간 1인칭 장비의 상하 각도에 매핑한다. 화면의 낚싯줄은 기존 가이드와 물고기 입술 연결을 유지하며 물리 질점 전체를 그대로 그리지 않는다. 시험은 투척 후 물림까지 진행한 뒤 어종·크기·시드를 지정한다. 첫 세 싸움은 신호, 마지막은 실제 포획 화면 진입과 임시 기록까지 확인한다.
