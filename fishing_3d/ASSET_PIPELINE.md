# 에셋 관리와 복원

실행용 GLB 57종, 수제 소품 16종, PBR 재질 11세트는 프로젝트에 있다. `assets/catalog.json`에서 web_bytes 없는 6종은 참고용이다. `tools/originals.json`은 Poly Haven CC0의 1k glTF 원본 63종, 376파일(2,161,635,979바이트)의 크기와 SHA-256이다. 다른 텍스처·오디오·웹 빌드를 포함하는 전체 디스크 백업은 아니다.

## 어류 GLB 경량화 참고 기준

[Galiano의 제작 사례](https://x.com/Gal1an0/status/2132191656073974269)에서 [Blender](https://github.com/blender/blender)와 [glTF Transform](https://github.com/donmccurdy/glTF-Transform)을 후보로 채택한다. 설치·도입 완료를 뜻하지 않는다. [원본 및 해시](../docs/FISH_SOURCES.md)와 별개로 작업 사본을 만든다.

1. Blender에서 잉어·메기의 축, 크기, UV 경계, 지느러미·수염을 검사한다. 대량 처리는 Python으로 재현하고 [Blender MCP](https://github.com/ahujasid/blender-mcp)는 수동 보정의 선택지로 둔다.
2. glTF Transform의 inspect로 전후 통계를 남긴다. 중복 제거·미사용 데이터 정리·텍스처 축소를 각각 비교한다. 압축 확장은 Godot 임포트와 Web 내보내기를 모두 통과한 경우에만 쓴다.
3. 정면·사선·파이팅에서 외형과 움직임을 확인한다. 원본 GLB뿐 아니라 최종 PCK 용량, 첫 로드 시간, 드로콜과 프레임 시간으로 판단한다. 게시물의 성능 수치는 보장값이 아니다.

React Three Fiber·Rapier.js·three-mesh-bvh·postprocessing은 웹 전용 사례로 참고하고 Godot 런타임에 추가하지 않는다. 공간 분할과 후처리는 [셰이더 계획](SHADER_PLAN.md) 및 Godot Compatibility 기준으로 검토한다.

## 복원

Python 3.11 이상과 curl, 하드링크를 지원하는 로컬 디스크(NTFS 등)를 사용한다. 저장소 루트에서 아래 두 방법 중 하나만 실행한다. `--dest`는 짧고 비어 있는 경로 권장. 기본은 홈 아래 Sanbit-originals다. 중단 후 재실행하면 일치하는 파일은 건너뛰며 기존 불일치 파일은 덮어쓰지 않는다. 실패한 파일은 따로 보존한 뒤 재시도한다.

```powershell
python -I fishing_3d/tools/restore.py --download --dest C:/SanbitSources
```

한 종만 받을 때는 `--asset rock_07`을 붙인다. 공개 원본이 바뀌면 해시가 달라지므로 기존 ZIP을 사용한다. ZIP이 내려받기 폴더에 있다면:

```powershell
python -I fishing_3d/tools/restore.py --zip "$HOME/Downloads/Sanbit-originals-63.zip" --dest C:/SanbitSources
```
```powershell
python -I fishing_3d/tools/restore.py --verify --dest C:/SanbitSources
```

정상 결과는 `OK: 376, failed: 0`. ZIP SHA-256: `8cce58959f59e8e7b027c8b6cf70d6d5f95caa48b0f45e5112e304f57b2ab580`.

## 변환

기존 웹용 모델은 100만 삼각형 초과 원본을 제외하고 gltfpack 0.23의 -si, -sa, -noq로 약 5,200삼각형을 목표로 가공했다. 색상은 최대 512px, 나머지는 256px. 텍스처·재질의 라이선스는 Credits.txt 참조. 변환본은 이미 Git에 있으니 원본 복원 뒤 덮어쓰지 않는다. 재가공은 별도 폴더에서 한 뒤 Godot에서 갤러리와 충돌을 확인한다. 원본 복원은 세이브나 편집 이력 복원이 아니다.
