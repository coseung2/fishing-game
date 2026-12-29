# 솔바람항 RTX 도착 진단 v2 (별도 작업트리 전용)

기준 #356 Windows 재굽기 head `41f0bf97bb1e02e85e6e038a8ad065d88e220017`, tree `b32b781296e61eed4032ae0c8f16f4d72d8993b1`. 캐시 key `05ae8209a43a3b198dea626cd36d17e07364e61482f2869b6ea1f89e63aa0f8c`, 실제 bin SHA256 `4e98f5487e9b89402ee7b8ceb1a27d151afaba9c0619f7f822bfc207ccf85011`. 실측한 v1 진단의 후속으로 동일 기준을 유지한다. 굽기/구운 파일의 수정 금지. 진단을 merge/export/deploy하지 않는다.

## 로컬 Windows RTX: 동일 격리 프로필의 1/2번째 실행을 쌍으로

새 진단 작업트리 루트, Godot 4.8.0 표준판에서 실행. `$godot`은 로컬 exe 절대 경로. import된 진단 작업트리 사용. **쌍마다** 서로 다른 빈 APPDATA/LOCALAPPDATA/TEMP/TMP를 생성하고 한 쌍의 두 **별도 프로세스**만 똑같이 사용한다. 새로운 게임 journal/settings 하위 폴더는 매번 만든다(동일 초기 화면 및 기본 그래픽 설정 재현). 엔진 user://, APPDATA/LOCALAPPDATA 및 캐시 디렉터리는 쌍 안에서 재사용한다. 절대 실제 사용자 프로필을 사용하지 않는다. `hidden.ps1`은 별도 비가시 데스크톱으로 포커스를 보호한다. 실제 RTX 실행에 `--headless` 금지.

```powershell
$godot = 'D:\Godot\Godot_v4.8-stable_win64.exe'
$root = (Get-Location).Path
$share = Join-Path $root 'builds\share\harbor-profile-4152'
New-Item -ItemType Directory -Force $share | Out-Null
$logs = @()
# 먼저 장치/파이프라인 카운터 및 자식 상세 계측 없는 wall-clock 3쌍.
$extra = @()
foreach ($i in 1..3) {
  $p = Join-Path $share ("pair-" + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force $p,"$p\Roaming","$p\Local","$p\Temp" | Out-Null
  $env:HARBOR_PROFILE_ROOT=$p
  $env:APPDATA="$p\Roaming"; $env:LOCALAPPDATA="$p\Local"
  $env:TEMP="$p\Temp"; $env:TMP="$p\Temp"
  foreach ($mode in @('cold','warm')) {
    $log = "$share\rtx-$i-$mode.log"
    pwsh -NoProfile -File fishing_3d/tools/hidden.ps1 300 $log $godot --path "$root\fishing_3d" --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --resolution 1920x1080 --windowed --script res://tools/HarborArrivalProfile.gd -- --harbor-profile --day "--pair-$mode" @extra
    if ($LASTEXITCODE -ne 0) { throw "profile failed: $LASTEXITCODE" }
    $logs += $log
  }
}
python fishing_3d/tools/harbor_profile_summary.py --paired @logs
```

별도 PowerShell 창에서 실행하고 창을 닫는다. 기존 실기가 새벽이라면 두 실행 모두 `--day`를 빼고 동일 시간대/화질/해상도/드라이버 유지. **같은 쌍에서 옵션을 바꾸지 않는다.** 정상 완료한 cold receipt가 있을 때에만 warm 허용; process exit 0 확인 후 2회차 실행. 실패/중단한 쌍은 새 폴더로 재시작한다(기존 폴더 삭제/초기화 없음). 요약기는 동일 pair ID, signature, 별도 PID, 설정 일치, 정확히 한 cold/warm을 검증하고 각각 중앙값 및 쌍내 warm−cold 중앙값을 보고한다.

### 별도 세부 코호트
기본 쌍 결과 후 필요할 때 별도 새 프로필 쌍으로 `$extra = @('--teardown-detail')`(산빛 직계 자식 signal 관찰), `@('--pipeline-counters')`(컴파일 횟수와 조회 구간의 별도 모드) 또는 `@('--gpu-counters')`(주/반사 뷰 GPU/CPU ms). 서로 다른 모드/원본 로그명을 섞지 않는다. 새 진단을 한 쌍 더 돌릴 때 별도 로그 이름/폴더 사용. GPU/파이프라인 카운터 조회 자체가 대기할 수 있어 기본 wall-clock 결과에 합치지 않는다.

## 해석
- `events_us_from_enter`는 단조 시계 마이크로초. Enter → 기존 날씨 retire / 견지 정리 / `remove_child(old)` / `old.free()`를 분리하고, 부두 재질·벽/연석/타이어·apron·개별 5척과 작업선·볼라드/시장·위판장 asset/window/model/mesh commit/attach/충돌/간판·조명·도구·소품·표시/토목/밧줄의 실제 기존 호출을 잰다. 중첩 span은 합산 금지; 인접 이벤트만 입력 반환까지 중복 없는 분해.
- LiveWater의 기존 `_exit_tree`/텍스처 분리/기존 render-thread 제출 및 실제 `_free_card` 시작/RID free 완료/끝을 기록한다. `render_callback_rows`에는 같은 카드 instance ID·스레드 ID를 남긴다. 제출→시작은 큐 지연이고 콜백 구간은 render thread의 자체 wall time이다. 동시 실행·중첩은 main 해제 시간과 합산 금지. 종료 이벤트 없음은 아직 관찰되지 않았다는 뜻이지 0ms가 아니다. WeatherLook의 기존 exit도 별도.
- `--teardown-detail`은 타이밍 전에 직계 자식 전체 class별 수를 세고, 상세 모드에서는 class당 최대 65개(처음·마지막 포함) 결정론적 표본에 signal callback을 연결하며 node/resource를 별도 보유하지 않는다. 표본 수/종류를 함께 기록한다. exiting/exited는 scene tree 경계로, C++ destructor를 가르지 못한다. 관찰 자체가 비용을 더할 수 있어 기본 쌍과 분리. native `old.free()` 전체 내부에서 메시/충돌/드라이버/worker wait의 정확한 귀속은 stock GDScript로 증명할 수 없다. 필요한 경우 별도 기존 엔진 native CPU/wait-stack trace에서 로그의 PID·Enter UTC unix와 상대 시간을 맞춘다. Godot thread ID는 프로세스 내 callback 구분에만 쓰며 Windows OS thread ID와 같다고 가정하지 않는다. 신호의 큰 인접 간격을 해당 오브젝트의 삭제 비용이라고 단정하지 않는다. 해제 순서 변경·추가 render-thread 제출·강제 sync 없음.
- `--pipeline-counters`는 Godot의 누적 canvas/mesh/surface/draw/specialization 컴파일 횟수와 각 카운터 조회 자체 소요시간을 저장한다. [Godot 공식 pipeline 문서](https://docs.godotengine.org/en/latest/tutorials/performance/pipeline_compilations.html). 구간 증가와 컴파일 활동의 상관은 볼 수 있으나 컴파일 시간·worker wait 원인을 입증하지는 못한다(비동기 작업). 별도 결과만 사용.
- 실제 Forward+에서 Enter 반환 뒤 새 `frame_pre_draw`가 시작된 첫/12번째 `frame_post_draw`까지 기록. engine draw 완료 신호이지 실제 표시/PresentMon 시각은 아니다. 숨김 데스크톱에서 draw 신호 없으면 실패. `--gpu-counters`의 latest-frame CPU/GPU ms 및 전역 frame setup CPU ms는 지연/0값 가능. [Godot RenderingServer 공식 문서](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html).
- cold/warm은 **동일한 격리 프로필의 첫/두 번째 프로세스**라는 뜻이다. 프로젝트 `.godot/shader_cache`, GPU driver/OS 파일 캐시가 다른 쌍과 공유될 수 있으므로 완전한 GPU cold라고 부르지 않는다. cache_before/after는 제한된 디렉터리 직접 항목 수의 관찰이고 바이트 내용/드라이버 cache hit는 미확인. 격리 루트 밖 OS cache는 읽지 않는다. 첫 실행 종료 후 엔진이 기록한 캐시를 그대로 재사용한다.
- 키 보존은 Estuary의 정확한 원본·계측 후 정규화 SHA 두 개를 비교하고 추가된 marker 행만 제거한 원본으로 일반 키를 계산한다. 추가 원본 변경/의존성 변경/캐시 손상은 기존 검사대로 실패. 실제 cache 6개 hit 필수. exact bin SHA 사전 확인 때문에 OS 파일 캐시가 따뜻할 수 있다.
- `--headless-validation`은 Linux Dummy 기능 확인 전용. 실제 GPU/드라이버 동작 미검증. `--baseline`은 원본 #356 소스에 두 진단 GDScript(+uid)만 복사하여 제품 marker 없는 Enter 및 draw 시간을 비교할 때 쓴다. 반드시 별도 코호트로 구분.
