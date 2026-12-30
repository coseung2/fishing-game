# 장소 생성 스레드와 자동 갱신 자원

기준: Godot 4.8 (6b1d9928), place-font 후보 bebc0962 위의 별도 수정.
실기 크래시의 모든 원인이 해결되었다는 주장이 아니다.

## 자원 생성 경계

Boot와 Lake는 맵의 `make()`를 장면 트리 밖에서 하나의 작업 스레드로
실행하고 그 스레드를 합류(wait_to_finish)한 뒤 맵을 붙인다.
`MapBase.later(Callable)`은 직접 메인 스레드 빌드/도구에서는 즉시
실행하고, 작업 스레드에서는 해당 맵만의 FIFO에 저장한다. 맵의
`_ready()`에서 `make()` 뒤에 실행한다. 합류만으로는 실행하지 않으며,
사용하지 않은 맵을 해제하면 PREDELETE에서 큐와 캡처가 해제된다.

* 메인에서 갱신되는 Label3D, NoiseTexture2D, GradientTexture1D/2D,
  CurveTexture(및 CurveXYZTexture)는 작업 스레드에서 생성하지 않는다.
* 먼저 배치/텍스트/Noise/Gradient/Curve 등 확정된 입력을 만든다.
  콜백에는 이미 맵이 소유하는 노드와 완성된 값만 캡처한다.
  콜백 결과에 의존해 이후 작업 스레드의 위치·물리·배치를 계산하지 않는다.
* 그대로 둘 속성은 원래처럼 설정한다. 이름·글꼴·숫자·텍스트·표면 방향,
  모양·크기·LOD·레이어·입자와 재질은 바꾸지 않는다.
  Props는 미리 잡은 기존 형제 뒤에 레이블을 넣어 원래 순서를 보존한다.
* `keep()`는 직렬화 가능한 순수 계산 경로다. later inside keep은
  런타임에서 거부하고 소스 검사에서도 직접 중첩을 거부한다.
  RNG 선택과 배치를 콜백으로 옮기지 않는다.
* 아예 생성되지 않는 경우를 메인에서 처리할 것은 없다. 선택한 맵이
  바뀌어 버려진 큐를 실행하지 않는다. 메인에서 만든 자원의 수명도
  원래 씬/재질 소유권을 따른다.

## 실제 도달 경로 및 수량

아래 수량은 소스 호출 개수의 결과다. A-frame GLB/앵커 누락 같은
기존 조건 분기에 따라 실제 숫자는 달라질 수 있다. RTX 실기 숫자가 아니다.

| 경로 | 작업 스레드에서 계획하는 Label3D 수 | 자동 갱신 텍스처 수 / 텍스처 콜백 |
|---|---:|---:|
| 산빛 | 4 | 0 |
| 물안개, 솔개 | 0 | 0 |
| 솔바람항 Forward+ | 정상 25 / 23 라벨 콜백 (A-frame 조건부) | 0 |
| 낙우송 | 2 | 0 |
| 후지 | 0 | 0 |
| 네그루 | 1 | 0 |
| 카심부, 노을 갯골 | 0 | 0 |
| 푸른여 Forward+ | 14 | 70 / 33 |
| 제주 Forward+ | 0 | 0 |

푸른여 텍스처: 7종 UpperHelm 마감 × 3 NoiseTexture2D = 21;
대시보드의 원래 공유 PBR/3배 UV 복제 콜백 1개; 암초 물보라
GradientTexture1D 1개; SeaBoil의 Splash 3세트 × 8 mist ×
(CurveTexture + GradientTexture1D) = 48. 입력과 material assignment를
함께 메인으로 넘긴다. 스캔이 아닌 직접 실행의 푸른여 원래 분기에는
26 텍스처/13 콜백, 6 레이블이 있고 제주 6/6 텍스처 경로도 동일하게
지원한다. 솔바람항 기본 분기에는 8 레이블이 있다.

MapBase의 여행 표지 2개는 모든 맵에서 Lake._arrive의 메인 전용이다.
Gallery, YoyoBayou의 이름표, Boot/Chrome/Kit/Bench의 UI 텍스처,
HookBait/SpinnerLure 장비 경로는 각각 메인 전용 예외다. 붓글씨
MarketStall.Hand._draw 역시 트리의 메인 렌더링이다. 숨은 TackleBench
스튜디오/썸네일은 생성·렌더/읽어오기 작업을 정지하며 보이는 페이지가
다시 준비되면 기존 큐를 잇는다.

A-frame 앵커 변환, HarbourFishingHull 등록 글자 크기와 선체 이격,
기존 물리 박스, UpperHelm 피벗, 밤의 조명/충돌 계산은 기존 빌드
경로에서 끝난다. Label3D 추가 전의 메시 전용 탐색은 동일하며,
Label3D 또는 PBR 재질 사본에 의존하는 부분은 그 큐의 콜백에서 처리한다.
솔바람항의 HarbourFacade 자동 이름은 인스턴스별 대기 중인 직접
표지 개수를 get_child_count에 더해 원래 번호를 유지한다. 콜백 전달
후 그 개수는 0으로 돌아온다; 별도의 표지용 노드를 만들지 않는다.
Registration 글자 폭은 place-font의 독립 측정 글꼴을 유지한다.
원래 기본 폰트를 쓰던 UpperHelm 영어 눈금과 Cypress/Amazon 표지의
폰트를 임의로 바꾸지 않는다.

## 검증

`python -I ci/deferred_resources.py`는 모든 런타임 GDScript를 탐색한다.
직접 `later(func(): ...)` 안이 아닌 위험한 생성자는 경로/함수/타입/
개수/함수 토큰 해시/리뷰 사유를 모두 대조한다. 이름 있는 람다는
명시적으로 검토된 스케줄링 경계 또는 런타임 메인 스레드 가드를 필요로
한다. 실제 코드에 새 생성자, 직접 call_deferred, ClassDB 생성, keep
중첩, 같거나 다른 개수의 미검토 변경을 추가하는 음성 계약 테스트도
필수 CI의 `ci/test_gate_split.py BuilderDeferredContract`에 포함한다.
코멘트/문자열을 생성으로 취급하지 않는다. 텍스트 씬/자원에 이 타입이
추가되는 것도 자동 통과하지 않는다.

정적 검사는 완전한 GDScript 호출/타입 분석이 아니다. 새 동적 타입
별칭, 외부 바이너리/씬 의존성, 임의의 Callable 전달은 별도 리뷰한다.
`BuilderDeferredTrial.gd`의 CI 마커는 정상/작업/합류/폐기/순서를
별도로 확인한다. 미승인 작업 스레드 keep 콜백은 push_error로 거부한다.

### 네이티브 비동기 리소스 요청

Godot 4.8의 `ResourceLoader.load_threaded_request`는 중첩 자식 로드의
중복 실행과 완료 후 읽기가 관측되었으므로, 새 런타임 호출은 메인
스레드나 `later()` 안에서도 자동 통과하지 않는다. 기존 세 곳만
`maps/builder_deferred_exceptions.json`의 경로/함수/개수/함수 토큰
해시/측정 사유를 모두 대조해 허용한다. 일반 `ResourceLoader.load`를
전용 스레드에서 수행하는 경로는 이 규칙의 대상이 아니다.

검사는 리터럴 `ResourceLoader` 수신자의 직접 멤버 호출/참조,
괄호 및 이름 타입 캐스트(예: `(ResourceLoader as Object)`)와
리터럴 메서드 이름을 쓰는 `Callable`, `call`, 인덱스 접근 등을
확인한다. 동적 별칭·변수·헬퍼 래퍼, 조합/계산된 메서드 문자열,
`Engine.get_singleton`으로 얻은 객체 및 임의의 간접 디스패치는
이 토큰 검사로 추적하지 않으므로 별도 소스 리뷰가 필요하다.
자동 검사 통과를 그런 호출의 부재나 안전성 보장으로 해석하지 않는다.

MapBase.gd는 SHARED 변경이므로 **11개 맵 모두 공식 도구로 다시 굽는다.**
기존 .key/.bin을 직접 고치거나 검증을 우회하지 않는다. 변경된
장소별 ALSO와 기존 source dependency guard는 그대로 유지한다.

로컬 Windows 실제 전체 게임에서 캐시 없는 실행, 캐시 있는
OpenSea→Estuary 이동, 여러 맵 반복 출입, 정상 종료/폐기를 비교한다.
같은 플레이 카메라/시각/날씨/설정에서 캡처, UI/조작 및 1080p 프레임
p50/p95와 처음 플레이 가능까지의 시간을 함께 측정한다. 성공 횟수만으로
희귀 메모리 손상 부재를 단정하지 않는다.
