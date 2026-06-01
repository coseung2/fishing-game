# ComfyUI 프롬프트 프리셋

현재 워크플로우 `tvl_image_to_spritesheet_all_in_one_preview_ui_v2.json`은 다음 흐름을 유지한다.

```text
Source Image To Pixel Character
-> Pixel Character To Motion Frames
-> Frames To Sprite Sheet
```

이 문서는 같은 워크플로우에 넣을 수 있는 Godot 낚시게임용 프롬프트 프리셋을 정리한다. 프롬프트 본문은 ComfyUI에 넣기 쉽도록 영어로 작성하고, 설명은 한국어로 둔다.

## 분리된 워크플로우 JSON

용도별 JSON은 `comfyui_workflows/`에 있다. 원본은 `comfyui_workflows/original/tvl_image_to_spritesheet_all_in_one_preview_ui_v2.original.json`으로 보존했다.

| 파일 | 주 용도 |
|---|---|
| `tvl_character_run_preview_ui_v2.json` | 캐릭터 달리기 |
| `tvl_character_walk_preview_ui_v2.json` | 캐릭터 걷기 |
| `tvl_character_cast_preview_ui_v2.json` | 캐릭터 캐스팅 |
| `tvl_character_hookset_preview_ui_v2.json` | 캐릭터 훅셋 |
| `tvl_character_reel_preview_ui_v2.json` | 캐릭터 릴 감기 |
| `tvl_fish_swim_preview_ui_v2.json` | 물고기 수영 |
| `tvl_fish_turn_preview_ui_v2.json` | 물고기 방향 전환 |
| `tvl_bobber_bite_preview_ui_v2.json` | 찌 입질 |
| `tvl_reel_spin_preview_ui_v2.json` | 릴 회전 |
| `tvl_aquarium_prop_preview_ui_v2.json` | 수족관 장식 |

물고기/찌/릴/장식용 JSON은 캐릭터 유지 문구를 제거했다. 그래도 사람 실루엣이 나오면 LoRA 영향이 남은 것이므로 해당 JSON의 LoRA 강도를 더 낮추거나 우회 버전을 만든다.

## LTX 2.3 워크플로우

LTX 2.3 변환본은 `comfyui_workflows/ltx/`에 있다. 기존 Wan/all-in-one JSON과 섞지 않고, 영상 생성 검증용으로 별도 관리한다.

| 파일 | 용도 |
|---|---|
| `ltx_fish_swim_i2v_v01.json` | 물고기 수영 |
| `ltx_fish_turn_i2v_v01.json` | 물고기 방향 전환 |
| `ltx_character_walk_i2v_v01.json` | 캐릭터 걷기 |
| `ltx_character_cast_i2v_v01.json` | 캐릭터 캐스팅 |
| `ltx_bobber_bite_i2v_v01.json` | 찌 입질 |
| `ltx_reel_spin_i2v_v01.json` | 릴 회전 |
| `ltx_aquarium_prop_i2v_v01.json` | 수족관 장식 idle |

LTX용 프롬프트는 각 JSON의 `DenoLTXPromptGuide` 노드에 들어 있다. 결과가 배경만 흔들리면 입력 이미지를 더 작게 중앙 배치하고 배경을 단색으로 고정한 뒤 다시 테스트한다.

`*_v02_sprite.json` 패치본은 원본 prompt를 노드 `properties.tvl_original_positive_prompt`에 보존하고, 게임 sprite 안정성을 위한 문구를 추가한다.

| Variant | 개선 방향 |
|---|---|
| `ltx_fish_swim_i2v_v01.json` | 물고기가 캔버스를 가로질러 이동하지 않고, 배경이 완전히 고정되며, 같은 실루엣으로 짧은 loop swim cycle을 만들도록 강화 |
| `ltx_fish_turn_i2v_v01.json` | 방향 전환은 보너스 연출로 쓰되, 즉시 미러링이 아니라 몸이 굽고 꼬리가 따라오는 전환을 요구 |
| `ltx_character_walk_i2v_v01.json` | fixed ground baseline, feet stay on same line, no sliding, no scale/camera drift를 추가 |
| `ltx_character_cast_i2v_v01.json` | loopable 대신 one-shot action, idle stance 시작, fishing stance 종료로 변경 |
| `ltx_bobber_bite_i2v_v01.json` | changing waterline, moving camera, bobber size change, extra bobbers를 negative에 추가 |
| `ltx_reel_spin_i2v_v01.json` | AI I2V보다 reel_body/reel_handle 파츠 분리 후 Godot rotation 또는 수작업 4프레임이 더 안정적일 수 있음 |

## LTX 개선 프롬프트 요약

### Fish Swim

```text
Pixel art golden carp fish swimming in place on a perfectly static plain background, fixed camera. The fish itself moves visibly in every frame: body bends in a clear S-curve, tail fin sweeps widely left and right, pectoral and belly fins flutter. The fish does not move across the canvas, background remains perfectly static, same fish silhouette, loopable short swim cycle.
```

### Character Walk

```text
Pixel art chibi fisherman character walking in place, fixed camera, full body centered, stable outfit and colors. Clear readable walk cycle with alternating feet, knees bending, arms swinging opposite the legs, subtle body bob, fixed ground baseline, feet stay on the same ground line, no sliding, no change in scale, no camera drift, full body remains visible.
```

### Character Cast

```text
Pixel art chibi fisherman casting a fishing rod, fixed camera, full body centered, same outfit and colors. Short game action animation with a clear start pose and clear end pose: starts from idle stance, rod pulls back, body twists, rod swings forward, line releases, then ends in stable fishing stance.
```

## 공통 네거티브

```text
standing still, frozen pose, camera movement, zoom, rotation, realistic, 3d render, blurry, motion smear, extra limbs, missing limbs, cropped body, changing outfit, changing colors, text, watermark, green spill, green outline, background bleeding into character.
```

## 캐릭터 걷기

플레이어가 낚시터 맵에서 이동할 때 쓰는 기본 걷기 애니메이션.

```text
Pixel art game animation of the same chibi fisherman character, full body centered, fixed camera, clean flat pure green background. The character is walking in place with small readable steps, arms gently swinging, body slightly bobbing, looping 2D RPG walk cycle, same outfit, same hair, same face, consistent pixel art, consistent scale.
```

권장 후처리:

```bash
python tools/process_spritesheet.py --input outputs/character/walk/raw_frame --preset character_walk --frame-count 6 --align baseline --output godot_fishing_aquarium/assets/sprites/character/char_player_walk_64x64_6f_v01.png
```

## 캐릭터 캐스팅

1인칭 낚시 진입 전이나 HUD 캐릭터 표현에 사용할 수 있는 캐스팅 액션.

```text
Pixel art game animation of the same chibi fisherman character, full body centered, fixed camera, clean flat pure green background. The character performs a fishing rod casting motion: raises the fishing rod back, swings forward, releases the line, then returns to a stable fishing stance. Readable exaggerated motion for a 2D sprite sheet, same outfit, same hair, consistent pixel art.
```

권장 후처리:

```bash
python tools/process_spritesheet.py --input outputs/character/cast/raw_frame --preset character_cast --frame-count 4 --align baseline --output godot_fishing_aquarium/assets/sprites/character/char_player_cast_64x64_4f_v01.png
```

## 캐릭터 훅셋

입질 직후 낚싯대를 확 올리는 짧은 타격 모션.

```text
Pixel art game animation of the same chibi fisherman character, full body centered, fixed camera, clean flat pure green background. The character quickly pulls the fishing rod upward for a hook set, strong upward arm motion, body leans back slightly, short snappy animation, same outfit, same hair, consistent pixel art.
```

권장 후처리:

```bash
python tools/process_spritesheet.py --input outputs/character/hookset/raw_frame --preset character_hookset --frame-count 4 --align baseline --output godot_fishing_aquarium/assets/sprites/character/char_player_hookset_64x64_4f_v01.png
```

## 캐릭터 릴 감기

릴을 감는 반복 동작. 낚시 전투 UI나 작은 캐릭터 오버레이에 쓴다.

```text
Pixel art game animation of the same chibi fisherman character, full body centered, fixed camera, clean flat pure green background. The character holds a fishing rod and reels with one hand, small repeated circular hand motion, stable stance, looping fishing reel animation, same outfit, same hair, consistent pixel art.
```

권장 후처리:

```bash
python tools/process_spritesheet.py --input outputs/character/reel/raw_frame --preset character_reel --indices 0,12,24,36 --align baseline --output godot_fishing_aquarium/assets/sprites/character/char_player_reel_64x64_4f_v01.png
```

## 물고기 수영

수족관 전시, 물속 실루엣, 도감 미리보기에 쓴다.

```text
pixel art sprite sheet, side view fish, 4 frame swim animation, pure green background or transparent background, centered in each frame, consistent size, readable silhouette, crisp pixel edges, 1 row 4 columns, game asset. Four visibly different key poses: frame 1 tail slightly up, frame 2 tail strongly up, frame 3 tail slightly down, frame 4 tail strongly down. Body rear subtly waves, pectoral fins flutter, no identical frames.
```

작은 물고기:

```bash
python tools/process_spritesheet.py --input outputs/fish/carp/raw_frame --preset fish_small --indices 0,12,24,36 --align center --output godot_fishing_aquarium/assets/sprites/fish/fish_carp_swim_64x32_4f_v01.png
```

큰 물고기:

```bash
python tools/process_spritesheet.py --input outputs/fish/tuna/raw_frame --preset fish_large --indices 0,12,24,36 --align center --output godot_fishing_aquarium/assets/sprites/fish/fish_tuna_swim_96x48_4f_v01.png
```

## 물고기 방향 전환

수족관, 맵, 전투 연출에서 물고기가 오른쪽 이동에서 왼쪽 이동으로 바뀌거나 그 반대로 바뀔 때 쓴다. 단순 좌우 반전으로 처리하지 말고, 몸통 폭이 좁아지는 회전 중간 포즈를 별도 에셋으로 둔다.

```text
pixel art sprite sheet, side view fish turning around, 6 frame turn animation, pure green background or transparent background, centered in each frame, consistent species, consistent colors, crisp pixel edges, 1 row 6 columns, game asset. Six visibly different key poses: frame 1 fish facing right side view, frame 2 rear body bends toward camera, frame 3 narrow front three-quarter pose, frame 4 narrow opposite three-quarter pose, frame 5 fish facing left side view, frame 6 settle into left swim pose. Body compresses during the turn, tail crosses behind the body, pectoral fins flutter, no identical frames, no static frames.
```

작은 물고기:

```bash
python tools/process_spritesheet.py --input outputs/fish/carp_turn/raw_frame --preset fish_turn_small --frame-count 6 --align center --output godot_fishing_aquarium/assets/sprites/fish/fish_carp_turn_64x32_6f_v01.png
```

큰 물고기:

```bash
python tools/process_spritesheet.py --input outputs/fish/tuna_turn/raw_frame --preset fish_turn_large --frame-count 6 --align center --output godot_fishing_aquarium/assets/sprites/fish/fish_tuna_turn_96x48_6f_v01.png
```

## 찌 입질

입질 대기, 예신, 본신 표시용.

```text
pixel art sprite sheet, fishing bobber bite animation, 4 frames, pure green background or transparent background, centered object, crisp pixel edges, small game asset, 1 row 4 columns.
```

권장 후처리:

```bash
python tools/process_spritesheet.py --input outputs/bobber/basic/raw_frame --preset bobber --indices 0,12,24,36 --align center --output godot_fishing_aquarium/assets/sprites/bobber/bobber_basic_bite_32x32_4f_v01.png
```

## 릴 회전

드래그/릴 감기 UI 또는 장비 화면에 쓴다.

```text
pixel art sprite sheet, fishing reel handle rotating animation, 4 frames, pure green background or transparent background, centered object, crisp pixel edges, 1 row 4 columns.
```

권장 후처리:

```bash
python tools/process_spritesheet.py --input outputs/reel/t1/raw_frame --preset reel --indices 0,12,24,36 --align center --output godot_fishing_aquarium/assets/sprites/reel/reel_t1_spin_64x64_4f_v01.png
```

## 수족관 장식

산호, 수초, 돌, 조명, 작은 장식품에 쓴다. 정적 오브젝트는 1프레임, 움직이는 수초나 버블 장식은 4프레임을 권장한다.

```text
pixel art aquarium decoration game asset, centered object, pure green background or transparent background, crisp pixel edges, readable silhouette, no text, no watermark, clean small prop for a fishing aquarium tycoon game.
```

정적 장식:

```bash
python tools/process_spritesheet.py --input outputs/aquarium/plant/raw_frame --preset aquarium_prop --frame-count 1 --align center --output godot_fishing_aquarium/assets/sprites/aquarium/aquarium_plant_32x32_1f_v01.png
```

움직이는 장식:

```bash
python tools/process_spritesheet.py --input outputs/aquarium/seaweed/raw_frame --preset aquarium_prop_animated --indices 0,12,24,36 --align center --output godot_fishing_aquarium/assets/sprites/aquarium/aquarium_seaweed_48x48_4f_v01.png
```
