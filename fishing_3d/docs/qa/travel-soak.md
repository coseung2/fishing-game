# 무작위 이동 장시간 시험

## 시험 방법

`tools/TravelSoak.gd`는 임시 저장 경로에 `Lake.tscn`을 열고, 시드별 셔플 순서로 11곳을 반복 방문합니다. 각 이동 후 0~20초 머물며 CSV에 이동 시간, 정적 메모리, 노드·고아 노드·리소스 수를 기록합니다. 각 장소를 한 순회에 한 번씩 방문하고, 시작 장소와 같은 목적지는 피합니다.

`tools/TravelSoakWatch.py`는 Godot 프로세스를 메모리 여유와 CPU 수에 맞춰 실행합니다. 이동 60초 초과, 비정상 종료, 시작·유휴 감시 시간 초과 때 시드와 로그 마지막 100줄을 `incidents/`에 저장하고 다음 시드로 재시작합니다. SIGKILL은 OOM 또는 외부 종료로 분류해 게임 비정상 종료 수에 넣지 않습니다.

시험은 CI와 같은 Godot 4.8-stable 공식 Linux x86-64 빌드와 SHA-512 검증을 사용합니다. CI 핀과 다운로드 주소는 [`ci/godot_gate.py`](../../../ci/godot_gate.py)에 있습니다. 프로젝트 임포트는 실행 전에 한 번 완료해야 합니다.

```sh
godot --headless --path fishing_3d --import
python3 fishing_3d/tools/TravelSoakWatch.py --godot /path/to/Godot_v4.8-stable_linux.x86_64
```

기본 실행 시간은 8시간입니다. CSV·전체 로그·사고별 마지막 100줄은 `builds/travel-soak/<시각>/`에만 저장되며 커밋하지 않습니다. `summary.md`는 맵별 첫 방문값과 11곳을 모두 불러온 뒤의 재방문 중앙값을 나누고, 완전 워밍업 뒤에만 100회 재방문당 메모리·노드·고아 노드·리소스 기울기를 계산합니다.

## 이번 실행 결과

8시간 실행 후 측정 결과와 실제 재현 시드를 기록합니다. 아직 실행 전입니다.
