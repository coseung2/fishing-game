#!/usr/bin/env python
"""Build a compact dashboard for the active vertical-slice/polish goal."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "goal_dashboard.json"
CHECK_KEYS = ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
SCORE_KEYS = [
    "input_responsiveness",
    "fishing_readability",
    "fight_tension",
    "reward_clarity",
    "aquarium_motivation",
    "visual_polish",
]


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def pass_fail(value: bool) -> str:
    return "PASS" if value else "BLOCKED"


def with_auto_review_note(command: str) -> str:
    if "playtest_cycle.py" in command and "--watch" in command and "--review-note" not in command:
        return f'{command} --review-note "<플레이 후 관찰>"'
    return command


def required_asset_rows(completion: dict, next_action: dict) -> list[dict]:
    rows = []
    next_blockers = {
        str(item.get("asset_key", "")): item
        for item in next_action.get("runpod_required_blockers", [])
        if str(item.get("asset_key", ""))
    }
    for item in completion.get("runpod_required_assets", []):
        asset_key = str(item.get("asset_key", ""))
        merged = dict(item)
        merged.update({k: v for k, v in next_blockers.get(asset_key, {}).items() if v not in ("", None)})
        rows.append(
            {
                "asset_key": asset_key,
                "status": str(merged.get("status", "unknown")),
                "matched": int(merged.get("matched", 0) or 0),
                "min_frames": int(merged.get("min_frames", 1) or 1),
                "workflow": str(merged.get("workflow", "")),
                "next_action": str(merged.get("next_action", "")),
            }
        )
    return rows


def checklist_ready_count(manual: dict) -> int:
    coverage = manual.get("check_coverage", {})
    ready = 0
    for key in CHECK_KEYS:
        item = coverage.get(key, {})
        if int(item.get("missing", 5) or 0) <= 0:
            ready += 1
    return ready


def checklist_coverage_rows(manual: dict) -> list[dict]:
    coverage = manual.get("check_coverage", {})
    rows = []
    for key in CHECK_KEYS:
        item = coverage.get(key, {})
        if "total" in item:
            total = int(item.get("total", 0) or 0)
            missing = int(item.get("missing", max(0, 5 - total)) or 0)
        else:
            missing = int(item.get("missing", 5) or 0)
            total = max(0, 5 - missing)
        rows.append(
            {
                "key": key,
                "total": total,
                "required": 5,
                "missing": max(0, missing),
            }
        )
    return rows


def score_ready_count(manual: dict) -> int:
    counts = manual.get("score_counts", {})
    ready = 0
    for key in SCORE_KEYS:
        if int(counts.get(key, 0) or 0) >= 5:
            ready += 1
    return ready


def score_coverage_rows(manual: dict) -> list[dict]:
    counts = manual.get("score_counts", {})
    rows = []
    for key in SCORE_KEYS:
        total = int(counts.get(key, 0) or 0)
        rows.append(
            {
                "key": key,
                "total": total,
                "required": 5,
                "missing": max(0, 5 - total),
            }
        )
    return rows


def build_execution_brief(report: dict) -> list[dict]:
    runpod = report["runpod"]
    playtest = report["playtest"]
    required_assets = report["required_assets"]
    asset_progress = report["asset_progress"]
    top_actions = report.get("top_actions", [])

    start_command = ""
    install_command = ""
    generation_command = "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence."
    receive_command = "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict"
    playtest_command = "python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\""
    completion_command = "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion"
    for item in top_actions:
        title = str(item.get("title", "")).lower()
        command = str(item.get("command", ""))
        if "start" in title or "discover" in title:
            start_command = command
        elif "install" in title and "custom" in title:
            install_command = command
        elif "generate" in title and "raw png" in title:
            generation_command = command or generation_command
        elif "receive" in title or "import" in title:
            receive_command = command or receive_command
        elif "playtest" in title:
            playtest_command = with_auto_review_note(command or playtest_command)

    runpod_environment_ready = (
        runpod["running_comfyui_urls"] > 0
        and runpod["environment_blocker_count"] == 0
    )
    receiver_waiting = runpod.get("receiver_waiting_for_source", False)
    receiver_done = runpod.get("receiver_status") == "processed" and not receiver_waiting
    all_required_assets_ready = asset_progress["ready"] == asset_progress["total"] and asset_progress["total"] > 0
    runpod_work_complete = all_required_assets_ready and receiver_done
    return [
        {
            "mode": "RunPod environment",
            "status": "DONE" if runpod_work_complete else ("READY" if runpod_environment_ready else "NEEDS ACTION"),
            "why": "RunPod is only needed when new sprite generation is required; current required vertical-slice assets are already local." if runpod_work_complete else "Start the Pod and clear Deno LTX node blockers before spending generation time.",
            "primary_command": "No action needed unless regenerating assets." if runpod_work_complete else (start_command or "python tools\\runpod_goal_orchestrator.py --pod-id <pod_id> --apply-start --confirm-cost --wait-attempts 12 --wait-interval 10 --strict-object-info"),
            "secondary_command": "Pod may remain stopped while collecting real-input playtests." if runpod_work_complete else (install_command or "Upload/extract runpod_jobs\\custom_nodes\\runpod_custom_nodes.zip into RunPod ComfyUI custom_nodes/, restart ComfyUI, then refresh /object_info."),
            "done_when": "required RunPod assets are ready locally" if runpod_work_complete else "running ComfyUI URL exists and missing node count is 0",
            "approval": "" if runpod_work_complete else "Explicit user approval required before starting a billable RunPod Pod.",
        },
        {
            "mode": "RunPod asset generation",
            "status": "DONE" if all_required_assets_ready else "NEEDS ACTION",
            "why": "Required raw PNG outputs have been received and passed quality checks." if all_required_assets_ready else "Generate the missing raw PNG frames from the required v03 RunPod-safe workflows before local import.",
            "primary_command": "No action needed unless regenerating assets." if all_required_assets_ready else generation_command,
            "secondary_command": "Required workflows: " + ", ".join(item["workflow"] for item in required_assets if item["status"] != "ready"),
            "done_when": "Downloaded raw PNG frames exist for every required asset.",
            "approval": "" if all_required_assets_ready else "Run only after the RunPod environment is ready and the generation job has been intentionally started.",
        },
        {
            "mode": "RunPod asset receive",
            "status": "DONE" if receiver_done and all_required_assets_ready else ("WAITING" if receiver_waiting else "NEEDS ACTION"),
            "why": "Receiver has processed the local raw PNG source and no placeholder blockers remain." if receiver_done and all_required_assets_ready else "Replace placeholder vertical-slice assets locally after the RunPod raw PNG output folder or zip is downloaded.",
            "primary_command": "No action needed unless importing a new download." if receiver_done and all_required_assets_ready else receive_command,
            "secondary_command": ("Receiver is waiting for a downloaded RunPod raw PNG source. " if receiver_waiting else "") + "Required assets: " + ", ".join(item["asset_key"] for item in required_assets if item["status"] != "ready"),
            "done_when": f"{asset_progress['total']}/{asset_progress['total']} required assets ready, receiver status is processed, and no placeholder assets remain",
        },
        {
            "mode": "Real-input playtest",
            "status": "READY" if playtest["real_input_sessions"] >= 5 else "NEEDS ACTION",
            "why": "Smoke tests prove the loop loads; real hand input is still needed to judge feel, timing, and clarity.",
            "primary_command": playtest_command,
            "secondary_command": "After each run, record the suggested score/check/review command for the same real-input session index.",
            "done_when": "5/5 real-input sessions exist",
        },
        {
            "mode": "Qualitative polish review",
            "status": "READY"
            if playtest["manual_reviews"] >= 5
            and playtest["score_ready_keys"] == playtest["score_total_keys"]
            and playtest["reviewed_session_links"] >= 5
            and playtest["review_notes"] >= 5
            and playtest["checklist_ready_keys"] == playtest["checklist_total_keys"]
            else "NEEDS ACTION",
            "why": "Completion requires scored reviews with notes linked to unique real-input sessions, not just telemetry rows.",
            "primary_command": "python tools\\suggest_manual_review_command.py",
            "secondary_command": "Use score, review note, and pass/fail/na for cast,hud,tackle,cue,pattern,result,aquarium,reward after each observed session.",
            "done_when": "5 scored linked reviews, 6/6 score keys, 5 notes, and 8/8 checklist keys complete",
        },
        {
            "mode": "Completion gate",
            "status": "READY" if report["completion_complete"] else "NEEDS ACTION",
            "why": "Only the strict gate proves both vertical slice and polish loop are finished.",
            "primary_command": completion_command,
            "secondary_command": "Run after RunPod assets, real-input telemetry, and qualitative reviews are ready.",
            "done_when": "reports/completion_audit.md says Complete: YES",
        },
    ]


def build_dashboard(reports_dir: Path = REPORTS) -> dict:
    completion = load_json(reports_dir / "completion_audit.json")
    next_action = load_json(reports_dir / "next_goal_action.json")
    verification = load_json(reports_dir / "verification_summary.json")
    asset_integration = load_json(reports_dir / "godot_asset_integration.json")
    telemetry = load_json(reports_dir / "playtest_telemetry_summary.json")
    manual = load_json(reports_dir / "manual_playtest_review_summary.json")
    manual_run = load_json(reports_dir / "manual_playtest_run.json")
    polish = load_json(reports_dir / "polish_priority_plan.json")
    operator = load_json(reports_dir / "runpod_operator_checklist.json")
    start_preflight = load_json(reports_dir / "runpod_start_preflight.json")
    approval_packet = load_json(reports_dir / "runpod_start_approval_packet.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    manual_preflight = load_json(reports_dir / "manual_playtest_preflight.json")
    next_manual_packet = load_json(reports_dir / "next_manual_playtest_packet.json")

    required_assets = required_asset_rows(completion, next_action)
    assets_ready = sum(1 for item in required_assets if item["status"] == "ready")
    real_sessions = int(next_action.get("real_input_sessions", telemetry.get("sessions", 0)) or 0)
    real_remaining = max(0, 5 - real_sessions)
    review_count = int(next_action.get("manual_review_count", manual.get("reviews", 0)) or 0)
    reviewed_sessions = len(next_action.get("manual_reviewed_session_indices", manual.get("reviewed_session_indices", [])))
    review_gate = manual.get("review_gate", {})
    review_notes = int(review_gate.get("notes", 0) or 0)
    score_coverage = score_coverage_rows(manual)
    score_ready = sum(1 for item in score_coverage if item["missing"] <= 0)
    checklist_coverage = checklist_coverage_rows(manual)
    checklist_ready = sum(1 for item in checklist_coverage if item["missing"] <= 0)
    environment_blockers = list(next_action.get("runpod_environment_blockers", []))
    actions = list(next_action.get("actions", []))

    phases = [
        {
            "name": "base verification",
            "status": "PASS" if bool(verification.get("passed", False)) else "REVIEW",
            "evidence": "reports/verification_summary.md",
        },
        {
            "name": "Godot asset integration",
            "status": "PASS" if bool(asset_integration.get("passed", False)) else "BLOCKED",
            "evidence": "reports/godot_asset_integration.md",
        },
        {
            "name": "RunPod asset replacement",
            "status": pass_fail(assets_ready == len(required_assets) and len(required_assets) > 0),
            "evidence": f"{assets_ready}/{len(required_assets)} required assets ready",
        },
        {
            "name": "real-input sample",
            "status": pass_fail(real_sessions >= 5),
            "evidence": f"{real_sessions}/5 sessions, {real_remaining} remaining",
        },
        {
            "name": "qualitative reviews",
            "status": pass_fail(review_count >= 5 and score_ready == len(SCORE_KEYS) and reviewed_sessions >= 5 and review_notes >= 5 and checklist_ready == len(CHECK_KEYS)),
            "evidence": f"{review_count}/5 reviews, {score_ready}/{len(SCORE_KEYS)} score keys, {review_notes}/5 notes, {reviewed_sessions}/5 linked sessions, {checklist_ready}/{len(CHECK_KEYS)} checklist keys complete",
        },
        {
            "name": "strict completion",
            "status": "PASS" if bool(completion.get("complete", False)) else "BLOCKED",
            "evidence": "reports/completion_audit.md",
        },
    ]

    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "completion_complete": bool(completion.get("complete", False)),
        "verification_passed": bool(verification.get("passed", False)),
        "required_assets": required_assets,
        "asset_progress": {
            "ready": assets_ready,
            "total": len(required_assets),
            "placeholder_assets": list(completion.get("placeholder_assets", [])),
            "quality_review_assets": list(completion.get("quality_review_assets", [])),
        },
        "runpod": {
            "selected_pod_id": str(next_action.get("selected_pod_id", "")),
            "running_comfyui_urls": len(next_action.get("running_comfyui_urls", [])),
            "environment_blockers": environment_blockers,
            "environment_blocker_count": len(environment_blockers),
            "upload_pack_passed": bool(next_action.get("runpod_upload_pack_passed", False)),
            "upload_pack_zip": str(next_action.get("runpod_upload_pack_zip", "")),
            "custom_nodes_bundle_passed": bool(next_action.get("runpod_custom_nodes_bundle_passed", False)),
            "custom_nodes_zip": str(next_action.get("runpod_custom_nodes_bundle_zip", "")),
            "operator_phase": dict(operator.get("operator_phase", {})),
            "start_preflight_ready": bool(next_action.get("runpod_start_preflight_ready", start_preflight.get("ready_for_cost_approval", False))),
            "start_preflight_pod": str(next_action.get("runpod_start_preflight_selected_pod", start_preflight.get("selected_pod_id", ""))),
            "start_preflight_command": str(next_action.get("runpod_start_preflight_command", start_preflight.get("next_billable_command", ""))),
            "approval_packet_ready": bool(approval_packet.get("ready_for_user_approval", False)),
            "approval_packet_did_start": bool(approval_packet.get("did_start_runpod", False)),
            "approval_packet_download_rules_match": bool(approval_packet.get("download_rules_match_required_assets", False)),
            "approval_packet_download_rules_frame_outputs": bool(approval_packet.get("download_rules_have_frame_outputs", False)),
            "approval_packet_rules": list(approval_packet.get("required_download_rules", [])),
            "approval_packet_download_checks": list(approval_packet.get("download_acceptance_checks", [])),
            "receiver_status": str(receiver.get("status", "unknown")),
            "receiver_waiting_for_source": bool(receiver) and str(receiver.get("status", "")) == "no_source",
            "receiver_source": str(receiver.get("source", "")),
            "receiver_next_action": str(receiver.get("next_action", "")),
        },
        "playtest": {
            "real_input_sessions": real_sessions,
            "real_input_remaining": real_remaining,
            "manual_reviews": review_count,
            "score_ready_keys": score_ready,
            "score_total_keys": len(SCORE_KEYS),
            "review_notes": review_notes,
            "reviewed_session_links": reviewed_sessions,
            "checklist_ready_keys": checklist_ready,
            "checklist_total_keys": len(CHECK_KEYS),
            "score_coverage": score_coverage,
            "missing_score_coverage": [item for item in score_coverage if item["missing"] > 0],
            "checklist_coverage": checklist_coverage,
            "missing_checklist_coverage": [item for item in checklist_coverage if item["missing"] > 0],
            "next_focus": list(telemetry.get("next_playtest_focus", [])),
            "failure_diagnostics": list(telemetry.get("failure_diagnostics", [])),
            "preflight_status": str(manual_preflight.get("status", "unknown")),
            "preflight_ready_to_launch": bool(manual_preflight.get("ready_to_launch", False)),
            "final_asset_visuals_pending": bool(manual_preflight.get("final_asset_visuals_pending", False)),
            "asset_visual_note": str(manual_preflight.get("asset_visual_note", "")),
            "watch_command": with_auto_review_note(str(manual_preflight.get("watch_command", "python tools\\playtest_cycle.py --clean-instances --watch"))),
            "after_session_review_flow": {
                "after_play_command": str(next_manual_packet.get("after_play_command", "")),
                "required_action": str(next_manual_packet.get("required_action", "")),
                "suggested_scores": dict(next_manual_packet.get("suggested_scores", {})),
                "suggested_checks": dict(next_manual_packet.get("suggested_checks", {})),
                "observation_points": list(next_manual_packet.get("observation_points", [])),
            },
        },
        "playtest_card": {
            **dict(manual_run.get("playtest_card", {})),
            "record": with_auto_review_note(str(manual_preflight.get("watch_command", "python tools\\playtest_cycle.py --clean-instances --watch"))),
            "after_play_record": str(next_manual_packet.get("after_play_command", "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\"")),
        },
        "asset_integration": {
            "passed": bool(asset_integration.get("passed", False)),
            "failed_checks": list(asset_integration.get("failed_checks", [])),
            "report": "reports/godot_asset_integration.md",
        },
        "polish_priorities": list(polish.get("priorities", []))[:5],
        "top_actions": actions[:4],
        "phases": phases,
    }
    report["execution_brief"] = build_execution_brief(report)
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    asset = report["asset_progress"]
    runpod = report["runpod"]
    playtest = report["playtest"]
    runpod_assets_done = (
        asset["total"] > 0
        and asset["ready"] == asset["total"]
        and not asset["placeholder_assets"]
        and not runpod.get("receiver_waiting_for_source")
        and str(runpod.get("receiver_status", "")).lower() == "processed"
    )
    lines = [
        "# Goal Dashboard",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Completion: {'YES' if report['completion_complete'] else 'NO'}",
        f"- Verification: {'PASS' if report['verification_passed'] else 'REVIEW'}",
        f"- Godot asset integration: {'PASS' if report.get('asset_integration', {}).get('passed') else 'BLOCKED'}",
        f"- Required assets: {asset['ready']}/{asset['total']}",
        f"- Placeholder assets: {', '.join(asset['placeholder_assets']) if asset['placeholder_assets'] else 'none'}",
        f"- RunPod assets: {'DONE' if runpod_assets_done else 'NEEDS ACTION'}",
        f"- RunPod URLs: {runpod['running_comfyui_urls']}",
        f"- RunPod env blockers: {runpod['environment_blocker_count']}",
        f"- RunPod operator phase: {'not needed unless regenerating assets' if runpod_assets_done else runpod.get('operator_phase', {}).get('phase', 'unknown')}",
        f"- RunPod start preflight: {'not needed' if runpod_assets_done else ('READY' if runpod.get('start_preflight_ready') else 'REVIEW')}",
        f"- RunPod approval packet: {'not needed' if runpod_assets_done else ('READY' if runpod.get('approval_packet_ready') else 'REVIEW')}",
        f"- RunPod receiver: {'WAITING' if runpod.get('receiver_waiting_for_source') else runpod.get('receiver_status', 'unknown').upper()}",
        f"- Real-input sessions: {playtest['real_input_sessions']}/5",
        f"- Manual preflight: {playtest.get('preflight_status', 'unknown')}",
        f"- Final asset visuals pending: {'YES' if playtest.get('final_asset_visuals_pending') else 'NO'}",
        f"- Manual reviews: {playtest['manual_reviews']}/5",
        f"- Score coverage: {playtest['score_ready_keys']}/{playtest['score_total_keys']}",
        f"- Review notes: {playtest['review_notes']}/5",
        f"- Checklist coverage: {playtest['checklist_ready_keys']}/{playtest['checklist_total_keys']}",
        "",
        "## Phases",
        "",
        "| phase | status | evidence |",
        "|---|---|---|",
    ]
    for phase in report["phases"]:
        lines.append(f"| {phase['name']} | {phase['status']} | {phase['evidence']} |")
    card = report.get("playtest_card", {})
    if card:
        lines.extend(["", "## Next Real-Input Session", ""])
        lines.append(f"- objective: {card.get('objective', '')}")
        if card.get("watch"):
            lines.append("- watch:")
            for item in card.get("watch", []):
                lines.append(f"  - {item}")
        if card.get("controls"):
            lines.append("- controls:")
            for item in card.get("controls", []):
                lines.append(f"  - {item}")
        lines.append(f"- stop after: {card.get('stop_after', '')}")
        review_flow = playtest.get("after_session_review_flow", {})
        record_command = playtest.get("watch_command") or card.get("record", "")
        after_session_command = review_flow.get("after_play_command") or card.get("after_play_record", "")
        lines.append(f"- launch/watch: `{record_command}`")
        if after_session_command and after_session_command != record_command:
            lines.append(f"- after session: `{after_session_command}`")
        if review_flow.get("required_action"):
            lines.append(f"- review action: {review_flow.get('required_action')}")
        if review_flow.get("suggested_scores"):
            score_seed = ", ".join(f"{key}={value}" for key, value in review_flow.get("suggested_scores", {}).items())
            lines.append(f"- score seed: `{score_seed}`")
        if review_flow.get("suggested_checks"):
            check_seed = ", ".join(f"{key}={value}" for key, value in review_flow.get("suggested_checks", {}).items())
            lines.append(f"- check seed: `{check_seed}`")
        if playtest.get("asset_visual_note"):
            lines.append(f"- asset visual note: {playtest.get('asset_visual_note')}")
        if playtest.get("after_session_review_flow", {}).get("observation_points"):
            lines.append("- after-session observations:")
            for item in playtest["after_session_review_flow"]["observation_points"][:3]:
                lines.append(f"  - {item}")
    lines.extend(["", "## Execution Brief", "", "| mode | status | primary command | done when |", "|---|---|---|---|"])
    for item in report.get("execution_brief", []):
        lines.append(
            f"| {item['mode']} | {item['status']} | `{item['primary_command']}` | {item['done_when']} |"
        )
    lines.extend(["", "## Execution Notes", ""])
    for item in report.get("execution_brief", []):
        lines.append(f"- {item['mode']}: {item['why']}")
        if item.get("approval"):
            lines.append(f"  - approval: {item['approval']}")
        if item.get("secondary_command"):
            lines.append(f"  - next detail: {item['secondary_command']}")
    lines.extend(["", "## Manual Score Coverage", "", "| score | progress | missing |", "|---|---:|---:|"])
    for item in playtest.get("score_coverage", []):
        lines.append(f"| {item['key']} | {item['total']}/{item['required']} | {item['missing']} |")
    lines.extend(["", "## Manual Checklist Coverage", "", "| check | progress | missing |", "|---|---:|---:|"])
    for item in playtest.get("checklist_coverage", []):
        lines.append(f"| {item['key']} | {item['total']}/{item['required']} | {item['missing']} |")
    lines.extend(["", "## Failure Diagnostics", ""])
    if playtest.get("failure_diagnostics"):
        lines.append("| fail reason | count | top action | controls | next tuning action |")
        lines.append("|---|---:|---|---|---|")
        for item in playtest.get("failure_diagnostics", []):
            lines.append(
                f"| {item.get('fail_reason', '')} | {int(item.get('count', 0) or 0)} | "
                f"{item.get('top_feedback_action', '') or '-'} | {item.get('top_feedback_controls', '') or '-'} | "
                f"{item.get('tuning_action', '')} |"
            )
    else:
        lines.append("- none")
    lines.extend(["", "## Required RunPod Assets", "", "| asset | status | matched/min | workflow | next |", "|---|---|---:|---|---|"])
    for item in report["required_assets"]:
        lines.append(f"| {item['asset_key']} | {item['status']} | {item['matched']}/{item['min_frames']} | `{item['workflow']}` | {item['next_action']} |")
    lines.extend(["", "## Top Actions", ""])
    for index, item in enumerate(report.get("top_actions", []), start=1):
        lines.append(f"{index}. {item.get('priority', 'P?')} {item.get('title', '')}")
        lines.append(f"   - command: `{item.get('command', '')}`")
    lines.extend(["", "## Polish Priorities", ""])
    for item in report.get("polish_priorities", []):
        lines.append(f"- {item.get('severity', 'P?')} {item.get('title', '')}: {item.get('action', '')}")
    lines.extend(["", "## RunPod Handoff", ""])
    if runpod_assets_done:
        lines.append("- status: DONE, no action needed unless regenerating assets.")
        lines.append("- current focus: real-input playtest sessions and linked qualitative reviews.")
    phase = runpod.get("operator_phase", {})
    if phase and not runpod_assets_done:
        lines.append(f"- operator phase: `{phase.get('phase', 'unknown')}`")
        lines.append(f"- operator status: {phase.get('status', 'unknown')}")
        lines.append(f"- next command: `{phase.get('next_command', '')}`")
        lines.append(f"- done when: {phase.get('done_when', '')}")
    if not runpod_assets_done:
        lines.append(f"- start preflight: {'READY' if runpod.get('start_preflight_ready') else 'REVIEW'}")
        lines.append(f"- approval packet: {'READY' if runpod.get('approval_packet_ready') else 'REVIEW'}")
        lines.append(f"- approval packet did start RunPod: {'YES' if runpod.get('approval_packet_did_start') else 'NO'}")
        lines.append(f"- approval download rules match assets: {'YES' if runpod.get('approval_packet_download_rules_match') else 'NO'}")
        lines.append(f"- approval download rules are raw frame outputs: {'YES' if runpod.get('approval_packet_download_rules_frame_outputs') else 'NO'}")
    lines.append(f"- receiver: {'WAITING' if runpod.get('receiver_waiting_for_source') else runpod.get('receiver_status', 'unknown').upper()}")
    if runpod.get("receiver_next_action"):
        lines.append(f"- receiver next: {runpod.get('receiver_next_action')}")
    if runpod.get("start_preflight_command") and not runpod_assets_done:
        lines.append(f"- preflight-approved billable command: `{runpod.get('start_preflight_command')}`")
    lines.append(f"- upload pack: `{runpod['upload_pack_zip']}`")
    lines.append(f"- custom nodes: `{runpod['custom_nodes_zip']}`")
    if runpod["environment_blockers"]:
        lines.append(f"- missing nodes: {', '.join(runpod['environment_blockers'])}")
    if runpod.get("approval_packet_rules") and not runpod_assets_done:
        lines.extend(["", "## RunPod Download Acceptance", "", "| asset | keywords | min frames | raw output |", "|---|---|---:|---|"])
        for item in runpod.get("approval_packet_rules", []):
            keywords = ", ".join(str(keyword) for keyword in item.get("keywords", []))
            lines.append(
                f"| {item.get('asset_key', '')} | `{keywords}` | {int(item.get('min_frames', 0) or 0)} | `{item.get('expected_output', '')}` |"
            )
    if runpod.get("approval_packet_download_checks") and not runpod_assets_done:
        lines.extend(["", "## RunPod Download Checks", ""])
        for check in runpod.get("approval_packet_download_checks", []):
            lines.append(f"- {check}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a compact dashboard for the active goal.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_dashboard(Path(args.reports))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"goal_dashboard_json={json_path}")
    print(f"goal_dashboard_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
