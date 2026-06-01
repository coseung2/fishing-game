from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import process_static_generated_assets as static_assets


def test_process_grid_asset_creates_resized_sheet_and_metadata(tmp_path: Path, monkeypatch) -> None:
    monkeypatch.setattr(static_assets, "ROOT", tmp_path)
    source = tmp_path / "art_sources" / "generated" / "tilesets" / "tiles.png"
    source.parent.mkdir(parents=True)
    image = Image.new("RGBA", (80, 40), (255, 0, 255, 255))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 19, 19), fill=(30, 180, 60, 255))
    draw.rectangle((20, 0, 39, 19), fill=(40, 120, 220, 255))
    image.save(source)
    spec = {
        "category": "tileset",
        "source_path": "art_sources/generated/tilesets/tiles.png",
        "godot_output": "godot_fishing_aquarium/assets/tilesets/tiles_out.png",
        "metadata_output": "godot_fishing_aquarium/assets/tilesets/tiles_out.json",
        "cell_width": 8,
        "cell_height": 8,
        "columns": 4,
        "rows": 2,
        "contexts": ["map"],
    }
    result = static_assets.process_asset("tiles", spec, True)
    output = tmp_path / "godot_fishing_aquarium" / "assets" / "tilesets" / "tiles_out.png"
    metadata = tmp_path / "godot_fishing_aquarium" / "assets" / "tilesets" / "tiles_out.json"
    assert result.status == "processed"
    assert Image.open(output).size == (32, 16)
    data = json.loads(metadata.read_text(encoding="utf-8"))
    assert data["path"] == "res://assets/tilesets/tiles_out.png"
    assert data["columns"] == 4


def test_missing_source_is_reported(tmp_path: Path, monkeypatch) -> None:
    monkeypatch.setattr(static_assets, "ROOT", tmp_path)
    spec = {
        "category": "background",
        "source_path": "art_sources/generated/backgrounds/missing.png",
        "godot_output": "godot_fishing_aquarium/assets/backgrounds/missing.png",
    }
    result = static_assets.process_asset("missing_bg", spec, False)
    assert result.status == "missing_source"


def test_magenta_grid_inset_is_removed_from_prop_cells(tmp_path: Path, monkeypatch) -> None:
    monkeypatch.setattr(static_assets, "ROOT", tmp_path)
    source = tmp_path / "art_sources" / "generated" / "props" / "props.png"
    source.parent.mkdir(parents=True)
    image = Image.new("RGBA", (20, 10), (255, 0, 255, 255))
    draw = ImageDraw.Draw(image)
    draw.rectangle((2, 2, 7, 7), fill=(180, 90, 30, 255))
    draw.rectangle((12, 2, 17, 7), fill=(40, 120, 220, 255))
    image.save(source)
    spec = {
        "category": "prop_atlas",
        "source_path": "art_sources/generated/props/props.png",
        "godot_output": "godot_fishing_aquarium/assets/props/props_out.png",
        "metadata_output": "godot_fishing_aquarium/assets/props/props_out.json",
        "cell_width": 8,
        "cell_height": 8,
        "columns": 2,
        "rows": 1,
        "cell_inset": 1,
    }
    static_assets.process_asset("props", spec, True)
    output = tmp_path / "godot_fishing_aquarium" / "assets" / "props" / "props_out.png"
    processed = Image.open(output)
    assert processed.getpixel((4, 4))[3] == 255
    opaque_magenta = []
    for y in range(processed.height):
        for x in range(processed.width):
            pixel = processed.getpixel((x, y))
            if pixel[3] > 0 and pixel[0] > 220 and pixel[1] < 80 and pixel[2] > 220:
                opaque_magenta.append(pixel)
    assert opaque_magenta == []


def test_vfx_sheet_category_uses_grid_processing(tmp_path: Path, monkeypatch) -> None:
    monkeypatch.setattr(static_assets, "ROOT", tmp_path)
    source = tmp_path / "art_sources" / "generated" / "vfx" / "vfx.png"
    source.parent.mkdir(parents=True)
    image = Image.new("RGBA", (40, 20), (255, 0, 255, 255))
    draw = ImageDraw.Draw(image)
    draw.ellipse((2, 2, 8, 8), outline=(255, 240, 170, 255), width=2)
    image.save(source)
    spec = {
        "category": "vfx_sheet",
        "source_path": "art_sources/generated/vfx/vfx.png",
        "godot_output": "godot_fishing_aquarium/assets/vfx/vfx_out.png",
        "metadata_output": "godot_fishing_aquarium/assets/vfx/vfx_out.json",
        "cell_width": 8,
        "cell_height": 8,
        "columns": 4,
        "rows": 2,
        "cell_inset": 1,
    }
    result = static_assets.process_asset("vfx", spec, True)
    output = tmp_path / "godot_fishing_aquarium" / "assets" / "vfx" / "vfx_out.png"
    assert result.status == "processed"
    assert Image.open(output).size == (32, 16)


def test_preserve_aspect_centers_trimmed_ui_element(tmp_path: Path, monkeypatch) -> None:
    monkeypatch.setattr(static_assets, "ROOT", tmp_path)
    source = tmp_path / "art_sources" / "generated" / "ui" / "ui.png"
    source.parent.mkdir(parents=True)
    image = Image.new("RGBA", (40, 20), (255, 0, 255, 255))
    draw = ImageDraw.Draw(image)
    draw.rectangle((5, 6, 34, 13), fill=(40, 120, 160, 255))
    image.save(source)
    spec = {
        "category": "ui_grid",
        "source_path": "art_sources/generated/ui/ui.png",
        "godot_output": "godot_fishing_aquarium/assets/ui/ui_out.png",
        "metadata_output": "godot_fishing_aquarium/assets/ui/ui_out.json",
        "cell_width": 20,
        "cell_height": 20,
        "columns": 1,
        "rows": 1,
        "trim_cells": True,
        "preserve_aspect": True,
    }
    static_assets.process_asset("ui", spec, True)
    output = tmp_path / "godot_fishing_aquarium" / "assets" / "ui" / "ui_out.png"
    processed = Image.open(output)
    assert processed.size == (20, 20)
    assert processed.getpixel((0, 0))[3] == 0
    assert processed.getpixel((10, 10))[3] == 255
