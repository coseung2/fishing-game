#!/usr/bin/env python
"""Fetch active RunPod/ComfyUI object_info and refresh environment validation."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path
from urllib.parse import urljoin

try:
    from discover_runpod_pods import DEFAULT_ENV_FILES, find_runpod_token
except ModuleNotFoundError:
    from tools.discover_runpod_pods import DEFAULT_ENV_FILES, find_runpod_token


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OBJECT_INFO = ROOT / "outputs" / "runpod_object_info.json"
DEFAULT_REPORT = ROOT / "reports" / "runpod_object_info_refresh.json"


def normalize_object_info_url(base_url: str) -> str:
    value = base_url.strip()
    if not value:
        raise ValueError("base URL is empty")
    if not value.startswith(("http://", "https://")):
        value = "https://" + value
    if value.rstrip("/").endswith("/object_info"):
        return value.rstrip("/")
    return urljoin(value.rstrip("/") + "/", "object_info")


def runpod_proxy_headers(env_files: list[Path] | None = None) -> tuple[dict[str, str], str]:
    token, token_source = find_runpod_token(env_files or DEFAULT_ENV_FILES)
    headers = {
        "Accept": "application/json",
        # RunPod proxy can return 403 to Python's default urllib User-Agent even
        # when the ComfyUI endpoint is healthy.
        "User-Agent": "Mozilla/5.0 CodexRunPodComfyUI/1.0",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers, token_source


def fetch_json(url: str, timeout: int = 20, env_files: list[Path] | None = None) -> dict:
    headers, _token_source = runpod_proxy_headers(env_files)
    request = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(request, timeout=timeout) as response:
        charset = response.headers.get_content_charset() or "utf-8"
        text = response.read().decode(charset)
    parsed = json.loads(text)
    if not isinstance(parsed, dict):
        raise ValueError("object_info response is not a JSON object")
    return parsed


def run_validation(object_info: Path, strict: bool = False) -> dict:
    command = [
        sys.executable,
        str(ROOT / "tools" / "validate_runpod_environment.py"),
        "--object-info",
        str(object_info),
    ]
    if strict:
        command.append("--strict")
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    return {
        "command": command,
        "returncode": completed.returncode,
        "passed": completed.returncode == 0,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def refresh_object_info(base_url: str, output: Path = DEFAULT_OBJECT_INFO, timeout: int = 20, validate: bool = True, strict: bool = False, env_files: list[Path] | None = None) -> dict:
    url = normalize_object_info_url(base_url)
    headers, token_source = runpod_proxy_headers(env_files)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "base_url": base_url,
        "object_info_url": url,
        "output": str(output),
        "auth_header_used": "Authorization" in headers,
        "token_source": token_source,
        "fetched": False,
        "node_type_count": 0,
        "error": "",
        "validation": {},
    }
    try:
        data = fetch_json(url, timeout, env_files)
    except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError, json.JSONDecodeError, ValueError) as exc:
        report["error"] = str(exc)
        return report
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    report["fetched"] = True
    report["node_type_count"] = len(data)
    if validate:
        report["validation"] = run_validation(output, strict)
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    validation = report.get("validation", {})
    lines = [
        "# RunPod Object Info Refresh",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Object info URL: `{report['object_info_url']}`",
        f"- Output: `{report['output']}`",
        f"- Auth header used: {'YES' if report.get('auth_header_used') else 'NO'}",
        f"- Token source: `{report.get('token_source', '')}`",
        f"- Fetched: {'YES' if report['fetched'] else 'NO'}",
        f"- Node types: {report.get('node_type_count', 0)}",
    ]
    if report.get("error"):
        lines.append(f"- Error: {report['error']}")
    if validation:
        lines.extend(
            [
                f"- Validation returncode: {validation.get('returncode')}",
                f"- Validation passed: {'YES' if validation.get('passed') else 'NO'}",
            ]
        )
    lines.extend(["", "## Next Action", ""])
    if not report.get("fetched"):
        error = str(report.get("error", ""))
        if "403" in error or "Forbidden" in error:
            lines.append("- The RunPod proxy is reachable but returned 403 Forbidden for `/object_info`.")
            if not report.get("auth_header_used"):
                lines.append("- No RunPod proxy auth header was attached. Check `RUNPOD_API_KEY` / `RUNPOD_TOKEN` in `F:\\AI\\env.local` or pass `--env-file`.")
            else:
                lines.append("- A RunPod auth header was attached, so open the RunPod web UI/terminal, confirm ComfyUI is actually serving API requests on the exposed port, and restart ComfyUI after installing the custom nodes bundle.")
            lines.append("- Then rerun `python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict`.")
        elif "502" in error or "Bad Gateway" in error:
            lines.append("- The RunPod proxy is reachable but the backend service is not ready yet. Wait or restart ComfyUI, then rerun with `--base-url`.")
        else:
            lines.append("- Check that the RunPod ComfyUI proxy URL is active, then rerun this command with `--base-url`.")
    elif validation and not validation.get("passed"):
        lines.append("- Open `reports/runpod_environment_validation.md` and install/enable the missing custom nodes before running generation.")
    else:
        lines.append("- Continue with `reports/runpod_operator_checklist.md`.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch RunPod ComfyUI /object_info and validate workflow node compatibility.")
    parser.add_argument("--base-url", required=True, help="Active ComfyUI base URL, e.g. https://xxx-8188.proxy.runpod.net")
    parser.add_argument("--output-object-info", default=str(DEFAULT_OBJECT_INFO))
    parser.add_argument("--report", default=str(DEFAULT_REPORT))
    parser.add_argument("--timeout", type=int, default=20)
    parser.add_argument("--env-file", action="append", default=[], help="Env file containing a RunPod API key. Can be passed multiple times.")
    parser.add_argument("--no-validate", action="store_true")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero when fetch fails or validation fails.")
    args = parser.parse_args()

    env_files = [Path(item) for item in args.env_file] if args.env_file else DEFAULT_ENV_FILES
    report = refresh_object_info(
        args.base_url,
        Path(args.output_object_info),
        args.timeout,
        validate=not args.no_validate,
        strict=args.strict,
        env_files=env_files,
    )
    json_path, md_path = write_reports(report, Path(args.report))
    print(f"runpod_object_info_refresh_json={json_path}")
    print(f"runpod_object_info_refresh_md={md_path}")
    if args.strict and (not report.get("fetched") or not report.get("validation", {}).get("passed", True)):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
