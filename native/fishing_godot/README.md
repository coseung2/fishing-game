# Windows용 Rust 낚시 연결

Godot 4.8 표준판 x86_64, Rust stable MSVC와 C++ 빌드 도구가 필요하다. Godot을 닫고 저장소 루트에서 다음을 실행한다. `godot`은 로컬 Godot 콘솔 실행 파일로 대체할 수 있다.

```powershell
pwsh -NoProfile -File native/fishing_godot/build.ps1
godot --headless --audio-driver Dummy --path fishing_3d --import
godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/NativeLineRouteTrial.gd ++ --rust-fight
godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/NativeLineLakeTrial.gd ++ --rust-fight
godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/LineCutTrial.gd ++ --rust-fight
godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/RustFightTrial.gd ++ --rust-fight
godot --path fishing_3d --rendering-method forward_plus
```

DLL과 확장 등록 파일은 빌드 후 `fishing_3d/native`에 생성되며 Git에는 넣지 않는다. 새 체크아웃에서는 빌드와 임포트를 먼저 한다. 내보내기도 빌드·임포트 이후에 진행한다. ABI3 DLL은 장비 등급을 적용하며 ABI2 DLL은 기존 native 경로를 사용한다. 확장 없음·ABI1·알 수 없는 ABI는 챔질 전에 Classic으로 간다. ABI v2는 투척 시 확정된 릴의 줄 용량(현재 카탈로그 100m), 어종·실제 무게·강도(kgf), 중립 5개 기질값을 받는다. 손에 든 싱글 찌/바닥 낚시는 모든 장소와 160 어종을 대상으로 한다. 기존 산빛 3어종은 종전 물리 프로필·첫 물고기 경로를 유지하며, 새 경로의 첫 낚시 학습은 기존 Classic으로 유지한다. 루어, 거치·회수한 대, 견지·여러 바늘/물고기, 이빨·철사 및 수몰림 장애물 특수 경로는 기존 솔버를 유지한다. 시작 후에는 다른 솔버로 바꾸지 않는다. `++ --classic-fight`는 기존 기본 모드, `++ --tug-fight`는 기존 실험 모드다. 헤드리스에서는 `++ --rust-fight`가 있어야 활성화된다. 실제 옛 ABI2 DLL 검사는 `++ --rust-fight --expect-abi2`, ABI1/미지원은 `++ --expect-incompatible-dll`, 미설치 경로는 `++ --expect-no-native`로 별도 실행한다.

왼쪽 버튼 감기, 오른쪽 또는 Space 들기, 휠 위/아래 드래그 강화/완화, [ / ] 기본 감기 속도 조절(50~150%, 10% 단위), Shift+감기 1.8배, 좌우 동시 입력으로 들면서 감기, V 베일 전환. 소리는 첫 실행에 켜지고 M으로 끄고 켠다. 기존 장력계와 휠 조작 때 나타나는 드래그 값으로 구분할 수 있다. 스풀에서 줄이 실제 풀리는 동안 같은 도넛에 남은 줄(m)을 표시한다. 손의 낚싯대에 아직 물고기가 연결된 겨루기/연안 단계에서 Q를 0.8초 연속 누르면 긴급히 목줄을 끊는다. 짧게 누르거나 중간에 떼면 겨루기/감기는 그대로이며, 잠시 멈춤·초점 상실·다른 물고기는 새 누르기가 필요하다. 끊은 목줄은 교체해야 하고 물고기와 이미 쓴 미끼는 돌아오지 않는다. 나머지 부품의 기존 마모는 그대로 저장한다. 대기·회수·견지의 Q는 종전과 같다.

물리는 60Hz다. 투척 기준 우측·전방 좌표를 +X·−Z로 변환하고 물고기 위치와 수심을 반대로 변환한다. 기존 장비 한계와 추진력은 kgf에서 N으로 한 번만 바꾼다. ABI2의 바늘/목줄 보정은 기존과 같이 어군 스테이션 정의 낚시터에서만 적용한다. ABI3는 장비 단계와 장착 바늘의 목줄 정격을 적용하되 기존 강화줄 보너스를 낮추지 않는다. 수심은 착수 지점 고정이며 유속은 0이다. 16구간 굽힘을 12구간 1인칭 장비의 상하 각도에 매핑한다. 화면의 낚싯줄은 기존 가이드와 물고기 입술 연결을 유지하며 물리 질점 전체를 그대로 그리지 않는다. 시험은 투척 후 물림까지 진행한 뒤 어종·크기·시드를 지정한다. RustFightTrial과 NativeLineLakeTrial은 네이티브 종료 후 #320의 실제 연안·뜰채·결과 카드 경로를 검사한다.

출력에는 기존 실제 감기/풀림 속도와 현재 줄 길이 외에 `capacity`, `remaining`, `spool_bound`, `broken_part`(실제로 끊어진 메인줄/목줄) 및 `spool_out` 결과가 추가된다. 줄이 완전히 나갔다는 이유만으로 실패하지 않고, 더 풀리지 못해 실제 파단 조건에 이르렀을 때 해당 부품의 마모를 남긴다.

격리 검증(동일 ABI의 Linux 확장 또는 Windows 빌드/임포트 후):

```
godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/NativeLineRouteTrial.gd ++ --rust-fight
```

이 테스트는 실제 게임 Angling 입력과 브리지의 160어종 × 3크기, 이전 begin ABI와 기본 100m v2의 기존 3어종 프레임 일치를 검사한다. ABI2 DLL에는 `++ --rust-fight --expect-abi2`, ABI1/미지원 DLL에는 `++ --expect-incompatible-dll`, 확장 없는 사본에는 `++ --rust-fight --expect-no-native`를 붙인다. 모든 시험은 격리 스크래치/빈 사용자 프로필로 실행한다.

전체 Lake 실제 장면의 학습, 100m 바닥 채비, Camp 거치/회수, 새로운 투척, 실제 포획 신호와 내구도 파일 검증은 `res://tests/NativeLineLakeTrial.gd ++ --rust-fight`로 실행한다.

Q의 실제 물리 입력 검증은 `LineCutTrial.gd ++ --rust-fight` 및 `++ --classic-fight`로 실행한다. 이전 DLL/확장 없음에서는 위 호환성 인자를 추가한다. 스풀 여유가 남거나 물고기를 들거나 뜰채로 뜰 수 있다면 자르는 것만이 항상 유리한 행동은 아니다. 충분한 채비로 지친 물고기를 연안에 가깝게 가져왔을 때 낚싯대를 낮추고 계속 감는 회귀는 코어의 generic_spool 시험에 있다.
