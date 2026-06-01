from __future__ import annotations

import json
import zipfile
from pathlib import Path

from tools.export_runpod_custom_nodes_bundle import export_bundle, write_reports


def test_export_bundle_includes_candidate_plugin_files(tmp_path: Path) -> None:
    repair = tmp_path / "repair.json"
    repair.write_text(
        json.dumps({"nodes": [{"candidate_plugins": ["comfyui-deno-custom-nodes"]}]}),
        encoding="utf-8",
    )
    plugin = tmp_path / "custom_nodes" / "comfyui-deno-custom-nodes"
    plugin.mkdir(parents=True)
    (plugin / "__init__.py").write_text("NODE_CLASS_MAPPINGS = {}\n", encoding="utf-8")
    (plugin / "requirements.txt").write_text("pillow\n", encoding="utf-8")
    pycache = plugin / "__pycache__"
    pycache.mkdir()
    (pycache / "ignored.pyc").write_bytes(b"cache")

    report = export_bundle(tmp_path / "custom_nodes", repair, tmp_path / "out")

    assert report["passed"] is True
    assert report["plugin_count"] == 1
    assert report["included_files"] == 2
    with zipfile.ZipFile(report["zip"]) as archive:
        names = set(archive.namelist())
    assert "comfyui-deno-custom-nodes/__init__.py" in names
    assert "comfyui-deno-custom-nodes/requirements.txt" in names
    assert "comfyui-deno-custom-nodes/__pycache__/ignored.pyc" not in names
    assert "RUNPOD_CUSTOM_NODES_README.md" in names


def test_write_reports_mentions_zip_and_requirements(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "repair_guide": "reports/runpod_environment_repair_guide.json",
        "custom_nodes_root": "F:/AI/ComfyUI/custom_nodes",
        "output_dir": "runpod_jobs/custom_nodes",
        "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip",
        "plugins": [
            {
                "plugin": "comfyui-deno-custom-nodes",
                "source_exists": True,
                "included_files": 10,
                "requirements": ["requirements.txt"],
            }
        ],
        "plugin_count": 1,
        "included_files": 10,
        "passed": True,
    }

    json_path, md_path = write_reports(report, tmp_path / "bundle.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Custom Nodes Bundle" in text
    assert "runpod_custom_nodes.zip" in text
    assert "requirements.txt" in text
