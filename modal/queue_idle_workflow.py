#!/usr/bin/env python
"""Submit the generated no-audio idle API workflow to a Modal ComfyUI URL."""

from __future__ import annotations

import argparse
import json
import time
import urllib.request
import uuid
from pathlib import Path


DEFAULT_WORKFLOW = Path(__file__).resolve().parent / "workflows" / "cat_idle_no_audio_api.json"


def get_json(url: str) -> dict:
    with urllib.request.urlopen(url, timeout=30) as response:
        return json.loads(response.read().decode("utf-8"))


def post_json(url: str, payload: dict) -> dict:
    request = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=120) as response:
        return json.loads(response.read().decode("utf-8"))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-url", required=True, help="Modal ComfyUI URL printed by modal deploy")
    parser.add_argument("--workflow", type=Path, default=DEFAULT_WORKFLOW)
    parser.add_argument("--wait", action="store_true")
    args = parser.parse_args()

    base_url = args.base_url.rstrip("/")
    workflow = json.loads(args.workflow.read_text(encoding="utf-8"))
    response = post_json(f"{base_url}/prompt", {"prompt": workflow, "client_id": uuid.uuid4().hex})
    prompt_id = str(response["prompt_id"])
    print(f"Queued {prompt_id}")

    if not args.wait:
        return
    while True:
        history = get_json(f"{base_url}/history/{prompt_id}")
        if prompt_id in history:
            print(json.dumps(history[prompt_id], ensure_ascii=False, indent=2))
            return
        time.sleep(5)


if __name__ == "__main__":
    main()
