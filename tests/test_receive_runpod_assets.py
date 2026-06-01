from __future__ import annotations

import json
from pathlib import Path

from tools.receive_runpod_assets import choose_source, receive_assets, write_reports


def test_choose_source_uses_explicit_path_without_discovery(tmp_path: Path) -> None:
    source = tmp_path / "runpod.zip"

    selected, discovery = choose_source(str(source), roots=[tmp_path / "unused"])

    assert selected == source
    assert discovery["explicit_source"] == str(source)
    assert discovery["best_source"] == str(source)


def test_receive_assets_without_source_can_pass_as_waiting(monkeypatch, tmp_path: Path) -> None:
    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": False, "best_source": "", "sources": []},
    )

    report = receive_assets(roots=[tmp_path], refresh=False)

    assert report["status"] == "no_source"
    assert report["passed"] is True
    assert any(item["asset_key"] == "bobber_basic_bite" for item in report["required_download_rules"])
    assert "download raw PNG outputs" in report["next_action"]


def test_receive_assets_strict_source_fails_when_no_candidate(monkeypatch, tmp_path: Path) -> None:
    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": False, "best_source": "", "sources": []},
    )

    report = receive_assets(roots=[tmp_path], strict_source=True, refresh=False)

    assert report["status"] == "no_source"
    assert report["passed"] is False


def test_receive_assets_runs_pipeline_for_best_source(monkeypatch, tmp_path: Path) -> None:
    source = tmp_path / "download"
    calls: list[dict] = []

    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": True, "best_source": str(source), "sources": []},
    )

    def fake_run_pipeline(selected_source: Path, apply: bool = False, only: str = "", strict: bool = False) -> dict:
        calls.append({"source": selected_source, "apply": apply, "only": only, "strict": strict})
        return {
            "passed": True,
            "import_summary": {
                "missing_required": 0,
                "insufficient_required": 0,
                "quality_failed_required": 0,
                "quality_review_required": 0,
                "source_diagnosis": {"status": "scan_ready", "message": "PNG files were found", "action": "Review matched/min counts below."},
            },
            "steps": [{"name": "import_runpod_outputs", "passed": True, "required": True}],
        }

    monkeypatch.setattr("tools.receive_runpod_assets.run_pipeline", fake_run_pipeline)

    report = receive_assets(roots=[tmp_path], apply=True, strict=True, only="bobber_basic_bite", refresh=False)

    assert report["status"] == "processed"
    assert report["passed"] is True
    assert report["source_diagnosis"]["status"] == "scan_ready"
    assert calls == [{"source": source, "apply": True, "only": "bobber_basic_bite", "strict": True}]


def test_receive_assets_refreshes_goal_reports(monkeypatch, tmp_path: Path) -> None:
    source = tmp_path / "download"
    refresh_commands: list[list[str]] = []

    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": True, "best_source": str(source), "sources": []},
    )

    def fake_run_pipeline(selected_source: Path, apply: bool = False, only: str = "", strict: bool = False) -> dict:
        return {
            "passed": True,
            "import_summary": {"source_diagnosis": {"status": "scan_ready"}},
            "steps": [],
        }

    def fake_run_step(command: list[str], required: bool = False) -> dict:
        refresh_commands.append(command)
        return {
            "command": command,
            "returncode": 0,
            "passed": True,
            "required": required,
            "stdout": "",
            "stderr": "",
        }

    monkeypatch.setattr("tools.receive_runpod_assets.run_pipeline", fake_run_pipeline)
    monkeypatch.setattr("tools.receive_runpod_assets.run_step", fake_run_step)

    report = receive_assets(roots=[tmp_path], apply=True, strict=True, refresh=True)

    assert report["passed"] is True
    assert any("build_runpod_operator_checklist.py" in " ".join(command) for command in refresh_commands)
    assert any("refresh_goal_reports.py" in " ".join(command) for command in refresh_commands)


def test_receive_assets_without_source_refreshes_goal_reports(monkeypatch, tmp_path: Path) -> None:
    refresh_commands: list[list[str]] = []
    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": False, "best_source": "", "sources": []},
    )

    def fake_run_step(command: list[str], required: bool = False) -> dict:
        refresh_commands.append(command)
        return {
            "command": command,
            "returncode": 0,
            "passed": True,
            "required": required,
            "stdout": "",
            "stderr": "",
        }

    monkeypatch.setattr("tools.receive_runpod_assets.run_step", fake_run_step)

    report = receive_assets(roots=[tmp_path], refresh=True)

    assert report["status"] == "no_source"
    assert report["passed"] is True
    assert any("refresh_goal_reports.py" in " ".join(command) for command in refresh_commands)


def test_receive_assets_surfaces_upload_pack_diagnosis(monkeypatch, tmp_path: Path) -> None:
    source = tmp_path / "upload_pack"
    source.mkdir()

    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": True, "best_source": str(source), "sources": []},
    )

    def fake_run_pipeline(selected_source: Path, apply: bool = False, only: str = "", strict: bool = False) -> dict:
        return {
            "passed": False,
            "import_summary": {
                "missing_required": 3,
                "insufficient_required": 0,
                "quality_failed_required": 0,
                "quality_review_required": 0,
                "source_diagnosis": {
                    "status": "upload_pack",
                    "message": "This is the single-file RunPod upload pack.",
                    "action": "Upload this pack to RunPod and run the workflows first.",
                },
            },
            "steps": [{"name": "import_runpod_outputs", "passed": False, "required": True}],
        }

    monkeypatch.setattr("tools.receive_runpod_assets.run_pipeline", fake_run_pipeline)

    report = receive_assets(roots=[tmp_path], apply=True, strict=True, refresh=False)

    assert report["status"] == "failed"
    assert report["source_diagnosis"]["status"] == "upload_pack"
    assert report["next_action"] == "Upload this pack to RunPod and run the workflows first."


def test_receive_assets_surfaces_preview_only_diagnosis(monkeypatch, tmp_path: Path) -> None:
    source = tmp_path / "download"
    source.mkdir()

    monkeypatch.setattr(
        "tools.receive_runpod_assets.discover",
        lambda roots: {"found_any_required": True, "best_source": str(source), "sources": []},
    )

    def fake_run_pipeline(selected_source: Path, apply: bool = False, only: str = "", strict: bool = False) -> dict:
        return {
            "passed": False,
            "import_summary": {
                "missing_required": 3,
                "insufficient_required": 0,
                "quality_failed_required": 0,
                "quality_review_required": 0,
                "source_diagnosis": {
                    "status": "preview_only",
                    "message": "Preview video files were found, but no generated raw PNG frames were found.",
                    "action": "Download/export the ComfyUI raw PNG frame folder from RunPod.",
                    "preview_file_count": 1,
                },
            },
            "steps": [{"name": "import_runpod_outputs", "passed": False, "required": True}],
        }

    monkeypatch.setattr("tools.receive_runpod_assets.run_pipeline", fake_run_pipeline)

    report = receive_assets(roots=[tmp_path], apply=True, strict=True, refresh=False)

    assert report["status"] == "failed"
    assert report["source_diagnosis"]["status"] == "preview_only"
    assert "raw PNG frame folder" in report["next_action"]


def test_write_reports_includes_pipeline_summary(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "status": "processed",
        "passed": True,
        "source": str(tmp_path / "download"),
        "source_diagnosis": {"status": "scan_ready", "message": "PNG files were found", "preview_file_count": 1},
        "applied": True,
        "strict": True,
        "strict_source": False,
        "next_action": "verify",
        "discovery": {"found_any_required": True, "best_source": str(tmp_path / "download"), "sources": []},
        "required_download_rules": [
            {
                "asset_key": "bobber_basic_bite",
                "keywords": ["bobber_bite", "bobber"],
                "min_frames": 4,
                "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
                "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
            }
        ],
        "pipeline": {
            "passed": True,
            "import_summary": {
                "missing_required": 0,
                "insufficient_required": 0,
                "quality_failed_required": 0,
                "quality_review_required": 0,
                "source_diagnosis": {"preview_file_count": 1},
                "required_assets": [
                    {
                        "asset_key": "bobber_basic_bite",
                        "status": "ready",
                        "quality_status": "pass",
                        "matched": 4,
                        "min_frames": 4,
                        "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
                        "next_action": "finalize",
                    }
                ],
            },
            "steps": [{"name": "completion_audit", "passed": True, "required": True}],
        },
        "refresh_steps": [],
    }

    json_path, md_path = write_reports(report, tmp_path / "receiver.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["status"] == "processed"
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Asset Receiver" in text
    assert "Source diagnosis: scan_ready" in text
    assert "Preview video files: 1" in text
    assert "Pipeline overall: PASS" in text
    assert "Required Download Naming Rules" in text
    assert "bobber_bite, bobber" in text
    assert "outputs/ltx/raw/bobber_bite/frame*.png" in text
    assert "Required Asset Status" in text
    assert "bobber_basic_bite" in text
    assert "4/4" in text
    assert "completion_audit" in text


def test_write_reports_labels_no_source_pass_as_waiting(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "status": "no_source",
        "passed": True,
        "source": "",
        "source_diagnosis": {},
        "applied": False,
        "strict": False,
        "strict_source": False,
        "next_action": "Run the RunPod upload pack.",
        "discovery": {"found_any_required": False, "best_source": "", "sources": []},
        "required_download_rules": [
            {
                "asset_key": "char_player_cast",
                "keywords": ["character_cast", "cast"],
                "min_frames": 8,
                "expected_output": "outputs/ltx/raw/character_cast/frame*.png",
                "workflow": "ltx_character_cast_i2v_v03_runpod_safe.json",
            }
        ],
        "pipeline": None,
        "refresh_steps": [],
    }

    _json_path, md_path = write_reports(report, tmp_path / "receiver.json")

    text = md_path.read_text(encoding="utf-8")
    assert "Overall: WAITING" in text
    assert "Overall: PASS" not in text
    assert "Required Download Naming Rules" in text
    assert "char_player_cast" in text


def test_write_reports_lists_near_miss_png_folders(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "status": "no_source",
        "passed": True,
        "source": "",
        "source_diagnosis": {},
        "applied": False,
        "strict": False,
        "strict_source": False,
        "next_action": "Run the RunPod upload pack.",
        "discovery": {
            "found_any_required": False,
            "best_source": "",
            "sources": [
                {
                    "root": str(tmp_path / "outputs"),
                    "recommended": False,
                    "ready_required": 0,
                    "matched_required": 0,
                    "total_pngs": 49,
                    "top_png_directories": [
                        {
                            "directory": str(tmp_path / "outputs" / "old_walk"),
                            "count": 49,
                            "sample": str(tmp_path / "outputs" / "old_walk" / "frame_00001.png"),
                        }
                    ],
                    "nearest_asset_candidates": {
                        "bobber_basic_bite": [],
                        "aquarium_plant_idle": [],
                        "char_player_cast": [],
                    },
                }
            ],
        },
        "required_download_rules": [],
        "pipeline": None,
        "refresh_steps": [],
    }

    _json_path, md_path = write_reports(report, tmp_path / "receiver.json")

    text = md_path.read_text(encoding="utf-8")
    assert "PNG Folders Found But Not Usable Yet" in text
    assert "old_walk" in text
    assert "do not match the required asset keywords" in text
    assert "No plausible near-miss candidates" in text


def test_write_reports_includes_nearest_required_asset_candidates(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "status": "no_source",
        "passed": True,
        "source": "",
        "source_diagnosis": {},
        "applied": False,
        "strict": False,
        "strict_source": False,
        "next_action": "download raw PNG outputs",
        "required_download_rules": [],
        "discovery": {
            "found_any_required": False,
            "best_source": "",
            "sources": [
                {
                    "root": str(tmp_path / "outputs"),
                    "ready_required": 0,
                    "matched_required": 0,
                    "total_pngs": 3,
                    "top_png_directories": [],
                    "nearest_asset_candidates": {
                        "bobber_basic_bite": [
                            {
                                "directory": "outputs/bobber_preview_only",
                                "count": 3,
                                "score": 5,
                                "missing_keywords": ["bobber_bite"],
                            }
                        ]
                    },
                }
            ],
        },
        "pipeline": None,
        "refresh_steps": [],
    }

    _, md_path = write_reports(report, tmp_path / "receiver.json")

    text = md_path.read_text(encoding="utf-8")
    assert "Nearest Required-Asset Candidates" in text
    assert "bobber_preview_only" in text
    assert "bobber_bite" in text
