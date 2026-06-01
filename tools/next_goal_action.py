#!/usr/bin/env python
"""Write the next concrete actions for the active vertical-slice/polish goal."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "next_goal_action.json"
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


def import_blockers(runpod: dict, runpod_import: dict | None = None) -> list[dict]:
    summary = runpod.get("import_summary", {})
    import_items = {
        str(item.get("asset_key", "")): item
        for item in (runpod_import or {}).get("items", [])
        if str(item.get("asset_key", ""))
    }
    blockers = []
    for item in summary.get("required_assets", []):
        asset_key = str(item.get("asset_key", ""))
        status = str(item.get("status", "unknown"))
        if status != "ready":
            import_item = import_items.get(asset_key, {})
            blockers.append(
                {
                    "asset_key": asset_key,
                    "status": status,
                    "matched": int(item.get("matched", 0) or 0),
                    "min_frames": int(item.get("min_frames", 1) or 1),
                    "blocking_reason": str(import_item.get("blocking_reason", "")),
                    "next_action": str(import_item.get("next_action", "")),
                }
            )
    return blockers


def selected_pod_id(pods: dict) -> str:
    running = next((item for item in pods.get("pods", []) if item.get("running") and item.get("id")), {})
    if running:
        return str(running.get("id", ""))
    exited = next((item for item in pods.get("pods", []) if str(item.get("desired_status", "")).upper() == "EXITED"), {})
    if exited:
        return str(exited.get("id", ""))
    first = next((item for item in pods.get("pods", []) if item.get("id")), {})
    return str(first.get("id", "")) if first else ""


def score_coverage_rows(manual_reviews: dict) -> list[dict]:
    counts = manual_reviews.get("score_counts", {})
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


def compact_review_queue(items: list[dict], limit: int = 6) -> list[dict]:
    queue: list[dict] = []
    for item in items:
        if not isinstance(item, dict):
            continue
        session_index = int(item.get("session_index", 0) or 0)
        if session_index <= 0:
            continue
        queue.append(
            {
                "session_index": session_index,
                "fish_id": str(item.get("fish_id", "unknown")),
                "result": str(item.get("result", "unknown")),
                "fail_reason": str(item.get("fail_reason", "")),
                "fish_pattern": str(item.get("fish_pattern", "unknown")),
                "hookset_quality": str(item.get("hookset_quality", "")),
                "command": str(item.get("command", "")),
            }
        )
        if len(queue) >= limit:
            break
    return queue


def build_actions(reports_dir: Path = REPORTS) -> dict:
    completion = load_json(reports_dir / "completion_audit.json")
    runpod = load_json(reports_dir / "runpod_to_godot_assets.json")
    runpod_import = load_json(reports_dir / "runpod_output_import.json")
    telemetry = load_json(reports_dir / "playtest_telemetry_summary.json")
    manual = load_json(reports_dir / "manual_playtest_run.json")
    polish = load_json(reports_dir / "polish_priority_plan.json")
    practice = load_json(reports_dir / "manual_practice_plan.json")
    manual_reviews = load_json(reports_dir / "manual_playtest_review_summary.json")
    manual_suggestion = load_json(reports_dir / "manual_review_command_suggestion.json")
    manual_review_waiver = load_json(reports_dir / "manual_review_waiver.json")
    manual_preflight = load_json(reports_dir / "manual_playtest_preflight.json")
    environment = load_json(reports_dir / "runpod_environment_validation.json")
    environment_repair = load_json(reports_dir / "runpod_environment_repair_guide.json")
    custom_nodes = load_json(reports_dir / "runpod_custom_nodes_bundle.json")
    pods = load_json(reports_dir / "runpod_pods.json")
    upload_pack = load_json(reports_dir / "runpod_upload_pack.json")
    start_preflight = load_json(reports_dir / "runpod_start_preflight.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    receiver_import_summary = receiver.get("pipeline", {}).get("import_summary", {})
    if receiver_import_summary.get("required_assets"):
        runpod = {"import_summary": receiver_import_summary}
    upload_pack_zip = str(upload_pack.get("output_zip", ""))
    receiver_status = str(receiver.get("status", "unknown"))
    receiver_waiting_for_source = bool(receiver) and receiver_status == "no_source"
    receiver_required_assets = receiver_import_summary.get("required_assets", [])
    receiver_assets_ready = bool(receiver_required_assets) and all(
        isinstance(item, dict)
        and str(item.get("status", "")) == "ready"
        and str(item.get("quality_status", "")) == "pass"
        for item in receiver_required_assets
    )
    required_blockers = import_blockers(runpod, runpod_import)
    runpod_stage_done = receiver_assets_ready and not required_blockers

    actions = []
    running_comfyui_urls = list(pods.get("running_comfyui_urls", []))
    pod_id = selected_pod_id(pods)
    if (required_blockers or not receiver_assets_ready) and not running_comfyui_urls:
        pod_rows = pods.get("pods", [])
        exited_pod = next((item for item in pod_rows if str(item.get("desired_status", "")).upper() == "EXITED"), {})
        why = "No running RunPod ComfyUI proxy URL was found."
        if exited_pod:
            why = f"Existing RunPod Pod `{exited_pod.get('id', '')}` is {exited_pod.get('desired_status', '')}."
        actions.append(
            {
                "priority": "P0",
                "title": "Confirm RunPod start preflight before cost approval",
                "why": "RunPod start may incur cost, so verify token, selected Pod, upload pack, clean v03 workflows, and post-download preflight handoff before starting.",
                "command": "python tools\\runpod_start_preflight.py",
                "evidence": "reports/runpod_start_preflight.md",
            }
        )
        actions.append(
            {
                "priority": "P0",
                "title": "Start/discover active RunPod ComfyUI Pod",
                "why": why + (" Start preflight is ready for cost approval." if bool(start_preflight.get("ready_for_cost_approval", False)) else " Start preflight still needs review."),
                "command": f"python tools\\runpod_goal_orchestrator.py --pod-id {pod_id or '<pod_id>'} --apply-start --confirm-cost --wait-attempts 12 --wait-interval 10 --strict-object-info",
                "evidence": "reports/runpod_pods.md + reports/runpod_pod_start.md + reports/runpod_comfyui_wait.md",
            }
        )
    environment_missing = list(environment.get("blocking_missing_node_types", []))
    if (required_blockers or not receiver_assets_ready) and environment_missing:
        local_candidate_count = int(environment_repair.get("local_candidate_count", 0) or 0)
        no_local_candidate_count = int(environment_repair.get("no_local_candidate_count", 0) or 0)
        custom_nodes_zip = str(custom_nodes.get("zip", ""))
        if bool(custom_nodes.get("passed", False)) and custom_nodes_zip:
            actions.append(
                {
                    "priority": "P0",
                    "title": "Install RunPod Deno custom nodes before workflow execution",
                    "why": f"Blocking Deno LTX nodes are missing, and a ready custom_nodes bundle exists at {custom_nodes_zip}. Install it after the Pod starts, then restart ComfyUI.",
                    "command": "Upload/extract runpod_jobs\\custom_nodes\\runpod_custom_nodes.zip into RunPod ComfyUI custom_nodes/, restart ComfyUI, then run python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict",
                    "evidence": "reports/runpod_custom_nodes_bundle.md + reports/runpod_environment_repair_guide.md",
                }
            )
        actions.append(
            {
                "priority": "P0",
                "title": "Refresh/repair RunPod Deno LTX environment",
                "why": f"Cached RunPod object_info is missing blocking workflow nodes: {', '.join(environment_missing[:5])}. Local repair candidates: {local_candidate_count}; no local candidate: {no_local_candidate_count}.",
                "command": "python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict",
                "evidence": "reports/runpod_environment_validation.md + reports/runpod_environment_repair_guide.md + reports/runpod_object_info_refresh.md",
            }
        )
    if required_blockers:
        missing_names = ", ".join(item["asset_key"] for item in required_blockers)
        blocker_reasons = "; ".join(
            "%s: %s" % (item["asset_key"], item.get("blocking_reason") or item["status"])
            for item in required_blockers[:3]
        )
        actions.append(
            {
                "priority": "P0",
                "title": "Generate required RunPod raw PNG assets",
                "why": f"Required raw PNGs are not ready: {missing_names}. {blocker_reasons}. Upload pack: {upload_pack_zip or 'runpod_jobs/upload_pack/runpod_upload_pack.zip'}.",
                "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                "evidence": "reports/runpod_operator_checklist.md + reports/runpod_upload_pack_validation.md",
            }
        )
        actions.append(
            {
                "priority": "P0",
                "title": "Receive downloaded RunPod raw outputs",
                "why": (
                    f"After RunPod v03 workflows finish, import the downloaded raw PNG output folder or zip for: {missing_names}. "
                    + ("Current receiver status is WAITING/no_source, so no downloaded raw output source has been applied yet." if receiver_waiting_for_source else "")
                ),
                "command": "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
                "evidence": "reports/runpod_asset_receiver.md + reports/runpod_to_godot_assets.md",
            }
        )

    progress = telemetry.get("target_progress", {})
    remaining_sessions = int(progress.get("remaining_sessions", manual.get("remaining_real_input_sessions", 5)) or 0)
    if remaining_sessions > 0:
        watch_command = str(manual_preflight.get("watch_command", "")).strip()
        if not watch_command:
            watch_command = 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
        if "--review-note" not in watch_command:
            watch_command = f'{watch_command} --review-note "<플레이 후 관찰>"'
        actions.append(
            {
                "priority": "P0",
                "title": "Collect scored real-input playtest sessions",
                "why": f"{remaining_sessions} real-input session(s) remain before balance targets are trustworthy. Record score/check/review notes after each run.",
                "command": watch_command,
                "evidence": "reports/playtest_cycle.md + reports/manual_playtest_watch.md + reports/manual_playtest_run.md",
            }
        )
        practice_drills = list(practice.get("drills", []))
        if practice_drills:
            primary_drill = practice_drills[0]
            failure_drill = next((item for item in practice_drills if str(item.get("source", "")) == "failure_diagnostic"), {})
            chosen = failure_drill or primary_drill
            actions.append(
                {
                    "priority": "P1",
                    "title": "Practice handfeel drill before next scored run",
                    "why": (
                        f"Next drill `{chosen.get('action', '')}` prepares the real-input session without counting as completion evidence. "
                        f"Observe: {chosen.get('observe', '')}"
                    ),
                    "command": str(
                        practice.get(
                            "next_command",
                            "python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\"",
                        )
                    ),
                    "evidence": "reports/manual_practice_plan.md",
                }
            )
    elif not bool(telemetry.get("target_check", {}).get("passed", False)):
        actions.append(
            {
                "priority": "P0",
                "title": "Tune fight balance against real-input telemetry",
                "why": "The sample exists, but target balance checks are still failing.",
                "command": "python tools\\run_verification.py --assert-targets",
                "evidence": "reports/playtest_telemetry_summary.md",
            }
        )

    review_count = int(manual_reviews.get("reviews", 0) or 0)
    review_gate = manual_reviews.get("review_gate", {})
    score_coverage = score_coverage_rows(manual_reviews)
    missing_score_coverage = [item for item in score_coverage if item["missing"] > 0]
    missing_score_keys = [item["key"] for item in missing_score_coverage]
    score_sample_ready = not missing_score_coverage
    review_notes = int(review_gate.get("notes", 0) or 0)
    note_sample_ready = bool(review_gate.get("note_sample_ready", False))
    reviewed_session_indices = sorted(
        {
            int(item)
            for item in manual_reviews.get("reviewed_session_indices", [])
            if str(item).isdigit() and int(item) > 0
        }
    )
    duplicate_session_indices = sorted(
        {
            int(item)
            for item in manual_reviews.get("duplicate_session_indices", [])
            if str(item).isdigit() and int(item) > 0
        }
    )
    real_input_sessions = int(telemetry.get("sessions", 0) or 0)
    out_of_range_session_indices = [
        item
        for item in reviewed_session_indices
        if item > real_input_sessions
    ]
    session_link_ready = (
        real_input_sessions >= 5
        and len(reviewed_session_indices) >= 5
        and not duplicate_session_indices
        and not out_of_range_session_indices
    )
    missing_check_coverage = list(manual_reviews.get("missing_check_coverage", []))
    missing_check_keys = [
        str(item.get("key", ""))
        for item in missing_check_coverage
        if isinstance(item, dict) and item.get("key")
    ]
    checklist_sample_ready = bool(manual_reviews.get("checklist_sample_ready", False))
    suggestion_has_review_debt = "review_debt" in manual_suggestion
    review_debt = int(manual_suggestion.get("review_debt", max(0, real_input_sessions - len(reviewed_session_indices))) or 0)
    remaining_linked_reviews = int(
        manual_suggestion.get("remaining_linked_reviews", max(0, 5 - len(reviewed_session_indices))) or 0
    )
    next_review_gate_action = str(manual_suggestion.get("next_gate_action", ""))
    unreviewed_session_indices = [
        int(item)
        for item in manual_suggestion.get("unreviewed_session_indices", [])
        if str(item).isdigit() and int(item) > 0
    ]
    manual_review_queue = compact_review_queue(list(manual_suggestion.get("review_queue", [])))
    queue_real_input_sessions = int(manual_suggestion.get("real_input_sessions", 0) or 0)
    manual_review_queue_fresh = queue_real_input_sessions == real_input_sessions
    review_waived = bool(manual_review_waiver.get("waived", False)) and bool(manual_review_waiver.get("requested_by_user", False))
    if not review_waived and remaining_sessions <= 0 and (
        review_debt > 0
        or review_count < 5
        or not score_sample_ready
        or not note_sample_ready
        or missing_check_keys
        or not session_link_ready
    ):
        review_why = f"{max(0, 5 - review_count)} scored review(s) remain before polish-loop evidence is complete."
        if suggestion_has_review_debt and review_debt > 0:
            next_session = unreviewed_session_indices[0] if unreviewed_session_indices else 0
            review_why = f"{review_debt} real-input session review(s) remain; record session {next_session} before another launch."
        elif review_count >= 5 and not score_sample_ready:
            review_why = "Score coverage is incomplete for: " + ", ".join(missing_score_keys)
        elif review_count >= 5 and not note_sample_ready:
            review_why = f"Review notes are incomplete: {review_notes}/5 non-empty notes recorded."
        elif review_count >= 5 and missing_check_keys:
            review_why = f"Checklist coverage is incomplete for: {', '.join(missing_check_keys[:8])}."
        elif review_count >= 5 and not session_link_ready:
            review_why = f"Review session links are incomplete: {len(reviewed_session_indices)}/5 unique real-input sessions reviewed."
        actions.append(
            {
                "priority": "P0",
                "title": "Record qualitative polish reviews",
                "why": review_why,
                "command": "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\"",
                "evidence": "reports/manual_playtest_review_summary.md + reports/manual_review_command_suggestion.md",
            }
        )
    if not review_waived and remaining_sessions <= 0 and review_count >= 5 and (
        manual_reviews.get("low_scores") or manual_reviews.get("failed_checks")
    ):
        low_score_names = ", ".join(str(item.get("key", "")) for item in manual_reviews.get("low_scores", [])[:3])
        failed_check_names = ", ".join(str(item.get("key", "")) for item in manual_reviews.get("failed_checks", [])[:3])
        actions.append(
            {
                "priority": "P0",
                "title": "Tune fight balance against real-input telemetry",
                "why": (
                    "Qualitative review gate still has polish blockers"
                    + (f"; low scores: {low_score_names}" if low_score_names else "")
                    + (f"; failed checks: {failed_check_names}" if failed_check_names else "")
                    + "."
                ),
                "command": "Fix the cited cue/tackle/pattern/readability issues, then run python tools\\run_verification.py --assert-targets",
                "evidence": "reports/manual_playtest_review_summary.md + reports/playtest_telemetry_summary.md",
            }
        )

    if not bool(completion.get("complete", False)):
        actions.append(
            {
                "priority": "P1",
                "title": "Re-run full completion gate after blockers move",
                "why": "The full objective is not yet proven complete.",
                "command": "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
                "evidence": "reports/completion_audit.md",
            }
        )

    if not actions:
        actions.append(
            {
                "priority": "P2",
                "title": "Run qualitative polish pass",
                "why": "No immediate P0 blockers were found in generated reports.",
                "command": "python tools\\run_verification.py",
                "evidence": "reports/polish_priority_plan.md",
            }
        )

    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "completion_complete": bool(completion.get("complete", False)),
        "runpod_required_blockers": required_blockers,
        "runpod_environment_blockers": environment_missing,
        "runpod_environment_repair": {
            "local_candidate_count": int(environment_repair.get("local_candidate_count", 0) or 0),
            "no_local_candidate_count": int(environment_repair.get("no_local_candidate_count", 0) or 0),
        },
        "runpod_custom_nodes_bundle_passed": bool(custom_nodes.get("passed", False)),
        "runpod_custom_nodes_bundle_zip": str(custom_nodes.get("zip", "")),
        "runpod_upload_pack_zip": upload_pack_zip,
        "runpod_upload_pack_passed": bool(upload_pack.get("passed", False)),
        "runpod_start_preflight_ready": bool(start_preflight.get("ready_for_cost_approval", False)),
        "runpod_start_preflight_selected_pod": str(start_preflight.get("selected_pod_id", "")),
        "runpod_start_preflight_command": str(start_preflight.get("next_billable_command", "")),
        "runpod_receiver_status": receiver_status,
        "runpod_receiver_waiting_for_source": receiver_waiting_for_source,
        "runpod_receiver_source": str(receiver.get("source", "")),
        "runpod_stage_done": runpod_stage_done,
        "selected_pod_id": pod_id,
        "running_comfyui_urls": running_comfyui_urls,
        "real_input_sessions": real_input_sessions,
        "real_input_remaining": remaining_sessions,
        "manual_review_count": review_count,
        "manual_score_sample_ready": score_sample_ready,
        "manual_score_coverage": score_coverage,
        "manual_missing_score_coverage": missing_score_coverage,
        "manual_missing_score_keys": missing_score_keys,
        "manual_review_notes": review_notes,
        "manual_review_note_sample_ready": note_sample_ready,
        "manual_checklist_sample_ready": checklist_sample_ready,
        "manual_missing_check_coverage": missing_check_coverage,
        "manual_reviewed_session_indices": reviewed_session_indices,
        "manual_duplicate_session_indices": duplicate_session_indices,
        "manual_out_of_range_session_indices": out_of_range_session_indices,
        "manual_session_link_ready": session_link_ready,
        "manual_review_debt": review_debt,
        "manual_review_queue_generated_at": str(manual_suggestion.get("generated_at", "")),
        "manual_review_queue_real_input_sessions": queue_real_input_sessions,
        "manual_review_queue_fresh": manual_review_queue_fresh,
        "manual_remaining_linked_reviews": remaining_linked_reviews,
        "manual_next_review_gate_action": next_review_gate_action,
        "manual_unreviewed_session_indices": unreviewed_session_indices,
        "manual_review_queue": manual_review_queue,
        "manual_review_waived": review_waived,
        "manual_review_waiver_reason": str(manual_review_waiver.get("reason", "")),
        "polish_priorities": polish.get("priorities", []),
        "practice_drills": list(practice.get("drills", [])),
        "practice_completion_evidence": bool(practice.get("completion_evidence", False)),
        "practice_source_note": str(practice.get("source_note", "")),
        "actions": actions,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Next Goal Action",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Completion complete: {'YES' if report['completion_complete'] else 'NO'}",
        f"- Real-input sessions: {report['real_input_sessions']}/5",
        f"- Real-input remaining: {report['real_input_remaining']}",
        f"- Manual scored reviews: {report.get('manual_review_count', 0)}/5",
        f"- Manual score coverage: {'READY' if report.get('manual_score_sample_ready') else 'INCOMPLETE'}",
        f"- Manual review notes: {report.get('manual_review_notes', 0)}/5",
        f"- Manual checklist coverage: {'READY' if report.get('manual_checklist_sample_ready') else 'INCOMPLETE'}",
        f"- Manual session links: {'READY' if report.get('manual_session_link_ready') else 'INCOMPLETE'}",
        f"- Manual review debt: {report.get('manual_review_debt', 0)}",
        f"- Manual review queue generated: {report.get('manual_review_queue_generated_at', '') or 'unknown'}",
        f"- Manual review queue sessions: {report.get('manual_review_queue_real_input_sessions', 0)}",
        f"- Manual review queue freshness: {'FRESH' if report.get('manual_review_queue_fresh') else 'STALE'}",
        f"- Manual linked reviews remaining: {report.get('manual_remaining_linked_reviews', 5)}",
        f"- Next review gate action: {report.get('manual_next_review_gate_action', '') or 'n/a'}",
        f"- RunPod stage: {'DONE' if report.get('runpod_stage_done') else 'NEEDS ACTION'}",
        f"- Practice plan completion evidence: {'YES' if report.get('practice_completion_evidence') else 'NO'}",
        "",
        "## Actions",
        "",
    ]
    for index, item in enumerate(report["actions"], start=1):
        lines.append(f"{index}. {item['priority']} {item['title']}")
        lines.append(f"   - why: {item['why']}")
        lines.append(f"   - command: `{item['command']}`")
        lines.append(f"   - evidence: `{item['evidence']}`")
    if not report.get("runpod_stage_done"):
        lines.extend(["", "## RunPod Workstream", ""])
        lines.append(f"- Required blockers: {len(report['runpod_required_blockers'])}")
        lines.append(f"- Environment blockers: {len(report.get('runpod_environment_blockers', []))}")
        lines.append(f"- RunPod custom nodes bundle: {'PASS' if report.get('runpod_custom_nodes_bundle_passed') else 'REVIEW'}")
        lines.append(f"- RunPod custom nodes zip: `{report.get('runpod_custom_nodes_bundle_zip', '')}`")
        lines.append(f"- RunPod upload pack: {'PASS' if report.get('runpod_upload_pack_passed') else 'REVIEW'}")
        lines.append(f"- RunPod upload pack zip: `{report.get('runpod_upload_pack_zip', '')}`")
        lines.append(f"- RunPod start preflight: {'READY' if report.get('runpod_start_preflight_ready') else 'REVIEW'}")
        lines.append(
            f"- RunPod receiver: {'WAITING' if report.get('runpod_receiver_waiting_for_source') else str(report.get('runpod_receiver_status', 'unknown')).upper()}"
        )
        lines.append(f"- Selected RunPod Pod: `{report.get('selected_pod_id', '')}`")
        lines.append(f"- Running ComfyUI URLs: {len(report.get('running_comfyui_urls', []))}")
    if report["runpod_required_blockers"]:
        lines.extend(["", "## Required RunPod Assets", ""])
        for item in report["runpod_required_blockers"]:
            reason = item.get("blocking_reason") or item["status"]
            lines.append(f"- {item['asset_key']}: {reason} ({item['matched']}/{item['min_frames']})")
            if item.get("next_action"):
                lines.append(f"  - next: {item['next_action']}")
    if report.get("runpod_environment_blockers"):
        lines.extend(["", "## RunPod Environment Blockers", ""])
        for node_type in report["runpod_environment_blockers"]:
            lines.append(f"- `{node_type}`")
    if report.get("manual_missing_check_coverage"):
        lines.extend(["", "## Manual Checklist Coverage Gaps", ""])
        for item in report["manual_missing_check_coverage"]:
            lines.append(f"- {item.get('key', '')}: {item.get('total', 0)}/5, missing {item.get('missing', 0)}")
    if report.get("manual_missing_score_keys"):
        lines.extend(["", "## Manual Score Coverage Gaps", ""])
        coverage_by_key = {
            item.get("key"): item
            for item in report.get("manual_missing_score_coverage", [])
        }
        for key in report["manual_missing_score_keys"]:
            item = coverage_by_key.get(key, {})
            if item:
                lines.append(f"- {key}: {item.get('total', 0)}/{item.get('required', 5)}, missing {item.get('missing', 0)}")
            else:
                lines.append(f"- {key}")
    if report.get("practice_drills"):
        lines.extend(["", "## Manual Practice Drills", ""])
        if report.get("practice_source_note"):
            lines.append(f"- source note: {report.get('practice_source_note')}")
        lines.append("| action | source | drill | observe | check | evidence |")
        lines.append("|---|---|---|---|---|---:|")
        for item in report.get("practice_drills", [])[:5]:
            lines.append(
                f"| {item.get('action', '')} | {item.get('source', '')} | {item.get('drill', '')} | "
                f"{item.get('observe', '')} | {item.get('check', '')} | {item.get('evidence_count', 0)} |"
            )
    if not report.get("manual_session_link_ready"):
        lines.extend(["", "## Manual Session Link Gaps", ""])
        reviewed = report.get("manual_reviewed_session_indices", [])
        duplicates = report.get("manual_duplicate_session_indices", [])
        out_of_range = report.get("manual_out_of_range_session_indices", [])
        lines.append(f"- reviewed unique real-input sessions: {len(reviewed)}/5")
        lines.append(f"- reviewed indices: {', '.join(str(item) for item in reviewed) if reviewed else 'none'}")
        unreviewed = report.get("manual_unreviewed_session_indices", [])
        lines.append(f"- unreviewed indices: {', '.join(str(item) for item in unreviewed) if unreviewed else 'none'}")
        lines.append(f"- duplicate indices: {', '.join(str(item) for item in duplicates) if duplicates else 'none'}")
        lines.append(f"- out-of-range indices: {', '.join(str(item) for item in out_of_range) if out_of_range else 'none'}")
    if report.get("manual_review_queue"):
        lines.extend(["", "## Manual Review Queue", ""])
        for item in report.get("manual_review_queue", []):
            result = str(item.get("result", ""))
            fail_reason = str(item.get("fail_reason", ""))
            if fail_reason:
                result = f"{result}:{fail_reason}"
            lines.append(f"### Session {item.get('session_index', '')} · {item.get('fish_id', '')} · {result}")
            lines.append("")
            lines.append(f"- pattern: {item.get('fish_pattern', '')}")
            lines.append(f"- hook: {item.get('hookset_quality', '') or '-'}")
            lines.append("```powershell")
            lines.append(str(item.get("command", "")))
            lines.append("```")
            lines.append("")
    if report.get("polish_priorities"):
        lines.extend(["", "## Top Polish Priorities", ""])
        for item in report["polish_priorities"][:5]:
            lines.append(f"- {item.get('severity', 'P?')} {item.get('title', 'Untitled')}: {item.get('action', '')}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Summarize the next concrete actions for the active goal.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_actions(Path(args.reports))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"next_goal_action_json={json_path}")
    print(f"next_goal_action_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
