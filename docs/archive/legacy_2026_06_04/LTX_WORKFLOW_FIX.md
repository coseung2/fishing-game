# LTX 워크플로우 안정화 메모

## 문제

현재 LTX 2.3 I2V JSON은 영상 미리보기 워크플로우에서 출발했기 때문에 게임 스프라이트 생산에는 몇 가지 위험이 있다.

- `MANIFEST.json`의 `frames` 값과 실제 `EmptyLTXVLatentVideo.length`가 다르면 17/25프레임 의도와 달리 65/81/97프레임이 생성될 수 있다.
- Seconds/FPS 계산 노드가 latent length에 연결되어 있으면 manifest 값이 무시될 수 있다.
- MP4 preview는 압축과 색공간 변환을 거치므로 픽셀 경계, green screen, 프레임 간 일관성이 손상된다.
- RIFE/RTX/upscale/interpolation 경로는 보기 좋은 preview에는 유용하지만 최종 sprite raw frame에는 섞이면 안 된다.

## 고정 원칙

`*_v02_sprite.json`은 원본을 덮어쓰지 않는 패치 결과다.

1. manifest의 `frames` 값을 `EmptyLTXVLatentVideo.length`에 직접 반영한다.
2. `length` 입력에 링크가 있으면 제거하고 widget length를 사용한다.
3. 입력 이미지는 manifest의 `input` 값을 `DenoMultiImageLoader.image_paths`에 반영한다.
4. MP4 preview는 유지한다.
5. sprite path는 decode 직후 `SaveImage` raw PNG 저장 노드로 분리한다.
6. RIFE/RTX/interpolation/upscale은 preview path로만 취급한다.

## 권장 프레임

| Variant | 생성 프레임 | 최종 스프라이트 |
|---|---:|---:|
| fish_swim | 17 | 4 |
| fish_turn | 25 | 5~8 |
| character_walk | 25 | 6~8 |
| character_cast | 25 | 6~8 |
| bobber_bite | 17 | 4 |
| reel_spin | 17 | 4 |
| aquarium_prop | 17 | 4 |

## 실행

```bash
python tools/inspect_ltx_workflows.py --manifest MANIFEST.json
python tools/patch_ltx_workflows.py --manifest MANIFEST.json --dry-run
python tools/patch_ltx_workflows.py --manifest MANIFEST.json --apply
```

생성된 raw PNG는 `tools/process_ltx_frames.py`로 4~8프레임 시트로 줄인다.

