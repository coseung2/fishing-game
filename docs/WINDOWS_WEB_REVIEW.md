# Windows에서 산빛 저수지 Web 검수

**목표:** 일반 Web 빌드에서 마우스 조작, 사진 저장, 포획 기록 복원을 확인한다. 성능은 같은 커밋으로 만든 별도 검수 사본에서 잰다. Windows·Chrome·Edge 실기 결과는 아직 없다.

## 1. 검사할 버전 고르기

[통합 검수 #5](https://github.com/coseung2/fishing-game/pull/5)의 두 시점을 비교한다. 브랜치 끝을 따라가지 말고 아래 커밋을 고정한다.

| 구분 | 전체 커밋 SHA | 차이 |
|---|---|---|
| 현재 후보 | `aeab63c730c32d9104c9046ee61636093755fa49` | 이전 기준에 #2의 저장 실패 복구 개선과 #17의 재잠금 버튼·재시도·입질 안내 추가 |
| 이전 기준 | `3dc7b067a8785dd0969889397decaf76b327b144` | #2 초기 저장 복구, #3 리그 3종, #6 마우스 조작. L로 잠금 요청은 가능하지만 #17의 버튼과 응답 누락 복구는 없다. |

두 시점 모두 #8 홍채, #13 관리소 접근로, #16 수면은 포함하지 않는다. 다른 PR을 임의로 합치지 않는다.

[후보 CI 기록](https://github.com/coseung2/fishing-game/actions/runs/49679505613/job/153024687652)은 원본 LFS 252개로 Linux의 Chrome 158 소프트웨어 WebGL에서 다음 두 경로를 따로 검사했다.

- **일반 릴리스:** 게임 기동 → 클릭으로 마우스 잠금 → T로 해제하고 수족관 진입.
- **검수용 사본:** 호수 3D와 반사만 끈 상태에서 캐스팅 → 입질 → 파이팅 → 수족관 저장 → 브라우저 프로세스 재시작 → IndexedDB의 동일 기록과 수족관 물고기 움직임 확인.

**이 실행에는 내려받을 빌드가 없다.** 출처와 커밋이 확인된 일반 Web 내보내기가 없으면 아래 [준비 절차](#build)를 먼저 따른다. 축소 렌더 사본으로 실기 통과를 판정하지 않는다.

## 2. 일반 릴리스 열기

**서버 창:** 검수 도구가 있는 #18 체크아웃 루트에서 Node.js 22 이상으로 실행한다. 두 빌드의 출력 폴더, 주소, 브라우저 프로필을 섞지 않는다. 아래 기본값은 현재 후보용이다. 이전 기준은 `$Tag`를 `3dc7b067`로, `$Port`를 `8098`로 바꾼다.

```powershell
$Tag = 'aeab63c7'
$Port = 8097
$Web = Join-Path $env:LOCALAPPDATA "SanbitWebReview\web-$Tag"
node .\qa\serve-web-review.mjs "$Web" --port $Port
```

기존 내보내기를 쓴다면 `$Web`만 해당 폴더로 바꾼다. 서버가 출력한 URL과 WASM·PCK의 SHA-256을 적는다. 서버는 127.0.0.1에서만 정해진 Web 파일을 제공한다. 포트가 사용 중이면 이전 검수 서버를 닫고 다시 시작한다. 검수 중에는 서버를 유지하고 끝나면 Ctrl+C로 종료한다.

기본 전송은 원본이다. [#14](https://github.com/coseung2/fishing-game/pull/14)로 같은 내보내기의 Brotli 보조 파일과 명세를 이미 만들었다면 `--brotli`를 붙여 별도 진단할 수 있다. 검수기는 원본·복원 바이트와 해시를 대조하고 브라우저가 Brotli를 허용하지 않으면 원본을 보낸다. 운영 서버나 CDN은 변경하지 않는다.

**브라우저 창:** 다른 PowerShell 창에서 아래 코드를 실행한다. 서버와 같은 `$Tag`, `$Port`를 쓴다. Chrome을 마친 다음 `$Client`를 `Edge`로 바꿔 반복한다. 실제 설치 위치가 다르면 실행 파일 경로를 수정한다.

```powershell
$Tag = 'aeab63c7'
$Port = 8097
$Client = 'Chrome'
$Run = '01'
$Apps = @{
    Chrome = "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
    Edge = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft\Edge\Application\msedge.exe'
}
$Exe = $Apps[$Client]
$UserData = Join-Path $env:LOCALAPPDATA "SanbitWebReview\$Tag-$Client-$Run"
& $Exe "--user-data-dir=$UserData" --no-first-run --disable-sync --no-default-browser-check "http://127.0.0.1:$Port/index.html"
```

- 새 검사 때는 `$Run`을 사용하지 않은 번호(예: `02`)로 바꾼다. 재시작 복원 중에는 **같은 번호**를 유지한다.
- 로그인·동기화·시크릿 모드는 쓰지 않는다. 검수용 창에는 게임 탭 하나만 연다. 여러 탭의 동시 저장은 검증 대상이 아니다.
- 후보 주소는 `http://127.0.0.1:8097/index.html`이다. `localhost`나 다른 포트는 저장소가 다르다.

## 3. Chrome과 Edge에서 각각 검사하기

| 순서 | 조작 | 통과 조건 |
|---|---|---|
| 시작 | 제목에서 한 번 클릭하고 버튼을 누르지 않은 채 마우스를 움직인다. T로 수족관을 열고 Enter로 돌아와 L을 누른다. | 화면 가장자리에서도 시점이 돌아간다. 시작 클릭으로 충전·캐스팅되지 않는다. 수족관은 0마리다. 이미 기록이 있으면 새 검수 프로필로 처음부터 시작한다. |
| 복귀 | 마우스 잠금 상태에서 왼쪽 버튼을 누른 채 Esc를 누른 뒤 버튼을 뗀다. Enter로 복귀한다. Alt+Tab으로 창을 바꿨다가 돌아와 같은 동작도 확인한다. | 버튼을 놓아도 던져지지 않고 이전 누름이 남지 않는다. Enter 복귀는 끌기 모드다. 누른 채 충분히 움직였다 놓으면 시점만 바뀌고 던져지지 않는다. |
| 재잠금 | 낚싯대가 대기 상태일 때 L을 누른다. 후보에서는 Esc → Enter 후 `마우스 고정 (L)` 클릭, 다시 Esc → Enter 후 Tab → Enter도 확인한다. | 각 동작으로 새 잠금을 요청해도 낚싯대가 충전되거나 던져지지 않는다. 거절할 수 있는 환경에서는 거절 후 끌기로 조작하고 다시 시도한다. 거절을 재현 못 하면 해당 칸은 미검수다. |
| 입질 | 기본 자동 장력으로 선착장에서 수면을 향해 왼쪽 버튼을 약 1초 고정해 눌렀다 뗀다. | 잠금 중 입질은 눌러 감는다. 끌기 모드에서는 드래그만으로 챔질되지 않아야 한다. 움직이지 않고 톡 눌렀다 떼면 챔질되고 다시 누르면 감긴다. 필요하면 다시 던진다. |
| 사진·입수 | 첫 결과 카드에서 어종·길이·무게를 기록한다. P를 누르고 다운로드된 `Sanbit-*.png`를 실제로 연다. 카드가 돌아오면 3을 딱 한 번 누른다. | 요청 안내만으로 성공 처리하지 않는다. 사진에 해당 물고기가 보여야 한다. 저장 성공 후 자동으로 잠기지 않는다. 후보에서는 버튼 또는 L로 직접 재잠금할 수 있다. |
| 복원 | T에서 유영하는 1마리, Enter → J에서 어종과 최고 길이를 확인한다. 저장 후 몇 초 기다려 검수 브라우저를 메뉴에서 완전히 종료한다. 프로세스 종료 후 같은 실행 명령으로 다시 열어 Enter → T, 이어서 Enter → J로 확인한다. | 같은 브라우저·프로필·주소에서 유영하는 **1마리**와 첫 포획의 **어종·길이**가 그대로다. 새로고침은 재시작이 아니다. |
| 방생 | 위 복원을 마친 뒤 다른 한 마리를 잡아 2로 방생한다. | 연출 후 자동 잠금·오발이 없다. 후보의 대기 화면에서 버튼이나 L로 다시 잠글 수 있다. |

한 번이라도 오발이 있으면 실패다. 잠금 허용과 거절은 각각 기록한다. 잠금과 끌기 모드의 입질은 서로 다른 새 `$Run`에서 검사해 복원 전 저장 기록을 한 건으로 유지한다. 정확한 원시 저장값까지 대조하려면 검수 전용 프로필에서만 [#5의 읽기 전용 검사](https://github.com/coseung2/fishing-game/blob/aeab63c730c32d9104c9046ee61636093755fa49/ci/web_catch_smoke.mjs#L152-L181)를 참고한다. 첫 입수 직후와 재시작 후의 `id/cm/grams/place`가 같은 1건인지 확인한다. 화면의 최고 길이만으로 원시 무게까지 검증했다고 쓰지 않는다.

## 4. 실기 성능 판정

[로드맵 #1](https://github.com/coseung2/fishing-game/blob/f1b761befb4d24c0c800dae68b1005b155662dc0/docs/PRODUCTION_ROADMAP.md)에 따라 **기준 PC와 저사양 검증기**를 측정 전에 한 대씩 지정한다. `chrome://gpu` 또는 `edge://gpu`에서 실제 GPU 가속을 확인한다. SwiftShader, 헤드리스, 기기 에뮬레이션은 실기 결과로 세지 않는다.

1. 위 일반 릴리스의 저장 복원 검사를 마친 뒤 서버를 종료한다. [#7 고정 검수 절차](https://github.com/coseung2/fishing-game/blob/21a845cc907afd8ca8fb9170f96067d68c072565/docs/FISH_VISUAL_REVIEW.md)의 **공통 검수 사본 만들기**부터 따른다. 아래 `source-…` 작업 폴더 두 개를 나란히 두고, 같은 [VisualAudit.gd](https://github.com/coseung2/fishing-game/blob/21a845cc907afd8ca8fb9170f96067d68c072565/fishing_3d/tools/VisualAudit.gd)를 두 폴더 옆 `lake-audit-input`에 둔다. 두 사본의 `RUNNER_SHA256`이 같아야 한다. 게임 원본이나 일반 내보내기를 고치지 않는다.
2. 각 사본을 일반 릴리스와 다른 검수용 프로필로 열고 `audit=bench`, `expect=rigged`, 해당 전체 SHA와 익명 기기명을 지정한다. 실제 캔버스 버퍼는 **1280×720**이어야 한다. CSS 크기나 모니터 해상도로 대신하지 않는다. 개발자 도구는 닫고 창을 가리거나 포커스를 옮기지 않는다.
3. 기기·브라우저·커밋 조합마다 **선착장 이동, 포획 연출, 10마리 수족관**을 각각 **10초 예열 후 60초 이상씩 3회** 잰다. 9개 구간 **각각**의 p95가 기준 PC **16.7ms 이하**, 저사양 검증기 **33.3ms 이하**여야 한다. 평균으로 대체하지 않는다. `focus_ok=false`, `coverage_complete=false`, 누락·해상도 변경이 있으면 해당 측정을 다시 한다. 미측정 또는 기준 초과면 병합을 보류한다.
4. `Download visual audit`에서 받은 ZIP의 `audit.json`과 따로 실행한 `audit=photos` 결과를 구분해 보관한다. 일반 릴리스의 첫 포획 지연·콜드 다운로드 바이트·최대 메모리도 별도로 전후 기록한다. 루프백 시간은 인터넷 로딩 시간이 아니다.

선택 진단: `qa/sample-review-frames.js`는 실행 후 5초 동안 게임으로 포커스를 돌린 뒤 10초간 브라우저 화면 갱신 요청 간격을 잰다. GPU 렌더 시간이나 위 9개 측정 구간을 대신하지 않는다.

### 기록 양식

```text
커밋 / WASM·PCK SHA-256 / 원본 LFS 확인 / 전송 방식:
CPU / GPU·드라이버 / Windows·브라우저 버전 / WebGL 백엔드·가속:
CSS·실제 버퍼 / DPR·줌·Windows 배율 / 주사율·VSync / 전원 모드:
잠금 허용·거절 / Esc·Alt+Tab / 버튼·L / 끌기·챔질 / 오발 횟수:
PNG 열기 / 첫 어종·길이·무게 / 입수·복원 마릿수 / 도감 대조 / 방생:
p95 ms (각 3회): 선착장 [ , , ] / 포획 [ , , ] / 수족관 [ , , ]
첫 포획 지연 / 콜드 다운로드 바이트 / 최대 메모리:
판정(통과·실패·미검수) / 실패 재현 순서 / 비공개 보고서·화면 링크:
```

개인정보와 브라우저 프로필, 원본 로그·세이브는 공유하지 않는다. 사진·보고서·내보낸 게임을 저장소에 올리지 않는다.

<a name="build"></a>

## 준비: 일반 Web 내보내기가 없을 때

이미 권한이 있고 검사할 커밋과 필요한 LFS 객체가 모두 있는 로컬 저장소에서만 진행한다. Git, Git LFS가 필요하다. 원격에서 객체를 자동으로 가져오는 부분 복제본은 쓰지 않는다. 로컬에 원본이 없으면 중단하고 해당 버전은 미검수로 둔다. 아래는 기존 작업 폴더를 바꾸지 않고 [분리한 작업 폴더](https://git-scm.com/docs/git-worktree)에 [로컬 LFS 원본을 복원](https://github.com/git-lfs/git-lfs/blob/main/docs/man/git-lfs-checkout.adoc)한다. 네트워크에서 빌드나 에셋을 받지 않는다.

저장소 루트의 PowerShell에서 아래를 실행한다. 이전 기준은 `$Head`를 표의 이전 전체 SHA로 바꿔 한 번 더 실행한다. 기존 작업·출력 폴더를 덮어쓰지 않는다.

```powershell
$Head = 'aeab63c730c32d9104c9046ee61636093755fa49'
$Tag = $Head.Substring(0, 8)
$Root = Join-Path $env:LOCALAPPDATA 'SanbitWebReview'
$QA = Join-Path $Root "source-$Tag"
$Web = Join-Path $Root "web-$Tag"
if ((Test-Path $QA) -or (Test-Path $Web)) { throw '이미 사용된 경로입니다.' }
New-Item -ItemType Directory -Force -Path $Root | Out-Null
git cat-file -e "$Head^{commit}"
if ($LASTEXITCODE -ne 0) { throw '지정한 커밋이 없습니다.' }
$Previous = $env:GIT_LFS_SKIP_SMUDGE
try {
    $env:GIT_LFS_SKIP_SMUDGE = '1'
    git worktree add --detach $QA $Head
    if ($LASTEXITCODE -ne 0) { throw '분리 체크아웃 실패' }
} finally {
    $env:GIT_LFS_SKIP_SMUDGE = $Previous
}
if ((git -C $QA rev-parse HEAD) -ne $Head) { throw '커밋 불일치' }
git -C $QA lfs checkout "fishing_3d/**"
if ($LASTEXITCODE -ne 0) { throw '로컬 LFS 복원 실패' }
$Lfs = @(git -C $QA lfs ls-files --long --include="fishing_3d/**")
if ($LASTEXITCODE -ne 0 -or $Lfs.Count -ne 252) { throw 'LFS 개수 불일치' }
foreach ($Row in $Lfs) {
    if (-not ($Row -match '^([0-9a-f]{64}) \* (fishing_3d/.+)$')) { throw "원본 없음: $Row" }
    $Expected = $Matches[1]
    $Path = Join-Path $QA $Matches[2]
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Expected) {
        throw "LFS 해시 불일치: $Path"
    }
}
```

[Godot 4.6.1 공식 릴리스](https://github.com/godotengine/godot-builds/releases/tag/4.6.1-stable)의 표준 Windows x64 에디터와 같은 버전의 Export Templates를 쓴다. 두 파일의 `Get-FileHash -Algorithm SHA512` 결과를 아래와 비교한다. 일치한 에디터와 템플릿을 사용하고, 템플릿이 없다면 Export Template Manager의 `Install from File`로 검증한 `.tpz`를 선택한다.

| 파일 | SHA-512 |
|---|---|
| `Godot_v4.6.1-stable_win64.exe.zip` | `67c63291115c66ebe7145415b5aac235e1667e417d6cd3d1975848670a1d31cbfad111c8231cb53195bb62e6e4fde951d97aaca227736a94f93dcbf8f23b1fbb` |
| `Godot_v4.6.1-stable_export_templates.tpz` | `d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541` |

아래 `$Godot`을 실제 위치로 바꾼다. 같은 PowerShell 창에서 [일반 Web 프리셋](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_web.html)으로 내보낸다.

```powershell
$Godot = 'C:\Godot\Godot_v4.6.1-stable_win64_console.exe'
$Version = & $Godot --version
if ($LASTEXITCODE -ne 0 -or $Version -notmatch '^4\.6\.1\.stable\.official\.14d19694e') { throw "Wrong Godot: $Version" }
$Project = Join-Path $QA 'fishing_3d'
New-Item -ItemType Directory -Path $Web -ErrorAction Stop | Out-Null
& $Godot --headless --path $Project --import
if ($LASTEXITCODE -ne 0) { throw 'Godot import 실패' }
& $Godot --headless --path $Project --export-release Web (Join-Path $Web 'index.html')
if ($LASTEXITCODE -ne 0) { throw 'Godot Web export 실패' }
```

종료 코드가 0이어도 로그에 `ERROR:` 또는 리소스 누락이 있으면 중단한다. 문제가 없으면 2단계에서 해당 버전의 서버를 시작한다.
