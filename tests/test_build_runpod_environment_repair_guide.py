from __future__ import annotations

import json
from pathlib import Path

from tools.build_runpod_environment_repair_guide import build_guide, write_reports


def test_build_guide_finds_local_candidate_plugins(tmp_path: Path) -> None:
    validation = tmp_path / "validation.json"
    validation.write_text(
        json.dumps(
            {
                "blocking_missing_node_types": [
                    "DenoLTXSequencer",
                    "RAMCleanup",
                ]
            }
        ),
        encoding="utf-8",
    )
    custom_nodes = tmp_path / "custom_nodes"
    plugin = custom_nodes / "comfyui-deno-custom-nodes"
    plugin.mkdir(parents=True)
    (plugin / "node.py").write_text("class DenoLTXSequencer:\n    pass\n", encoding="utf-8")

    report = build_guide(validation, custom_nodes)

    sequencer = next(item for item in report["nodes"] if item["node_type"] == "DenoLTXSequencer")
    cleanup = next(item for item in report["nodes"] if item["node_type"] == "RAMCleanup")
    assert sequencer["status"] == "local_candidate_found"
    assert sequencer["candidate_plugins"] == ["comfyui-deno-custom-nodes"]
    assert cleanup["status"] == "no_local_candidate"
    assert report["local_candidate_count"] == 1
    assert report["no_local_candidate_count"] == 1


def test_comfyui_manager_map_is_index_only_not_provider(tmp_path: Path) -> None:
    validation = tmp_path / "validation.json"
    validation.write_text(
        json.dumps({"blocking_missing_node_types": ["RAMCleanup"]}),
        encoding="utf-8",
    )
    manager = tmp_path / "custom_nodes" / "ComfyUI-Manager"
    manager.mkdir(parents=True)
    (manager / "extension-node-map.json").write_text('{"RAMCleanup": "some-provider"}', encoding="utf-8")

    report = build_guide(validation, tmp_path / "custom_nodes")

    row = report["nodes"][0]
    assert row["status"] == "no_local_candidate"
    assert row["candidate_plugins"] == []
    assert row["index_plugins"] == ["ComfyUI-Manager"]
    assert report["local_candidate_count"] == 0
    assert report["no_local_candidate_count"] == 1


def test_write_reports_includes_repair_matrix(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "validation_report": "reports/runpod_environment_validation.json",
        "custom_nodes_root": "F:/AI/ComfyUI/custom_nodes",
        "custom_nodes_root_exists": True,
        "blocking_missing_count": 1,
        "local_candidate_count": 1,
        "no_local_candidate_count": 0,
        "nodes": [
            {
                "node_type": "DenoLTXSequencer",
                "status": "local_candidate_found",
                "candidate_plugins": ["comfyui-deno-custom-nodes"],
                "index_plugins": [],
                "candidates": [
                    {
                        "plugin": "comfyui-deno-custom-nodes",
                        "path": "F:/AI/ComfyUI/custom_nodes/comfyui-deno-custom-nodes",
                        "matches": ["node.py"],
                    }
                ],
                "index_matches": [],
                "recommended_action": "install",
            }
        ],
        "next_commands": ["python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict"],
    }

    json_path, md_path = write_reports(report, tmp_path / "repair.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["blocking_missing_count"] == 1
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Environment Repair Guide" in text
    assert "DenoLTXSequencer" in text
    assert "comfyui-deno-custom-nodes" in text
