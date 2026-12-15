# 에셋 관리와 복원

실행용 GLB 57종, 수제 소품 16종, PBR 재질 11세트는 프로젝트에 있다. `assets/catalog.json`에서 web_bytes 없는 6종은 참고용이다. `tools/originals.json`은 Poly Haven CC0의 1k glTF 원본 63종, 376파일(2,161,635,979바이트)의 크기와 SHA-256이다. 다른 텍스처·오디오·웹 빌드를 포함하는 전체 디스크 백업은 아니다.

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

## 물고기 각막을 다시 내보낼 때

Compatibility용 각막 보정은 이름이 Subtle wet cornea인 표면의 선형 glTF COLOR_0을 사용한다. 텍스처 없는 흰 기본색, 꼭짓점 색, 불투명 재질, 후면 컬링, 노멀맵 없음으로 내보낸다. 반투명·양면·노멀맵 등 별도의 효과를 쓰는 각막은 기존 임포트 재질을 보존한다. 재질 이름이나 표현을 고치면 같은 카메라와 조명에서 홍채와 동공을 다시 비교하고 SpecimenTrial을 실행한다.
