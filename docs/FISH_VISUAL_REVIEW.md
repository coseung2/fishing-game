# 물고기 눈과 실제 장면 검수

목표는 물고기만 띄운 뷰어가 아니라 `fishing_3d/Lake.tscn`의 물, 빛, 카메라와 UI 아래에서 판정하는 것이다.
`tools/VisualAudit.gd`는 실제 포획, 결과, 수족관 장면을 반복해서 보여 주는 검수용 스크립트다.
게임 코드와 세이브는 바꾸지 않는다. 플레이어 입력 대신 포획 시작·처분과 카메라 경로를 스크립트로 고정한다. 자동 선착장 경로는 실제 걷기나 충돌 시험이 아니다.
**사진으로 실제 입력, 저장 복원, 브라우저 성능을 통과 처리하지 않는다.**

## 같은 조건으로 두 번 실행

1. 변경 전 커밋과 후보 커밋을 별도 체크아웃한다. 실제 LFS가 있는 저장소에서 아래를 실행한다.
   대체 오디오·폰트·메시·텍스처를 넣은 테스트와 소프트웨어 GPU 캡처는 참고로만 남긴다.
   `git lfs fsck` 또는 임포트가 실패하면 그 체크아웃은 판정하지 않는다.
2. 두 체크아웃에 같은 VisualAudit 스크립트를 복사한다. 아래 내용을 임시로
   `fishing_3d/tools/VisualAudit.tscn`에 저장한다. 씬은 검수 후 추적하지 않는다.
3. Godot 4.6.1 표준판, Compatibility, 1280×720, 같은 브라우저·기기·전원 설정으로 비교한다.
   성능은 창을 가리지 말고, 탭과 개발자 도구로 포커스를 옮기지 않는다.
   SHA는 각 체크아웃의 `git rev-parse HEAD` 값을 쓴다. 기본 무음 상태 그대로 진행한다.

```text
git lfs pull --include="fishing_3d/**"
git lfs fsck
godot --headless --path fishing_3d --import
```

```ini
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tools/VisualAudit.gd" id="1"]

[node name="VisualAudit" type="Node"]
script = ExtResource("1")
```

### 네이티브 진단

다음 명령은 저장소 루트에서 실행한다. 첫 번째는 실제 그래픽이 필요하다. 기준 버전에 리그가 없으면
`--expect=legacy`, 후보 버전에는 `--expect=rigged`를 사용한다.

```text
godot --path fishing_3d --resolution 1280x720 --audio-driver Dummy res://tools/VisualAudit.tscn -- --audit=photos --expect=rigged --revision=<40자리 SHA> --device=<검수기>
godot --headless --path fishing_3d --audio-driver Dummy res://tools/VisualAudit.tscn -- --audit=logic --expect=rigged --revision=<40자리 SHA>
```

`photos`는 PNG 17장과 `audit.json`을 `VISUAL_AUDIT_OK`에 표시한 위치에 쓴다.
`logic`은 장면 연결 검사만 한다. 스크립트가 기대한 카메라·종별 리그·무음 상태와 다르면 실패한다.
원본 에셋이 없는 진단 실행은 별도로 표시한다. 실제 모든 장면 검증에는 `Smoke`, `TechniqueTrial`,
`CatchTrial`, `SpecimenTrial` 및 아래의 Web 입력 확인이 필요하다.

### 실제 브라우저 내보내기

**배포용이 아닌 별도 사본**에서만 `project.godot`의 `run/main_scene`을
`"res://tools/VisualAudit.tscn"`으로 바꾸고, Web 프리셋 `exclude_filter`에서 `tools/*,`만 뺀다.
다른 옵션(단일 스레드, Compatibility)은 그대로 둔다. 같은 방식을 기준·후보에 적용한다.
Godot 4.6.1과 정확히 일치하는 공식 템플릿을 설치한 후:

```text
godot --headless --path fishing_3d --import
godot --headless --path fishing_3d --export-release Web <빈 출력 폴더>/index.html
python -m http.server 8097 --bind 127.0.0.1 --directory <빈 출력 폴더>
```

브라우저 페이지의 실제 캔버스가 1280×720이 되도록 화면을 고정한다(100% 배율, 충분히 큰 창).
아래에서 `<SHA>`와 `<기기명>`을 치환한다. 종료 시 왼쪽 위 **Download visual audit**에서 ZIP을 저장한다.

```text
http://127.0.0.1:8097/?audit=photos&expect=rigged&revision=<SHA>&device=<기기명>
http://127.0.0.1:8097/?audit=bench&expect=rigged&revision=<SHA>&device=<기기명>
```

별도의 시크릿 창이나 테스트용 프로필을 사용한다. 실제 플레이 저장이 있는 사이트에 임시 빌드를 덮어쓰지
않는다. 사진, ZIP, 결과 JSON, 임시 씬과 내보낸 게임을 저장소에 추가하지 않는다. `bench`는 정상 기기에서
약 11분이 걸리며, 진행 단계와 완료 여부는 브라우저 콘솔에서 확인할 수 있다.

## 사진 판정: 눈 우선

| 파일 | 판정할 부분 |
|---|---|
| `dock` | 같은 카메라의 비교 기준. 반사 누락, 검은 텍스처, 심한 반짝임이 없어야 한다. |
| 어종별 `fight`, `lift` | 입에 줄이 닿고 머리가 앞을 향해야 한다. 지느러미나 수염이 몸 안으로 사라지지 않아야 한다. 잉어·메기는 뜰채, 송어는 들어 올리기 연출을 확인한다. |
| 어종별 `result-side` | 눈이 따로 붙인 구슬처럼 돌출되지 않는다. 피부와 안와의 경계가 이어지며, 아가미·입과 함께 종별 비율이 읽힌다. |
| 어종별 `result-oblique` | 각막 반사가 홍채·동공을 통째로 가리지 않고, 홍채가 검은 동공과 구분된다. 눈 테두리의 이중 윤곽, 하얀 칠처럼 고정된 광점, 면이 겹쳐 깜빡이는 현상이 없어야 한다. |
| 어종별 `result-front` | 좌우 눈의 눈구멍 위치가 자연스럽고 코나 눈이 찌그러지지 않는다. 메기의 작은 눈과 수염 접합부, 잉어의 입 방향, 송어의 양쪽 눈을 확인한다. |
| `tank-ten` | 열 마리 모두 나타나고 겹쳐 사라지거나 통째로 잘리지 않는다. 무음과 반사 유지. 한 시점의 캡처만으로 꼬리 움직임을 판정하지 않는다. |

사진은 원본 100%에서도 본다. 색감 보정, AI 보정, 지면이나 눈 확대 재구성은 비교에 사용하지 않는다.
정지 사진으로 깜빡임, 눈 반사 변화와 줄 떨림을 확인할 수 없으므로 실제 결과에서 2회전하고 3초 이상
유영을 본다. 탱크 시점은 고정하지만 개체의 위치는 실제 게임 시계에 따르므로 이전 사진과 픽셀 차이만으로
불합격을 결정하지 않는다. 전후로 같은 흠이 남았거나 새로 도드라지면 어종·각도·해상도·프레임을 남긴다.

## 측정 판정

- 장면별 10초 예열 후 **실제 프레임 간격**을 60초 이상씩 세 번 기록한다. 선착장은 같은 경로로 12초
  왕복한다. 포획은 세 종을 순환하며 파이팅·들어 올리기·감상·방생을 보여 준다. 수족관은 실제
  조명과 반사를 켜고 열 마리를 띄운다. 측정 중 PNG 읽기·인코딩은 하지 않는다.
- 각 회차 `p50/p95/p99_ms`, 최장 프레임, 처리 프레임 수/초와 draw call을 기록한다. 목표는
  실사용 전환 계획(PR #1)의 p95 기준 PC 16.7ms, 저사양 검증기 33.3ms 이하다.
  실기 분류표에 GPU·드라이버·OS·브라우저 버전·VSync·전원 모드와 가속 사용 여부를 넣는다.
  `coverage_complete=false`이면 포획 장면의 일부를 그리지 못한 회차다. 프레임 간격을 보존하되
  비교 합격 판정에는 쓰지 않는다.
  수족관에도 실제 반사 서브뷰포트가 렌더되므로 draw call이나 성능 전체를 리그 비용으로 단정하지 않는다.
- 포획 첫 조립 시간은 CPU에서 리그를 처음 로드하고 장면을 추가하는 시간이다. 첫 화면·GPU 업로드 지연과
  같지 않다. 별도의 프로덕션 Web 빌드에서 캐시를 끈 첫 다운로드 전송량, 편집기 밖 첫 포획 지연과
  최대 메모리를 전후 기록한다. DevTools를 연 계측은 프레임 창과 분리한다.
- 자동 포즈가 물리 이동·조작 시험을 대신하지 않는다. 실제 Web 빌드에서 첫 클릭, 마우스 잠금 허용/거절,
  Esc와 탭 복귀 후 오발 0회, 낚기 → 사진 저장 → 방생/수족관 → 재시작 후 복원을 별도로 확인한다.
  사진 한 장, 헤드리스 실행, 소프트웨어 렌더 또는 대체 에셋 실행은 실기 통과로 적지 않는다.
- 증거: 기준 SHA / 후보 SHA, Godot 템플릿 버전, 기기, 브라우저, 캔버스 크기, 원본 LFS 확인 여부,
  9개 측정창 로그 및 동일 카메라 PNG, 문제 프레임 설명. 둘 중 하나를 못 실행했다면 ‘미검증’과 원인을 적는다.
