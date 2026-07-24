"""Modal host for the Deno LTX no-audio ComfyUI pipeline.

Deploy this only after the model Volume has been populated as described in
README.md.  The server exposes ComfyUI on a 24 GB L4 and never loads audio
models or preview/interpolation nodes for the supplied idle workflow.
"""

from __future__ import annotations

import subprocess

import modal


APP_NAME = "pixel-idle-ltx"
COMFY_ROOT = "/opt/ComfyUI"
MODEL_ROOT = "/models"

app = modal.App(APP_NAME)
models = modal.Volume.from_name("pixel-idle-ltx-models", create_if_missing=True)
outputs = modal.Volume.from_name("pixel-idle-ltx-outputs", create_if_missing=True)
inputs = modal.Volume.from_name("pixel-idle-ltx-inputs", create_if_missing=True)

image = (
    modal.Image.debian_slim(python_version="3.12")
    .apt_install("ffmpeg", "git")
    .run_commands(
        f"git clone --depth 1 https://github.com/comfyanonymous/ComfyUI.git {COMFY_ROOT}",
        f"pip install --no-cache-dir -r {COMFY_ROOT}/requirements.txt",
        f"git clone --depth 1 https://github.com/city96/ComfyUI-GGUF.git {COMFY_ROOT}/custom_nodes/ComfyUI-GGUF",
        f"git clone --depth 1 https://github.com/Deno2026/comfyui-deno-custom-nodes.git {COMFY_ROOT}/custom_nodes/comfyui-deno-custom-nodes",
        f"git clone --depth 1 https://github.com/kijai/ComfyUI-KJNodes.git {COMFY_ROOT}/custom_nodes/comfyui-kjnodes",
        f"pip install --no-cache-dir -r {COMFY_ROOT}/custom_nodes/ComfyUI-GGUF/requirements.txt",
        f"pip install --no-cache-dir -r {COMFY_ROOT}/custom_nodes/comfyui-kjnodes/requirements.txt",
        f"mkdir -p {COMFY_ROOT}/models {COMFY_ROOT}/input",
        f"ln -s {MODEL_ROOT}/unet {COMFY_ROOT}/models/unet",
        f"ln -s {MODEL_ROOT}/vae {COMFY_ROOT}/models/vae",
        f"ln -s {MODEL_ROOT}/text_encoders {COMFY_ROOT}/models/text_encoders",
    )
    # Keep the project's proven video-only Deno loader. The upstream combined
    # loader now insists on an audio VAE, which this no-audio job intentionally
    # does not ship or load.
    .add_local_file(
        r"F:\AI\ComfyUI\custom_nodes\comfyui-deno-custom-nodes\deno_ltx23_preset_loader.py",
        remote_path=f"{COMFY_ROOT}/custom_nodes/comfyui-deno-custom-nodes/deno_ltx23_preset_loader.py",
        copy=True,
    )
    .add_local_file(
        r"F:\AI\ComfyUI\custom_nodes\comfyui-deno-custom-nodes\__init__.py",
        remote_path=f"{COMFY_ROOT}/custom_nodes/comfyui-deno-custom-nodes/__init__.py",
        copy=True,
    )
    .add_local_dir(
        r"F:\AI\ComfyUI\custom_nodes\tvl_sprite_tools",
        remote_path=f"{COMFY_ROOT}/custom_nodes/tvl_sprite_tools",
        copy=True,
    )
)


@app.function(
    image=image,
    gpu="L4",
    cpu=4,
    memory=32768,
    timeout=60 * 60,
    scaledown_window=60,
    volumes={MODEL_ROOT: models, "/inputs": inputs, "/outputs": outputs},
)
@modal.web_server(8188, startup_timeout=120)
def comfyui() -> None:
    subprocess.Popen(
        [
            "python",
            "main.py",
            "--listen",
            "0.0.0.0",
            "--port",
            "8188",
            "--reserve-vram",
            "0.75",
            "--input-directory",
            "/inputs",
            "--output-directory",
            "/outputs",
        ],
        cwd=COMFY_ROOT,
    )
