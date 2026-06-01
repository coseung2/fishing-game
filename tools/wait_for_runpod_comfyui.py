#!/usr/bin/env python
"""Wait for a running RunPod ComfyUI URL, optionally fetching object_info once found."""

from __future__ import annotations

import argparse
import json
import time
from datetime import datetime
from pathlib import Path

try:
    from discover_runpod_pods import DEFAULT_ENV_FILES, discover_pods
    from fetch_runpod_object_info import refresh_object_info, write_reports as write_refresh_reports
except ModuleNotFoundError:
    from tools.discover_runpod_pods import DEFAULT_ENV_FILES, discover_pods
    from tools.fetch_runpod_object_info import refresh_object_info, write_reports as write_refresh_reports


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_comfyui_wait.json"


def wait_for_comfyui(env_files: list[Path] | None = None, attempts: int = 12, interval: float = 10.0, timeout: int = 20, fetch_object_info: bool = False, strict_object_info: bool = False) -> dict:
    env_files = env_files or DEFAULT_ENV_FILES
    attempts = max(1, int(attempts))
    interval = max(0.0, float(interval))
    snapshots = []
    found_url = ""
    refresh_report = {}
    for attempt in range(1, attempts + 1):
        snapshot = discover_pods(env_files, timeout)
        snapshot_summary = {
            "attempt": attempt,
            "generated_at": snapshot.get("generated_at", ""),
            "fetched": bool(snapshot.get("fetched", False)),
            "error": str(snapshot.get("error", "")),
            "running_comfyui_urls": list(snapshot.get("running_comfyui_urls", [])),
            "pod_statuses": [
                {
                    "id": pod.get("id", ""),
                    "status": pod.get("desired_status", ""),
                    "comfyui_url": pod.get("comfyui_url", ""),
                }
                for pod in snapshot.get("pods", [])
            ],
        }
        if snapshot.get("running_comfyui_urls"):
            found_url = str(snapshot["running_comfyui_urls"][0])
            if fetch_object_info:
                refresh_report = refresh_object_info(found_url, timeout=timeout, validate=True, strict=strict_object_info)
                write_refresh_reports(refresh_report, ROOT / "reports" / "runpod_object_info_refresh.json")
                if refresh_report.get("validation", {}).get("passed", False):
                    snapshot_summary["object_info_status"] = "PASS"
                elif refresh_report.get("fetched", False):
                    snapshot_summary["object_info_status"] = "FETCHED_VALIDATION_FAILED"
                else:
                    snapshot_summary["object_info_status"] = "FETCH_FAILED"
                    snapshot_summary["error"] = str(refresh_report.get("error", "")) or snapshot_summary["error"]
                snapshots.append(snapshot_summary)
                if not strict_object_info or refresh_report.get("validation", {}).get("passed", False):
                    break
            else:
                snapshots.append(snapshot_summary)
                break
        else:
            snapshots.append(snapshot_summary)
        if attempt < attempts and interval > 0.0:
            time.sleep(interval)
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "attempts_requested": attempts,
        "attempts_used": len(snapshots),
        "interval_seconds": interval,
        "found": bool(found_url),
        "comfyui_url": found_url,
        "fetch_object_info": fetch_object_info,
        "object_info_fetched": bool(refresh_report.get("fetched", False)),
        "object_info_validation_passed": bool(refresh_report.get("validation", {}).get("passed", False)) if refresh_report else False,
        "snapshots": snapshots,
        "refresh_report": refresh_report,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod ComfyUI Wait",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Attempts used/requested: {report['attempts_used']}/{report['attempts_requested']}",
        f"- Found: {'YES' if report['found'] else 'NO'}",
        f"- ComfyUI URL: `{report.get('comfyui_url', '')}`",
        f"- Object info fetched: {'YES' if report.get('object_info_fetched') else 'NO'}",
        f"- Object info validation passed: {'YES' if report.get('object_info_validation_passed') else 'NO'}",
        "",
        "## Attempts",
        "",
        "| # | fetched | running urls | pod statuses | object_info | error |",
        "|---:|---|---|---|---|---|",
    ]
    for snapshot in report.get("snapshots", []):
        urls = ", ".join(snapshot.get("running_comfyui_urls", [])) or "-"
        statuses = ", ".join(f"{item.get('id')}:{item.get('status')}" for item in snapshot.get("pod_statuses", [])) or "-"
        object_info_status = str(snapshot.get("object_info_status", "-"))
        lines.append(f"| {snapshot.get('attempt')} | {'YES' if snapshot.get('fetched') else 'NO'} | `{urls}` | {statuses} | {object_info_status} | {snapshot.get('error', '')} |")
    lines.extend(["", "## Next Action", ""])
    if report.get("found") and report.get("object_info_validation_passed"):
        lines.append("- Continue with the RunPod operator checklist and run the v03 RunPod-safe sprite workflows.")
    elif report.get("found") and report.get("fetch_object_info"):
        lines.append("- Open `reports/runpod_object_info_refresh.md` and `reports/runpod_environment_validation.md` to resolve environment issues.")
    elif report.get("found"):
        lines.append("```powershell")
        lines.append(f"python tools\\fetch_runpod_object_info.py --base-url {report.get('comfyui_url')} --strict")
        lines.append("```")
    else:
        lines.append("- No running ComfyUI URL found yet. Start the Pod or wait longer, then rerun this command.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Wait for RunPod ComfyUI to become discoverable.")
    parser.add_argument("--env-file", action="append", default=[], help="Env file containing a RunPod API key. Can be passed multiple times.")
    parser.add_argument("--attempts", type=int, default=12)
    parser.add_argument("--interval", type=float, default=10.0)
    parser.add_argument("--timeout", type=int, default=20)
    parser.add_argument("--fetch-object-info", action="store_true")
    parser.add_argument("--strict-object-info", action="store_true")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if no URL is found or requested validation fails.")
    args = parser.parse_args()

    env_files = [Path(item) for item in args.env_file] if args.env_file else DEFAULT_ENV_FILES
    report = wait_for_comfyui(
        env_files,
        attempts=args.attempts,
        interval=args.interval,
        timeout=args.timeout,
        fetch_object_info=args.fetch_object_info,
        strict_object_info=args.strict_object_info,
    )
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_comfyui_wait_json={json_path}")
    print(f"runpod_comfyui_wait_md={md_path}")
    if args.strict and not report.get("found"):
        return 1
    if args.strict and args.fetch_object_info and args.strict_object_info and not report.get("object_info_validation_passed"):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
