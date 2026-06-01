#!/usr/bin/env python
"""Explain what remains before the full fishing-game goal can be marked complete."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def packet_command_is_safe(command: str) -> bool:
    if "watch_manual_playtest.py" in command:
        return "--launch" in command
    if "playtest_cycle.py" in command:
        return "--watch" in command
    if "run_manual_playtest.py" not in command:
        return False
    if "--no-launch" in command:
        return "--score" in command and "--review-note" in command
    return "--require-review-before-launch" in command and "--assert-new" in command


def base_verification_passed(summary: dict) -> bool:
    if not summary:
        return False
    if bool(summary.get("passed", False)):
        return True
    ignored_goal_gate_steps = {
        "completion_audit",
        "manual_playtest_preflight",
        "goal_handoff_validation",
    }
    steps = summary.get("steps", [])
    if not isinstance(steps, list) or not steps:
        return False
    required_steps = [item for item in steps if isinstance(item, dict) and bool(item.get("required", False))]
    if not required_steps:
        return False
    return all(
        bool(item.get("passed", False)) or str(item.get("name", "")) in ignored_goal_gate_steps
        for item in required_steps
    )


def audit_completion(reports_dir: Path) -> dict:
    verification = load_json(reports_dir / "verification_summary.json")
    assets = load_json(reports_dir / "godot_asset_audit.json").get("assets", [])
    asset_integration = load_json(reports_dir / "godot_asset_integration.json")
    vertical_assets = load_json(reports_dir / "vertical_slice_asset_verification.json")
    sprite_quality = load_json(reports_dir / "sprite_quality_report.json")
    telemetry = load_json(reports_dir / "playtest_telemetry_summary.json")
    runpod_handoff = load_json(reports_dir / "runpod_to_godot_assets.json")
    runpod_receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    next_goal_action = load_json(reports_dir / "next_goal_action.json")
    operator_checklist = load_json(reports_dir / "runpod_operator_checklist.json")
    manual_reviews = load_json(reports_dir / "manual_playtest_review_summary.json")
    manual_review_waiver = load_json(reports_dir / "manual_review_waiver.json")
    playtest_packet = load_json(reports_dir / "next_manual_playtest_packet.json")
    goal_state_card = load_json(reports_dir / "goal_state_card.json")
    approval_packet = load_json(reports_dir / "runpod_start_approval_packet.json")
    review_gate = manual_reviews.get("review_gate", {})

    checks = []

    def add(name: str, passed: bool, evidence: str, next_action: str = "") -> None:
        checks.append({"name": name, "passed": passed, "evidence": evidence, "next_action": next_action})

    add(
        "base_verification_gate",
        base_verification_passed(verification),
        "reports/verification_summary.json",
        "Run python tools/run_verification.py and fix failing steps.",
    )
    packet_checklist = playtest_packet.get("checklist", [])
    packet_contexts = playtest_packet.get("contexts", [])
    if not isinstance(packet_checklist, list):
        packet_checklist = []
    if not isinstance(packet_contexts, list):
        packet_contexts = []
    packet_command = str(playtest_packet.get("next_command", ""))
    packet_watch_command = str(playtest_packet.get("watch_command", ""))
    packet_ready = (
        bool(playtest_packet)
        and bool(playtest_packet.get("next_command_safe", False))
        and (packet_command_is_safe(packet_command) or packet_command_is_safe(packet_watch_command))
        and len(packet_checklist) >= 8
        and len(packet_contexts) >= 3
    )
    add(
        "manual_playtest_packet_ready",
        packet_ready,
        "reports/next_manual_playtest_packet.json",
        "Run python tools/build_next_playtest_packet.py and confirm the safe next command, 8 review checks, and screen responsibilities."
        if not packet_ready
        else "",
    )
    add(
        "godot_asset_integration_gate",
        bool(asset_integration.get("passed", False)),
        "reports/godot_asset_integration.json",
        "Run python tools/verify_godot_asset_integration.py --strict and fix ASSET_MANIFEST/AssetDB/Main.gd wiring drift."
        if not bool(asset_integration.get("passed", False))
        else "",
    )

    placeholder_assets = [item["asset_key"] for item in assets if item.get("source_type") == "placeholder"]
    missing_assets = [item["asset_key"] for item in assets if str(item.get("status", "")).startswith("missing")]
    receiver_summary = runpod_receiver.get("pipeline", {}).get("import_summary", {})
    receiver_required_assets = receiver_summary.get("required_assets", [])
    handoff_required_assets = runpod_handoff.get("import_summary", {}).get("required_assets", [])
    runpod_required_assets = receiver_required_assets or handoff_required_assets
    runpod_frame_blockers = [
        item
        for item in runpod_required_assets
        if str(item.get("status", "unknown")) != "ready"
    ]
    receiver_status = str(runpod_receiver.get("status", "unknown"))
    receiver_has_report = bool(runpod_receiver)
    receiver_waiting_for_source = receiver_has_report and receiver_status == "no_source"
    receiver_source = str(runpod_receiver.get("source", ""))
    receiver_ready = (
        (not receiver_has_report)
        or (
            not receiver_waiting_for_source
            and bool(runpod_receiver.get("passed", False) or runpod_receiver.get("pipeline", {}).get("passed", False))
            and not runpod_frame_blockers
        )
    )
    receiver_evidence = "reports/runpod_asset_receiver.json"
    if receiver_has_report:
        receiver_evidence = f"{receiver_evidence} ({receiver_status}{', source=' + receiver_source if receiver_source else ''})"
    add(
        "runpod_assets_replaced",
        not placeholder_assets and not missing_assets and bool(assets) and bool(vertical_assets.get("passed", False)),
        "reports/godot_asset_audit.json + reports/vertical_slice_asset_verification.json + reports/runpod_asset_receiver.json",
        "Generate remaining RunPod raw frames and run python tools/receive_runpod_assets.py --source <download> --apply --strict."
        if placeholder_assets or missing_assets or runpod_frame_blockers or not bool(vertical_assets.get("passed", False))
        else "",
    )
    add(
        "runpod_raw_output_source",
        receiver_ready,
        receiver_evidence,
        "Download RunPod raw PNG output zip/folder and run python tools/receive_runpod_assets.py --source <download> --apply --strict."
        if receiver_waiting_for_source
        else "",
    )

    quality_review_assets = [item["asset_key"] for item in sprite_quality.get("assets", []) if not item.get("passed", False)]
    add(
        "sprite_quality_gate",
        bool(sprite_quality.get("passed", False)),
        "reports/sprite_quality_report.json",
        "Review reports/sprite_quality_report.md; replace static, transparent, mismatched, or placeholder sheets."
        if quality_review_assets or not bool(sprite_quality.get("passed", False))
        else "",
    )

    target_check = telemetry.get("target_check", {})
    add(
        "manual_balance_targets",
        bool(target_check.get("passed", False)),
        "reports/playtest_telemetry_summary.json",
        "Collect at least 5 real-input sessions and tune until python tools/run_verification.py --assert-targets passes.",
    )

    sessions = int(telemetry.get("sessions", 0))
    source_filter = str(telemetry.get("source_filter", "real_input"))
    add(
        "manual_playtest_sample",
        source_filter == "real_input" and sessions >= 5 and bool(target_check.get("passed", False)),
        f"{sessions} {source_filter} telemetry sessions in reports/playtest_telemetry_summary.json",
        "Run real input playtests; smoke sessions are excluded from final feel validation.",
    )

    review_count = int(manual_reviews.get("reviews", 0) or 0)
    provisional_visual_score_count = int(manual_reviews.get("provisional_visual_score_count", 0) or 0)
    provisional_visual_average = manual_reviews.get("provisional_visual_average")
    note_sample_ready = bool(review_gate.get("note_sample_ready", False))
    score_counts = manual_reviews.get("score_counts", {})
    score_sample_ready = bool(score_counts) and all(int(score_counts.get(key, 0) or 0) >= 5 for key in [
        "input_responsiveness",
        "fishing_readability",
        "fight_tension",
        "reward_clarity",
        "aquarium_motivation",
        "visual_polish",
    ])
    check_counts = manual_reviews.get("check_counts", {})
    required_check_keys = [
        "cast",
        "hud",
        "tackle",
        "cue",
        "pattern",
        "result",
        "aquarium",
        "reward",
    ]
    checklist_sample_ready = bool(check_counts) and all(
        sum(int(check_counts.get(key, {}).get(value, 0) or 0) for value in ["pass", "fail", "na"]) >= 5
        for key in required_check_keys
    )
    low_scores = list(manual_reviews.get("low_scores", []))
    failed_checks = list(manual_reviews.get("failed_checks", []))
    reviewed_session_indices = [
        int(item)
        for item in manual_reviews.get("reviewed_session_indices", [])
        if str(item).isdigit() and int(item) > 0
    ]
    duplicate_session_indices = [
        int(item)
        for item in manual_reviews.get("duplicate_session_indices", [])
        if str(item).isdigit() and int(item) > 0
    ]
    out_of_range_review_session_indices = [
        item
        for item in reviewed_session_indices
        if item > sessions
    ]
    review_session_links_ready = (
        sessions >= 5
        and len(set(reviewed_session_indices)) >= 5
        and not duplicate_session_indices
        and not out_of_range_review_session_indices
    )
    qualitative_waived = bool(manual_review_waiver.get("waived", False)) and bool(manual_review_waiver.get("requested_by_user", False))
    qualitative_ready_without_waiver = (
        review_count >= 5
        and score_sample_ready
        and note_sample_ready
        and checklist_sample_ready
        and review_session_links_ready
        and not low_scores
        and not failed_checks
    )
    qualitative_ready = qualitative_ready_without_waiver or qualitative_waived
    add(
        "qualitative_polish_review",
        qualitative_ready,
        "reports/manual_review_waiver.json" if qualitative_waived else "reports/manual_playtest_review_summary.json",
        "Record at least 5 scored real-input reviews with notes linked to unique real-input session indices, then fix low-score or failed checklist items."
        if not qualitative_ready
        else "",
    )

    strict_ready = all(item["passed"] for item in checks)
    blockers = [item for item in checks if not item["passed"]]
    audited_by_key = {
        str(item.get("asset_key", "")): item
        for item in vertical_assets.get("audited_assets", [])
        if str(item.get("asset_key", ""))
    }
    required_asset_keys = [
        str(item)
        for item in vertical_assets.get("required_assets", [])
        if str(item)
    ]
    playable_asset_missing = []
    for key in required_asset_keys:
        item = audited_by_key.get(key, {})
        if not item.get("metadata_exists") or not item.get("png_exists") or int(item.get("frames", 0) or 0) <= 0:
            playable_asset_missing.append(key)
    playable_assets_ready = bool(required_asset_keys) and not playable_asset_missing
    evidence_matrix = [
        {
            "phase": "1차 vertical slice",
            "requirement": "Godot asset manifest, AssetDB, Main.gd 표시 경로가 같은 필수 asset key를 공유한다",
            "passed": bool(asset_integration.get("passed", False)),
            "evidence": "reports/godot_asset_integration.json",
            "missing": ", ".join(str(item.get("name", "")) for item in asset_integration.get("failed_checks", [])) if not bool(asset_integration.get("passed", False)) else "",
        },
        {
            "phase": "1차 vertical slice",
            "requirement": "RunPod 에셋 생산 결과가 placeholder를 대체한다",
            "passed": not placeholder_assets and not missing_assets and not runpod_frame_blockers,
            "evidence": "reports/runpod_asset_receiver.json + reports/godot_asset_audit.json",
            "missing": ", ".join(placeholder_assets or missing_assets or [item.get("asset_key", "") for item in runpod_frame_blockers]) if (placeholder_assets or missing_assets or runpod_frame_blockers) else "",
        },
        {
            "phase": "1차 vertical slice",
            "requirement": "RunPod raw PNG output source가 로컬 receiver에 연결된다",
            "passed": receiver_ready,
            "evidence": receiver_evidence,
            "missing": "downloaded RunPod raw PNG source" if receiver_waiting_for_source else "",
        },
        {
            "phase": "1차 vertical slice",
            "requirement": "Godot가 플레이 가능한 필수 sprite 또는 placeholder fallback을 로드한다",
            "passed": playable_assets_ready,
            "evidence": "reports/vertical_slice_asset_verification.json",
            "missing": ", ".join(playable_asset_missing) if playable_asset_missing else ("" if playable_assets_ready else "required asset audit missing"),
        },
        {
            "phase": "1차 vertical slice",
            "requirement": "낚시 1회와 수족관 전시 smoke loop가 실행된다",
            "passed": base_verification_passed(verification),
            "evidence": "reports/verification_summary.json",
            "missing": "" if base_verification_passed(verification) else "verification suite not passed",
        },
        {
            "phase": "1차 vertical slice",
            "requirement": "최종 sprite 품질이 placeholder/static/metadata blocker 없이 통과한다",
            "passed": bool(sprite_quality.get("passed", False)),
            "evidence": "reports/sprite_quality_report.json",
            "missing": ", ".join(quality_review_assets),
        },
        {
            "phase": "2차 polish loop",
            "requirement": "실제 입력 세션 5회 이상이 수집된다",
            "passed": source_filter == "real_input" and sessions >= 5,
            "evidence": "reports/playtest_telemetry_summary.json",
            "missing": f"{max(0, 5 - sessions)} more real-input sessions",
        },
        {
            "phase": "2차 polish loop",
            "requirement": "실제 입력 밸런스 목표가 통과한다",
            "passed": bool(target_check.get("passed", False)),
            "evidence": "reports/playtest_telemetry_summary.json target_check",
            "missing": "" if bool(target_check.get("passed", False)) else "target_check not passed",
        },
        {
            "phase": "2차 polish loop",
            "requirement": "정성 리뷰 5개가 서로 다른 real-input 세션에 연결된다",
            "passed": review_session_links_ready,
            "evidence": "reports/manual_playtest_review_summary.json",
            "missing": f"{max(0, 5 - len(set(reviewed_session_indices)))} more linked review(s)",
        },
        {
            "phase": "2차 polish loop",
            "requirement": "점수/노트/체크리스트 리뷰 샘플이 충분하고 낮은 점수나 fail 체크가 없다",
            "passed": qualitative_ready,
            "evidence": "reports/manual_review_waiver.json" if qualitative_waived else "reports/manual_playtest_review_summary.json review_gate",
            "missing": "" if qualitative_ready else "review gate not ready",
        },
    ]
    selected_pod_id = str(
        next_goal_action.get("selected_pod_id")
        or operator_checklist.get("selected_pod_id")
        or "<pod_id>"
    )
    running_comfyui_urls = list(next_goal_action.get("running_comfyui_urls", []) or [])
    runpod_environment_blockers = list(next_goal_action.get("runpod_environment_blockers", []) or [])
    if not runpod_environment_blockers:
        runpod_environment_blockers = list(operator_checklist.get("environment_blocking_missing", []) or [])
    operator_phase = str(operator_checklist.get("operator_phase", {}).get("phase", ""))
    needs_runpod_assets = bool(placeholder_assets or missing_assets or runpod_frame_blockers)
    needs_runpod_environment = needs_runpod_assets and (
        not running_comfyui_urls
        or bool(runpod_environment_blockers)
        or operator_phase in {"start_runpod_environment", "repair_runpod_environment"}
    )

    next_completion_sequence = []
    if needs_runpod_environment:
        next_completion_sequence.append(
            {
                "step": "Start and repair RunPod environment",
                "command": (
                    "python tools\\runpod_goal_orchestrator.py "
                    f"--pod-id {selected_pod_id} --apply-start --confirm-cost "
                    "--wait-attempts 12 --wait-interval 10 --strict-object-info"
                ),
                "done_when": "A running ComfyUI URL exists and the Deno LTX blocking node list is empty.",
                "approval": "Requires explicit user approval because --apply-start --confirm-cost may start a billable RunPod Pod.",
            }
        )
    if needs_runpod_environment or placeholder_assets or missing_assets or runpod_frame_blockers:
        if needs_runpod_environment or placeholder_assets or missing_assets or runpod_frame_blockers:
            next_completion_sequence.append(
                {
                    "step": "Run required v03 workflows on RunPod",
                    "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                    "done_when": "bobber_basic_bite, aquarium_plant_idle, and char_player_cast raw PNG outputs are downloaded with required frames.",
                    "note": "Use raw PNG frames from outputs/ltx/raw/*/frame*.png; MP4 preview files are not sprite-production inputs.",
                }
            )
    if placeholder_assets or missing_assets or runpod_frame_blockers:
        next_completion_sequence.append(
            {
                "step": "Replace required RunPod assets",
                "command": "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
                "done_when": "bobber_basic_bite, aquarium_plant_idle, and char_player_cast are non-placeholder assets with enough raw frames.",
            }
        )
    if not bool(sprite_quality.get("passed", False)):
        next_completion_sequence.append(
            {
                "step": "Pass sprite quality gate",
                "command": "python tools\\inspect_sprite_quality.py --strict",
                "done_when": "No required sprite is placeholder, static, missing metadata, or missing raw-frame evidence.",
            }
        )
    if source_filter != "real_input" or sessions < 5 or not bool(target_check.get("passed", False)):
        playtest_command = packet_watch_command if packet_command_is_safe(packet_watch_command) else packet_command
        if not playtest_command:
            playtest_command = 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
        if "playtest_cycle.py" in playtest_command and "--watch" in playtest_command and "--review-note" not in playtest_command:
            playtest_command = f'{playtest_command} --review-note "<플레이 후 관찰>"'
        next_completion_sequence.append(
            {
                "step": "Collect and tune real-input playtests",
                "command": playtest_command
                if "--review-note" in playtest_command
                else f"{playtest_command} && python tools\\record_suggested_review.py --note \"<플레이 후 관찰>\"",
                "done_when": "At least 5 real-input sessions are recorded and telemetry target_check passes.",
            }
        )
    if not qualitative_ready:
        next_completion_sequence.append(
            {
                "step": "Record linked qualitative reviews",
                "command": "python tools\\record_suggested_review.py --note \"<플레이 후 관찰>\"",
                "done_when": "At least 5 scored reviews with notes are linked to unique real-input sessions with no low-score or failed checklist blockers.",
            }
        )
    next_completion_sequence.append(
        {
            "step": "Run strict completion gate",
            "command": "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
            "done_when": "The strict verification command exits successfully and reports completion.",
        }
    )
    immediate_handoff = goal_state_card.get("immediate_handoff", {})
    runpod_handoff = immediate_handoff.get("runpod", {}) if isinstance(immediate_handoff, dict) else {}
    playtest_handoff = immediate_handoff.get("playtest", {}) if isinstance(immediate_handoff, dict) else {}
    runpod_stage_done = receiver_ready and not runpod_frame_blockers and not placeholder_assets and not missing_assets
    handoff_snapshot = {
        "runpod": {
            "stage_done": runpod_stage_done,
            "approval_ready": False if runpod_stage_done else bool(
                runpod_handoff.get("approval_ready", False)
                or approval_packet.get("ready_for_user_approval", False)
            ),
            "did_start_runpod": bool(approval_packet.get("did_start_runpod", False)),
            "billable_command": "" if runpod_stage_done else str(
                runpod_handoff.get("billable_command")
                or approval_packet.get("billable_command")
                or ""
            ),
            "download_rules_match": bool(
                runpod_handoff.get("download_rules_match", False)
                or approval_packet.get("download_rules_match_required_assets", False)
            ),
            "download_rules_are_raw_frames": bool(
                runpod_handoff.get("download_rules_are_raw_frames", False)
                or approval_packet.get("download_rules_have_frame_outputs", False)
            ),
            "download_rules": list(
                runpod_handoff.get("download_rules")
                or approval_packet.get("required_download_rules")
                or []
            ),
            "download_checks": list(
                runpod_handoff.get("download_checks")
                or approval_packet.get("download_acceptance_checks")
                or []
            ),
            "receiver_next": "" if runpod_stage_done else str(runpod_handoff.get("receiver_next") or runpod_receiver.get("next_action", "")),
            "approval_note": "RunPod is complete for this slice; no start approval is needed unless regenerating assets." if runpod_stage_done else str(
                approval_packet.get("approval_required")
                or "Explicit user approval is required before running a billable RunPod start command."
            ),
        },
        "playtest": {
            "record": str(packet_watch_command or playtest_handoff.get("record") or packet_command),
            "after_session": str(
                "python tools\\record_suggested_review.py --note \"<플레이 후 관찰>\""
                if packet_watch_command
                else playtest_handoff.get("after_session") or "python tools\\suggest_manual_review_command.py"
            ),
            "review_action": str(playtest_handoff.get("review_action") or "Record a linked score/check/note review after the session."),
            "score_seed": playtest_handoff.get("score_seed", {}),
            "check_seed": playtest_handoff.get("check_seed", {}),
            "asset_visual_note": str(playtest_handoff.get("asset_visual_note", "")),
        },
    }
    return {
        "complete": strict_ready,
        "checks": checks,
        "blockers": blockers,
        "evidence_matrix": evidence_matrix,
        "next_completion_sequence": next_completion_sequence,
        "placeholder_assets": placeholder_assets,
        "missing_assets": missing_assets,
        "runpod_required_assets": runpod_required_assets,
        "runpod_frame_blockers": runpod_frame_blockers,
        "runpod_receiver": {
            "status": receiver_status,
            "waiting_for_source": receiver_waiting_for_source,
            "source": receiver_source,
            "next_action": str(runpod_receiver.get("next_action", "")),
        },
        "quality_review_assets": quality_review_assets,
        "manual_review_count": review_count,
        "manual_review_provisional_visual_score_count": provisional_visual_score_count,
        "manual_review_provisional_visual_average": provisional_visual_average,
        "manual_review_low_scores": low_scores,
        "manual_review_failed_checks": failed_checks,
        "manual_review_waiver": manual_review_waiver,
        "manual_review_waived": qualitative_waived,
        "manual_review_check_counts": check_counts,
        "manual_review_checklist_sample_ready": checklist_sample_ready,
        "manual_review_note_sample_ready": note_sample_ready,
        "manual_reviewed_session_indices": sorted(set(reviewed_session_indices)),
        "manual_review_duplicate_session_indices": sorted(set(duplicate_session_indices)),
        "manual_review_out_of_range_session_indices": out_of_range_review_session_indices,
        "manual_review_session_links_ready": review_session_links_ready,
        "manual_review_gate": review_gate,
        "manual_playtest_packet": {
            "status": str(playtest_packet.get("status", "")),
            "safe_to_launch": bool(playtest_packet.get("safe_to_launch", False)),
            "next_command_safe": bool(playtest_packet.get("next_command_safe", False)),
            "next_command": packet_command,
            "watch_command": packet_watch_command,
            "checklist_items": len(packet_checklist),
            "contexts": len(packet_contexts),
            "asset_visuals_pending": bool(playtest_packet.get("asset_visuals_pending", False)),
        },
        "handoff_snapshot": handoff_snapshot,
    }


def write_reports(audit: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Completion Audit",
        "",
        f"- Complete: {'YES' if audit['complete'] else 'NO'}",
        "",
        "| Check | Result | Evidence | Next Action |",
        "|---|---|---|---|",
    ]
    for item in audit["checks"]:
        lines.append(
            f"| {item['name']} | {'PASS' if item['passed'] else 'BLOCKED'} | {item['evidence']} | {item.get('next_action', '') or '-'} |"
        )
    if audit.get("evidence_matrix"):
        lines.extend(["", "## Goal Evidence Matrix", "", "| phase | requirement | result | evidence | missing |", "|---|---|---|---|---|"])
        for item in audit["evidence_matrix"]:
            lines.append(
                f"| {item.get('phase', '')} | {item.get('requirement', '')} | "
                f"{'PASS' if item.get('passed') else 'MISSING'} | {item.get('evidence', '')} | {item.get('missing', '') or '-'} |"
            )
    if audit["placeholder_assets"]:
        lines.extend(["", "## Placeholder Assets", ""])
        for key in audit["placeholder_assets"]:
            lines.append(f"- {key}")
    if audit.get("runpod_frame_blockers"):
        lines.extend(["", "## Required RunPod Frame Status", "", "| asset | status | matched/min |", "|---|---|---:|"])
        for item in audit["runpod_frame_blockers"]:
            lines.append(
                f"| {item.get('asset_key', '')} | {item.get('status', 'unknown')} | "
                f"{int(item.get('matched', 0) or 0)}/{int(item.get('min_frames', 1) or 1)} |"
            )
    receiver = audit.get("runpod_receiver", {})
    if receiver and receiver.get("waiting_for_source"):
        lines.extend(["", "## RunPod Receiver", ""])
        lines.append("- status: WAITING")
        lines.append(f"- raw source: {receiver.get('source') or 'none'}")
        if receiver.get("next_action"):
            lines.append(f"- next: {receiver.get('next_action')}")
    if audit.get("quality_review_assets"):
        lines.extend(["", "## Quality Review Assets", ""])
        for key in audit["quality_review_assets"]:
            lines.append(f"- {key}")
    if audit.get("manual_review_low_scores") or audit.get("manual_review_failed_checks"):
        lines.extend(["", "## Manual Review Polish Blockers", ""])
        if audit.get("manual_review_low_scores"):
            lines.append("### Low Scores")
            for item in audit["manual_review_low_scores"]:
                lines.append(f"- {item.get('key', '')}: {item.get('average', '')}/5")
        if audit.get("manual_review_failed_checks"):
            lines.append("### Failed Checks")
            for item in audit["manual_review_failed_checks"]:
                lines.append(f"- {item.get('key', '')}: fail {item.get('fail', 0)}")
    if audit.get("manual_review_provisional_visual_score_count", 0):
        lines.extend(["", "## Provisional Visual Reviews", ""])
        lines.append(
            f"- excluded from final visual_polish coverage: {audit.get('manual_review_provisional_visual_score_count', 0)}"
        )
        if audit.get("manual_review_provisional_visual_average") is not None:
            lines.append(f"- fallback visual average: {float(audit.get('manual_review_provisional_visual_average')):.2f}/5")
        lines.append("- reason: placeholder/fallback visual sessions cannot satisfy final RunPod sprite polish evidence.")
    if audit.get("manual_review_check_counts") and not audit.get("manual_review_checklist_sample_ready", False):
        lines.extend(["", "## Manual Review Checklist Coverage", ""])
        for key, counts in audit["manual_review_check_counts"].items():
            total = sum(int(counts.get(value, 0) or 0) for value in ["pass", "fail", "na"])
            lines.append(f"- {key}: {total}/5")
    if not audit.get("manual_review_session_links_ready", False):
        lines.extend(["", "## Manual Review Session Links", ""])
        reviewed = audit.get("manual_reviewed_session_indices", [])
        duplicates = audit.get("manual_review_duplicate_session_indices", [])
        out_of_range = audit.get("manual_review_out_of_range_session_indices", [])
        lines.append(f"- reviewed unique real-input sessions: {len(reviewed)}/5")
        lines.append(f"- reviewed indices: {', '.join(str(item) for item in reviewed) if reviewed else 'none'}")
        lines.append(f"- duplicate indices: {', '.join(str(item) for item in duplicates) if duplicates else 'none'}")
        lines.append(f"- out-of-range indices: {', '.join(str(item) for item in out_of_range) if out_of_range else 'none'}")
    gate = audit.get("manual_review_gate", {})
    if gate:
        lines.extend(["", "## Manual Review Gate", ""])
        lines.append(f"- ready: {'YES' if gate.get('ready') else 'NO'}")
        lines.append(f"- reviews: {gate.get('reviews', 0)}/{gate.get('reviews_required', 5)}")
        lines.append(f"- scores: {'READY' if gate.get('score_sample_ready') else 'INCOMPLETE'}")
        lines.append(f"- notes: {gate.get('notes', 0)}/{gate.get('notes_required', 5)}")
        lines.append(f"- checklist: {'READY' if gate.get('checklist_sample_ready') else 'INCOMPLETE'}")
        lines.append(
            f"- linked sessions: {gate.get('unique_reviewed_sessions', 0)}/"
            f"{gate.get('unique_reviewed_sessions_required', 5)}"
        )
    packet = audit.get("manual_playtest_packet", {})
    if packet:
        lines.extend(["", "## Manual Playtest Packet", ""])
        lines.append(f"- status: {packet.get('status') or 'unknown'}")
        lines.append(f"- safe next command: {'YES' if packet.get('next_command_safe') else 'NO'}")
        lines.append(f"- next command: `{packet.get('next_command', '')}`")
        if packet.get("watch_command"):
            lines.append(f"- watch command: `{packet.get('watch_command', '')}`")
        lines.append(f"- checklist items: {packet.get('checklist_items', 0)}/8")
        lines.append(f"- screen contexts: {packet.get('contexts', 0)}/3")
        lines.append(f"- asset visuals pending: {'YES' if packet.get('asset_visuals_pending') else 'NO'}")
    handoff = audit.get("handoff_snapshot", {})
    if handoff:
        runpod = handoff.get("runpod", {})
        playtest = handoff.get("playtest", {})
        lines.extend(["", "## Immediate Handoff Snapshot", ""])
        if runpod:
            lines.append("### RunPod")
            lines.append(f"- stage: {'DONE' if runpod.get('stage_done') else 'NEEDS ACTION'}")
            if not runpod.get("stage_done"):
                lines.append(f"- approval ready: {'YES' if runpod.get('approval_ready') else 'NO'}")
                lines.append(f"- did start RunPod: {'YES' if runpod.get('did_start_runpod') else 'NO'}")
                lines.append(f"- billable command: `{runpod.get('billable_command', '')}`")
            lines.append(f"- note: {runpod.get('approval_note', '')}")
            lines.append(f"- download rules match required assets: {'YES' if runpod.get('download_rules_match') else 'NO'}")
            lines.append(f"- download rules are raw frame outputs: {'YES' if runpod.get('download_rules_are_raw_frames') else 'NO'}")
            if runpod.get("receiver_next"):
                lines.append(f"- receiver next: {runpod.get('receiver_next')}")
            rules = runpod.get("download_rules", [])
            if rules:
                lines.append("- download rules:")
                for rule in rules:
                    lines.append(
                        f"  - {rule.get('asset_key', '')}: {rule.get('expected_output', '')} "
                        f"({int(rule.get('min_frames', 0) or 0)}f, {rule.get('workflow', '')})"
                    )
            checks = runpod.get("download_checks", [])
            if checks:
                lines.append("- download checks:")
                for check in checks:
                    lines.append(f"  - {check}")
        if playtest:
            lines.append("### Playtest")
            lines.append(f"- record: `{playtest.get('record', '')}`")
            lines.append(f"- after session: `{playtest.get('after_session', '')}`")
            lines.append(f"- review action: {playtest.get('review_action', '')}")
            if playtest.get("score_seed"):
                lines.append(f"- score seed: {json.dumps(playtest.get('score_seed'), ensure_ascii=False)}")
            if playtest.get("check_seed"):
                lines.append(f"- check seed: {json.dumps(playtest.get('check_seed'), ensure_ascii=False)}")
            if playtest.get("asset_visual_note"):
                lines.append(f"- asset visual note: {playtest.get('asset_visual_note')}")
    if audit.get("next_completion_sequence"):
        lines.extend(["", "## Next Completion Sequence", ""])
        for index, item in enumerate(audit["next_completion_sequence"], start=1):
            lines.append(f"{index}. {item.get('step', '')}")
            lines.append(f"   - command: `{item.get('command', '')}`")
            lines.append(f"   - done when: {item.get('done_when', '')}")
            if item.get("approval"):
                lines.append(f"   - approval: {item.get('approval', '')}")
            if item.get("note"):
                lines.append(f"   - note: {item.get('note', '')}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit full goal completion from generated reports.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(REPORTS / "completion_audit.json"))
    args = parser.parse_args()

    audit = audit_completion(Path(args.reports))
    json_path, md_path = write_reports(audit, Path(args.output))
    print(f"completion_audit_json={json_path}")
    print(f"completion_audit_md={md_path}")
    return 0 if audit["complete"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
