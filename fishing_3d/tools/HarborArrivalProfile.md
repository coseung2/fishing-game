# 솔바람항 RTX 도착 진단 (별도 작업트리 전용)

기준 #356 Windows 재굽기 head `41f0bf97bb1e02e85e6e038a8ad065d88e220017`, tree `b32b781296e61eed4032ae0c8f16f4d72d8993b1`. 캐시 key `05ae8209a43a3b198dea626cd36d17e07364e61482f2869b6ea1f89e63aa0f8c`, 실제 bin SHA256 `4e98f5487e9b89402ee7b8ceb1a27d151afaba9c0619f7f822bfc207ccf85011`. 굽기/구운 파일의 수정 금지. 이 진단을 merge/export/deploy하지 않는다.

## 로컬 Windows RTX
아래는 새 진단 작업트리 루트, Godot 4.8.0 표준판에서 실행한다. `$godot`은 실제 로컬 exe 절대 경로. 이미 import된 진단 작업트리 사용. 매 실행마다 서로 다른 빈 APPDATA/LOCALAPPDATA/TEMP/TMP를 설정한다. 원래 Windows 프로필/세이브를 쓰지 않는다. `hidden.ps1`은 별도 비가시 데스크톱으로 실행해 사용자의 마우스와 포커스를 보호한다. 진단에는 `--headless` 금지(RTX 실제 렌더러 필수).

```powershell
$godot = 'D:\Godot\Godot_v4.8-stable_win64.exe'
$root = (Get-Location).Path
$share = Join-Path $root 'builds\share\harbor-profile-4127'
New-Item -ItemType Directory -Force $share | Out-Null
# 3개 새 프로세스: GPU 계측을 끈 실제 wall-clock 추적 우선.
foreach ($i in 1..3) {
  $p = Join-Path $share ("profile-" + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force $p,"$p\Roaming","$p\Local","$p\Temp" | Out-Null
  $env:HARBOR_PROFILE_ROOT=$p
  $env:APPDATA="$p\Roaming"; $env:LOCALAPPDATA="$p\Local"
  $env:TEMP="$p\Temp"; $env:TMP="$p\Temp"
  pwsh -NoProfile -File fishing_3d/tools/hidden.ps1 240 "$share\rtx-$i.log" $godot --path "$root\fishing_3d" --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --resolution 1920x1080 --windowed --script res://tools/HarborArrivalProfile.gd -- --harbor-profile --day
  if ($LASTEXITCODE -ne 0) { throw "profile failed: $LASTEXITCODE" }
}
python fishing_3d/tools/harbor_profile_summary.py "$share\rtx-1.log" "$share\rtx-2.log" "$share\rtx-3.log"
```

전용 PowerShell 창에서 실행 후 창을 닫으면 임시 환경변수가 원래 환경에 영향을 주지 않는다. 로컬 기존 측정이 새벽이었다면 `--day`를 빼고 동일 시간대/화질/해상도/드라이버를 유지한다. GPU 카운터는 별도 3회, 동일 명령에 `--gpu-counters` 추가 및 로그명 변경. 성능 로그는 3회 원본 전체를 보내며 GPU 카운터 ON/OFF 표본을 섞지 않는다. 프로젝트의 기본 high 설정을 기록한다. 스크립트는 제목 산빛 → 실제 장소 카드 → Enter → play로 한 번만 이동. 제목에서 60 process_frame 동안 기다려 초기 준비와 대상 맵의 입장을 분리한다. 초기에 실제 Boot 전체 경로를 측정하는 실험은 아니다.

## 해석
- `events_us_from_enter`는 같은 단조 시계의 마이크로초. 구간은 **동기 호출 wall time**이며 GPU 드라이버 대기/메시·텍스처 로딩·렌더 제출을 포함할 수 있다. 포함 구간과 하위 구간은 합산하지 않는다. 연속 이벤트 차이는 입력 반환까지의 중복 없는 분해다.
- `build.begin/end`과 `travel.add_child.begin/done` 차이에는 make 이전/이후의 scene-tree attach·ready·렌더 왕복 등 여러 작업이 포함된다. GPU 업로드만의 시간으로 해석하지 않는다.
- 실제 Forward+에서 Enter 반환 뒤 새 `frame_pre_draw`가 시작된 첫/12번째 `frame_post_draw` 이벤트까지 기록(이전 진행 중 프레임 제외). 엔진 draw 완료 신호이지 실제 디스플레이 표시/PresentMon 시각은 아니다. 숨김 데스크톱에서 draw 신호가 오지 않으면 실패로 기록한다.
- `--gpu-counters`는 주 뷰와 반사 뷰의 최신 CPU/GPU ms 및 전역 frame setup CPU ms. GPU timestamp는 프레임 지연/0값일 수 있고 물리 Present와 동일하지 않다. 카운터 조회 자체의 오버헤드를 분리하므로 기본 측정에서는 카운터를 사용하지 않는다. [Godot RenderingServer 공식 문서](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html).
- 키 보존은 Estuary의 **정확한** 원본·계측 후 정규화 SHA 두 개를 비교하고 추가한 marker 행만 제거한 원본으로 기존 키를 계산한다. 다른 소스 수정/의존성 변경/캐시 손상은 기존 검사대로 실패한다. 실제 캐시 6개 hit를 확인하는 진단이며 읽기/재굽기를 강제하지 않는다. 진단 전에 exact bin SHA를 확인하므로 파일 시스템 캐시는 따뜻할 수 있다. GPU/리소스 캐시 cold라고 부르지 않는다.
- `--headless-validation`만 허용한 Linux Dummy는 CPU 작업/기능 검증 전용이다; frame signal 대신 process_frame을 기록한다. 실제 RTX 수치로 해석 금지.
- `--baseline`은 원본 #356 소스에서 두 진단 GDScript(+uid)만 복사해 실행할 때 사용한다. 제품 marker를 요구하지 않으므로 Enter와 draw 시간만 비교할 수 있다. 같은 방법으로 3회, 동일 설정, 실제 RTX에서 계측 오버헤드를 확인한다.
