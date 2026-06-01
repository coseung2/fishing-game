#!/usr/bin/env python
"""Build a concise RunPod operator checklist from the handoff manifest and reports."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path

try:
    from import_runpod_outputs import VARIANTS
except ModuleNotFoundError:
    from tools.import_runpod_outputs import VARIANTS


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MANIFEST = ROOT / "runpod_jobs" / "vertical_slice_assets" / "RUNPOD_JOB_MANIFEST.json"
DEFAULT_VALIDATION = ROOT / "reports" / "runpod_bundle_validation.json"
DEFAULT_ENVIRONMENT = ROOT / "reports" / "runpod_environment_validation.json"
DEFAULT_CUSTOM_NODES = ROOT / "reports" / "runpod_custom_nodes_bundle.json"
DEFAULT_UPLOAD_PACK = ROOT / "reports" / "runpod_upload_pack.json"
DEFAULT_UPLOAD_PACK_VALIDATION = ROOT / "reports" / "runpod_upload_pack_validation.json"
DEFAULT_PODS = ROOT / "reports" / "runpod_pods.json"
DEFAULT_HANDOFF = ROOT / "reports" / "runpod_to_godot_assets.json"
DEFAULT_IMPORT = ROOT / "reports" / "runpod_output_import.json"
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_operator_checklist.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def normalize_path(value: str) -> str:
    return value.replace("\\", "/")


def selected_pod_id(pods: dict) -> str:
    pod_rows = pods.get("pods", [])
    running = next((item for item in pod_rows if item.get("running") and item.get("id")), {})
    if running:
        return str(running.get("id", ""))
    exited = next((item for item in pod_rows if str(item.get("desired_status", "")).upper() == "EXITED" and item.get("id")), {})
    if exited:
        return str(exited.get("id", ""))
    first = next((item for item in pod_rows if item.get("id")), {})
    return str(first.get("id", "")) if first else ""


def operator_phase(report: dict) -> dict:
    if not report.get("validation_passed") or not report.get("upload_pack_passed") or not report.get("upload_pack_validation_passed"):
        return {
            "phase": "prepare_upload_pack",
            "status": "NEEDS ACTION",
            "next_command": "python tools\\export_runpod_upload_pack.py && python tools\\validate_runpod_upload_pack.py",
            "done_when": "bundle, upload pack, and upload pack validation all pass",
        }
    if not report.get("running_comfyui_urls"):
        pod_id = str(report.get("selected_pod_id", ""))
        pod_arg = pod_id or "<pod_id>"
        return {
            "phase": "start_runpod_environment",
            "status": "NEEDS APPROVAL",
            "next_command": f"python tools\\runpod_goal_orchestrator.py --pod-id {pod_arg} --apply-start --confirm-cost --wait-attempts 12 --wait-interval 10 --strict-object-info",
            "done_when": "a running ComfyUI URL is available",
        }
    if report.get("environment_blocking_missing"):
        return {
            "phase": "repair_runpod_environment",
            "status": "NEEDS ACTION",
            "next_command": "Upload/extract runpod_jobs\\custom_nodes\\runpod_custom_nodes.zip into RunPod ComfyUI custom_nodes/, restart ComfyUI, then run python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict",
            "done_when": "Deno LTX blocking node list is empty",
        }
    if report.get("required_output_blockers"):
        return {
            "phase": "generate_required_assets",
            "status": "NEEDS ACTION",
            "next_command": "Run the listed v03 RunPod-safe workflows in ComfyUI, download raw PNG outputs, then run python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
            "done_when": "bobber_basic_bite, aquarium_plant_idle, and char_player_cast have required raw PNG frames",
        }
    return {
        "phase": "import_and_verify",
        "status": "READY",
        "next_command": "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
        "done_when": "strict completion gate passes after real-input playtests and reviews",
    }


def runpod_terminal_commands(report: dict) -> list[str]:
    upload_pack_name = Path(str(report.get("upload_pack_zip", "runpod_upload_pack.zip"))).name or "runpod_upload_pack.zip"
    custom_nodes_name = Path(str(report.get("custom_nodes_bundle_zip", "runpod_custom_nodes.zip"))).name or "runpod_custom_nodes.zip"
    asset_zip_name = Path(str(report.get("bundle_zip", "vertical_slice_assets.zip"))).name or "vertical_slice_assets.zip"
    return [
        "# Run inside the RunPod terminal from the directory where the upload pack was uploaded.",
        "set -e",
        "mkdir -p /workspace/fishing_asset_job",
        f"unzip -o {upload_pack_name} -d /workspace/fishing_asset_job",
        "cd /workspace/fishing_asset_job",
        "mkdir -p /workspace/ComfyUI/custom_nodes",
        f"unzip -o {custom_nodes_name} -d /workspace/ComfyUI/custom_nodes",
        "find /workspace/ComfyUI/custom_nodes -maxdepth 2 -type f -name '__init__.py' | sort",
        "# Restart ComfyUI after this point, then verify /object_info locally with fetch_runpod_object_info.py.",
        f"unzip -o {asset_zip_name} -d /workspace/fishing_asset_job/vertical_slice_assets",
        "find /workspace/fishing_asset_job/vertical_slice_assets/source_images -maxdepth 1 -type f -name '*.png' | sort",
        "find /workspace/fishing_asset_job/vertical_slice_assets/workflows -maxdepth 1 -type f -name '*_v03_runpod_safe.json' | sort",
    ]


def copy_paste_sequence(report: dict) -> list[dict]:
    phase = report.get("operator_phase", {})
    return [
        {
            "label": "1. Local: start or discover RunPod ComfyUI",
            "language": "powershell",
            "commands": [str(phase.get("next_command", ""))],
            "note": "This command may start a billable Pod when it includes --apply-start --confirm-cost.",
        },
        {
            "label": "2. RunPod terminal: unpack upload pack and install nodes",
            "language": "bash",
            "commands": report.get("runpod_terminal_commands", []),
            "note": "Run inside the RunPod terminal from the directory where runpod_upload_pack.zip was uploaded.",
        },
        {
            "label": "3. Local: verify active ComfyUI nodes",
            "language": "powershell",
            "commands": ["python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict"],
            "note": "Continue only when Deno LTX blocking node list is empty.",
        },
        {
            "label": "4. RunPod ComfyUI: execute required v03 workflows",
            "language": "text",
            "commands": [
                f"{item.get('asset_key', '')}: {item.get('workflow', '')} -> {item.get('expected_raw_glob', '')}"
                for item in report.get("required_output_blockers", [])
            ],
            "note": "Download raw PNG frames, not MP4 preview output.",
        },
        {
            "label": "5. Local: receive downloaded raw outputs and enter playtest loop",
            "language": "powershell",
            "commands": [
                "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
                "python tools\\manual_playtest_preflight.py --refresh",
                "python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\"",
                "# Repeat the watched playtest cycle until reports\\goal_state_card.md shows Real-input sessions 5/5 and Manual reviews 5/5.",
                "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
            ],
            "note": "The strict completion gate will remain blocked until RunPod sprites pass quality and 5 linked real-input playtest reviews are complete.",
        },
    ]


def build_checklist(
    manifest: dict,
    validation: dict,
    handoff: dict,
    environment: dict | None = None,
    pods: dict | None = None,
    custom_nodes: dict | None = None,
    upload_pack: dict | None = None,
    upload_pack_validation: dict | None = None,
    import_report: dict | None = None,
) -> dict:
    environment = environment or {}
    pods = pods or {}
    custom_nodes = custom_nodes or {}
    upload_pack = upload_pack or {}
    upload_pack_validation = upload_pack_validation or {}
    import_report = import_report or {}
    jobs = manifest.get("jobs", []) if isinstance(manifest.get("jobs", []), list) else []
    validation_by_asset = {str(item.get("asset_key", "")): item for item in validation.get("jobs", [])}
    handoff_required = {
        str(item.get("asset_key", "")): item
        for item in handoff.get("import_summary", {}).get("required_assets", [])
    }
    import_required = {
        str(item.get("asset_key", "")): item
        for item in import_report.get("items", [])
        if bool(item.get("required", True)) and str(item.get("asset_key", ""))
    }
    steps = [
        "Run `python tools\\export_runpod_job_bundle.py --zip` if workflows or source images changed.",
        "Run `python tools\\validate_runpod_bundle.py` and confirm Overall PASS.",
        "Run `python tools\\export_runpod_custom_nodes_bundle.py` and keep `runpod_jobs/custom_nodes/runpod_custom_nodes.zip` ready if Deno LTX nodes are missing.",
        "Run `python tools\\export_runpod_upload_pack.py` and upload `runpod_jobs/upload_pack/runpod_upload_pack.zip` if you want one file for RunPod.",
        "Run `python tools\\runpod_goal_orchestrator.py` for a dry-run, cost-free sequence that validates the upload pack, discovers Pods, previews Pod start, and refreshes this checklist. Use `--pod-id <pod_id> --apply-start --confirm-cost` only when you intentionally want to start the Pod.",
        "Run `python tools\\discover_runpod_pods.py`; if the Pod is EXITED and you approve cost, start it with `python tools\\start_runpod_pod.py --pod-id <pod_id> --apply --confirm-cost`.",
        "Before executing workflows, upload/extract `runpod_jobs/custom_nodes/runpod_custom_nodes.zip` into RunPod ComfyUI `custom_nodes/` when Deno LTX nodes are missing, then restart ComfyUI.",
        "Wait with `python tools\\wait_for_runpod_comfyui.py --fetch-object-info --strict-object-info` and fetch fresh active RunPod `/object_info` with `python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict`.",
        "Only proceed to workflow execution after the Deno LTX blocking node list is empty.",
        "Upload `runpod_jobs/upload_pack/runpod_upload_pack.zip` to RunPod, or upload `vertical_slice_assets.zip` and `runpod_custom_nodes.zip` separately.",
        "In ComfyUI, put every `source_images/*.png` file into the input folder with the same filename.",
        "Run each listed sprite workflow from the Jobs table, preferably the `*_v03_runpod_safe.json` bundle copy, and verify raw PNG frames, not MP4 previews.",
        "Download the RunPod output folder or zip that contains generated raw PNG frame files.",
        "Run `python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict` and inspect `reports/runpod_asset_receiver.md` Required Asset Status.",
        "After import, run `python tools\\manual_playtest_preflight.py --refresh` before launching the next real-input session.",
        "Use `python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\"` to launch/watch one real-input session and automatically record the linked review after detection.",
        "Repeat the real-input playtest/review cycle until `reports/goal_state_card.md` shows real-input sessions 5/5, manual reviews 5/5, and target_check ready.",
        "After real-input telemetry and reviews are ready, run `python tools\\run_verification.py --strict-assets --assert-targets --strict-completion`.",
    ]
    job_rows = []
    required_output_blockers = []
    for job in jobs:
        asset_key = str(job.get("asset_key", ""))
        validation_job = validation_by_asset.get(asset_key, {})
        handoff_job = handoff_required.get(asset_key, {})
        import_item = import_required.get(asset_key, {})
        workflow_name = Path(str(job.get("workflow", ""))).name
        expected_raw_dir = normalize_path(str(job.get("expected_local_raw_dir", "")))
        expected_keywords = list(VARIANTS.get(asset_key, {}).get("keywords", []))
        current_status = str(handoff_job.get("status", import_item.get("status", "unknown")))
        current_matched = int(handoff_job.get("matched", import_item.get("matched", 0)) or 0)
        current_min_frames = int(handoff_job.get("min_frames", import_item.get("min_frames", job.get("min_final_sprite_frames", 1))) or 1)
        blocking_reason = str(import_item.get("blocking_reason", ""))
        next_action = str(import_item.get("next_action", ""))
        if current_status != "ready" or blocking_reason:
            required_output_blockers.append(
                {
                    "asset_key": asset_key,
                    "status": current_status,
                    "matched": current_matched,
                    "min_frames": current_min_frames,
                    "blocking_reason": blocking_reason or current_status,
                    "workflow": workflow_name,
                    "expected_raw_glob": f"{expected_raw_dir.rstrip('/')}/frame*.png" if expected_raw_dir else "",
                    "expected_keywords": expected_keywords,
                    "next_action": next_action,
                }
            )
        job_rows.append(
            {
                "asset_key": asset_key,
                "workflow": workflow_name,
                "source_image": str(job.get("source_image", "")),
                "intended_frames": int(job.get("intended_frames", 0) or 0),
                "intended_fps": int(job.get("intended_fps", 0) or 0),
                "min_final_sprite_frames": int(job.get("min_final_sprite_frames", 0) or 0),
                "expected_raw_dir": expected_raw_dir,
                "expected_raw_glob": f"{expected_raw_dir.rstrip('/')}/frame*.png" if expected_raw_dir else "",
                "expected_keywords": expected_keywords,
                "godot_output": normalize_path(str(job.get("godot_output", ""))),
                "bundle_validation": "PASS" if validation_job.get("passed") else "FAIL",
                "workflow_refs": "YES"
                if (
                    validation_job.get("workflow_mentions_source_image")
                    and validation_job.get("workflow_mentions_raw_prefix")
                    and validation_job.get("zipped_workflow_mentions_source_image")
                    and validation_job.get("zipped_workflow_mentions_raw_prefix")
                )
                else "NO",
                "current_import_status": current_status,
                "current_matched": current_matched,
                "current_min_frames": current_min_frames,
                "blocking_reason": blocking_reason,
                "next_action": next_action,
            }
        )
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "bundle_zip": "runpod_jobs/vertical_slice_assets.zip",
        "validation_passed": bool(validation.get("passed", False)),
        "source_contact_sheet": str(validation.get("source_contact_sheet", "")),
        "environment_passed": bool(environment.get("passed", False)),
        "environment_blocking_missing": list(environment.get("blocking_missing_node_types", [])),
        "environment_report": "reports/runpod_environment_validation.md",
        "custom_nodes_bundle_passed": bool(custom_nodes.get("passed", False)),
        "custom_nodes_bundle_zip": str(custom_nodes.get("zip", "")),
        "custom_nodes_plugin_count": int(custom_nodes.get("plugin_count", 0) or 0),
        "custom_nodes_report": "reports/runpod_custom_nodes_bundle.md",
        "upload_pack_passed": bool(upload_pack.get("passed", False)),
        "upload_pack_zip": str(upload_pack.get("output_zip", "")),
        "upload_pack_info": dict(upload_pack.get("output_zip_info", {})),
        "upload_pack_report": "reports/runpod_upload_pack.md",
        "upload_pack_validation_passed": bool(upload_pack_validation.get("passed", False)),
        "upload_pack_validation_report": "reports/runpod_upload_pack_validation.md",
        "running_comfyui_urls": list(pods.get("running_comfyui_urls", [])),
        "selected_pod_id": selected_pod_id(pods),
        "pods_report": "reports/runpod_pods.md",
        "source_diagnosis": handoff.get("import_summary", {}).get("source_diagnosis", {}),
        "required_output_blockers": required_output_blockers,
        "steps": steps,
        "jobs": job_rows,
    }
    report["operator_phase"] = operator_phase(report)
    report["runpod_terminal_commands"] = runpod_terminal_commands(report)
    report["copy_paste_sequence"] = copy_paste_sequence(report)
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    diagnosis = report.get("source_diagnosis", {})
    lines = [
        "# RunPod Operator Checklist",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Bundle zip: `{report['bundle_zip']}`",
        f"- Bundle validation: {'PASS' if report['validation_passed'] else 'FAIL'}",
        f"- Source contact sheet: `{report.get('source_contact_sheet', '')}`",
        f"- Environment validation: {'PASS' if report.get('environment_passed') else 'NEEDS ATTENTION'}",
        f"- Environment report: `{report.get('environment_report', '')}`",
        f"- Custom nodes bundle: {'PASS' if report.get('custom_nodes_bundle_passed') else 'REVIEW'}",
        f"- Custom nodes zip: `{report.get('custom_nodes_bundle_zip', '')}`",
        f"- Custom nodes report: `{report.get('custom_nodes_report', '')}`",
        f"- Upload pack: {'PASS' if report.get('upload_pack_passed') else 'REVIEW'}",
        f"- Upload pack zip: `{report.get('upload_pack_zip', '')}`",
        f"- Upload pack size/sha256: {report.get('upload_pack_info', {}).get('size_bytes', 0)} / `{report.get('upload_pack_info', {}).get('sha256', '')}`",
        f"- Upload pack report: `{report.get('upload_pack_report', '')}`",
        f"- Upload pack validation: {'PASS' if report.get('upload_pack_validation_passed') else 'REVIEW'}",
        f"- Upload pack validation report: `{report.get('upload_pack_validation_report', '')}`",
        f"- Running ComfyUI URLs: {len(report.get('running_comfyui_urls', []))}",
        f"- Selected Pod ID: `{report.get('selected_pod_id', '')}`",
        f"- Pod report: `{report.get('pods_report', '')}`",
        f"- Current import diagnosis: {diagnosis.get('status', 'unknown')}",
        f"- Diagnosis detail: {diagnosis.get('message', '')}",
        f"- Operator phase: {report.get('operator_phase', {}).get('phase', 'unknown')}",
        f"- Operator status: {report.get('operator_phase', {}).get('status', 'unknown')}",
        f"- Next operator command: `{report.get('operator_phase', {}).get('next_command', '')}`",
        f"- Phase done when: {report.get('operator_phase', {}).get('done_when', '')}",
        "",
        "## Current Operator Phase",
        "",
        f"- phase: {report.get('operator_phase', {}).get('phase', 'unknown')}",
        f"- status: {report.get('operator_phase', {}).get('status', 'unknown')}",
        f"- next command: `{report.get('operator_phase', {}).get('next_command', '')}`",
        f"- done when: {report.get('operator_phase', {}).get('done_when', '')}",
        "",
        "## Copy/Paste Run Sequence",
        "",
    ]
    for block in report.get("copy_paste_sequence", []):
        lines.append(f"### {block.get('label', '')}")
        if block.get("note"):
            lines.append(f"- {block.get('note')}")
        lines.append(f"```{block.get('language', 'text')}")
        for command in block.get("commands", []):
            if command:
                lines.append(str(command))
        lines.append("```")
        lines.append("")
    lines.extend([
        "## RunPod Terminal Repair Commands",
        "",
        "```bash",
        *report.get("runpod_terminal_commands", []),
        "```",
        "",
        "## Steps",
        "",
    ])
    for index, step in enumerate(report["steps"], start=1):
        lines.append(f"{index}. {step}")
    lines.extend(
        [
            "",
            "## Download/Import Naming Rules",
            "",
            "The local importer matches raw PNGs by these keywords in the downloaded path. If a RunPod folder has PNGs but none of these words, discovery lists it under unmatched PNG folders.",
            "",
            "| asset | matching keywords | expected raw glob | min frames |",
            "|---|---|---|---:|",
        ]
    )
    for item in report.get("jobs", []):
        keywords = ", ".join(item.get("expected_keywords", [])) or "-"
        lines.append(
            f"| {item.get('asset_key', '')} | {keywords} | `{item.get('expected_raw_glob', '')}` | {item.get('current_min_frames', 0)} |"
        )
    if report.get("required_output_blockers"):
        lines.extend(["", "## Required Output Blockers", ""])
        for item in report["required_output_blockers"]:
            lines.append(
                f"- {item['asset_key']}: {item.get('blocking_reason', item.get('status', 'unknown'))} "
                f"({item.get('matched', 0)}/{item.get('min_frames', 1)})"
            )
            lines.append(f"  - workflow: `{item.get('workflow', '')}`")
            lines.append(f"  - raw: `{item.get('expected_raw_glob', '')}`")
            if item.get("expected_keywords"):
                lines.append(f"  - import keywords: {', '.join(item.get('expected_keywords', []))}")
            if item.get("next_action"):
                lines.append(f"  - next: {item.get('next_action')}")
    lines.extend(
        [
            "",
            "## Jobs",
            "",
            "| asset | workflow | source image | LTX frames/fps | min final | expected raw glob | import keywords | validation | current import | Godot output |",
            "|---|---|---|---|---:|---|---|---|---|---|",
        ]
    )
    for job in report["jobs"]:
        keywords = ", ".join(job.get("expected_keywords", [])) or "-"
        lines.append(
            f"| {job['asset_key']} | `{job['workflow']}` | `{job['source_image']}` | "
            f"{job['intended_frames']} / {job['intended_fps']} | {job['min_final_sprite_frames']} | "
            f"`{job['expected_raw_glob']}` | {keywords} | {job['bundle_validation']} refs {job['workflow_refs']} | "
            f"{job['current_import_status']} {job['current_matched']}/{job['current_min_frames']} | "
            f"`{job['godot_output']}` |"
        )
    if report.get("environment_blocking_missing"):
        lines.extend(["", "## Environment Warning", ""])
        lines.append("The cached RunPod `object_info` is missing blocking workflow node types:")
        for node_type in report["environment_blocking_missing"]:
            lines.append(f"- `{node_type}`")
        lines.append("")
        lines.append("Refresh `/object_info` from the active RunPod ComfyUI after installing/enabling Deno LTX nodes:")
        lines.append("")
        lines.append("```powershell")
        lines.append("python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict")
        lines.append("```")
        if report.get("custom_nodes_bundle_zip"):
            lines.append("")
            lines.append("Prepared local custom node bundle:")
            lines.append(f"- `{report.get('custom_nodes_bundle_zip')}`")
    if report.get("upload_pack_zip"):
        lines.extend(["", "## Upload Pack", ""])
        lines.append(f"- `{report.get('upload_pack_zip')}`")
        lines.append("- Upload this single zip to RunPod and follow `START_HERE.md` inside it.")
    lines.extend(
        [
            "",
            "## After Download",
            "",
            "```powershell",
            "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
            "python tools\\manual_playtest_preflight.py --refresh",
            "python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\"",
            "# Repeat the watched playtest cycle until 5 real-input sessions and 5 linked reviews are recorded.",
            "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
            "```",
            "",
            "After receiving, open `reports/runpod_asset_receiver.md` and check the Required Asset Status table for matched/min frames, quality, and per-asset next action.",
            "Do not treat one real-input session as completion evidence for the 2차 polish loop; the strict gate requires 5 real-input sessions and 5 linked qualitative reviews.",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a RunPod operator checklist report.")
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--validation", default=str(DEFAULT_VALIDATION))
    parser.add_argument("--handoff", default=str(DEFAULT_HANDOFF))
    parser.add_argument("--import-report", default=str(DEFAULT_IMPORT))
    parser.add_argument("--environment", default=str(DEFAULT_ENVIRONMENT))
    parser.add_argument("--custom-nodes", default=str(DEFAULT_CUSTOM_NODES))
    parser.add_argument("--upload-pack", default=str(DEFAULT_UPLOAD_PACK))
    parser.add_argument("--upload-pack-validation", default=str(DEFAULT_UPLOAD_PACK_VALIDATION))
    parser.add_argument("--pods", default=str(DEFAULT_PODS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_checklist(
        load_json(Path(args.manifest)),
        load_json(Path(args.validation)),
        load_json(Path(args.handoff)),
        load_json(Path(args.environment)),
        load_json(Path(args.pods)),
        load_json(Path(args.custom_nodes)),
        load_json(Path(args.upload_pack)),
        load_json(Path(args.upload_pack_validation)),
        load_json(Path(args.import_report)),
    )
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_operator_checklist_json={json_path}")
    print(f"runpod_operator_checklist_md={md_path}")
    return 0 if report["validation_passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
