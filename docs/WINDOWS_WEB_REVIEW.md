# Windows에서 로컬 Web 검수

이미 내보낸 Web 폴더가 있으면 **검수 도구가 있는 체크아웃**에서 이 명령을 실행한다. 설치된 Node.js 22 이상만 쓴다. npm 설치나 배포는 없다.

```powershell
node .\qa\serve-web-review.mjs "C:\경로\내보낸-web"
```

Chrome이나 Edge에서 **http://127.0.0.1:8097/index.html**을 연다. 명령 창은 켜 둔다. 종료는 Ctrl+C. 8097이 사용 중이면 이전 검수 서버를 종료한다. 다른 포트나 `localhost`는 별도의 저장소를 열므로 같은 저장 복원 테스트 도중에는 주소를 바꾸지 않는다.

검수기는 127.0.0.1에서만 듣고 내보낸 Web 파일만 제공한다. WASM은 `application/wasm`으로 보낸다. 기본은 원본 전송이다. [WASM Brotli 도구](https://github.com/coseung2/fishing-game/pull/14)로 같은 폴더에 `.br`과 명세를 이미 만들었다면 `--brotli`를 추가할 수 있다. 크기·해시와 압축을 푼 내용까지 원본과 대조한다. 브라우저가 Brotli를 허용하지 않으면 원본을 보낸다. 운영 호스트나 CDN을 설정하는 도구가 아니다.

## 검수할 버전

[통합 검수 #5](https://github.com/coseung2/fishing-game/pull/5)의 고정 SHA는 `3dc7b067a8785dd0969889397decaf76b327b144`다. #2 저장 복구, #3 리깅, #6 마우스 조작을 담았다. 원본 LFS로 Linux/Chromium의 일반 릴리스 기동과 잠금을 확인했고, 별도 렌더 제한 검수 빌드에서 포획과 브라우저 재시작 복원까지 확인했다.

#8 홍채, #13 관리소·선착장, #16 수면, #17 잠금 재시도는 **이 기준에 없다**. 추가 검수는 해당 PR이나 별도로 지정된 통합 커밋의 SHA를 새로 기록한다. 검수 중 임의로 브랜치를 합치지 않는다. Windows·Edge·실제 GPU에서는 아직 검수하지 않았다.

## Chrome과 Edge에서 각각 한 번

평소 브라우저와 다른 **검수용 로컬 프로필**을 쓰고 로그인·동기화·시크릿 모드는 쓰지 않는다. Chrome과 Edge의 프로필은 각각 따로 유지한다.

1. **처음**: 시작 화면을 클릭하고 버튼 없이 마우스를 움직인다. 화면 가장자리에서도 시점이 돌아가고, 시작 클릭만으로 낚싯대가 충전되거나 던져지지 않아야 한다. T에서 빈 수족관을 본 뒤 클릭해 돌아온다. 이미 기록이 있는 전용 프로필이면 기존 마릿수를 적는다.
2. **복귀**: 왼쪽 버튼을 누른 채 Esc를 누른다. 커서가 돌아오고 그 뒤에 버튼을 놓아도 던져지지 않아야 한다. Enter로 돌아오면 잠금 없이 왼쪽 버튼을 누르고 끌어 시점을 바꿀 수 있다. 끌기만 했을 때는 던져지면 안 된다. L로 잠금을 재요청한다. Alt+Tab을 하고 돌아와도 이전 누름이 남지 않는지 본다.
3. **포획**: 시작 선착장에서 빈 수면을 향해 왼쪽 버튼을 1초쯤 눌렀다 놓는다. 주황빛 입질 표시가 뜨면 잠금 상태에서는 누른 채 감는다. 끌기 모드에선 톡 눌렀다 뗀 다음 다시 누른 채 감는다. 초보 자동 장력 모드를 유지한다. 결과 카드에서 3, 이어서 T를 눌러 마릿수가 하나 늘고 새 물고기가 움직이는지 본다.
4. **재시작**: 저장 뒤 몇 초 기다렸다가 검수용 브라우저만 메뉴에서 종료한다. 검수 서버는 그대로 둔다. **같은 브라우저, 같은 전용 프로필, 같은 주소**로 다시 열어 T에서 같은 물고기와 마릿수를 확인한다. 새로고침은 재시작이 아니다.

실행 파일에 `--user-data-dir`을 따로 주면 평소 창을 건드리지 않는다. 아래 경로가 다르면 실제 설치 경로를 넣는다. 재시작 때도 같은 명령을 쓴다.

```powershell
$Sandbox = Join-Path $env:LOCALAPPDATA 'SanbitWebReview'
$Chrome = "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
$Edge = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft\Edge\Application\msedge.exe'
& $Chrome "--user-data-dir=$Sandbox\Chrome" --no-first-run --disable-sync --no-default-browser-check http://127.0.0.1:8097/index.html
& $Edge "--user-data-dir=$Sandbox\Edge" --no-first-run --disable-sync --no-default-browser-check http://127.0.0.1:8097/index.html
```

## 선택: 화면과 시간도 측정하기

- **해상도**: Godot 설계 해상도 1280×720, 브라우저 내용 영역(CSS 픽셀), 실제 화면 버퍼(`canvas.width × height`), 모니터 해상도는 다르다. 1280×720과 1920×1080을 비교할 때 실제 버퍼, 브라우저 줌, DPR과 Windows 배율을 적는다. DevTools에서 맞춘 크기라면 **에뮬레이션**이라고 표시한다.
- **기기**: CPU·그래픽카드, Windows·브라우저 버전, 화면 주사율을 적는다. `chrome://gpu` 또는 `edge://gpu`에서 실제 WebGL 백엔드가 그래픽카드인지 SwiftShader 같은 소프트웨어인지 확인한다.
- **첫 제목 화면**: 같은 조건에서 주소 실행부터 제목이 제대로 그려질 때까지 3회 잰다. 새 전용 프로필과 기존 프로필 재시작을 구분한다. 루프백에서 본 시간이지 인터넷 로딩 시간이 아니다.
- **프레임 간격**: [DevTools Snippets](https://developer.chrome.com/docs/devtools/javascript/snippets/)에서 이 저장소의 `qa/sample-review-frames.js`를 검토해 실행한다. 5초 안에 게임으로 포커스를 돌리면 10초간 화면 갱신 요청 간격의 p50·p95·p99를 출력한다. 선착장 정지, 파이팅, **실제 10마리를 넣은** 수족관을 별개로 잰다. 도중에 화면이 바뀐 샘플은 버린다. GPU 렌더 시간과 다른 지표다.

```text
커밋 / 브라우저·버전 / GPU 백엔드 / Windows:
CSS·버퍼·DPR / 주사율 / 에뮬레이션 여부:
시작 잠금 / Esc·Alt+Tab / Enter 끌기 / L 재잠금: 통과·실패·미검수
포획 [어종·길이] / 입수 후 [ ]마리 / 재시작 후 [ ]마리:
첫 제목 화면 3회: [ ] / [ ] / [ ]초 (새 프로필 여부, identity·br)
p50·p95·p99 ms: [선착장] [파이팅] [10마리 수족관] 또는 미검수
실패했을 때 눌렀던 순서·화면 표시:
```

브라우저 프로필 폴더, 개인정보, 원본 로그 묶음은 공유할 필요 없다.

## 내보낸 Web 폴더가 아직 없다면

이미 권한이 있는 `fishing-game` 체크아웃에서 시작한다. 원본이 로컬에 없다면 준비 단계에서만 Git/LFS를 쓴다. 기존 편집 내용을 보존하기 위해 새 분리 작업 폴더를 만든다. 아래는 #5 기준이다.

```powershell
$Head = '3dc7b067a8785dd0969889397decaf76b327b144'
$QA = Join-Path $env:LOCALAPPDATA 'SanbitWebReview\source-3dc7b067'
New-Item -ItemType Directory -Force -Path (Split-Path $QA) | Out-Null
git cat-file -e "$Head^{commit}" 2>$null
if ($LASTEXITCODE -ne 0) { git fetch origin refs/pull/5/head }
$Previous = $env:GIT_LFS_SKIP_SMUDGE
try {
  $env:GIT_LFS_SKIP_SMUDGE = '1'
  git worktree add --detach $QA $Head
  if ($LASTEXITCODE -ne 0) { throw '분리 체크아웃 실패' }
} finally {
  $env:GIT_LFS_SKIP_SMUDGE = $Previous
}
git -C $QA lfs pull --include="fishing_3d/**"
if ($LASTEXITCODE -ne 0) { throw '원본 LFS 가져오기 실패' }
$Lfs = @(git -C $QA lfs ls-files --long --include="fishing_3d/**")
if ($LASTEXITCODE -ne 0 -or $Lfs.Count -ne 252 -or ($Lfs | Where-Object { $_ -notmatch '^[0-9a-f]{64} \* fishing_3d/' })) {
  throw '#5 기준 게임 미디어 원본 252개를 모두 받지 못했습니다.'
}
git -C $QA rev-parse HEAD
```

[Godot 4.6.1 공식 릴리스](https://github.com/godotengine/godot-builds/releases/tag/4.6.1-stable)의 표준 Windows x64 에디터와 일치하는 Export Templates를 재사용한다. 준비할 때는 `Get-FileHash -Algorithm SHA512`로 아래 파일을 확인하고 Export Template Manager의 `Install from File`로 `.tpz`를 설치한다.

| 파일 | SHA-512 |
|---|---|
| `Godot_v4.6.1-stable_win64.exe.zip` | `67c63291115c66ebe7145415b5aac235e1667e417d6cd3d1975848670a1d31cbfad111c8231cb53195bb62e6e4fde951d97aaca227736a94f93dcbf8f23b1fbb` |
| `Godot_v4.6.1-stable_export_templates.tpz` | `d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541` |

아래 `$Godot`을 압축 푼 위치로 바꾸고 [일반 Web 릴리스 프리셋](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_web.html)으로 새 폴더에 내보낸다. CI용 렌더 제한 빌드는 쓰지 않는다.

```powershell
$Godot = 'C:\Godot\Godot_v4.6.1-stable_win64_console.exe'
$Version = & $Godot --version
if ($Version -notmatch '^4\.6\.1\.stable\.official\.14d19694e') { throw "Wrong Godot: $Version" }
$Project = Join-Path $QA 'fishing_3d'
$Web = Join-Path $env:LOCALAPPDATA 'SanbitWebReview\web-3dc7b067'
if (Test-Path $Web) { throw '빈 다른 내보내기 폴더를 지정하세요.' }
New-Item -ItemType Directory -Path $Web | Out-Null
& $Godot --headless --path $Project --import
if ($LASTEXITCODE -ne 0) { throw 'Godot import 실패' }
& $Godot --headless --path $Project --export-release Web (Join-Path $Web 'index.html')
if ($LASTEXITCODE -ne 0) { throw 'Godot Web export 실패' }
```

가져오기나 내보내기 로그에 리소스 오류가 있으면 먼저 해결한다. 완료 후 문서 위의 실행 명령에 `$Web`을 넣는다. 검수기는 프로젝트 설정이나 내보내기 파일을 바꾸지 않는다.
