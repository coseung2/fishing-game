# Modal: LTX no-audio character idle

This is a deployment scaffold for the existing fishing-game LTX pipeline.  It
uses the Deno video-only loader, a 24 GB L4 GPU, and raw PNG output only.
No GPU is allocated until the server is deployed.

## 1. Prepare the API graph

From the project root:

```powershell
py -3.12 modal/prepare_character_idle_workflow.py
py -3.12 modal/prepare_cat_source_image.py --input tmp/cat_idle_latest_export3.png --output modal/assets/source_cat_idle_v02.png
```

The generated `modal/workflows/cat_idle_no_audio_api.json` starts from
the existing character no-audio graph.  It sets a 512x512, 17-frame, 10 FPS
idle prompt, keeps `SaveImage`, and removes MP4-preview and prebuilt-sheet
outputs.

## 2. Create and populate the model volume

Create the persistent volume once:

```powershell
py -3.12 -m modal volume create pixel-idle-ltx-models
```

Upload only these local model files.  They match the Deno video-only workflow:

```powershell
py -3.12 -m modal volume put pixel-idle-ltx-models "F:\AI\models\ComfyUI\unet\LTX-2.3-22B-distilled-1.1-Q4_K_M.gguf" unet/
py -3.12 -m modal volume put pixel-idle-ltx-models "F:\AI\models\ComfyUI\vae\LTX23_video_vae_bf16.safetensors" vae/
py -3.12 -m modal volume put pixel-idle-ltx-models "F:\AI\models\ComfyUI\text_encoders\gemma_3_12B_it_fp4_mixed.safetensors" text_encoders/
py -3.12 -m modal volume put pixel-idle-ltx-models "F:\AI\models\ComfyUI\text_encoders\ltx-2.3_text_projection_bf16.safetensors" text_encoders/
```

Do not upload the audio VAE.  The no-audio graph does not use it.

## 3. Deploy the ComfyUI server

```powershell
py -3.12 -m modal deploy modal/modal_comfyui_server.py
```

Modal prints the ComfyUI URL.  In that UI, upload
`modal/assets/source_cat_idle_v02.png` with the exact name `source_cat_idle.png`.
Then queue the generated API graph:

```powershell
py -3.12 modal/queue_idle_workflow.py --base-url "https://YOUR-MODAL-URL" --wait
```

Retrieve raw frames from the `pixel-idle-ltx-outputs` volume after the run.

## Cost guardrail

The deployment uses a single 24 GB L4, a 1-minute scale-down window, and a
60-minute hard function timeout.  Stop/delete the deployed app after testing
to avoid idle compute charges.
