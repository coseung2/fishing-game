#!/usr/bin/env python
"""Create a single RunPod upload pack containing asset workflows, custom nodes, and start-here notes."""

from __future__ import annotations

import argparse
import hashlib
import json
import zipfile
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ASSET_ZIP = ROOT / "runpod_jobs" / "vertical_slice_assets.zip"
DEFAULT_CUSTOM_NODES_ZIP = ROOT / "runpod_jobs" / "custom_nodes" / "runpod_custom_nodes.zip"
DEFAULT_OUTPUT_DIR = ROOT / "runpod_jobs" / "upload_pack"
DEFAULT_REPORT = ROOT / "reports" / "runpod_upload_pack.json"


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def read_text(path: Path) -> str:
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8", errors="ignore")


def file_info(path: Path) -> dict:
    if not path.exists() or not path.is_file():
        return {"exists": False, "size_bytes": 0, "sha256": ""}
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return {
        "exists": True,
        "size_bytes": path.stat().st_size,
        "sha256": digest.hexdigest(),
    }


def required_output_lines(asset_zip: Path) -> list[str]:
    if not asset_zip.exists():
        return []
    try:
        with zipfile.ZipFile(asset_zip) as archive:
            if "RUNPOD_JOB_MANIFEST.json" not in archive.namelist():
                return []
            manifest = json.loads(archive.read("RUNPOD_JOB_MANIFEST.json").decode("utf-8", errors="ignore"))
    except (OSError, zipfile.BadZipFile, json.JSONDecodeError):
        return []
    lines = []
    for job in manifest.get("jobs", []):
        if not bool(job.get("required", True)):
            continue
        workflow = Path(str(job.get("workflow", ""))).name
        raw_dir = str(job.get("expected_local_raw_dir", "")).replace("\\", "/").rstrip("/")
        source_image = str(job.get("source_image", ""))
        min_frames = int(job.get("min_final_sprite_frames", 0) or 0)
        asset_key = str(job.get("asset_key", ""))
        raw_glob = f"{raw_dir}/frame*.png" if raw_dir else ""
        lines.append(f"- `{asset_key}`: run `{workflow}`, input `{source_image}`, download `{raw_glob}`, need at least {min_frames} usable PNG frames.")
    return lines


def required_workflow_checklist(asset_zip: Path) -> list[str]:
    raw_lines = required_output_lines(asset_zip)
    if not raw_lines:
        return ["- [ ] Open `RUNPOD_OPERATOR_CHECKLIST.md` and run every required v03 workflow listed there."]
    return [line.replace("- `", "- [ ] `", 1) for line in raw_lines]


def build_terminal_commands(asset_zip: Path, custom_nodes_zip: Path) -> str:
    return "\n".join(
        [
            "# RunPod Terminal Commands",
            "",
            "Run these commands inside the RunPod terminal from the directory where `runpod_upload_pack.zip` was uploaded.",
            "",
            "```bash",
            "set -e",
            "mkdir -p /workspace/fishing_asset_job",
            "unzip -o runpod_upload_pack.zip -d /workspace/fishing_asset_job",
            "cd /workspace/fishing_asset_job",
            "mkdir -p /workspace/ComfyUI/custom_nodes",
            f"unzip -o {custom_nodes_zip.name} -d /workspace/ComfyUI/custom_nodes",
            "find /workspace/ComfyUI/custom_nodes -maxdepth 2 -type f -name '__init__.py' | sort",
            "# Restart ComfyUI after this point, then verify /object_info from the local machine.",
            f"unzip -o {asset_zip.name} -d /workspace/fishing_asset_job/vertical_slice_assets",
            "find /workspace/fishing_asset_job/vertical_slice_assets/source_images -maxdepth 1 -type f -name '*.png' | sort",
            "find /workspace/fishing_asset_job/vertical_slice_assets/workflows -maxdepth 1 -type f -name '*_v03_runpod_safe.json' | sort",
            "```",
            "",
            "After restart, run locally:",
            "",
            "```powershell",
            "python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict",
            "```",
            "",
        ]
    )


def build_start_here(asset_zip: Path, custom_nodes_zip: Path) -> str:
    output_lines = required_output_lines(asset_zip)
    asset_info = file_info(asset_zip)
    custom_info = file_info(custom_nodes_zip)
    workflow_lines = required_workflow_checklist(asset_zip)
    required_workflows = ["## Required Workflow Checklist", ""]
    required_workflows.extend(workflow_lines)
    required_workflows.extend(
        [
            "",
            "각 workflow는 MP4 preview가 아니라 raw PNG frame output을 확인해야 합니다. Preview MP4에서 프레임을 다시 추출하지 마세요.",
            "",
        ]
    )
    required_outputs = ["## Required Raw Outputs", ""]
    if output_lines:
        required_outputs.extend(output_lines)
    else:
        required_outputs.append("- See `RUNPOD_OPERATOR_CHECKLIST.md` for required workflow/raw output pairs.")
    required_outputs.append("")
    return "\n".join(
        [
            "# RunPod Upload Pack - Start Here",
            "",
            "이 pack은 Godot 픽셀 낚시게임 1차 vertical slice에 필요한 RunPod 실행 파일을 한 번에 올리기 위한 묶음입니다.",
            "",
            "## Files",
            "",
            f"- `{asset_zip.name}`: LTX v03 runpod-safe sprite workflows, source images, manifest.",
            f"- `{custom_nodes_zip.name}`: missing Deno LTX custom node 후보 플러그인.",
            "- `RUNPOD_OPERATOR_CHECKLIST.md`: 로컬에서 생성한 실행 체크리스트 사본.",
            "- `RUNPOD_TERMINAL_COMMANDS.md`: RunPod 터미널에서 바로 실행할 압축 해제/검증 명령.",
            "",
            "## File Fingerprints",
            "",
            f"- `{asset_zip.name}`: {asset_info.get('size_bytes', 0)} bytes, sha256 `{asset_info.get('sha256', '')}`",
            f"- `{custom_nodes_zip.name}`: {custom_info.get('size_bytes', 0)} bytes, sha256 `{custom_info.get('sha256', '')}`",
            "",
            "## Order",
            "",
            "1. RunPod ComfyUI Pod를 시작한다.",
            "2. `RUNPOD_TERMINAL_COMMANDS.md`의 bash 명령으로 `runpod_custom_nodes.zip`을 ComfyUI `custom_nodes/`에 풀어 Deno LTX custom nodes를 설치한다.",
            "3. ComfyUI를 재시작한 뒤 `/object_info`에서 Deno LTX 노드가 로드됐는지 확인한다.",
            "4. `vertical_slice_assets.zip`을 풀고 `source_images/*.png`를 ComfyUI input 폴더에 넣는다.",
            "5. `workflows/*_v03_runpod_safe.json`을 실행한다.",
            "6. MP4 preview가 아니라 raw PNG frame을 다운로드한다.",
            "7. 로컬에서 `python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict`를 실행한다.",
            "8. 로컬에서 `python tools\\manual_playtest_preflight.py --refresh`를 실행해 다음 real-input playtest가 안전한지 확인한다.",
            "",
            "원본 v02 workflow는 bundle 안에 보존되어 있지만, RunPod 실행은 `*_v03_runpod_safe.json`을 우선 사용한다.",
            "",
            *required_workflows,
            *required_outputs,
        ]
    ) + "\n"


def export_pack(asset_zip: Path = DEFAULT_ASSET_ZIP, custom_nodes_zip: Path = DEFAULT_CUSTOM_NODES_ZIP, output_dir: Path = DEFAULT_OUTPUT_DIR) -> dict:
    output_dir.mkdir(parents=True, exist_ok=True)
    pack_zip = output_dir / "runpod_upload_pack.zip"
    start_here = build_start_here(asset_zip, custom_nodes_zip)
    terminal_commands = build_terminal_commands(asset_zip, custom_nodes_zip)
    checklist_text = read_text(ROOT / "reports" / "runpod_operator_checklist.md")
    with zipfile.ZipFile(pack_zip, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        if asset_zip.exists():
            archive.write(asset_zip, asset_zip.name)
        if custom_nodes_zip.exists():
            archive.write(custom_nodes_zip, custom_nodes_zip.name)
        archive.writestr("START_HERE.md", start_here)
        archive.writestr("RUNPOD_TERMINAL_COMMANDS.md", terminal_commands)
        if checklist_text:
            archive.writestr("RUNPOD_OPERATOR_CHECKLIST.md", checklist_text)
    manifest = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "asset_zip": str(asset_zip),
        "asset_zip_exists": asset_zip.exists(),
        "asset_zip_info": file_info(asset_zip),
        "custom_nodes_zip": str(custom_nodes_zip),
        "custom_nodes_zip_exists": custom_nodes_zip.exists(),
        "custom_nodes_zip_info": file_info(custom_nodes_zip),
        "output_zip": str(pack_zip),
        "output_zip_info": file_info(pack_zip),
        "entries": [],
        "passed": asset_zip.exists() and custom_nodes_zip.exists() and pack_zip.exists(),
    }
    with zipfile.ZipFile(pack_zip) as archive:
        manifest["entries"] = sorted(archive.namelist())
    return manifest


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Upload Pack",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Asset zip: `{report['asset_zip']}` ({'YES' if report['asset_zip_exists'] else 'NO'})",
        f"  - size/sha256: {report.get('asset_zip_info', {}).get('size_bytes', 0)} / `{report.get('asset_zip_info', {}).get('sha256', '')}`",
        f"- Custom nodes zip: `{report['custom_nodes_zip']}` ({'YES' if report['custom_nodes_zip_exists'] else 'NO'})",
        f"  - size/sha256: {report.get('custom_nodes_zip_info', {}).get('size_bytes', 0)} / `{report.get('custom_nodes_zip_info', {}).get('sha256', '')}`",
        f"- Upload pack: `{report['output_zip']}`",
        f"  - size/sha256: {report.get('output_zip_info', {}).get('size_bytes', 0)} / `{report.get('output_zip_info', {}).get('sha256', '')}`",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        "",
        "## Entries",
        "",
    ]
    for entry in report.get("entries", []):
        lines.append(f"- `{entry}`")
    lines.extend(
        [
            "",
            "## Local Next Step",
            "",
            "Upload `runpod_jobs/upload_pack/runpod_upload_pack.zip` to RunPod, then follow `START_HERE.md` inside the zip.",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Create a single RunPod upload pack zip.")
    parser.add_argument("--asset-zip", default=str(DEFAULT_ASSET_ZIP))
    parser.add_argument("--custom-nodes-zip", default=str(DEFAULT_CUSTOM_NODES_ZIP))
    parser.add_argument("--output-dir", default=str(DEFAULT_OUTPUT_DIR))
    parser.add_argument("--report", default=str(DEFAULT_REPORT))
    args = parser.parse_args()

    report = export_pack(Path(args.asset_zip), Path(args.custom_nodes_zip), Path(args.output_dir))
    json_path, md_path = write_reports(report, Path(args.report))
    print(f"runpod_upload_pack_json={json_path}")
    print(f"runpod_upload_pack_md={md_path}")
    print(f"runpod_upload_pack_zip={report['output_zip']}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
