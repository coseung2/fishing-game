from __future__ import annotations

import json
from pathlib import Path

from tools.run_verification import write_reports


def test_write_verification_reports(tmp_path: Path) -> None:
    steps = [
        {"name": "ok", "command": ["echo", "ok"], "returncode": 0, "passed": True, "stdout": "ok", "stderr": ""},
        {"name": "also_ok", "command": ["echo", "done"], "returncode": 0, "passed": True, "stdout": "done", "stderr": ""},
    ]
    json_path, md_path = write_reports(steps, tmp_path)

    report = json.loads(json_path.read_text(encoding="utf-8"))
    assert report["passed"] is True
    assert md_path.exists()
    assert "Overall: PASS" in md_path.read_text(encoding="utf-8")
    assert "ok" in md_path.read_text(encoding="utf-8")


def test_verification_includes_risk_cue_telemetry_smoke() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_risk_cue_telemetry_smoke" in source
    assert "--risk-cue-telemetry-smoke" in source


def test_verification_includes_fight_grace_window_smoke_after_risk_cue() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_fight_grace_window_smoke" in source
    assert "--fight-grace-window-smoke" in source
    assert source.find("godot_risk_cue_telemetry_smoke") < source.find("godot_fight_grace_window_smoke")
    assert source.find("godot_fight_grace_window_smoke") < source.find("godot_telemetry_progress_smoke")


def test_verification_resets_only_dedicated_telemetry_file() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "verification_telemetry_arg" in source
    progress_block = source[source.find("godot_telemetry_progress_smoke") : source.find("godot_balance_sim_smoke")]
    assert "godot_telemetry_progress_smoke" in progress_block
    assert "f\"--telemetry-path={verification_telemetry_arg}\"" in progress_block
    assert '"--reset-telemetry"' in progress_block
    assert progress_block.find("--telemetry-path=") < progress_block.find("--reset-telemetry")


def test_verification_includes_manual_source_smoke_after_input_loop() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_left_click_cast_smoke" in source
    assert "--left-click-cast-smoke" in source
    assert "godot_manual_source_smoke" in source
    assert "--manual-source-smoke" in source
    assert source.find("godot_input_loop_smoke") < source.find("godot_left_click_cast_smoke")
    assert source.find("godot_left_click_cast_smoke") < source.find("godot_manual_source_smoke")


def test_verification_includes_text_fit_and_collection_layout_before_ui_cue() -> None:
	source = Path("tools/run_verification.py").read_text(encoding="utf-8")

	assert "godot_ui_text_fit_smoke" in source
	assert "--ui-text-fit-smoke" in source
	assert "godot_ui_resolution_snapshot_smoke" in source
	assert "--ui-resolution-snapshot-smoke" in source
	assert "godot_collection_layout_smoke" in source
	assert "--collection-layout-smoke" in source
	assert source.find("godot_manual_source_smoke") < source.find("godot_ui_text_fit_smoke")
	assert source.find("godot_ui_text_fit_smoke") < source.find("godot_ui_resolution_snapshot_smoke")
	assert source.find("godot_ui_resolution_snapshot_smoke") < source.find("godot_collection_layout_smoke")
	assert source.find("godot_collection_layout_smoke") < source.find("godot_ui_cue_smoke")


def test_verification_includes_post_catch_reward_handoff_smoke_after_vertical_slice() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_post_catch_reward_handoff_smoke" in source
    assert "--post-catch-reward-handoff-smoke" in source
    assert source.find("godot_vertical_slice_smoke") < source.find("godot_post_catch_reward_handoff_smoke")
    assert source.find("godot_post_catch_reward_handoff_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_breeding_flow_after_fish_individual_save() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_fish_individual_save_smoke" in source
    assert "godot_breeding_flow_smoke" in source
    assert "--breeding-flow-smoke" in source
    assert source.find("godot_fish_individual_save_smoke") < source.find("godot_breeding_flow_smoke")
    assert source.find("godot_breeding_flow_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_fish_catalog_after_breeding_flow() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_fish_catalog_smoke" in source
    assert "--region-fish-catalog-smoke" in source
    assert source.find("godot_breeding_flow_smoke") < source.find("godot_region_fish_catalog_smoke")
    assert source.find("godot_region_fish_catalog_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_map_runtime_after_region_fish_catalog() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_map_runtime_smoke" in source
    assert "--region-map-runtime-smoke" in source
    assert source.find("godot_region_fish_catalog_smoke") < source.find("godot_region_map_runtime_smoke")
    assert source.find("godot_region_map_runtime_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_switch_after_region_map_runtime() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_switch_smoke" in source
    assert "--region-switch-smoke" in source
    assert source.find("godot_region_map_runtime_smoke") < source.find("godot_region_switch_smoke")
    assert source.find("godot_region_switch_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_save_after_region_switch() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_save_smoke" in source
    assert "--region-save-smoke" in source
    assert "verification_region_save.json" in source
    assert source.find("godot_region_switch_smoke") < source.find("godot_region_save_smoke")
    assert source.find("godot_region_save_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_collection_after_region_save() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_collection_smoke" in source
    assert "--region-collection-smoke" in source
    assert "verification_region_collection.json" in source
    assert source.find("godot_region_save_smoke") < source.find("godot_region_collection_smoke")
    assert source.find("godot_region_collection_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_visual_snapshot_after_region_collection() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_visual_snapshot_smoke" in source
    assert "--region-visual-snapshot-smoke" in source
    assert "visual_snapshots_regions" in source
    assert source.find("godot_region_collection_smoke") < source.find("godot_region_visual_snapshot_smoke")
    assert source.find("godot_region_visual_snapshot_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_region_aquarium_loop_after_region_visual_snapshot() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_region_aquarium_loop_smoke" in source
    assert "--region-aquarium-loop-smoke" in source
    assert "verification_region_aquarium_loop.json" in source
    assert source.find("godot_region_visual_snapshot_smoke") < source.find("godot_region_aquarium_loop_smoke")
    assert source.find("godot_region_aquarium_loop_smoke") < source.find("godot_aquarium_reward_smoke")


def test_verification_includes_tilemap_smoke_for_world_map_gate() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_tilemap_smoke" in source
    assert "--tilemap-smoke" in source
    assert source.find("godot_aquarium_reward_smoke") < source.find("godot_tilemap_smoke")
    assert source.find("godot_tilemap_smoke") < source.find("godot_input_loop_smoke")


def test_verification_includes_tilemap_region_snapshot_after_tilemap_smoke() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_tilemap_region_snapshot_smoke" in source
    assert "--tilemap-region-snapshot-smoke" in source
    assert source.find("godot_tilemap_smoke") < source.find("godot_tilemap_region_snapshot_smoke")
    assert source.find("godot_tilemap_region_snapshot_smoke") < source.find("godot_input_loop_smoke")


def test_verification_includes_shoreline_quality_after_tilemap_snapshot() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "shoreline_quality_report" in source
    assert "measure_shoreline_quality.py" in source
    assert source.find("godot_tilemap_region_snapshot_smoke") < source.find("shoreline_quality_report")
    assert source.find("shoreline_quality_report") < source.find("godot_walkability_rule_smoke")


def test_verification_includes_walkability_rule_smoke_after_shoreline_quality() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_walkability_rule_smoke" in source
    assert "--walkability-rule-smoke" in source
    assert source.find("shoreline_quality_report") < source.find("godot_walkability_rule_smoke")
    assert source.find("godot_walkability_rule_smoke") < source.find("godot_input_loop_smoke")


def test_verification_includes_fishing_hotspot_smoke_after_walkability() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_fishing_hotspot_smoke" in source
    assert "--fishing-hotspot-smoke" in source
    assert source.find("godot_walkability_rule_smoke") < source.find("godot_fishing_hotspot_smoke")
    assert source.find("godot_fishing_hotspot_smoke") < source.find("godot_input_loop_smoke")


def test_verification_includes_godot_asset_integration_before_vertical_asset_verification() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "godot_asset_integration" in source
    assert "verify_godot_asset_integration.py" in source
    assert source.find("godot_asset_integration") < source.find("vertical_slice_asset_verification")


def test_verification_refreshes_operator_checklist_before_upload_pack() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "runpod_operator_checklist_prepack" in source
    assert source.find("runpod_operator_checklist_prepack") < source.find("runpod_upload_pack")
    assert source.find("runpod_upload_pack_validation") > source.find("runpod_upload_pack")


def test_verification_includes_manual_playtest_preflight_after_handoff_validation() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "manual_playtest_preflight" in source
    assert source.find("goal_dashboard_preflight_input") < source.find("manual_playtest_preflight")
    assert source.find("manual_playtest_preflight") < source.find('"goal_dashboard"')
    assert source.find('"goal_dashboard"') < source.find("goal_handoff_validation")
    preflight_block = source[source.find("manual_playtest_preflight") : source.find("manual_playtest_preflight") + 220]
    assert "--refresh" not in preflight_block


def test_verification_builds_manual_practice_plan_before_preflight_and_next_packet() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "manual_practice_plan" in source
    assert source.find("manual_practice_plan") < source.find("manual_playtest_preflight")
    assert source.find("manual_practice_plan") < source.find("next_goal_action")
    assert source.find("next_goal_action") < source.find("manual_playtest_preflight")
    assert source.find("manual_practice_plan") < source.find("next_manual_playtest_packet")
    assert source.find("manual_practice_plan") < source.find("goal_state_card")


def test_verification_treats_manual_preflight_as_waiting_gate_not_base_failure() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    preflight_block = source[source.find('"manual_playtest_preflight"') : source.find('"manual_playtest_preflight"') + 180]
    assert "False" in preflight_block


def test_verification_includes_runpod_start_preflight_after_orchestrator() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "runpod_start_preflight" in source
    assert source.find("runpod_goal_orchestrator") < source.find("runpod_start_preflight")


def test_strict_asset_verification_requires_runpod_receiver_source() -> None:
    source = Path("tools/run_verification.py").read_text(encoding="utf-8")

    assert "runpod_asset_receiver_dry_run" in source
    receiver_block = source[source.find("runpod_asset_receiver_dry_run") : source.find("runpod_asset_finalize_dry_run")]
    assert "--strict-source" in receiver_block
    assert "args.strict_assets" in receiver_block
