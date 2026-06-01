#!/usr/bin/env python
"""List RunPod Pods and derive ComfyUI proxy URL candidates without printing secrets."""

from __future__ import annotations

import argparse
import json
import os
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_pods.json"
DEFAULT_ENV_FILES = [
    Path("F:/AI/env.local"),
    ROOT / ".env",
    ROOT / ".env.local",
]
RUNPOD_PODS_URL = "https://rest.runpod.io/v1/pods"


def parse_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw_line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def find_runpod_token(env_files: list[Path]) -> tuple[str, str]:
    for key in ["RUNPOD_API_KEY", "RUNPOD_TOKEN"]:
        if os.environ.get(key):
            return os.environ[key], f"env:{key}"
    for path in env_files:
        values = parse_env_file(path)
        for key, value in values.items():
            normalized = key.lower().replace("_", "").replace("-", "").replace(" ", "")
            if "runpod" in normalized and ("apikey" in normalized or "token" in normalized):
                return value, str(path)
    return "", ""


def fetch_pods(token: str, timeout: int = 20) -> list[dict]:
    request = urllib.request.Request(
        RUNPOD_PODS_URL,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        parsed = json.loads(response.read().decode("utf-8"))
    if not isinstance(parsed, list):
        raise ValueError("RunPod pods response is not a JSON list")
    return [item for item in parsed if isinstance(item, dict)]


def parse_port(value: str) -> tuple[int, str]:
    parts = value.split("/", 1)
    try:
        port = int(parts[0])
    except ValueError:
        return 0, ""
    protocol = parts[1] if len(parts) > 1 else ""
    return port, protocol


def proxy_url(pod_id: str, port: int) -> str:
    return f"https://{pod_id}-{port}.proxy.runpod.net"


def summarize_pod(pod: dict) -> dict:
    pod_id = str(pod.get("id", ""))
    ports = [str(item) for item in pod.get("ports", []) if isinstance(item, str)]
    port_rows = []
    for raw_port in ports:
        port, protocol = parse_port(raw_port)
        if port <= 0:
            continue
        port_rows.append(
            {
                "raw": raw_port,
                "port": port,
                "protocol": protocol,
                "proxy_url": proxy_url(pod_id, port) if protocol == "http" and pod_id else "",
                "role": "comfyui" if port == 8188 else ("dashboard" if port == 8189 else ("jupyter" if port == 8888 else "other")),
            }
        )
    status = str(pod.get("desiredStatus", "unknown"))
    return {
        "id": pod_id,
        "name": str(pod.get("name", "")),
        "desired_status": status,
        "gpu_count": pod.get("gpuCount"),
        "image_name": str(pod.get("imageName", "")),
        "last_started_at": str(pod.get("lastStartedAt", "")),
        "ports": port_rows,
        "running": status.upper() == "RUNNING",
        "comfyui_url": next((item["proxy_url"] for item in port_rows if item["role"] == "comfyui"), ""),
    }


def discover_pods(env_files: list[Path], timeout: int = 20) -> dict:
    token, token_source = find_runpod_token(env_files)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "api_url": RUNPOD_PODS_URL,
        "token_found": bool(token),
        "token_source": token_source,
        "token_value": "<redacted>" if token else "",
        "fetched": False,
        "error": "",
        "pods": [],
        "running_comfyui_urls": [],
    }
    if not token:
        report["error"] = "RunPod API token not found in environment or configured env files."
        return report
    try:
        pods = fetch_pods(token, timeout)
    except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError, json.JSONDecodeError, ValueError) as exc:
        report["error"] = str(exc)
        return report
    report["fetched"] = True
    report["pods"] = [summarize_pod(pod) for pod in pods]
    report["running_comfyui_urls"] = [
        pod["comfyui_url"] for pod in report["pods"] if pod.get("running") and pod.get("comfyui_url")
    ]
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Pods",
        "",
        f"- Generated: {report['generated_at']}",
        f"- API URL: `{report['api_url']}`",
        f"- Token found: {'YES' if report['token_found'] else 'NO'}",
        f"- Token source: `{report.get('token_source', '')}`",
        f"- Fetched: {'YES' if report['fetched'] else 'NO'}",
        f"- Running ComfyUI URLs: {len(report.get('running_comfyui_urls', []))}",
    ]
    if report.get("error"):
        lines.append(f"- Error: {report['error']}")
    lines.extend(["", "## Pods", "", "| pod | status | name | comfyui | ports |", "|---|---|---|---|---|"])
    for pod in report.get("pods", []):
        ports = ", ".join(item["raw"] for item in pod.get("ports", []))
        lines.append(
            f"| `{pod.get('id', '')}` | {pod.get('desired_status', '')} | {pod.get('name', '')} | `{pod.get('comfyui_url', '')}` | {ports} |"
        )
    lines.extend(["", "## Next Action", ""])
    if report.get("running_comfyui_urls"):
        url = report["running_comfyui_urls"][0]
        lines.append("```powershell")
        lines.append(f"python tools\\fetch_runpod_object_info.py --base-url {url} --strict")
        lines.append("```")
    elif report.get("fetched"):
        lines.append("- No running ComfyUI Pod was found. Start the existing RunPod Pod from the RunPod console, then rerun this discovery.")
    else:
        lines.append("- Fix the token/API issue, then rerun `python tools\\discover_runpod_pods.py`.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Discover active RunPod Pods and ComfyUI proxy URLs.")
    parser.add_argument("--env-file", action="append", default=[], help="Env file containing a RunPod API key. Can be passed multiple times.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--timeout", type=int, default=20)
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if no running ComfyUI URL is found.")
    args = parser.parse_args()

    env_files = [Path(item) for item in args.env_file] if args.env_file else DEFAULT_ENV_FILES
    report = discover_pods(env_files, args.timeout)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_pods_json={json_path}")
    print(f"runpod_pods_md={md_path}")
    if args.strict and not report.get("running_comfyui_urls"):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
