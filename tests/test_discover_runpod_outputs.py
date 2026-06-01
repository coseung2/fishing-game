from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

from tools.discover_runpod_outputs import discover, write_reports


def make_png(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.new("RGBA", (8, 8), (255, 0, 0, 255)).save(path)


def test_discovery_ranks_ready_required_source(tmp_path: Path) -> None:
    empty = tmp_path / "empty"
    ready = tmp_path / "download"
    empty.mkdir()
    for index in range(4):
        make_png(ready / "outputs" / "ltx" / "raw" / "bobber_bite" / f"frame_{index:04d}.png")

    report = discover([empty, ready])

    assert report["found_any_required"] is True
    assert report["best_source"] == str(ready)
    assert report["sources"][0]["ready_required"] == 1


def test_discovery_report_includes_import_command(tmp_path: Path) -> None:
    ready = tmp_path / "download"
    for index in range(4):
        make_png(ready / "outputs" / "ltx" / "raw" / "aquarium_prop" / f"frame_{index:04d}.png")

    report = discover([ready])
    json_path, md_path = write_reports(report, tmp_path / "discovery.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["best_source"] == str(ready)
    assert "runpod_to_godot_assets.py" in text
    assert "aquarium_plant_idle" in text


def test_discovery_reports_unmatched_png_directories(tmp_path: Path) -> None:
    source = tmp_path / "download"
    for index in range(3):
        make_png(source / "ComfyUI" / "output" / "unrelated_render" / f"frame_{index:04d}.png")

    report = discover([source])
    _, md_path = write_reports(report, tmp_path / "discovery.json")

    text = md_path.read_text(encoding="utf-8")
    assert report["found_any_required"] is False
    assert report["sources"][0]["top_png_directories"][0]["count"] == 3
    assert "PNG Folders That Did Not Match Required Keywords" in text
    assert "unrelated_render" in text
    assert "No plausible near-miss candidates" in text


def test_discovery_reports_nearest_required_asset_candidates(tmp_path: Path) -> None:
    source = tmp_path / "download"
    for index in range(3):
        make_png(source / "ComfyUI" / "output" / "bobber_preview_only" / f"frame_{index:04d}.png")
    for index in range(5):
        make_png(source / "ComfyUI" / "output" / "plant_frames" / f"frame_{index:04d}.png")

    report = discover([source])
    _, md_path = write_reports(report, tmp_path / "discovery.json")

    candidates = report["sources"][0]["nearest_asset_candidates"]
    assert candidates["bobber_basic_bite"][0]["directory"].endswith("bobber_preview_only")
    assert candidates["bobber_basic_bite"][0]["score"] > 0
    assert "bobber_bite" in candidates["bobber_basic_bite"][0]["missing_keywords"]
    text = md_path.read_text(encoding="utf-8")
    assert "Nearest Required-Asset Candidates" in text
    assert "bobber_preview_only" in text


def test_discovery_does_not_surface_zero_score_nearest_candidates(tmp_path: Path) -> None:
    source = tmp_path / "download"
    for index in range(3):
        make_png(source / "ComfyUI" / "output" / "totally_unrelated" / f"frame_{index:04d}.png")

    report = discover([source])

    candidates = report["sources"][0]["nearest_asset_candidates"]
    assert candidates["bobber_basic_bite"] == []
    assert candidates["aquarium_plant_idle"] == []
    assert candidates["char_player_cast"] == []
