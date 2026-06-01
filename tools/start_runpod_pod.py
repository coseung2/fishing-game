#!/usr/bin/env python
"""Start an existing RunPod Pod, dry-run by default."""

from __future__ import annotations

import argparse
import json
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

try:
    from discover_runpod_pods import DEFAULT_ENV_FILES, discover_pods, find_runpod_token
except ModuleNotFoundError:
    from tools.discover_runpod_pods import DEFAULT_ENV_FILES, discover_pods, find_runpod_token


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_pod_start.json"
RUNPOD_REST_BASE = "https://rest.runpod.io/v1"


def start_pod_request(token: str, pod_id: str, timeout: int = 30) -> dict:
    url = f"{RUNPOD_REST_BASE}/pods/{pod_id}/start"
    request = urllib.request.Request(
        url,
        method="POST",
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        body = response.read().decode("utf-8")
        parsed = json.loads(body) if body.strip() else {}
    return parsed if isinstance(parsed, dict) else {"response": parsed}


def choose_pod_id(discovery: dict, requested_pod_id: str = "") -> str:
    if requested_pod_id:
        return requested_pod_id
    pods = discovery.get("pods", [])
    exited = [pod for pod in pods if str(pod.get("desired_status", "")).upper() == "EXITED"]
    if exited:
        return str(exited[0].get("id", ""))
    if pods:
        return str(pods[0].get("id", ""))
    return ""


def start_pod(pod_id: str = "", apply: bool = False, env_files: list[Path] | None = None, timeout: int = 30, confirm_cost: bool = False) -> dict:
    env_files = env_files or DEFAULT_ENV_FILES
    token, token_source = find_runpod_token(env_files)
    discovery = discover_pods(env_files, timeout)
    selected_pod_id = choose_pod_id(discovery, pod_id)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "requested_apply": apply,
        "applied": False,
        "cost_confirmed": confirm_cost,
        "token_found": bool(token),
        "token_source": token_source,
        "token_value": "<redacted>" if token else "",
        "selected_pod_id": selected_pod_id,
        "started": False,
        "error": "",
        "request_url": f"{RUNPOD_REST_BASE}/pods/{selected_pod_id}/start" if selected_pod_id else "",
        "discovery": discovery,
        "response": {},
    }
    if not token:
        report["error"] = "RunPod API token not found."
        return report
    if not selected_pod_id:
        report["error"] = "No RunPod Pod ID was found."
        return report
    if not apply:
        return report
    if not confirm_cost:
        report["error"] = "Refusing to start RunPod Pod without --confirm-cost."
        return report
    report["applied"] = True
    try:
        report["response"] = start_pod_request(token, selected_pod_id, timeout)
        report["started"] = True
    except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError, json.JSONDecodeError, ValueError) as exc:
        report["error"] = str(exc)
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Pod Start",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Applied: {'YES' if report['applied'] else 'NO'}",
        f"- Requested apply: {'YES' if report.get('requested_apply') else 'NO'}",
        f"- Cost confirmed: {'YES' if report.get('cost_confirmed') else 'NO'}",
        f"- Token found: {'YES' if report['token_found'] else 'NO'}",
        f"- Token source: `{report.get('token_source', '')}`",
        f"- Selected Pod: `{report.get('selected_pod_id', '')}`",
        f"- Started: {'YES' if report.get('started') else 'NO'}",
        f"- Request URL: `{report.get('request_url', '')}`",
    ]
    if report.get("error"):
        lines.append(f"- Error: {report['error']}")
    lines.extend(["", "## Next Action", ""])
    if report.get("requested_apply") and not report.get("cost_confirmed"):
        lines.append("Apply was requested, but the Pod was not started because `--confirm-cost` was missing.")
        lines.append("")
        lines.append("```powershell")
        lines.append(f"python tools\\start_runpod_pod.py --pod-id {report.get('selected_pod_id', '<pod_id>')} --apply --confirm-cost")
        lines.append("```")
    elif not report.get("applied"):
        lines.append("Dry-run only. To start the selected Pod:")
        lines.append("")
        lines.append("```powershell")
        lines.append(f"python tools\\start_runpod_pod.py --pod-id {report.get('selected_pod_id', '<pod_id>')} --apply --confirm-cost")
        lines.append("```")
    elif report.get("started"):
        lines.append("Wait for the Pod to finish starting, then run:")
        lines.append("")
        lines.append("```powershell")
        lines.append("python tools\\discover_runpod_pods.py")
        lines.append("python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict")
        lines.append("```")
    else:
        lines.append("- Resolve the error above, then rerun the start command.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Start an existing RunPod Pod. Defaults to dry-run.")
    parser.add_argument("--pod-id", default="", help="Pod ID to start. Defaults to the first EXITED Pod discovered.")
    parser.add_argument("--env-file", action="append", default=[], help="Env file containing a RunPod API key. Can be passed multiple times.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--timeout", type=int, default=30)
    parser.add_argument("--apply", action="store_true", help="Actually call POST /pods/{podId}/start.")
    parser.add_argument("--confirm-cost", action="store_true", help="Required with --apply to acknowledge RunPod billing may start.")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if no Pod was started.")
    args = parser.parse_args()

    env_files = [Path(item) for item in args.env_file] if args.env_file else DEFAULT_ENV_FILES
    report = start_pod(args.pod_id, args.apply, env_files, args.timeout, args.confirm_cost)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_pod_start_json={json_path}")
    print(f"runpod_pod_start_md={md_path}")
    if args.strict and not report.get("started"):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
