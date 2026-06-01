from __future__ import annotations

import json
from pathlib import Path

from tools.validate_runpod_environment import validate_environment, write_reports


def test_validate_environment_passes_when_required_nodes_exist(tmp_path: Path) -> None:
    object_info = tmp_path / "object_info.json"
    object_info.write_text(json.dumps({"SaveImage": {}, "DenoLTXSequencer": {}}), encoding="utf-8")
    workflows = tmp_path / "workflows"
    workflows.mkdir()
    (workflows / "workflow.json").write_text(
        json.dumps({"nodes": [{"type": "SaveImage"}, {"type": "DenoLTXSequencer"}]}),
        encoding="utf-8",
    )

    report = validate_environment(object_info, workflows)

    assert report["passed"] is True
    assert report["blocking_missing_node_types"] == []


def test_validate_environment_reports_blocking_missing_nodes(tmp_path: Path) -> None:
    object_info = tmp_path / "object_info.json"
    object_info.write_text(json.dumps({"SaveImage": {}}), encoding="utf-8")
    workflows = tmp_path / "workflows"
    workflows.mkdir()
    (workflows / "workflow.json").write_text(
        json.dumps({"nodes": [{"type": "SaveImage"}, {"type": "DenoLTXSequencer"}]}),
        encoding="utf-8",
    )

    report = validate_environment(object_info, workflows)
    json_path, md_path = write_reports(report, tmp_path / "environment.json")

    assert report["passed"] is False
    assert report["blocking_missing_node_types"] == ["DenoLTXSequencer"]
    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is False
    assert "DenoLTXSequencer" in md_path.read_text(encoding="utf-8")


def test_validate_environment_treats_preview_nodes_as_warning(tmp_path: Path) -> None:
    object_info = tmp_path / "object_info.json"
    object_info.write_text(json.dumps({"SaveImage": {}}), encoding="utf-8")
    workflows = tmp_path / "workflows"
    workflows.mkdir()
    (workflows / "workflow.json").write_text(
        json.dumps({"nodes": [{"type": "SaveImage"}, {"type": "RIFEInterpolation"}]}),
        encoding="utf-8",
    )

    report = validate_environment(object_info, workflows)

    assert report["passed"] is True
    assert report["warning_missing_node_types"] == ["RIFEInterpolation"]


def test_validate_environment_uses_manifest_workflows_when_present(tmp_path: Path) -> None:
    object_info = tmp_path / "object_info.json"
    object_info.write_text(json.dumps({"SaveImage": {}}), encoding="utf-8")
    workflows = tmp_path / "workflows"
    workflows.mkdir()
    (workflows / "old_v02.json").write_text(
        json.dumps({"nodes": [{"type": "SaveImage"}, {"type": "RAMCleanup"}]}),
        encoding="utf-8",
    )
    safe = workflows / "safe_v03.json"
    safe.write_text(json.dumps({"nodes": [{"type": "SaveImage"}]}), encoding="utf-8")
    manifest = tmp_path / "RUNPOD_JOB_MANIFEST.json"
    manifest.write_text(json.dumps({"jobs": [{"workflow": str(safe)}]}), encoding="utf-8")

    report = validate_environment(object_info, workflows, manifest)

    assert report["passed"] is True
    assert report["workflow_count"] == 1
    assert report["blocking_missing_node_types"] == []
