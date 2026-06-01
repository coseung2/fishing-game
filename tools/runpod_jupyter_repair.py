#!/usr/bin/env python
"""Upload the RunPod asset pack through Jupyter and install ComfyUI custom nodes."""

from __future__ import annotations

import argparse
import base64
import json
import time
import uuid
from datetime import datetime
from pathlib import Path

import requests
import websocket


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BASE_URL = "https://tt1byoynu1iadf-8888.proxy.runpod.net"
DEFAULT_PACK = ROOT / "runpod_jobs" / "upload_pack" / "runpod_upload_pack.zip"
DEFAULT_REPORT = ROOT / "reports" / "runpod_jupyter_repair.json"


def normalize_base_url(base_url: str) -> str:
    value = base_url.strip().rstrip("/")
    if not value:
        raise ValueError("Jupyter base URL is empty")
    if not value.startswith(("http://", "https://")):
        value = "https://" + value
    return value


def ws_base_url(base_url: str) -> str:
    if base_url.startswith("https://"):
        return "wss://" + base_url[len("https://") :]
    if base_url.startswith("http://"):
        return "ws://" + base_url[len("http://") :]
    raise ValueError(f"unsupported URL scheme: {base_url}")


def xsrf_headers(session: requests.Session, base_url: str) -> dict[str, str]:
    session.get(f"{base_url}/", timeout=30)
    token = session.cookies.get("_xsrf", "")
    return {"X-XSRFToken": token} if token else {}


def request_json(method: str, url: str, session: requests.Session | None = None, **kwargs) -> dict:
    requester = session.request if session else requests.request
    response = requester(method, url, timeout=kwargs.pop("timeout", 60), **kwargs)
    response.raise_for_status()
    if not response.content:
        return {}
    parsed = response.json()
    if not isinstance(parsed, dict):
        raise ValueError(f"Expected JSON object from {url}")
    return parsed


def upload_file(base_url: str, local_path: Path, remote_path: str, session: requests.Session) -> dict:
    payload = {
        "type": "file",
        "format": "base64",
        "content": base64.b64encode(local_path.read_bytes()).decode("ascii"),
    }
    headers = {"Content-Type": "application/json"}
    headers.update(xsrf_headers(session, base_url))
    return request_json(
        "PUT",
        f"{base_url}/api/contents/{remote_path.strip('/')}",
        json=payload,
        headers=headers,
        session=session,
        timeout=180,
    )


def start_kernel(base_url: str, session: requests.Session) -> str:
    payload = {"name": "python3"}
    headers = xsrf_headers(session, base_url)
    data = request_json("POST", f"{base_url}/api/kernels", json=payload, headers=headers, session=session, timeout=30)
    kernel_id = str(data.get("id", ""))
    if not kernel_id:
        raise RuntimeError("Jupyter did not return a kernel id")
    return kernel_id


def stop_kernel(base_url: str, kernel_id: str, session: requests.Session) -> None:
    try:
        headers = xsrf_headers(session, base_url)
        session.delete(f"{base_url}/api/kernels/{kernel_id}", headers=headers, timeout=20)
    except requests.RequestException:
        pass


def execute_code(base_url: str, kernel_id: str, code: str, timeout: int = 600) -> dict:
    session_id = uuid.uuid4().hex
    msg_id = uuid.uuid4().hex
    url = f"{ws_base_url(base_url)}/api/kernels/{kernel_id}/channels?session_id={session_id}"
    message = {
        "header": {
            "msg_id": msg_id,
            "username": "codex",
            "session": session_id,
            "msg_type": "execute_request",
            "version": "5.3",
        },
        "parent_header": {},
        "metadata": {},
        "content": {
            "code": code,
            "silent": False,
            "store_history": False,
            "user_expressions": {},
            "allow_stdin": False,
            "stop_on_error": True,
        },
        "buffers": [],
        "channel": "shell",
    }
    output: list[str] = []
    errors: list[str] = []
    status = "unknown"
    started = time.monotonic()
    ws = websocket.create_connection(url, timeout=30)
    try:
        ws.send(json.dumps(message))
        while time.monotonic() - started < timeout:
            raw = ws.recv()
            data = json.loads(raw)
            parent_id = data.get("parent_header", {}).get("msg_id")
            if parent_id != msg_id:
                continue
            msg_type = data.get("msg_type") or data.get("header", {}).get("msg_type")
            content = data.get("content", {})
            if msg_type == "stream":
                output.append(str(content.get("text", "")))
            elif msg_type == "error":
                errors.extend(str(item) for item in content.get("traceback", []))
                status = "error"
            elif msg_type == "execute_result":
                output.append(json.dumps(content.get("data", {}), ensure_ascii=False))
            elif msg_type == "status" and content.get("execution_state") == "idle":
                if status != "error":
                    status = "idle"
                break
        else:
            status = "timeout"
    finally:
        ws.close()
    return {"status": status, "stdout": "".join(output), "errors": errors}


def repair_code(remote_pack_name: str, restart: bool) -> str:
    restart_block = ""
    if restart:
        restart_block = r'''
print("Restarting ComfyUI on port 8188...")
subprocess.run("pkill -f 'python.*main.py.*8188' || true", shell=True, check=False)
subprocess.run("pkill -f 'ComfyUI.*main.py' || true", shell=True, check=False)
time.sleep(3)
log_path = "/workspace/comfyui_codex_restart.log"
cmd = "cd /workspace/ComfyUI && CUDA_VISIBLE_DEVICES=0 nohup python main.py --listen 0.0.0.0 --port 8188 > {log} 2>&1 &".format(log=log_path)
subprocess.run(cmd, shell=True, check=True)
print("ComfyUI restart launched; log:", log_path)
'''
    return f'''
import os, zipfile, subprocess, shutil, time
from pathlib import Path

root = Path.cwd()
pack_candidates = [
    root / {remote_pack_name!r},
    Path("/workspace") / {remote_pack_name!r},
    Path.home() / {remote_pack_name!r},
]
pack = next((item for item in pack_candidates if item.exists()), pack_candidates[0])
workspace = Path("/workspace")
job = workspace / "fishing_asset_job"
comfy = workspace / "ComfyUI"
custom_nodes = comfy / "custom_nodes"

print("cwd=", root)
print("pack_candidates=", [str(item) for item in pack_candidates])
print("pack=", pack, "exists=", pack.exists(), "size=", pack.stat().st_size if pack.exists() else 0)
if not pack.exists():
    raise FileNotFoundError(pack)

job.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(pack) as z:
    z.extractall(job)
print("upload pack extracted to", job)

custom_nodes.mkdir(parents=True, exist_ok=True)
nodes_zip = job / "runpod_custom_nodes.zip"
assets_zip = job / "vertical_slice_assets.zip"
with zipfile.ZipFile(nodes_zip) as z:
    z.extractall(custom_nodes)
print("custom nodes extracted to", custom_nodes)

assets_dir = job / "vertical_slice_assets"
with zipfile.ZipFile(assets_zip) as z:
    z.extractall(assets_dir)
print("vertical slice assets extracted to", assets_dir)

for req in sorted((custom_nodes / "comfyui-deno-custom-nodes").glob("requirements.txt")):
    print("Installing requirements:", req)
    subprocess.run(["python", "-m", "pip", "install", "-r", str(req)], check=False)

input_dir = comfy / "input"
input_dir.mkdir(parents=True, exist_ok=True)
for src in sorted((assets_dir / "source_images").glob("*.png")):
    dst = input_dir / src.name
    shutil.copy2(src, dst)
    print("copied source image", src.name, "->", dst)

workflow_dir = job / "workflows"
workflow_dir.mkdir(parents=True, exist_ok=True)
for wf in sorted((assets_dir / "workflows").glob("*_v03_runpod_safe.json")):
    shutil.copy2(wf, workflow_dir / wf.name)
    print("staged workflow", wf.name)

print("custom node dirs:", [p.name for p in sorted(custom_nodes.iterdir()) if p.is_dir() and "deno" in p.name.lower()])
{restart_block}
print("RUNPOD_REPAIR_DONE")
'''


def repair_runpod(base_url: str, pack: Path, remote_name: str, restart: bool) -> dict:
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "base_url": base_url,
        "pack": str(pack),
        "remote_name": remote_name,
        "uploaded": False,
        "kernel_id": "",
        "execution": {},
        "error": "",
    }
    session = requests.Session()
    upload_file(base_url, pack, remote_name, session)
    report["uploaded"] = True
    kernel_id = start_kernel(base_url, session)
    report["kernel_id"] = kernel_id
    try:
        report["execution"] = execute_code(base_url, kernel_id, repair_code(remote_name, restart), timeout=900)
    finally:
        stop_kernel(base_url, kernel_id, session)
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    execution = report.get("execution", {})
    lines = [
        "# RunPod Jupyter Repair",
        "",
        f"- Generated: {report.get('generated_at', '')}",
        f"- Base URL: `{report.get('base_url', '')}`",
        f"- Pack: `{report.get('pack', '')}`",
        f"- Uploaded: {'YES' if report.get('uploaded') else 'NO'}",
        f"- Kernel: `{report.get('kernel_id', '')}`",
        f"- Execution status: `{execution.get('status', '')}`",
    ]
    if report.get("error"):
        lines.append(f"- Error: {report['error']}")
    lines.extend(["", "## Output", "", "```text", str(execution.get("stdout", ""))[-8000:], "```"])
    if execution.get("errors"):
        lines.extend(["", "## Errors", "", "```text", "\n".join(execution.get("errors", []))[-8000:], "```"])
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Repair RunPod ComfyUI through the open Jupyter API.")
    parser.add_argument("--base-url", default=DEFAULT_BASE_URL)
    parser.add_argument("--pack", default=str(DEFAULT_PACK))
    parser.add_argument("--remote-name", default="runpod_upload_pack.zip")
    parser.add_argument("--restart-comfyui", action="store_true")
    parser.add_argument("--output", default=str(DEFAULT_REPORT))
    parser.add_argument("--apply", action="store_true", help="Actually upload and execute the repair. Without this, only writes a dry-run report.")
    args = parser.parse_args()

    base_url = normalize_base_url(args.base_url)
    pack = Path(args.pack)
    if not pack.exists():
        raise SystemExit(f"pack not found: {pack}")
    if args.apply:
        try:
            report = repair_runpod(base_url, pack, args.remote_name, args.restart_comfyui)
        except Exception as exc:
            report = {
                "generated_at": datetime.now().isoformat(timespec="seconds"),
                "base_url": base_url,
                "pack": str(pack),
                "remote_name": args.remote_name,
                "uploaded": False,
                "kernel_id": "",
                "execution": {},
                "error": str(exc),
            }
    else:
        report = {
            "generated_at": datetime.now().isoformat(timespec="seconds"),
            "base_url": base_url,
            "pack": str(pack),
            "remote_name": args.remote_name,
            "uploaded": False,
            "kernel_id": "",
            "execution": {"status": "dry_run", "stdout": "Pass --apply to upload/install on RunPod.", "errors": []},
            "error": "",
        }
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_jupyter_repair_json={json_path}")
    print(f"runpod_jupyter_repair_md={md_path}")
    status = report.get("execution", {}).get("status")
    if report.get("error") or (args.apply and status != "idle"):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
