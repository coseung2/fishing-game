# Godot 낚시게임 에셋 파이프라인

이 문서는 ComfyUI에서 생성한 49프레임/7x7 원본 결과를 Godot 픽셀 낚시게임에서 바로 쓰기 좋은 4~8프레임 스프라이트 시트로 후처리하는 방법을 정리한다.

원본 ComfyUI 워크플로우는 보존한다.

- 원본 위치: `F:/AI/ComfyUI/input/tvl_image_to_spritesheet_all_in_one_preview_ui_v2.json`
- 기존 49프레임 7x7 출력은 보관용/선별용으로 유지
- 게임용 출력은 `tools/process_spritesheet.py`로 별도 생성

## 1. ComfyUI 워크플로우 분리

원본 워크플로우는 `comfyui_workflows/original/`에 백업했고, 게임 에셋 용도별 프롬프트가 섞이지 않도록 아래처럼 별도 JSON으로 분리했다.

| 파일 | 용도 | 입력 이미지 | LoRA 강도 |
|---|---|---|---:|
| `comfyui_workflows/tvl_character_run_preview_ui_v2.json` | 캐릭터 달리기 | `source_character.png` | 1.00 |
| `comfyui_workflows/tvl_character_walk_preview_ui_v2.json` | 캐릭터 걷기 | `source_character.png` | 1.00 |
| `comfyui_workflows/tvl_character_cast_preview_ui_v2.json` | 캐릭터 캐스팅 | `source_character.png` | 1.00 |
| `comfyui_workflows/tvl_character_hookset_preview_ui_v2.json` | 캐릭터 훅셋 | `source_character.png` | 1.00 |
| `comfyui_workflows/tvl_character_reel_preview_ui_v2.json` | 캐릭터 릴 감기 | `source_character.png` | 1.00 |
| `comfyui_workflows/tvl_fish_swim_preview_ui_v2.json` | 물고기 수영 | `source_fish.png` | 0.25 |
| `comfyui_workflows/tvl_fish_turn_preview_ui_v2.json` | 물고기 방향 전환 | `source_fish.png` | 0.25 |
| `comfyui_workflows/tvl_bobber_bite_preview_ui_v2.json` | 찌 입질 | `source_bobber.png` | 0.20 |
| `comfyui_workflows/tvl_reel_spin_preview_ui_v2.json` | 릴 회전 | `source_reel.png` | 0.20 |
| `comfyui_workflows/tvl_aquarium_prop_preview_ui_v2.json` | 수족관 장식 | `source_aquarium_prop.png` | 0.20 |

물고기/찌/릴/수족관 장식은 캐릭터 프롬프트를 제거하고 오브젝트 중심 프롬프트로 바꿨다. 사람 캐릭터가 다시 섞이면 해당 JSON의 Positive Prompt와 LoRA 강도부터 확인한다.

### LTX 2.3 변환 워크플로우

LTX 2.3용 워크플로우는 `comfyui_workflows/ltx/`에 별도로 둔다. 원본 8GB 워크플로우는 `LTX2.3_8GB_workflow.original.json`으로 보존했다.

| 파일 | 용도 | 권장 입력 이미지 |
|---|---|---|
| `ltx_fish_swim_i2v_v01.json` | 물고기 수영 영상 생성 | `source_fish.png` |
| `ltx_fish_turn_i2v_v01.json` | 물고기 방향 전환 영상 생성 | `source_fish.png` |
| `ltx_character_walk_i2v_v01.json` | 캐릭터 걷기 영상 생성 | `source_character.png` |
| `ltx_character_cast_i2v_v01.json` | 캐릭터 캐스팅 영상 생성 | `source_character.png` |
| `ltx_bobber_bite_i2v_v01.json` | 찌 입질 영상 생성 | `source_bobber.png` |
| `ltx_reel_spin_i2v_v01.json` | 릴 회전 영상 생성 | `source_reel.png` |
| `ltx_aquarium_prop_i2v_v01.json` | 수족관 장식 idle 영상 생성 | `source_aquarium_prop.png` |

모델 경로와 변환 메타데이터는 `comfyui_workflows/ltx/MANIFEST.json`에서 확인한다. LTX 결과도 바로 게임에 넣지 말고 원본 영상/프레임을 검수한 뒤 `tools/process_spritesheet.py`로 작은 시트를 만든다.

RunPod/원격 실행용 API 그래프는 오디오를 쓰지 않는다. `comfyui_workflows/ltx/api_no_audio/` 아래 파일들은 `DenoLTX23VideoPresetLoader`를 사용하고, `LTXVEmptyLatentAudio`, `LTXVConcatAVLatent`, `LTXVSeparateAVLatent`, `LTXVAudioVAEDecode`, `LTX2AudioLatentNormalizingSampling` 노드를 제거했다. 영상, raw frame, TVL 스프라이트 시트 출력만 남긴 버전이다.

현재 공식 생성 경로는 RunPod 실행이다. 로컬에서는 workflow 검사, 후처리, Godot 통합 검증을 담당하고, 실제 LTX frame 생성은 bundle manifest/README가 가리키는 `*_v03_runpod_safe.json` workflow를 우선 사용한다. 원본 `*_v02_sprite.json`과 `api_no_audio` workflow는 보존/비교용으로 유지한다. MP4는 preview 확인용으로만 사용하고, 게임용 sprite sheet는 반드시 raw PNG frame에서 만든다.

| 파일 | 용도 | 출력 |
|---|---|---|
| `api_no_audio/ltx_fish_swim_no_audio_api_v01.json` | 물고기 수영 RunPod API 실행 | MP4, raw frame, 4프레임 시트 |
| `api_no_audio/ltx_fish_turn_no_audio_api_v01.json` | 물고기 방향 전환 RunPod API 실행 | MP4, raw frame, 6프레임 시트 |
| `api_no_audio/tvl_ltx_8dir_gojo_down_no_audio_api_v01.json` | 기존 8방향 샘플 회귀 확인 | MP4, raw frame, 8프레임 시트 |

## 2. ComfyUI 출력 폴더 구조

권장 구조:

```text
outputs/
  tvl_all_in_one/
    raw_frame/
      frame_000.png
      frame_001.png
      ...
      frame_048.png
  fish/
    carp/
      raw_frame/
        frame_000.png
        ...
  bobber/
    basic/
      raw_frame/
        frame_000.png
        ...
```

ComfyUI에서 green screen 배경으로 저장한 연속 프레임을 `raw_frame` 폴더에 둔다. 원본 프레임은 사람이 Aseprite/Krita에서 다시 고칠 수 있도록 삭제하지 않는다.

## 3. 후처리 CLI 사용법

LTX 게임용 기본 파이프라인:

1. `source_fish.png` 같은 source image를 준비한다.
2. RunPod upload bundle의 `*_v03_runpod_safe.json`으로 LTX I2V를 실행한다.
3. ComfyUI에서 raw PNG frames를 저장한다.
4. `tools/process_ltx_frames.py`로 필요한 4~8프레임만 선별한다.
5. green screen/chroma key와 alpha를 정리한다.
6. bbox 기준으로 `center`, `bottom`, `baseline` 정렬을 적용한다.
7. Godot용 PNG sprite sheet와 metadata JSON을 생성한다.
8. Godot에서 Filter `Nearest`, Mipmaps `Off`, Repeat `Disabled`로 import한다.

1차 vertical slice 에셋은 배치 도구로 한 번에 처리할 수 있다.

```bash
python tools/process_vertical_slice_assets.py
python tools/process_vertical_slice_assets.py --apply
python tools/audit_godot_assets.py
```

- 첫 번째 명령은 실행할 후처리 명령과 missing input을 출력한다.
- `--apply`는 존재하는 raw frame 폴더만 실제 처리한다.
- `audit_godot_assets.py`는 `godot_fishing_aquarium/assets/sprites/ASSET_MANIFEST.json` 기준으로 metadata, PNG, placeholder 여부를 `reports/godot_asset_audit.*`에 기록한다.

RunPod에서 다운로드한 출력 폴더 또는 zip을 로컬 Godot 에셋까지 한 번에 연결하려면 아래 명령을 사용한다.

```bash
python tools/receive_runpod_assets.py
python tools/receive_runpod_assets.py --source <downloaded-runpod-output-folder> --apply --strict
python tools/receive_runpod_assets.py --source <downloaded-runpod-output.zip> --apply --strict
python tools/runpod_to_godot_assets.py --source <downloaded-runpod-output-folder>
python tools/runpod_to_godot_assets.py --source <downloaded-runpod-output-folder> --apply
python tools/runpod_to_godot_assets.py --source <downloaded-runpod-output-folder> --apply --strict
python tools/runpod_to_godot_assets.py --source <downloaded-runpod-output.zip> --apply --strict
```

- `receive_runpod_assets.py`는 source를 생략하면 `Downloads`, 프로젝트 후보 폴더, `F:/AI/ComfyUI/output(s)`를 스캔해 import 가능한 raw PNG 후보를 찾고, source가 있으면 import/finalize/audit/sprite quality/next-action 갱신을 한 번에 실행한다.
- 첫 번째 명령은 dry-run으로 import/finalize/audit/completion 흐름을 확인한다.
- `--apply`는 RunPod PNG를 `outputs/ltx/raw/<variant>/`로 복사하고 Godot용 sprite sheet를 생성한다.
- `--strict`는 placeholder asset, 누락 raw frame, sprite 품질 문제, completion blocker가 남아 있으면 실패한다.
- 결과는 `reports/runpod_asset_receiver.*`와 `reports/runpod_to_godot_assets.*`에 저장된다.
- import 단계는 `source_images/`와 `source_*.png` 입력 시드를 raw 결과로 오인하지 않도록 제외한다.
- import 단계는 raw PNG를 복사하기 전에 corrupt PNG, 전부 투명한 프레임, green-screen만 있는 프레임, 정지 프레임, 프레임 크기 불일치를 검사한다. `--strict`에서는 required asset이 `quality_review` 또는 `quality_failed`이면 finalize를 중단한다.
- `reports/runpod_output_import.md`의 `quality`, `alpha`, `non-green`, `green`, `diff` 열을 보고 RunPod 결과가 실제 애니메이션 프레임인지 확인한다. 특히 `diff`가 0에 가깝고 `quality_review`가 뜨면 “4프레임이 모두 같은 동작”일 가능성이 높다.
- `reports/runpod_asset_readiness.md`와 `runpod_jobs/vertical_slice_assets/README.md`는 각 job의 정확한 `source image` 파일명과 intended frames/fps를 표시한다. RunPod ComfyUI input 폴더에는 이 이름 그대로 source PNG를 넣어야 한다.
- `python tools/export_runpod_job_bundle.py`는 `runpod_jobs/vertical_slice_assets/source_images/`에 현재 Godot sprite sheet 첫 프레임에서 추출한 512x512 source PNG도 함께 만든다. 품질이 더 좋은 원본이 있으면 같은 파일명으로 덮어쓴 뒤 RunPod에 올린다.
- `python tools/export_runpod_job_bundle.py --zip`은 `runpod_jobs/vertical_slice_assets.zip`을 만든다. 이 zip에는 `workflows/`, `source_images/`, `README.md`, `RUNPOD_JOB_MANIFEST.json`이 함께 들어간다.
- RunPod 결과를 어디에 내려받았는지 헷갈리면 `python tools/discover_runpod_outputs.py`를 실행한다. 이 도구는 `Downloads`, 프로젝트 후보 폴더, `F:/AI/ComfyUI/output(s)`에서 required raw PNG 후보를 찾고 `reports/runpod_output_discovery.md`에 추천 import 명령을 기록한다.
- `python tools/validate_runpod_bundle.py`는 `reports/runpod_source_contact_sheet.png`도 생성한다. RunPod에 올리기 전에 bobber/prop/character source image가 의도한 실루엣인지 이 contact sheet로 먼저 확인한다.
- `python tools/validate_runpod_environment.py`는 cached 또는 active RunPod `/object_info`와 v02 workflow node type을 비교한다. Deno LTX 노드가 blocking missing으로 나오면 RunPod ComfyUI에 해당 custom node를 설치/활성화하고 `/object_info`를 새로 받아 다시 검증한다.
- `python tools/build_runpod_environment_repair_guide.py`는 missing node type을 로컬 `F:/AI/ComfyUI/custom_nodes`와 대조해, RunPod에 설치/복사할 후보 플러그인과 로컬에서도 찾지 못한 노드를 `reports/runpod_environment_repair_guide.md`에 정리한다.
- `python tools/export_runpod_custom_nodes_bundle.py`는 repair guide의 후보 플러그인을 `runpod_jobs/custom_nodes/runpod_custom_nodes.zip`으로 묶는다. RunPod에서 Deno LTX 노드가 없으면 이 zip을 ComfyUI `custom_nodes/`에 풀고 재시작한 뒤 `/object_info`를 다시 확인한다.
- `python tools/export_runpod_upload_pack.py`는 `vertical_slice_assets.zip`과 `runpod_custom_nodes.zip`을 `runpod_jobs/upload_pack/runpod_upload_pack.zip` 하나로 묶고 `START_HERE.md`를 넣는다. RunPod에는 이 파일 하나만 올려도 된다.
- `python tools/validate_runpod_upload_pack.py`는 최상위 upload pack 안에 `START_HERE.md`, `RUNPOD_OPERATOR_CHECKLIST.md`, `vertical_slice_assets.zip`, `runpod_custom_nodes.zip`이 모두 있고 nested asset zip 안에 manifest/workflow/source image가 있는지 확인한다.
- `python tools/runpod_goal_orchestrator.py`는 비용 없는 dry-run 기본값으로 upload pack 검증, Pod discovery, Pod start preview, ComfyUI 대기 1회, operator checklist/next action 갱신을 한 번에 수행한다. 실제 Pod 시작은 비용이 발생할 수 있으므로 `--pod-id <pod_id> --apply-start`를 명시했을 때만 진행한다.
- `runpod_upload_pack.zip`은 업로드용 묶음이지 다운로드 결과물이 아니다. 이 파일을 import 명령에 넣으면 `Source diagnosis: upload_pack`가 떠야 정상이며, 그 경우 RunPod에서 workflow 실행 후 ComfyUI output/raw PNG를 내려받아 다시 import한다.
- active ComfyUI URL이 있으면 `python tools/fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict`로 `/object_info`를 받아오고 환경 검증까지 한 번에 갱신한다.
- RunPod API 키가 로컬 env 파일에 있으면 `python tools/discover_runpod_pods.py`로 현재 Pod 상태와 ComfyUI proxy URL 후보를 확인한다. 실행 중인 URL이 없으면 RunPod 콘솔에서 기존 Pod를 시작한 뒤 다시 실행한다.
- `python tools/start_runpod_pod.py`는 기존 Pod 시작 명령을 dry-run으로 리포트한다. 실제 시작은 비용이 발생할 수 있으므로 `--apply`를 명시했을 때만 `POST /pods/{podId}/start`를 호출한다.
- Pod를 시작한 직후에는 `python tools/wait_for_runpod_comfyui.py --fetch-object-info --strict-object-info`로 RUNNING 상태와 ComfyUI URL을 기다린 뒤 `/object_info` 환경 검증까지 이어간다.
- 업로드 전 `python tools/validate_runpod_bundle.py`를 실행하면 zip, manifest, workflow, source image 크기와 내용을 검증한다. 또한 각 workflow JSON 안에 해당 `source image` 파일명과 `outputs/ltx/raw/<variant>/frame` raw 저장 prefix가 들어 있는지도 확인한다. 결과는 `reports/runpod_bundle_validation.*`에 저장된다.
- `python tools/patch_runpod_safe_workflows.py --zip`은 업로드 bundle 안에 원본 v02를 보존한 채 `*_v03_runpod_safe.json` 사본을 만든다. 이 사본은 cached RunPod object_info에 없는 `LTXFloatToInt`와 `RAMCleanup`을 제거하고, job manifest의 FPS를 PromptGuide 위젯에 직접 넣어 RunPod에서 필요한 custom node 수를 줄인다.
- RunPod에서 실제로 작업할 때는 `python tools/build_runpod_operator_checklist.py`가 만든 `reports/runpod_operator_checklist.md`를 따른다. 이 문서는 업로드 zip, source image 파일명, 실행할 workflow, 필요한 raw PNG 최소 프레임 수, 다운로드 후 로컬 명령을 한 화면에 정리한다.

에셋이 Godot에 연결된 뒤에는 스프라이트 시트 자체도 검사한다.

```bash
python tools/inspect_sprite_quality.py
python tools/inspect_sprite_quality.py --strict
```

- `reports/sprite_quality_report.*`에 프레임 alpha, 평균 프레임 차이, placeholder 여부가 기록된다.
- `reports/sprite_contact_sheet.png`에 각 asset의 프레임이 확대 contact sheet로 저장된다.
- `--strict`는 정지 프레임, 투명 프레임, 메타데이터 크기 불일치, placeholder가 있으면 실패한다.
- RunPod 결과를 받아도 4프레임이 거의 같은 동작이면 여기서 `frames appear static`으로 걸린다. 동시에 contact sheet를 열어 프레임 크롭, 투명도, 픽셀 경계, 동작 차이를 눈으로 확인한다.

권장 Godot 폴더:

```text
res://assets/sprites/fish/
res://assets/sprites/character/
res://assets/sprites/rods/
res://assets/sprites/aquarium/
res://assets/sprites/icons/
```

파일명 규칙:

```text
fish_carp_swim_64x32_4f_v01.png
char_player_walk_64x64_8f_v01.png
bobber_basic_bite_32x32_4f_v01.png
reel_t1_spin_64x64_4f_v01.png
```

기본 명령:

```bash
python tools/process_spritesheet.py \
  --input outputs/tvl_all_in_one/raw_frame \
  --preset character_run \
  --start-frame 4 \
  --end-frame 44 \
  --frame-count 8 \
  --green-threshold 40 \
  --align baseline \
  --output godot_fishing_aquarium/assets/sprites/character/char_player_run_64x64_8f_v01.png
```

직접 인덱스를 지정하는 예:

```bash
python tools/process_spritesheet.py \
  --input outputs/fish/carp/raw_frame \
  --preset fish_small \
  --indices 0,12,24,36 \
  --align center \
  --output godot_fishing_aquarium/assets/sprites/fish/fish_carp_swim_64x32_4f_v01.png
```

도구가 함께 생성하는 파일:

```text
char_player_run_64x64_8f_v01.png
char_player_run_64x64_8f_v01.json
char_player_run_64x64_8f_v01_raw_selected/
char_player_run_64x64_8f_v01_processed_frames/
```

## 4. 프리셋 설명

프리셋은 `tools/sprite_presets.json`에서 관리한다.

| 프리셋 | 용도 | 셀 | 프레임 | 정렬 |
|---|---:|---:|---:|---|
| `character_run` | 플레이어 달리기 | 64x64 | 8 | baseline |
| `character_walk` | 플레이어 걷기 | 64x64 | 6 | baseline |
| `character_cast` | 캐스팅 | 64x64 | 4 | baseline |
| `character_hookset` | 훅셋 | 64x64 | 4 | baseline |
| `character_reel` | 릴 감기 | 64x64 | 4 | baseline |
| `fish_small` | 작은 물고기 수영 | 64x32 | 4 | center |
| `fish_turn_small` | 작은 물고기 방향 전환 | 64x32 | 6 | center |
| `fish_large` | 큰 물고기 수영 | 96x48 | 4 | center |
| `fish_turn_large` | 큰 물고기 방향 전환 | 96x48 | 6 | center |
| `bobber` | 찌 입질 | 32x32 | 4 | center |
| `reel` | 릴 회전 | 64x64 | 4 | center |
| `aquarium_prop` | 정적 수족관 장식 | 32x32 | 1 | center |
| `aquarium_prop_animated` | 움직이는 수족관 장식 | 48x48 | 4 | center |

## 5. 주요 옵션

- `--start-frame`, `--end-frame`: 사용할 프레임 범위
- `--frame-count`: 범위 안에서 균등 샘플링할 프레임 수
- `--indices`: 직접 프레임 번호 지정
- `--stride`: 일정 간격으로 프레임 선택
- `--green-threshold`: green screen 제거 민감도
- `--spill-cleanup`: 외곽 녹색 번짐 완화 강도
- `--alpha-threshold`: 낮은 알파값 제거 기준
- `--align center`: 물고기, 찌, 릴, 아이콘
- `--align baseline`: 캐릭터 발바닥 기준선
- `--baseline-offset`: 발바닥 기준선을 셀 하단에서 얼마나 띄울지
- `--max-colors`: 팔레트 색 수 제한

## 6. Godot Import 설정

픽셀 아트가 흐려지지 않도록 Godot에서 다음 설정을 사용한다.

- Filter: Nearest
- Mipmaps: Off
- Repeat: Disabled

Godot 4에서는 Texture Import 탭에서 필터를 끄고, 필요하면 프로젝트 기본 Texture Filter도 Nearest로 맞춘다.

## 7. 추천 폴더 구조

```text
godot_fishing_aquarium/
  assets/
    sprites/
      character/
      fish/
      bobber/
      reel/
      aquarium/
```

메타데이터 JSON의 `path`는 출력 파일이 `godot_fishing_aquarium` 아래에 있으면 `res://assets/...` 형식으로 저장된다.

## 8. 파일명 규칙

```text
fish_carp_swim_64x32_4f_v01.png
fish_catfish_swim_96x48_4f_v01.png
char_player_run_64x64_8f_v01.png
char_player_cast_64x64_4f_v01.png
bobber_basic_bite_32x32_4f_v01.png
reel_t1_spin_64x64_4f_v01.png
```

권장 패턴:

```text
<category>_<name>_<action>_<cell-width>x<cell-height>_<frame-count>f_v<version>.png
```

## 9. 검수 체크리스트

- 프레임마다 캐릭터/물고기의 크기가 튀지 않는가
- green screen 배경이 투명하게 제거됐는가
- 외곽에 녹색 테두리가 남지 않았는가
- 캐릭터 발바닥 기준선이 흔들리지 않는가
- 물고기/찌/릴은 셀 중앙에 안정적으로 놓였는가
- 결과물이 흐릿하지 않고 nearest 픽셀 느낌을 유지하는가
- Godot에서 셀 크기와 프레임 수가 메타데이터와 일치하는가
- 원본 프레임과 processed frame이 둘 다 남아 있는가
