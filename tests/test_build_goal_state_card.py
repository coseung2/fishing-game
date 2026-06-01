from __future__ import annotations

import json
from pathlib import Path

from tools.build_goal_state_card import build_card, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def base_reports(tmp_path: Path) -> Path:
    reports = tmp_path / "reports"
    write_json(reports / "verification_summary.json", {"passed": True})
    write_json(
        reports / "completion_audit.json",
        {
            "complete": False,
            "evidence_matrix": [
                {"phase": "1차 vertical slice", "requirement": "smoke loop", "passed": True, "evidence": "smoke", "missing": ""},
                {"phase": "1차 vertical slice", "requirement": "runpod assets", "passed": False, "evidence": "assets", "missing": "bobber"},
                {"phase": "2차 polish loop", "requirement": "real input", "passed": False, "evidence": "telemetry", "missing": "5 sessions"},
            ],
            "runpod_required_assets": [
                {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4, "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json"}
            ],
            "next_completion_sequence": [
                {"step": "Start RunPod", "command": "python tools\\runpod_goal_orchestrator.py --apply-start --confirm-cost", "approval": "Requires approval."},
                {"step": "Receive assets", "command": "python tools\\receive_runpod_assets.py --source <download> --apply --strict"},
                {"step": "Collect real-input playtests", "command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new", "done_when": "5/5 real-input sessions exist"},
            ],
        },
    )
    write_json(
        reports / "goal_dashboard.json",
        {
            "asset_progress": {"ready": 0, "total": 1},
            "playtest": {
                "real_input_sessions": 16,
                "manual_reviews": 0,
                "asset_visual_note": "fallback/input feel validation; final visual review pending",
                "after_session_review_flow": {
                    "required_action": "Play one real-input session before recording score/check review data.",
                    "suggested_scores": {"input": 3, "visual": 2},
                    "suggested_checks": {"cast": "na", "result": "na"},
                },
            },
            "playtest_card": {
                "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                "after_play_record": "python tools\\suggest_manual_review_command.py",
            },
        },
    )
    write_json(reports / "manual_playtest_preflight.json", {"ready_to_launch": True})
    write_json(
        reports / "next_manual_playtest_packet.json",
        {"next_command_safe": True, "checklist": [{"key": str(index)} for index in range(8)]},
    )
    write_json(
        reports / "runpod_start_approval_packet.json",
        {
            "ready_for_user_approval": True,
            "billable_command": "python tools\\runpod_goal_orchestrator.py --apply-start --confirm-cost",
            "download_rules_match_required_assets": True,
            "download_rules_have_frame_outputs": True,
            "required_download_rules": [
                {
                    "asset_key": "bobber_basic_bite",
                    "keywords": ["bobber_bite", "bobber"],
                    "min_frames": 4,
                    "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
                }
            ],
            "download_acceptance_checks": ["Use raw PNG frames, not MP4 previews."],
        },
    )
    write_json(reports / "runpod_asset_receiver.json", {"status": "no_source", "next_action": "Download raw PNG outputs, then run receiver."})
    write_json(
        reports / "manual_review_command_suggestion.json",
        {
            "generated_at": "2026-06-01T21:00:00",
            "suggested_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "real_input_sessions": 16,
            "review_debt": 1,
            "remaining_real_input_sessions": 5,
            "remaining_linked_reviews": 5,
            "next_gate_action": "Record the oldest unreviewed session before launching another playtest.",
            "review_queue": [
                {
                    "session_index": 15,
                    "fish_id": "붕어",
                    "result": "caught",
                    "fish_pattern": "steady",
                    "hookset_quality": "solid",
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 15 --review-note \"note\"",
                },
                {
                    "session_index": 16,
                    "fish_id": "비단잉어",
                    "result": "caught",
                    "fish_pattern": "steady",
                    "hookset_quality": "solid",
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 16 --review-note \"note\"",
                },
            ],
        },
    )
    write_json(
        reports / "polish_priority_plan.json",
        {
            "priorities": [
                {
                    "severity": "P0",
                    "title": "Record linked qualitative review coverage",
                    "why": "5 linked session review(s) missing",
                    "action": "Use tools\\suggest_manual_review_command.py after each real-input run.",
                }
            ]
        },
    )
    return reports


def test_goal_state_card_summarizes_vertical_slice_and_polish(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)

    card = build_card(reports)

    assert card["complete"] is False
    assert card["summary"]["required_assets_ready"] == "0/1"
    assert card["summary"]["real_input_sessions"] == "16/5"
    assert card["summary"]["review_debt"] == 1
    assert card["summary"]["manual_review_queue_generated_at"] == "2026-06-01T21:00:00"
    assert card["summary"]["manual_review_queue_real_input_sessions"] == 16
    assert card["summary"]["manual_review_queue_fresh"] is True
    assert [item["session_index"] for item in card["manual_review_queue"]] == [15, 16]
    assert card["manual_review_queue"][0]["fish_id"] == "붕어"
    assert card["summary"]["remaining_linked_reviews"] == 5
    assert "oldest unreviewed" in card["summary"]["next_review_gate_action"]
    assert card["summary"]["runpod_approval_ready"] is True
    assert card["immediate_handoff"]["runpod"]["download_rules_are_raw_frames"] is True
    assert card["immediate_handoff"]["playtest"]["after_session"] == "python tools\\suggest_manual_review_command.py"
    assert card["immediate_handoff"]["playtest"]["score_seed"]["visual"] == 2
    assert card["top_polish_priorities"][0]["title"] == "Record linked qualitative review coverage"
    assert len(card["phase_cards"]) == 2
    assert card["phase_cards"][0]["phase"] == "1차 vertical slice"
    assert card["phase_cards"][0]["passed"] == 1
    assert card["phase_cards"][1]["waiting"][0]["missing"] == "5 sessions"
    assert len(card["next_actions"]) == 3
    assert card["next_actions"][-1]["done_when"] == "5/5 real-input sessions exist"
    assert [item["context"] for item in card["ux_contexts"]] == ["Primary activity", "Management", "Review"]


def test_goal_state_card_keeps_base_verification_pass_for_goal_gate_failures(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    write_json(
        reports / "verification_summary.json",
        {
            "passed": False,
            "steps": [
                {"name": "python_tests", "required": True, "passed": True},
                {"name": "godot_vertical_slice_smoke", "required": True, "passed": True},
                {"name": "manual_playtest_preflight", "required": True, "passed": False},
                {"name": "goal_handoff_validation", "required": True, "passed": False},
            ],
        },
    )

    card = build_card(reports)

    readiness = {item["name"]: item["state"] for item in card["readiness"]}
    assert card["verification_passed"] is True
    assert readiness["base verification"] == "PASS"


def test_write_goal_state_card_renders_current_blockers(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    card = build_card(reports)

    json_path, md_path = write_reports(card, tmp_path / "goal_state_card.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["summary"]["manual_ready_to_launch"] is True
    assert "Goal State Card" in text
    assert "Review debt: 1" in text
    assert "Manual review queue generated: 2026-06-01T21:00:00" in text
    assert "Manual review queue sessions: 16" in text
    assert "Manual review queue freshness: FRESH" in text
    assert "Remaining linked reviews: 5" in text
    assert "Top Polish Priorities" in text
    assert "Manual Review Queue" in text
    assert "Session 15 · 붕어 · caught" in text
    assert "```powershell" in text
    assert "--review-session-index 15" in text
    assert "Immediate Handoff" in text
    assert "download rules are raw frames: YES" in text
    assert "after session: `python tools\\suggest_manual_review_command.py`" in text
    assert "score seed: `input=3, visual=2`" in text
    assert "check seed: `cast=na, result=na`" in text
    assert "Record linked qualitative review coverage" in text
    assert "1차 vertical slice" in text
    assert "2차 polish loop" in text
    assert "bobber_basic_bite" in text
    assert "UX Contexts" in text
    assert "Primary activity" in text
    assert "--confirm-cost" in text
    assert "Collect real-input playtests" in text
    assert "done when: 5/5 real-input sessions exist" in text


def test_goal_state_card_deduplicates_waiting_evidence(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    completion = json.loads((reports / "completion_audit.json").read_text(encoding="utf-8"))
    completion["evidence_matrix"].append(
        {"phase": "1차 vertical slice", "requirement": "sprite quality", "passed": False, "evidence": "quality", "missing": "bobber"}
    )
    write_json(reports / "completion_audit.json", completion)

    card = build_card(reports)
    _json_path, md_path = write_reports(card, tmp_path / "goal_state_card.json")

    text = md_path.read_text(encoding="utf-8")
    phase_line = next(line for line in text.splitlines() if line.startswith("| 1차 vertical slice"))
    assert phase_line.count("bobber") == 1
