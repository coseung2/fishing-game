#!/usr/bin/env python
"""Create a no-audio LTX cat-idle API workflow for Modal ComfyUI.

The source workflow is kept untouched.  This script removes preview/spritesheet
outputs so the remote worker writes a post-processed game sprite sheet.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "comfyui_workflows" / "ltx" / "api_no_audio" / "tvl_ltx_8dir_gojo_down_no_audio_api_v01.json"
DESTINATION = Path(__file__).resolve().parent / "workflows" / "cat_idle_no_audio_api.json"

POSITIVE = (
    "Pixel art game sprite animation: a cute seated black-and-white chibi cat, full body, "
    "front view, centered, large dark round eyes, pink inner ears, curled dark tail, crisp "
    "one-pixel outlines, on a plain solid chroma green background. Fixed camera. A subtle "
    "loopable idle: one natural gentle blink, tiny breathing body bob, small ear twitch, "
    "and slight tail-tip sway. The cat remains seated with paws on the same baseline."
)

NEGATIVE = (
    "walking, stepping, running, jumping, sliding paws, frozen pose, camera movement, zoom, "
    "crop, rotation, changing scale, changing fur markings, extra limbs, missing paws, blur, "
    "motion smear, text, watermark, subtitles, background effects, particles"
)


def main() -> None:
    workflow = json.loads(SOURCE.read_text(encoding="utf-8"))

    # The model Volume is linked under standard ComfyUI folders. Current
    # ComfyUI exposes these mounted files with their folder-qualified names.
    workflow["1"]["inputs"].update(
        {
            "gguf_unet_name": "unet/LTX-2.3-22B-distilled-1.1-Q4_K_M.gguf",
            "video_vae_name": "vae/LTX23_video_vae_bf16.safetensors",
            "text_encoder_name": "text_encoders/gemma_3_12B_it_fp4_mixed.safetensors",
            "text_projection_name": "text_encoders/ltx-2.3_text_projection_bf16.safetensors",
        }
    )

    # Text-to-video: DenoLTXSequencer's bypass returns the untouched text
    # conditioning and video latent. EmptyImage is only a required-but-unused
    # port placeholder; no source image is encoded or passed to LTX.
    workflow["2"] = {
        "class_type": "EmptyImage",
        "inputs": {"width": 1, "height": 1, "batch_size": 1, "color": 0},
        "_meta": {"title": "Unused T2V placeholder"},
    }
    # LTX generates the motion sequence. The TVL node below then samples its
    # decoded video frames into the final 24-cell game sheet.
    workflow["4"]["inputs"].update({"width": 512, "height": 512, "length": 25, "batch_size": 1})
    workflow["6"]["inputs"].update(
        {"positive_prompt": POSITIVE, "negative_prompt": NEGATIVE, "frame_rate": 10}
    )
    workflow["7"]["inputs"]["frame_rate"] = 10
    workflow["7"]["inputs"].update({"num_images": 0, "bypass": True})
    workflow["22"]["inputs"].update(
        {
            "cell_size": 64,
            "columns": 6,
            "max_frames": 24,
            "start_frame": 0,
            "sample_step": 1,
            "green_threshold": 95,
            "background_tolerance": 46,
            "quantize_colors": 48,
            "padding": 4,
            "bottom_margin": 2,
        }
    )
    workflow["23"]["inputs"]["filename_prefix"] = "idle/cat_prompt_t2v/sheet_24f_6x4_64"

    # VHS is only a preview/video-export branch. LTX's decoded images already
    # are the generated video frames, so TVL can process them directly without
    # encoding an intermediate MP4 or loading audio support.
    for node_id in ("19", "20", "21"):
        workflow.pop(node_id, None)

    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    DESTINATION.write_text(json.dumps(workflow, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {DESTINATION}")


if __name__ == "__main__":
    main()
