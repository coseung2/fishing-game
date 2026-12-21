# Web PCK 크기 점검 (Godot 4.6.1 전용)

> **폐기된 웹 버전 문서.** 출시 대상은 Windows 데스크톱(Forward+) 하나이며 웹 버전은 2026-12-21에 폐기했다. 이 문서는 웹 코드 제거 작업 전까지만 참고용으로 남긴다. 새 작업에 쓰지 않는다.

Godot **4.6.1의 독립형 PCK v3만** 검사한다. 같은 v3라도 엔진 버전이 다르면 `Unsupported PCK`로 거부한다. `Header points outside…`는 지원 버전에서 오프셋이 잘못된 경우다. 본 도구는 쓰거나 압축을 풀지 않는다. 실행에는 Python 3.11 이상만 필요하다.

```sh
# 저장소 루트 기준: 실제 릴리스에서 내보낸 PCK 지정
python3 -I fishing_3d/tools/pck_inventory.py /path/to/web/index.pck --verify-payloads --top 20
python3 -I fishing_3d/tools/pck_inventory.py /path/to/web/index.pck --top 200 --json > inventory.json
python3 -m unittest discover -s fishing_3d/tools -p test_pck_inventory.py
```

- `pack_bytes`는 실제 파일 크기다. 헤더, 헤더 뒤 정렬, 페이로드, 페이로드 사이/뒤 정렬, 디렉터리, 후행 바이트로 나누며 합이 파일 크기와 일치한다. 큰 파일과 확장자 합계는 PCK에 들어간 **변환본**만 센다. HTTP 전송량과는 다르다.
- `source_aliases`와 `remaps`는 아카이브 내 `.import` / `.remap`의 명시적인 `[remap]` 경로만 보여준다. `path.s3tc`, `path.etc2` 등은 개별 링크이며 없는 대상도 그대로 표시한다. 메타데이터가 없거나 별칭이 없다고 미사용 파일은 아니다. `SetDressing.gd`의 경로 조합, `Specimen.gd`의 동적 모델/텍스처, 캣치·오디오·도감·수족관에서만 쓰는 리소스는 별도의 런타임 검증 없이는 제거하면 안 된다.
- 명시적 리맵은 **전체 의존성 그래프가 아니다**. `remap_metadata_unparsed`와 `target_in_pack: false`는 검토할 진단 정보다. 표준 검사에서 이것만으로 실패하지 않으며, 목록이 비어 있어도 로딩 성공을 보장하지 않는다.
- 암호화·패치·희소 번들, 잘린 디렉터리, 중복 경로, 범위를 벗어나거나 서로 겹치는 페이로드는 오류로 처리한다. `--verify-payloads`는 Godot 디렉터리에 기록된 MD5와 실제 페이로드가 맞는지 확인하며, 불일치하면 실패한다. MD5는 손상 검사이며, 파일 전체 SHA-256은 동일한 결과물인지 비교하는 값이다. 둘 다 출처를 보증하는 서명은 아니다.
- 원본 LFS와 공식 템플릿을 쓴 **같은 커밋·프리셋**끼리 비교한다. CI에 기록할 때는 원본 게임 아카이브를 업로드할 필요 없이 위 텍스트 명령의 상위 항목과 SHA-256만 남기면 된다. WASM처럼 PCK 밖의 파일은 따로 잰다.
- HTTP는 브라우저의 콜드 로드에서 `encodedBodySize`와 `decodedBodySize`를 함께 기록한다. 원본 압축 전후 내용이 동일하고 `Content-Encoding`과 WASM의 `Content-Type: application/wasm`이 올바른지 확인한다. 다운로드 완료와 첫 게임 화면은 별개다.

형식 근거: [Godot 4.6.1 PCK 리더](https://github.com/godotengine/godot/blob/4.6.1-stable/core/io/file_access_pack.cpp), [내보내기 작성기](https://github.com/godotengine/godot/blob/4.6.1-stable/editor/export/editor_export_platform.cpp).

## 엔진 픽스처 재현

테스트에 포함한 Base64는 Godot 4.6.1-stable 공식 에디터(`14d19694e`)의 `PCKPacker`가 생성한 300바이트다. 합성 입력 두 개만 사용하며 게임의 Web 익스포트 검사를 대체하지 않는다. 단위 테스트에는 엔진이 필요 없다.

재생성이 필요할 때만 **빈 임시 디렉터리**에서 다음을 실행한다. `godot`은 위의 에디터여야 한다.

```sh
printf '\000\001\376\377' > tiny.bin
printf '[remap]\npath="res://tiny.bin"\n' > tiny.txt
cat > make.gd <<'GD'
extends SceneTree

func _initialize() -> void:
    var p := PCKPacker.new()
    if (p.pck_start("fixture.pck", 32) != OK
        or p.add_file("res://tiny.bin", "tiny.bin") != OK
        or p.add_file("res://tiny.raw.remap", "tiny.txt") != OK
        or p.flush() != OK):
        quit(1)
        return
    quit()
GD
godot --headless --script make.gd
sha256sum fixture.pck
```

예상 SHA-256: `35206d3cbd40f424887633a60f63f68d2ccb739af9b06f1577990c677e0e0ac9`.

재현 확인: 공식 Linux 에디터 `4.6.1.stable.official.14d19694e`로 위 스크립트를 서로 다른 두 빈 디렉터리에서 실행한 결과, 두 파일 모두 300바이트였고 위 SHA-256과 일치했으며 테스트 내장 픽스처와 바이트 단위로 같았다.
