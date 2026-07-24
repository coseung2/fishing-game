from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

import pytest
from PIL import Image

from tools.analyze_playtest_telemetry import summarize


ROOT = Path(__file__).resolve().parents[1]


def test_audit_godot_assets_reports_placeholder_and_runpod(tmp_path: Path) -> None:
    godot_root = ROOT / "godot_fishing_aquarium"
    sprite_dir = tmp_path / "assets" / "sprites" / "fish"
    sprite_dir.mkdir(parents=True)
    image_path = sprite_dir / "fish_test.png"
    Image.new("RGBA", (128, 32), (255, 0, 0, 255)).save(image_path)
    metadata_path = sprite_dir / "fish_test.json"
    metadata_path.write_text(
        json.dumps(
            {
                "path": str(image_path),
                "cell_width": 32,
                "cell_height": 32,
                "frames": 4,
                "columns": 4,
                "rows": 1,
                "fps": 6,
                "source_frames": ["generated_placeholder"],
            }
        ),
        encoding="utf-8",
    )
    manifest = tmp_path / "manifest.json"
    manifest.write_text(json.dumps({"fish_test": str(metadata_path)}), encoding="utf-8")

    subprocess.run(
        [sys.executable, str(ROOT / "tools" / "audit_godot_assets.py"), "--manifest", str(manifest), "--reports", str(tmp_path / "reports")],
        cwd=ROOT,
        check=True,
    )
    report = json.loads((tmp_path / "reports" / "godot_asset_audit.json").read_text(encoding="utf-8"))
    assert report["assets"][0]["source_type"] == "placeholder"
    assert report["assets"][0]["status"] == "warning"
    assert godot_root.exists()

    failed = subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "audit_godot_assets.py"),
            "--manifest",
            str(manifest),
            "--reports",
            str(tmp_path / "reports_strict"),
            "--fail-on-placeholder",
        ],
        cwd=ROOT,
        check=False,
    )
    assert failed.returncode == 2


def test_analyze_playtest_telemetry_summary(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "real_input", "fish_id": "붕어", "fish_pattern": "steady", "result": "caught", "fight_duration": 5.0, "max_tension": 72, "min_tension": 28, "slack_time": 0.2, "tension_danger_time": 0.0, "line_out_warning_time": 0.0, "strike_window_time": 0.5, "risk_cue_time": 0.5, "slack_events": 0, "max_line_out_ratio": 0.32, "hookset_quality": "perfect", "hookset_window_remaining": 0.82, "max_fish_depth": 2.0, "min_fish_depth": 1.1, "max_abs_fish_side": 0.35, "max_abs_rod_aim": 0.38, "max_rod_pitch": 0.72, "min_rod_pitch": -0.15, "avg_depth_match": 0.82, "reel_time": 3.2, "reel_release_time": 1.8, "danger_reel_time": 0.0, "rod_lift_time": 0.6, "side_match_time": 4.1, "depth_match_time": 4.5, "reel_start_count": 3, "reel_release_count": 2, "drag_adjustments": 1, "strike_attempts": 1, "perfect_hits": 1, "feedback": "수족관 V 전시", "feedback_action_key": "aquarium_or_sell", "feedback_controls": "Tab,V,G", "practice_focus": "전시/판매 선택 확인", "review_metric": "보상 선택 이해", "asset_visual_review_state": "final_visual_blocked", "asset_placeholder_keys": ["bobber_basic_bite", "aquarium_plant_idle"]}),
                json.dumps({"source": "real_input", "fish_id": "붕어", "fish_pattern": "steady", "result": "failed", "fail_reason": "slack_lost", "fight_duration": 8.0, "max_tension": 61, "min_tension": 5, "slack_time": 4.6, "tension_danger_time": 0.0, "line_out_warning_time": 0.4, "strike_window_time": 0.2, "risk_cue_time": 4.8, "slack_events": 2, "max_line_out_ratio": 0.58, "hookset_quality": "late", "hookset_window_remaining": 0.18, "max_fish_depth": 2.4, "min_fish_depth": 1.0, "max_abs_fish_side": 0.62, "max_abs_rod_aim": 0.74, "max_rod_pitch": 0.52, "min_rod_pitch": -0.42, "avg_depth_match": 0.46, "reel_time": 6.0, "reel_release_time": 2.0, "danger_reel_time": 0.4, "rod_lift_time": 0.2, "side_match_time": 3.0, "depth_match_time": 2.5, "reel_start_count": 4, "reel_release_count": 4, "drag_adjustments": 2, "strike_attempts": 1, "perfect_hits": 0, "feedback": "짧게 릴", "feedback_action_key": "short_reel_recover_slack", "feedback_controls": "좌클릭 short", "practice_focus": "느슨 라벨에서 짧게 감기", "review_metric": "slack_time과 반응", "review_hint": "cue·tackle·느슨 라벨 체크"}),
                json.dumps({"source": "real_input", "input_actor": "codex_agent", "fish_id": "비단잉어", "fish_pattern": "steady", "result": "caught", "fight_duration": 7.0, "max_tension": 55, "min_tension": 28, "slack_time": 0.0}),
                json.dumps({"source": "smoke", "fish_id": "붕어", "result": "caught", "fight_duration": 2.0, "max_tension": 50, "min_tension": 30, "slack_time": 0.0}),
                json.dumps({"source": "balance_sim", "fish_id": "메기", "result": "failed", "fail_reason": "line_break", "fight_duration": 18.0, "max_tension": 108, "min_tension": 34, "slack_time": 0.1}),
            ]
        ),
        encoding="utf-8",
    )
    output = tmp_path / "summary.json"
    subprocess.run(
        [sys.executable, str(ROOT / "tools" / "analyze_playtest_telemetry.py"), "--input", str(telemetry), "--output", str(output)],
        cwd=ROOT,
        check=True,
    )
    summary = json.loads(output.read_text(encoding="utf-8"))
    assert summary["sessions"] == 2
    assert summary["raw_sessions"] == 5
    assert summary["source_filter"] == "real_input"
    assert summary["excluded_assisted_sessions"] == 1
    assert summary["input_actor_counts"]["codex_agent"] == 1
    assert summary["source_counts"]["balance_sim"] == 1
    assert summary["catch_rate"] == 0.5
    assert summary["fail_counts"]["slack_lost"] == 1
    assert summary["median_fight_duration"] == 6.5
    assert summary["max_observed_tension"] == 72
    assert summary["max_slack_time"] == 4.6
    assert summary["avg_slack_events"] == 1.0
    assert summary["avg_line_out_warning_time"] == pytest.approx(0.2)
    assert summary["avg_strike_window_time"] == pytest.approx(0.35)
    assert summary["avg_risk_cue_time"] == pytest.approx(2.65)
    assert summary["avg_max_line_out_ratio"] == pytest.approx(0.45)
    assert summary["pattern_counts"]["steady"] == 2
    assert summary["patterns"]["steady"]["avg_max_fish_depth"] == pytest.approx(2.2)
    assert summary["patterns"]["steady"]["avg_max_abs_fish_side"] == pytest.approx(0.485)
    assert summary["avg_max_abs_rod_aim"] == pytest.approx(0.56)
    assert summary["avg_max_rod_pitch"] == pytest.approx(0.62)
    assert summary["avg_min_rod_pitch"] == pytest.approx(-0.285)
    assert summary["avg_depth_match"] == pytest.approx(0.64)
    assert summary["avg_reel_time"] == pytest.approx(4.6)
    assert summary["avg_reel_release_time"] == pytest.approx(1.9)
    assert summary["avg_danger_reel_time"] == pytest.approx(0.2)
    assert summary["avg_rod_lift_time"] == pytest.approx(0.4)
    assert summary["avg_reel_release_ratio"] == pytest.approx(0.305)
    assert summary["total_reel_starts"] == 7
    assert summary["total_reel_releases"] == 6
    assert summary["total_drag_adjustments"] == 3
    assert summary["patterns"]["steady"]["avg_max_abs_rod_aim"] == pytest.approx(0.56)
    assert summary["patterns"]["steady"]["avg_depth_match"] == pytest.approx(0.64)
    assert summary["total_strike_attempts"] == 2
    assert summary["total_perfect_hits"] == 1
    assert summary["perfect_hit_rate"] == 0.5
    assert summary["fish"]["붕어"]["fail_counts"]["slack_lost"] == 1
    assert summary["fish"]["붕어"]["total_perfect_hits"] == 1
    assert summary["recent_sessions"][-1]["fail_reason"] == "slack_lost"
    assert summary["recent_sessions"][-1]["feedback"] == "짧게 릴"
    assert summary["recent_sessions"][-1]["feedback_action_key"] == "short_reel_recover_slack"
    assert summary["recent_sessions"][-1]["practice_focus"] == "느슨 라벨에서 짧게 감기"
    assert summary["recent_sessions"][-1]["review_metric"] == "slack_time과 반응"
    assert summary["recent_sessions"][-1]["review_hint"] == "cue·tackle·느슨 라벨 체크"
    assert summary["recent_sessions"][-1]["avg_depth_match"] == pytest.approx(0.46)
    assert summary["recent_sessions"][-1]["reel_time"] == pytest.approx(6.0)
    assert summary["recent_sessions"][-1]["danger_reel_time"] == pytest.approx(0.4)
    assert summary["recent_sessions"][-1]["risk_cue_time"] == pytest.approx(4.8)
    assert summary["feedback_action_counts"]["short_reel_recover_slack"] == 1
    assert summary["feedback_control_counts"]["좌클릭 short"] == 1
    assert summary["hookset_quality_counts"]["perfect"] == 1
    assert summary["hookset_quality_counts"]["late"] == 1
    assert summary["asset_visual_state_counts"]["final_visual_blocked"] == 1
    assert summary["asset_placeholder_key_counts"]["bobber_basic_bite"] == 1
    assert summary["recent_sessions"][0]["asset_visual_review_state"] == "final_visual_blocked"
    assert summary["recent_sessions"][0]["asset_placeholder_keys"] == ["bobber_basic_bite", "aquarium_plant_idle"]
    assert summary["target_progress"]["current_sessions"] == 2
    assert summary["target_progress"]["remaining_sessions"] == 3
    assert summary["failure_diagnostics"][0]["fail_reason"] == "slack_lost"
    assert summary["failure_diagnostics"][0]["top_feedback_action"] == "short_reel_recover_slack"
    assert "short-reel recovery" in summary["failure_diagnostics"][0]["tuning_action"]
    assert summary["next_playtest_focus"]
    assert any(item["name"] == "small_sample" for item in summary["risk_flags"])
    assert summary["tuning_notes"]
    assert summary["target_check"]["passed"] is False
    md = output.with_suffix(".md").read_text(encoding="utf-8")
    assert "Fish Breakdown" in md
    assert "Pattern Breakdown" in md
    assert "steady" in md
    assert "practice: 느슨 라벨에서 짧게 감기" in md
    assert "review metric: slack_time과 반응" in md
    assert "review hint: cue·tackle·느슨 라벨 체크" in md
    assert "Risk Flags" in md
    assert "Next Playtest Focus" in md
    assert "Failure Diagnostics" in md
    assert "slack_lost" in md
    assert "short_reel_recover_slack" in md
    assert "feedback" in md
    assert "Feedback Actions" in md
    assert "Hookset Quality" in md
    assert "Asset Visual State" in md
    assert "final_visual_blocked" in md
    assert "bobber_basic_bite" in md
    assert "short_reel_recover_slack" in md
    assert "Avg depth match" in md
    assert "Avg reel/release" in md
    assert "danger-reel 0.4s" in md
    assert "depth-match" in md
    assert "Avg risk-cue time" in md
    assert "risk-cue 4.8s" in md

    balance_output = tmp_path / "balance_summary.json"
    subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "analyze_playtest_telemetry.py"),
            "--input",
            str(telemetry),
            "--output",
            str(balance_output),
            "--source",
            "balance_sim",
        ],
        cwd=ROOT,
        check=True,
    )
    balance_summary = json.loads(balance_output.read_text(encoding="utf-8"))
    assert balance_summary["sessions"] == 1
    assert balance_summary["fish_counts"]["메기"] == 1


def test_asset_visual_blocked_becomes_risk_flag() -> None:
    sessions = [
        {
            "source": "real_input",
            "fish_id": "붕어",
            "fish_pattern": "steady",
            "result": "caught",
            "fight_duration": 12.0,
            "max_tension": 72.0,
            "min_tension": 30.0,
            "slack_time": 0.2,
            "asset_visual_review_state": "final_visual_blocked",
            "asset_placeholder_keys": ["bobber_basic_bite"],
        }
    ]

    summary = summarize(sessions, "real_input")

    assert summary["asset_visual_state_counts"]["final_visual_blocked"] == 1
    assert summary["asset_placeholder_key_counts"]["bobber_basic_bite"] == 1
    assert any(item["name"] == "visual_review_blocked" for item in summary["risk_flags"])
    assert any("RunPod replacement assets" in item for item in summary["tuning_notes"])


def test_empty_real_input_focus_mentions_behavior_cues() -> None:
    summary = summarize([], "real_input")
    focus_text = "\n".join(summary["next_playtest_focus"])

    assert "fish behavior" in focus_text
    assert "dash/dive/erratic" in focus_text


def test_analyze_playtest_telemetry_assert_targets(tmp_path: Path) -> None:
    telemetry = tmp_path / "balanced_sessions.jsonl"
    sessions = []
    for index in range(10):
        result = "caught" if index < 6 else "failed"
        item = {
            "fish_id": "붕어",
            "source": "real_input",
            "result": result,
            "fight_duration": 16.0 + index * 0.2,
            "max_tension": 74.0,
            "min_tension": 28.0,
            "slack_time": 0.4,
            "tension_danger_time": 0.6,
            "slack_events": 0,
                "max_line_out_ratio": 0.42,
                "hookset_quality": "solid",
                "hookset_window_remaining": 0.55,
                "avg_depth_match": 0.78,
            "max_abs_rod_aim": 0.55,
            "max_rod_pitch": 0.72,
            "min_rod_pitch": -0.2,
            "reel_time": 10.0,
            "reel_release_time": 6.0,
            "danger_reel_time": 0.2,
            "rod_lift_time": 2.0,
            "strike_attempts": 1,
            "perfect_hits": 1 if index < 5 else 0,
        }
        if result == "failed":
            item["fail_reason"] = "line_break" if index % 2 == 0 else "slack_lost"
        sessions.append(json.dumps(item, ensure_ascii=False))
    telemetry.write_text("\n".join(sessions), encoding="utf-8")
    output = tmp_path / "balanced_summary.json"

    subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "analyze_playtest_telemetry.py"),
            "--input",
            str(telemetry),
            "--output",
            str(output),
            "--assert-targets",
        ],
        cwd=ROOT,
        check=True,
    )
    summary = json.loads(output.read_text(encoding="utf-8"))
    assert summary["target_check"]["passed"] is True
    assert summary["target_progress"]["sample_ready"] is True
    assert summary["risk_flags"] == []
    assert summary["tuning_notes"] == ["Telemetry is inside first-pass targets; next tuning should come from qualitative feel notes."]


def test_repeated_feedback_action_becomes_playtest_focus() -> None:
    sessions = []
    for index in range(5):
        sessions.append(
            {
                "source": "real_input",
                "fish_id": "붕어",
                "fish_pattern": "steady",
                "result": "failed" if index < 3 else "caught",
                "fail_reason": "line_break" if index < 3 else "",
                "fight_duration": 12.0,
                "max_tension": 94.0,
                "min_tension": 30.0,
                "slack_time": 0.2,
                "feedback_action_key": "release_reel_reduce_drag" if index < 3 else "aquarium_or_sell",
                "feedback_controls": "좌클릭 release,휠↓" if index < 3 else "Tab,V,G",
            }
        )

    summary = summarize(sessions, "real_input")

    assert any(item["name"] == "repeated_feedback_action" for item in summary["risk_flags"])
    assert any("release_reel_reduce_drag" in item for item in summary["tuning_notes"])
    assert any("release_reel_reduce_drag" in item for item in summary["next_playtest_focus"])


def test_low_depth_match_becomes_playtest_focus() -> None:
    sessions = []
    for _index in range(5):
        sessions.append(
            {
                "source": "real_input",
                "fish_id": "메기",
                "fish_pattern": "dive",
                "result": "failed",
                "fail_reason": "line_break",
                "fight_duration": 14.0,
                "max_tension": 86.0,
                "min_tension": 30.0,
                "slack_time": 0.2,
                "avg_depth_match": 0.28,
                "max_abs_rod_aim": 0.2,
                "max_rod_pitch": 0.1,
                "min_rod_pitch": -0.2,
            }
        )

    summary = summarize(sessions, "real_input")

    assert any(item["name"] == "depth_control_low" for item in summary["risk_flags"])
    assert any("depth control" in item or "pitch" in item for item in summary["tuning_notes"])
    assert any("mouse-up" in item for item in summary["next_playtest_focus"])


def test_reeling_through_danger_becomes_playtest_focus() -> None:
    sessions = []
    for _index in range(5):
        sessions.append(
            {
                "source": "real_input",
                "fish_id": "청줄돔",
                "fish_pattern": "dash",
                "result": "failed",
                "fail_reason": "line_break",
                "fight_duration": 12.0,
                "max_tension": 92.0,
                "min_tension": 35.0,
                "slack_time": 0.2,
                "reel_time": 10.5,
                "reel_release_time": 1.5,
                "danger_reel_time": 1.2,
                "rod_lift_time": 0.4,
                "avg_depth_match": 0.8,
            }
        )

    summary = summarize(sessions, "real_input")

    assert any(item["name"] == "reeling_through_danger" for item in summary["risk_flags"])
    assert any("release cue" in item for item in summary["tuning_notes"])
    assert any("release the reel" in item for item in summary["next_playtest_focus"])


def test_late_hooksets_become_playtest_focus() -> None:
    sessions = []
    for _index in range(5):
        sessions.append(
            {
                "source": "real_input",
                "fish_id": "붕어",
                "fish_pattern": "steady",
                "result": "failed",
                "fail_reason": "slack_lost",
                "fight_duration": 12.0,
                "max_tension": 72.0,
                "min_tension": 22.0,
                "slack_time": 0.5,
                "hookset_quality": "late",
                "hookset_window_remaining": 0.18,
                "avg_depth_match": 0.8,
            }
        )

    summary = summarize(sessions, "real_input")

    assert any(item["name"] == "late_hookset_high" for item in summary["risk_flags"])
    assert any("hookset timing" in item for item in summary["tuning_notes"])
    assert any("shrinking hookset ring" in item for item in summary["next_playtest_focus"])


def test_failure_diagnostics_prioritize_reason_specific_tuning_actions() -> None:
    sessions = [
        {
            "source": "real_input",
            "result": "failed",
            "fail_reason": "line_break",
            "fight_duration": 10.0,
            "max_tension": 118.0,
            "slack_time": 0.1,
            "danger_reel_time": 1.4,
            "risk_cue_time": 3.0,
            "feedback_action_key": "release_reel_reduce_drag",
            "feedback_controls": "좌클릭 release,휠↓",
        },
        {
            "source": "real_input",
            "result": "failed",
            "fail_reason": "missed_hookset",
            "fight_duration": 0.0,
            "max_tension": 0.0,
            "slack_time": 0.0,
            "danger_reel_time": 0.0,
            "risk_cue_time": 0.0,
            "feedback_action_key": "hookset_timing",
            "feedback_controls": "F,Space",
        },
    ]

    summary = summarize(sessions, "real_input")
    by_reason = {item["fail_reason"]: item for item in summary["failure_diagnostics"]}

    assert by_reason["line_break"]["top_feedback_action"] == "release_reel_reduce_drag"
    assert "release/drag-down cue" in by_reason["line_break"]["tuning_action"]
    assert by_reason["missed_hookset"]["top_feedback_controls"] == "F,Space"
    assert "bite anticipation" in by_reason["missed_hookset"]["tuning_action"]
