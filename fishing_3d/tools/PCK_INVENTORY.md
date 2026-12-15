# Web PCK 크기 점검

Godot **4.6.1**의 Web 프리셋으로 만든 별도 `index.pck`를 검사한다. 본 도구는 쓰거나 압축을 풀지 않는다. 실행에는 Python 3.11 이상만 필요하다.

```sh
# 저장소 루트 기준: 실제 릴리스에서 내보낸 PCK 지정
python3 -I fishing_3d/tools/pck_inventory.py /path/to/web/index.pck --verify-payloads --top 20
python3 -I fishing_3d/tools/pck_inventory.py /path/to/web/index.pck --top 200 --json > inventory.json
python3 -m unittest discover -s fishing_3d/tools -p test_pck_inventory.py
```

- `pack_bytes`는 실제 파일 크기다. 헤더, 헤더 뒤 정렬, 페이로드, 페이로드 사이/뒤 정렬, 디렉터리, 후행 바이트로 나누며 합이 파일 크기와 일치한다. 큰 파일과 확장자 합계는 PCK에 들어간 **변환본**만 센다. HTTP 전송량과는 다르다.
- `source_aliases`와 `remaps`는 아카이브 내 `.import` / `.remap`의 명시적인 `[remap]` 경로만 보여준다. `path.s3tc`, `path.etc2` 등은 개별 링크이며 없는 대상도 그대로 표시한다. 메타데이터가 없거나 별칭이 없다고 미사용 파일은 아니다. `SetDressing.gd`의 경로 조합, `Specimen.gd`의 동적 모델/텍스처, 캣치·오디오·도감·수족관에서만 쓰는 리소스는 별도의 런타임 검증 없이는 제거하면 안 된다.
- 독립형 일반 PCK v3만 지원한다. 다른 엔진 버전, 암호화·패치·희소 번들, 잘린 디렉터리, 중복 경로, 범위를 벗어나거나 서로 겹치는 페이로드는 오류로 처리한다. `--verify-payloads`는 Godot 디렉터리에 기록된 MD5와 실제 페이로드가 맞는지 확인하며, 실행 산출물의 출처를 검증하는 서명은 아니다.
- 원본 LFS와 공식 템플릿을 쓴 **같은 커밋·프리셋**끼리 비교한다. CI에 기록할 때는 원본 게임 아카이브를 업로드할 필요 없이 위 텍스트 명령의 상위 항목과 SHA-256만 남기면 된다. WASM처럼 PCK 밖의 파일은 따로 잰다.
- HTTP는 브라우저의 콜드 로드에서 `encodedBodySize`와 `decodedBodySize`를 함께 기록한다. 원본 압축 전후 내용이 동일하고 `Content-Encoding`과 WASM의 `Content-Type: application/wasm`이 올바른지 확인한다. 다운로드 완료와 첫 게임 화면은 별개다.

형식 근거: [Godot 4.6.1 PCK 리더](https://github.com/godotengine/godot/blob/4.6.1-stable/core/io/file_access_pack.cpp), [내보내기 작성기](https://github.com/godotengine/godot/blob/4.6.1-stable/editor/export/editor_export_platform.cpp).
