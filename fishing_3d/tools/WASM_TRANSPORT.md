# Web WASM 전송용 사이드카 (오프라인 준비)

> **폐기된 웹 버전 문서.** 출시 대상은 Windows 데스크톱(Forward+) 하나이며 웹 버전은 2026-12-21에 폐기했다. 이 문서는 웹 코드 제거 작업 전까지만 참고용으로 남긴다. 새 작업에 쓰지 않는다.

Node.js 22 이상과 하드 링크를 지원하는 로컬 파일시스템이 필요하다. 먼저 Godot의 기존 Web 프리셋으로 별도 폴더에 내보내고, **내보내기가 끝난 폴더**를 지정한다. 실행 중에는 다른 프로세스가 내보내기 폴더에 쓰지 않게 한다.

```sh
# 저장소 루트 기준
node fishing_3d/tools/prepare_wasm_sidecar.mjs /path/to/web
node fishing_3d/tools/verify_wasm_transport.mjs /path/to/web
node --test fishing_3d/tools/test_wasm_transport.mjs
```

- 준비 도구는 `index.wasm.br` (Brotli 품질 6)와 `index.wasm.transport.json`만 추가한다. JSON은 원본 WASM, 압축본, 변경하지 않은 PCK의 바이트 수와 SHA-256, Node/Brotli 버전을 기록한다. WASM 모듈의 구조가 유효한지 먼저 확인하고, 압축본을 다시 풀어 원본과 일치하는지 확인한다.
- 원본 파일, HTML, JS, PCK와 게임 설정은 건드리지 않는다. 같은 입력과 Node/Brotli 버전이면 두 결과 파일 내용도 동일하다. 같은 결과는 재사용하고, 다른 기존 결과나 링크는 덮어쓰지 않는다. 해시가 맞는 압축본만 남은 중단 상태는 같은 입력으로 재실행해서 마칠 수 있다. 하드 링크를 만들 수 없는 파일시스템이면 안전하게 중단하므로 별도 로컬 내보내기 폴더를 사용한다.
- 강제 종료로 남은 `.wasm-transport-*` 임시 폴더는 배포에 포함하지 않는다. 완료 여부가 불분명하면 다른 작업이 쓰지 않는 새 로컬 내보내기 폴더에서 다시 준비한다.
- 검증 도구는 `127.0.0.1`의 임시 포트에서만 실행하고 종료한다. **원래 URL `/index.wasm`**의 실제 HTTP 응답을 검사한다. 압축 선택 시 `Content-Encoding: br`, 어느 쪽이든 `Content-Type: application/wasm` 및 `Vary: Accept-Encoding`을 확인한다. `br;q=0`이나 Brotli를 요청하지 않은 경우, 원본이 허용되면 그대로 응답한다. 둘 다 거부한 요청에는 406을 보낸다. 전송한 바이트 및 압축 해제 결과를 해시로 검증한다.
- 이 도구는 로컬 준비와 검증만 한다. 호스트 설정, 배포, 자동 업로드, PCK 압축, gzip 생성은 없다. 공개 서버로 사용하는 코드도 아니다.

## 실제 호스트에서 확인할 점

기존 로더의 `index.wasm` URL은 바꾸지 않는다. 호스트가 이미 WASM을 압축하는지 먼저 확인하고, 필요한 경우에만 같은 URL에서 헤더에 따라 콘텐츠 인코딩을 협상하도록 설정한다. 물리 파일을 `.br` URL로 연결하거나 이미 압축된 응답을 다시 압축하지 않는다. 캐시가 원본과 Brotli 응답을 구분하는지, 원본을 요청하면 실제로 원본 MIME 및 바이트를 받는지, 대표 브라우저에서 게임이 열리는지 배포 전에 확인한다. 로컬 통과만으로 특정 호스트의 지원, 실제 전송량 또는 첫 화면 시간을 보장하지 않는다.

[HTTP 콘텐츠 협상과 Accept-Encoding (RFC 9110 §12.5.3)](https://www.rfc-editor.org/rfc/rfc9110.html#section-12.5.3) · [Node.js Brotli API](https://nodejs.org/docs/latest-v22.x/api/zlib.html#class-brotlicompress)
