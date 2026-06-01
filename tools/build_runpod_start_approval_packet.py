#!/usr/bin/env python
"""Build a copy/paste approval packet for the billable RunPod start step."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "runpod_start_approval_packet.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def command_has_cost_flags(command: str) -> bool:
    return "--apply-start" in command and "--confirm-cost" in command


def normalize_required_asset_key(item: dict) -> str:
    return str(item.get("asset_key", item.get("id", "")))


def build_packet(reports_dir: Path = REPORTS) -> dict:
    preflight = load_json(reports_dir / "runpod_start_preflight.json")
    operator = load_json(reports_dir / "runpod_operator_checklist.json")
    upload_pack = load_json(reports_dir / "runpod_upload_pack.json")
    upload_validation = load_json(reports_dir / "runpod_upload_pack_validation.json")
    next_action = load_json(reports_dir / "next_goal_action.json")
    completion = load_json(reports_dir / "completion_audit.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")

    command = str(preflight.get("next_billable_command", "")) or str(operator.get("operator_phase", {}).get("next_command", ""))
    required_assets = completion.get("runpod_required_assets", [])
    if not isinstance(required_assets, list):
        required_assets = []
    if not required_assets:
        required_assets = next_action.get("runpod_required_blockers", [])
    if not isinstance(required_assets, list):
        required_assets = []

    jobs = operator.get("jobs", [])
    if not isinstance(jobs, list):
        jobs = []
    workflows = [
        {
            "asset_key": str(item.get("asset_key", "")),
            "workflow": str(item.get("workflow", "")),
            "expected_raw_glob": str(item.get("expected_raw_glob", "")),
        }
        for item in jobs
    ]
    clean_workflows = bool(workflows) and all(
        item["workflow"].endswith("_v03_runpod_safe.json")
        and "_v03_runpod_safe_v03_runpod_safe" not in item["workflow"]
        for item in workflows
    )
    required_asset_keys = {normalize_required_asset_key(item) for item in required_assets if normalize_required_asset_key(item)}
    required_download_rules = receiver.get("required_download_rules", [])
    if not isinstance(required_download_rules, list):
        required_download_rules = []
    rule_asset_keys = {normalize_required_asset_key(item) for item in required_download_rules if normalize_required_asset_key(item)}
    rules_match_required_assets = bool(rule_asset_keys) and rule_asset_keys == required_asset_keys
    rules_have_frame_outputs = all(
        item.get("keywords")
        and int(item.get("min_frames", 0) or 0) > 0
        and str(item.get("expected_output", "")).endswith("frame*.png")
        for item in required_download_rules
    )
    download_acceptance_checks = [
        "Downloaded source must be a RunPod raw PNG output zip/folder, not the upload pack or handoff bundle.",
        "Each required asset folder/file path must include one of the receiver naming keywords.",
        "Use outputs/ltx/raw/*/frame*.png raw frames; MP4 preview files are not sprite inputs.",
        "After download, run receive_runpod_assets.py --apply --strict before playtest or strict completion.",
    ]

    upload_zip = str(preflight.get("upload_pack_zip", "")) or str(upload_pack.get("output_zip", ""))
    ready = (
        bool(preflight.get("ready_for_cost_approval", False))
        and bool(command)
        and command_has_cost_flags(command)
        and clean_workflows
        and bool(upload_validation.get("passed", False))
        and rules_match_required_assets
        and rules_have_frame_outputs
    )
    packet = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "ready_for_user_approval": ready,
        "did_start_runpod": False,
        "selected_pod_id": str(preflight.get("selected_pod_id", "")),
        "selected_pod_name": str(preflight.get("selected_pod_name", "")),
        "billable_command": command,
        "billable_command_has_cost_flags": command_has_cost_flags(command),
        "approval_required": "Explicit user approval is required before running the billable command.",
        "do_not_run_note": "This packet is informational only and does not start RunPod.",
        "upload_pack_zip": upload_zip,
        "upload_pack_validation_passed": bool(upload_validation.get("passed", False)),
        "runpod_terminal_first_step": "Upload runpod_upload_pack.zip, extract it, install custom nodes, restart ComfyUI, then verify /object_info.",
        "post_start_verify_command": "python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict",
        "post_download_receive_command": "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
        "post_receive_playtest_command": "python tools\\manual_playtest_preflight.py --refresh && python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\"",
        "strict_completion_command": "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
        "required_assets": required_assets,
        "workflows": workflows,
        "clean_workflows": clean_workflows,
        "required_download_rules": required_download_rules,
        "download_rules_match_required_assets": rules_match_required_assets,
        "download_rules_have_frame_outputs": rules_have_frame_outputs,
        "download_acceptance_checks": download_acceptance_checks,
        "source_reports": {
            "preflight": str(reports_dir / "runpod_start_preflight.json"),
            "operator_checklist": str(reports_dir / "runpod_operator_checklist.json"),
            "upload_pack_validation": str(reports_dir / "runpod_upload_pack_validation.json"),
            "completion_audit": str(reports_dir / "completion_audit.json"),
            "asset_receiver": str(reports_dir / "runpod_asset_receiver.json"),
        },
    }
    return packet


def asset_line(asset: dict) -> str:
    key = str(asset.get("asset_key", asset.get("id", "-")))
    status = str(asset.get("status", "missing"))
    matched = int(asset.get("matched", 0) or 0)
    minimum = int(asset.get("min_frames", asset.get("min", 0)) or 0)
    workflow = str(asset.get("workflow", ""))
    suffix = f" ({matched}/{minimum})" if minimum else ""
    workflow_text = f" via `{workflow}`" if workflow else ""
    return f"- {key}: {status}{suffix}{workflow_text}"


def write_reports(packet: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(packet, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Start Approval Packet",
        "",
        f"- Generated: {packet['generated_at']}",
        f"- Ready for user approval: {'YES' if packet['ready_for_user_approval'] else 'NO'}",
        f"- Did start RunPod: {'YES' if packet['did_start_runpod'] else 'NO'}",
        f"- Selected Pod: `{packet['selected_pod_id']}` {packet['selected_pod_name']}",
        f"- Upload pack: `{packet['upload_pack_zip']}`",
        f"- Upload pack validation: {'PASS' if packet['upload_pack_validation_passed'] else 'FAIL'}",
        f"- Workflow set: {'clean v03 RunPod-safe' if packet['clean_workflows'] else 'REVIEW'}",
        f"- Approval required: {packet['approval_required']}",
        f"- Note: {packet['do_not_run_note']}",
        "",
        "## Billable Command",
        "",
        "Run this only after explicit approval:",
        "",
        "```powershell",
        packet["billable_command"],
        "```",
        "",
        "## Required Asset Jobs",
    ]
    if packet["required_assets"]:
        for item in packet["required_assets"]:
            lines.append(asset_line(item))
    else:
        lines.append("- No required asset rows found.")

    lines.extend(["", "## Workflow Targets", "", "| asset | workflow | raw PNG target |", "|---|---|---|"])
    for item in packet["workflows"]:
        lines.append(f"| {item['asset_key']} | `{item['workflow']}` | `{item['expected_raw_glob']}` |")

    lines.extend(
        [
            "",
            "## Download Acceptance Rules",
            "",
            f"- Rules match required assets: {'YES' if packet['download_rules_match_required_assets'] else 'NO'}",
            f"- Rules point to raw frame outputs: {'YES' if packet['download_rules_have_frame_outputs'] else 'NO'}",
            "",
            "| asset | required keywords | min frames | expected raw output | workflow |",
            "|---|---|---:|---|---|",
        ]
    )
    for item in packet["required_download_rules"]:
        keywords = ", ".join(str(keyword) for keyword in item.get("keywords", []))
        lines.append(
            f"| {normalize_required_asset_key(item)} | `{keywords}` | {int(item.get('min_frames', 0) or 0)} | `{item.get('expected_output', '')}` | `{item.get('workflow', '')}` |"
        )
    if not packet["required_download_rules"]:
        lines.append("| - | - | 0 | - | - |")
    lines.extend(["", "## Download Checks"])
    for check in packet["download_acceptance_checks"]:
        lines.append(f"- {check}")

    lines.extend(
        [
            "",
            "## After Approval Sequence",
            "",
            f"1. Start/discover Pod: `{packet['billable_command']}`",
            f"2. RunPod terminal: {packet['runpod_terminal_first_step']}",
            f"3. Verify active nodes: `{packet['post_start_verify_command']}`",
            "4. Execute the required v03 workflows in ComfyUI and download raw PNG frames, not MP4 previews.",
            f"5. Receive raw outputs: `{packet['post_download_receive_command']}`",
            f"6. Refresh preflight and run one real-input session: `{packet['post_receive_playtest_command']}`",
            f"7. Final strict gate after assets, sessions, and reviews: `{packet['strict_completion_command']}`",
            "",
            "## Source Reports",
        ]
    )
    for label, path in packet["source_reports"].items():
        lines.append(f"- {label}: `{path}`")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a RunPod start approval packet without starting RunPod.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    packet = build_packet(Path(args.reports))
    json_path, md_path = write_reports(packet, Path(args.output))
    print(f"runpod_start_approval_packet_json={json_path}")
    print(f"runpod_start_approval_packet_md={md_path}")
    print(f"ready_for_user_approval={'YES' if packet['ready_for_user_approval'] else 'NO'}")
    return 0 if packet["ready_for_user_approval"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
