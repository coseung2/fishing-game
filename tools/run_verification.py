#!/usr/bin/env python
"""Run the fishing game vertical-slice verification gate."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT_ROOT = ROOT / "godot_fishing_aquarium"
DEFAULT_GODOT = Path(
    r"C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe"
)
DEFAULT_TELEMETRY = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"


def run_step(name: str, command: list[str], required: bool = True) -> dict:
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    return {
        "name": name,
        "command": command,
        "returncode": completed.returncode,
        "passed": completed.returncode == 0,
        "required": required,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def write_reports(steps: list[dict], output_dir: Path) -> tuple[Path, Path]:
    output_dir.mkdir(parents=True, exist_ok=True)
    passed = all(step["passed"] or not step.get("required", True) for step in steps)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "passed": passed,
        "steps": steps,
    }
    json_path = output_dir / "verification_summary.json"
    md_path = output_dir / "verification_summary.md"
    json_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    lines = [
        "# Verification Summary",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Overall: {'PASS' if passed else 'FAIL'}",
        "",
        "| Step | Result |",
        "|---|---|",
    ]
    for step in steps:
        optional = "" if step.get("required", True) else " (info)"
        lines.append(f"| {step['name']}{optional} | {'PASS' if step['passed'] else 'FAIL'} |")
    lines.extend(["", "## Outputs"])
    for step in steps:
        lines.append(f"### {step['name']}")
        if step["stdout"]:
            lines.append("```text")
            lines.append(step["stdout"][-2000:])
            lines.append("```")
        if step["stderr"]:
            lines.append("```text")
            lines.append(step["stderr"][-2000:])
            lines.append("```")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return json_path, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Run Python, asset, Godot, and telemetry verification.")
    parser.add_argument("--godot", default=str(DEFAULT_GODOT))
    parser.add_argument("--telemetry", default=str(DEFAULT_TELEMETRY))
    parser.add_argument("--reports", default=str(ROOT / "reports"))
    parser.add_argument("--assert-targets", action="store_true", help="Fail when manual telemetry is outside target range.")
    parser.add_argument("--strict-assets", action="store_true", help="Fail when any manifest asset is still a placeholder.")
    parser.add_argument("--strict-completion", action="store_true", help="Fail when completion_audit still has blockers.")
    args = parser.parse_args()

    godot = Path(args.godot)
    reports_dir = Path(args.reports)
    reports_dir.mkdir(parents=True, exist_ok=True)
    verification_telemetry = reports_dir / "verification_telemetry.jsonl"
    verification_telemetry_arg = str(verification_telemetry).replace("\\", "/")
    if verification_telemetry.exists():
        verification_telemetry.unlink()
    steps = [
        ["python_tests", [sys.executable, "-m", "pytest", "tests", "-q"]],
        ["basemap_contract", [sys.executable, "-m", "pytest", "tests/test_basemap_mid_lake_v01.py", "-q"]],
        ["basemap_preview_render", [sys.executable, str(ROOT / "tools" / "render_dual_grid_map_preview.py")]],
        ["basemap_shoreline_quality", [sys.executable, str(ROOT / "tools" / "measure_shoreline_quality.py")]],
        ["basemap_fishing_access", [sys.executable, str(ROOT / "tools" / "build_basemap_fishing_access_report.py")]],
        ["basemap_visual_review", [sys.executable, str(ROOT / "tools" / "build_basemap_visual_review.py")]],
        ["basemap_completion_audit", [sys.executable, str(ROOT / "tools" / "build_basemap_completion_audit.py")]],
        ["basemap_review_packet", [sys.executable, str(ROOT / "tools" / "build_basemap_review_packet.py")]],
        ["asset_audit", [sys.executable, str(ROOT / "tools" / "audit_godot_assets.py"), *(["--fail-on-placeholder"] if args.strict_assets else [])]],
        ["godot_asset_integration", [sys.executable, str(ROOT / "tools" / "verify_godot_asset_integration.py"), "--strict"]],
        [
            "vertical_slice_asset_verification",
            [
                sys.executable,
                str(ROOT / "tools" / "verify_vertical_slice_assets.py"),
                *(["--strict"] if args.strict_assets else []),
            ],
        ],
        [
            "sprite_quality_report",
            [
                sys.executable,
                str(ROOT / "tools" / "inspect_sprite_quality.py"),
                *(["--strict"] if args.strict_assets else []),
            ],
        ],
        ["runpod_asset_readiness", [sys.executable, str(ROOT / "tools" / "check_runpod_asset_readiness.py")]],
        ["runpod_job_bundle", [sys.executable, str(ROOT / "tools" / "export_runpod_job_bundle.py"), "--zip"]],
        ["runpod_safe_workflow_patch", [sys.executable, str(ROOT / "tools" / "patch_runpod_safe_workflows.py"), "--zip"]],
        ["runpod_bundle_validation", [sys.executable, str(ROOT / "tools" / "validate_runpod_bundle.py")]],
        ["runpod_pod_discovery", [sys.executable, str(ROOT / "tools" / "discover_runpod_pods.py")], False],
        ["runpod_pod_start_dry_run", [sys.executable, str(ROOT / "tools" / "start_runpod_pod.py")], False],
        ["runpod_comfyui_wait_once", [sys.executable, str(ROOT / "tools" / "wait_for_runpod_comfyui.py"), "--attempts", "1", "--interval", "0"], False],
        ["runpod_environment_validation", [sys.executable, str(ROOT / "tools" / "validate_runpod_environment.py"), "--strict"], False],
        ["runpod_environment_repair_guide", [sys.executable, str(ROOT / "tools" / "build_runpod_environment_repair_guide.py")], False],
        ["runpod_custom_nodes_bundle", [sys.executable, str(ROOT / "tools" / "export_runpod_custom_nodes_bundle.py")], False],
        ["runpod_operator_checklist_prepack", [sys.executable, str(ROOT / "tools" / "build_runpod_operator_checklist.py")]],
        ["runpod_upload_pack", [sys.executable, str(ROOT / "tools" / "export_runpod_upload_pack.py")], False],
        ["runpod_upload_pack_validation", [sys.executable, str(ROOT / "tools" / "validate_runpod_upload_pack.py")]],
        ["runpod_goal_orchestrator", [sys.executable, str(ROOT / "tools" / "runpod_goal_orchestrator.py")], False],
        ["runpod_start_preflight", [sys.executable, str(ROOT / "tools" / "runpod_start_preflight.py")]],
        [
            "runpod_upload_pack_import_guard",
            [
                sys.executable,
                str(ROOT / "tools" / "import_runpod_outputs.py"),
                "--source",
                str(ROOT / "runpod_jobs" / "upload_pack" / "runpod_upload_pack.zip"),
                "--output",
                str(ROOT / "reports" / "runpod_upload_pack_import_guard.json"),
            ],
        ],
        ["runpod_output_import_dry_run", [sys.executable, str(ROOT / "tools" / "import_runpod_outputs.py"), "--source", str(ROOT / "runpod_jobs" / "vertical_slice_assets")]],
        ["runpod_output_discovery", [sys.executable, str(ROOT / "tools" / "discover_runpod_outputs.py")]],
        [
            "runpod_asset_receiver_dry_run",
            [
                sys.executable,
                str(ROOT / "tools" / "receive_runpod_assets.py"),
                "--no-refresh",
                *(["--strict-source"] if args.strict_assets else []),
            ],
        ],
        ["runpod_asset_finalize_dry_run", [sys.executable, str(ROOT / "tools" / "finalize_runpod_assets.py")]],
        ["runpod_to_godot_handoff_dry_run", [sys.executable, str(ROOT / "tools" / "runpod_to_godot_assets.py"), "--source", str(ROOT / "runpod_jobs" / "vertical_slice_assets")]],
        ["runpod_operator_checklist", [sys.executable, str(ROOT / "tools" / "build_runpod_operator_checklist.py")]],
        [
            "godot_vertical_slice_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--vertical-slice-smoke",
                f"--telemetry-path={verification_telemetry_arg}",
                "--reset-telemetry",
            ],
        ],
        [
            "godot_post_catch_reward_handoff_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--post-catch-reward-handoff-smoke",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        [
            "godot_fish_individual_save_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--fish-individual-save-smoke",
                f"--save-path={str(reports_dir / 'verification_save.json').replace(chr(92), '/')}",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        [
            "godot_breeding_flow_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--breeding-flow-smoke",
                f"--save-path={str(reports_dir / 'verification_breeding_save.json').replace(chr(92), '/')}",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        ["godot_region_fish_catalog_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--region-fish-catalog-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_region_map_runtime_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--region-map-runtime-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_region_switch_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--region-switch-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        [
            "godot_region_save_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--region-save-smoke",
                f"--save-path={str(reports_dir / 'verification_region_save.json').replace(chr(92), '/')}",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        [
            "godot_region_collection_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--region-collection-smoke",
                f"--save-path={str(reports_dir / 'verification_region_collection.json').replace(chr(92), '/')}",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        [
            "godot_region_visual_snapshot_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--region-visual-snapshot-smoke",
                f"--snapshot-dir={str(reports_dir / 'visual_snapshots_regions').replace(chr(92), '/')}",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        [
            "godot_region_aquarium_loop_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--",
                "--region-aquarium-loop-smoke",
                f"--save-path={str(reports_dir / 'verification_region_aquarium_loop.json').replace(chr(92), '/')}",
                f"--telemetry-path={verification_telemetry_arg}",
            ],
        ],
        ["godot_aquarium_reward_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--aquarium-reward-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_tilemap_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--tilemap-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        [
            "godot_tile_quality_testmap_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--scene",
                "res://scenes/debug/WorldMapDebugEditor.tscn",
                "--",
                "--debug-map=res://assets/maps/tile_quality_testmap_v01.json",
                "--debug-editor-snapshot-smoke",
            ],
        ],
        ["godot_tilemap_region_snapshot_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--tilemap-region-snapshot-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["shoreline_quality_report", [sys.executable, str(ROOT / "tools" / "measure_shoreline_quality.py")]],
        ["godot_walkability_rule_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--walkability-rule-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_fishing_hotspot_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--fishing-hotspot-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_input_loop_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--input-loop-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_left_click_cast_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--left-click-cast-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_manual_source_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--manual-source-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_ui_text_fit_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--ui-text-fit-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_ui_resolution_snapshot_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--ui-resolution-snapshot-smoke", f"--snapshot-dir={str(reports_dir / 'ui_resolution_snapshots').replace(chr(92), '/')}", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_collection_layout_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--collection-layout-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_ui_cue_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--ui-cue-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_risk_cue_telemetry_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--risk-cue-telemetry-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_fight_grace_window_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--fight-grace-window-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_telemetry_progress_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--telemetry-progress-smoke", f"--telemetry-path={verification_telemetry_arg}", "--reset-telemetry"]],
        ["godot_balance_sim_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--balance-sim-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        ["godot_failure_reason_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--failure-reason-smoke", f"--telemetry-path={verification_telemetry_arg}"]],
        [
            "balance_sim_summary",
            [
                sys.executable,
                str(ROOT / "tools" / "analyze_playtest_telemetry.py"),
                "--input",
                str(verification_telemetry),
                "--output",
                str(ROOT / "reports" / "balance_sim_summary.json"),
                "--source",
                "balance_sim",
            ],
        ],
        [
            "telemetry_summary",
            [
                sys.executable,
                str(ROOT / "tools" / "analyze_playtest_telemetry.py"),
                "--input",
                str(Path(args.telemetry)),
                "--output",
                str(ROOT / "reports" / "playtest_telemetry_summary.json"),
                *(["--assert-targets"] if args.assert_targets else []),
            ],
        ],
        [
            "playtest_csv_export",
            [
                sys.executable,
                str(ROOT / "tools" / "export_playtest_csv.py"),
                "--input",
                str(Path(args.telemetry)),
                "--output-csv",
                str(ROOT / "reports" / "playtest_sessions_real_input.csv"),
                "--report",
                str(ROOT / "reports" / "playtest_sessions_csv_export.json"),
            ],
        ],
        [
            "manual_review_command_suggestion",
            [
                sys.executable,
                str(ROOT / "tools" / "suggest_manual_review_command.py"),
                "--telemetry",
                str(Path(args.telemetry)),
            ],
        ],
        ["manual_review_summary", [sys.executable, str(ROOT / "tools" / "analyze_manual_reviews.py")]],
        ["polish_priority_plan", [sys.executable, str(ROOT / "tools" / "build_polish_plan.py")]],
        ["production_goal_gap_audit", [sys.executable, str(ROOT / "tools" / "production_goal_gap_audit.py")]],
        ["completion_audit", [sys.executable, str(ROOT / "tools" / "completion_audit.py")], args.strict_completion],
        ["runpod_start_approval_packet", [sys.executable, str(ROOT / "tools" / "build_runpod_start_approval_packet.py")]],
        ["goal_dashboard_preflight_input", [sys.executable, str(ROOT / "tools" / "goal_dashboard.py")]],
        ["manual_practice_plan", [sys.executable, str(ROOT / "tools" / "build_manual_practice_plan.py")]],
        ["next_goal_action", [sys.executable, str(ROOT / "tools" / "next_goal_action.py")]],
        ["manual_playtest_preflight", [sys.executable, str(ROOT / "tools" / "manual_playtest_preflight.py")], False],
        ["goal_dashboard", [sys.executable, str(ROOT / "tools" / "goal_dashboard.py")]],
        ["next_manual_playtest_packet", [sys.executable, str(ROOT / "tools" / "build_next_playtest_packet.py")]],
        ["goal_state_card", [sys.executable, str(ROOT / "tools" / "build_goal_state_card.py")]],
        ["goal_handoff_validation", [sys.executable, str(ROOT / "tools" / "validate_goal_handoff.py")]],
    ]

    results = []
    for step in steps:
        name = step[0]
        command = step[1]
        required = bool(step[2]) if len(step) > 2 else True
        results.append(run_step(name, command, required))
    json_path, md_path = write_reports(results, reports_dir)
    print(f"verification_summary_json={json_path}")
    print(f"verification_summary_md={md_path}")
    return 0 if all(step["passed"] or not step.get("required", True) for step in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
