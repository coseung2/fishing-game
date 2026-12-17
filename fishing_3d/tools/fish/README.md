어종 제작 절차와 기준은 [FISH_GUIDE.md](../../FISH_GUIDE.md)에 있다.

- `produce.py`: 사진과 프리셋에서 좌표 초안, 재질 보정, 모델 빌드, 격리 검수와 등록안을 생성한다. [사용법](../../FISH_GUIDE.md#3-한-종을-만드는-순서)
- `produce.py --size-exception-reason "..."`: GLB와 WebP 3장이 1MB를 넘는 종의 디테일 보존 사유를 기록한다. 1.5MB 상한은 그대로 적용되며, 예외는 자동 등록안 없이 검수 후보로만 남긴다.
- `build_fish.py`: 옆모습 이미지와 측정값으로 모델을 만든다.
- `grid.py`: 좌표를 재기 위한 격자 이미지를 만든다.
- `preview.gd`: 완성한 종을 각도, 크기군, 개체별로 한 장에 모은다.
- `_template.json`: 새 종의 측정값 양식. 나머지 JSON은 종별 실제 값이다.
- `sources/`: 프로젝트가 처음부터 갖고 있던 5종의 옆모습 원본.
