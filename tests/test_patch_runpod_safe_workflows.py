from __future__ import annotations

import json
from pathlib import Path

from tools.patch_runpod_safe_workflows import patch_workflow, safe_name


def test_safe_name_replaces_v02_suffix() -> None:
    assert safe_name("ltx_bobber_bite_i2v_v02_sprite.json") == "ltx_bobber_bite_i2v_v03_runpod_safe.json"


def test_safe_name_keeps_existing_v03_suffix() -> None:
    assert safe_name("ltx_bobber_bite_i2v_v03_runpod_safe.json") == "ltx_bobber_bite_i2v_v03_runpod_safe.json"


def test_patch_workflow_removes_unavailable_nodes_and_sets_prompt_fps(tmp_path: Path) -> None:
    source = tmp_path / "workflow.json"
    destination = tmp_path / "safe.json"
    workflow = {
        "nodes": [
            {
                "id": 1,
                "type": "PrimitiveFloat",
                "inputs": [{"name": "value", "type": "FLOAT", "widget": {"name": "value"}, "link": None}],
                "outputs": [{"name": "FLOAT", "type": "FLOAT", "links": [10]}],
                "widgets_values": [10],
            },
            {
                "id": 2,
                "type": "LTXFloatToInt",
                "inputs": [{"name": "a", "type": "FLOAT", "widget": {"name": "a"}, "link": 10}],
                "outputs": [{"name": "INT", "type": "INT", "links": [11]}],
                "widgets_values": [0],
            },
            {
                "id": 3,
                "type": "DenoLTXPromptGuide",
                "inputs": [
                    {"name": "positive_prompt", "type": "STRING", "widget": {"name": "positive_prompt"}, "link": None},
                    {"name": "language", "type": "COMBO", "widget": {"name": "language"}, "link": None},
                    {"name": "frame_rate", "type": "INT", "widget": {"name": "frame_rate"}, "link": 11},
                ],
                "outputs": [],
                "widgets_values": ["prompt", "English", 1],
            },
            {
                "id": 4,
                "type": "RAMCleanup",
                "inputs": [{"name": "anything", "type": "*", "link": 12}],
                "outputs": [],
                "widgets_values": [True],
            },
            {
                "id": 5,
                "type": "VHS_VideoCombine",
                "inputs": [],
                "outputs": [{"name": "Filenames", "type": "VHS_FILENAMES", "links": [12]}],
            },
        ],
        "links": [
            [10, 1, 0, 2, 0, "FLOAT"],
            [11, 2, 0, 3, 2, "INT"],
            [12, 5, 0, 4, 0, "VHS_FILENAMES"],
        ],
    }
    source.write_text(json.dumps(workflow), encoding="utf-8")

    result = patch_workflow(source, destination, intended_fps=12)
    patched = json.loads(destination.read_text(encoding="utf-8"))

    assert result["passed"] is True
    assert {node["type"] for node in patched["nodes"]} == {"PrimitiveFloat", "DenoLTXPromptGuide", "VHS_VideoCombine"}
    prompt = next(node for node in patched["nodes"] if node["type"] == "DenoLTXPromptGuide")
    assert prompt["inputs"][2]["link"] is None
    assert prompt["widgets_values"][2] == 12
    video = next(node for node in patched["nodes"] if node["type"] == "VHS_VideoCombine")
    assert video["outputs"][0]["links"] is None
    assert patched["links"] == []
