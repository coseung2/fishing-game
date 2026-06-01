from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

from tools.verify_godot_asset_integration import build_report, quoted_keys_from_gd_array, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def write_png(path: Path, size: tuple[int, int] = (8, 8)) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.new("RGBA", size, (255, 0, 0, 255)).save(path)


def test_quoted_keys_from_gd_array_reads_returned_keys() -> None:
    source = 'func vertical_slice_asset_keys() -> Array:\n\treturn ["fish", "bobber"]\n'

    assert quoted_keys_from_gd_array(source, "vertical_slice_asset_keys") == {"fish", "bobber"}


def test_godot_asset_integration_passes_when_manifest_and_code_are_wired(tmp_path: Path) -> None:
    manifest = tmp_path / "ASSET_MANIFEST.json"
    main = tmp_path / "Main.gd"
    asset_db = tmp_path / "AssetDB.gd"
    asset_keys = ["fish_golden_carp_swim", "bobber_basic_bite", "aquarium_plant_idle", "char_player_cast"]
    manifest_data = {}
    for key in asset_keys:
        png = tmp_path / f"{key}.png"
        meta = tmp_path / f"{key}.json"
        write_png(png)
        write_json(
            meta,
            {
                "path": str(png),
                "cell_width": 8,
                "cell_height": 8,
                "rows": 1,
                "columns": 1,
                "frames": 1,
                "fps": 8,
                "source_frames": ["outputs/ltx/raw/test/frame_0000.png"],
            },
        )
        manifest_data[key] = str(meta)
    write_json(manifest, manifest_data)
    main.write_text(
        '''
func vertical_slice_asset_keys() -> Array:
	return ["fish_golden_carp_swim", "bobber_basic_bite", "aquarium_plant_idle", "char_player_cast"]

func use_assets(fish):
	asset_db.get_asset("bobber_basic_bite")
	asset_db.get_asset("aquarium_plant_idle")
	asset_db.get_asset(String(fish.get("asset_key", "")))
	asset_placeholder_keys()
''',
        encoding="utf-8",
    )
    asset_db.write_text(
        '''
const DEFAULT_MANIFEST := {
	"fish_golden_carp_swim": "res://a.json",
	"bobber_basic_bite": "res://b.json",
	"aquarium_plant_idle": "res://c.json",
	"char_player_cast": "res://d.json",
}
const MANIFEST_PATH := "res://assets/sprites/ASSET_MANIFEST.json"
func _asset_manifest():
	if FileAccess.file_exists(MANIFEST_PATH):
		pass
''',
        encoding="utf-8",
    )

    report = build_report(manifest, main, asset_db)

    assert report["passed"] is True
    assert not report["failed_checks"]


def test_godot_asset_integration_fails_when_main_omits_required_key(tmp_path: Path) -> None:
    manifest = tmp_path / "ASSET_MANIFEST.json"
    main = tmp_path / "Main.gd"
    asset_db = tmp_path / "AssetDB.gd"
    write_json(
        manifest,
        {
            "fish_golden_carp_swim": "missing.json",
            "bobber_basic_bite": "missing.json",
            "aquarium_plant_idle": "missing.json",
            "char_player_cast": "missing.json",
        },
    )
    main.write_text(
        '''
func vertical_slice_asset_keys() -> Array:
	return ["fish_golden_carp_swim", "bobber_basic_bite", "aquarium_plant_idle"]
''',
        encoding="utf-8",
    )
    asset_db.write_text(
        '''
const DEFAULT_MANIFEST := {
	"fish_golden_carp_swim": "res://a.json",
	"bobber_basic_bite": "res://b.json",
	"aquarium_plant_idle": "res://c.json",
	"char_player_cast": "res://d.json",
}
const MANIFEST_PATH := "res://assets/sprites/ASSET_MANIFEST.json"
func _asset_manifest():
	if FileAccess.file_exists(MANIFEST_PATH):
		pass
''',
        encoding="utf-8",
    )

    report = build_report(manifest, main, asset_db)

    assert report["passed"] is False
    assert any(item["name"] == "main_vertical_slice_keys_contain_required_assets" for item in report["failed_checks"])


def test_write_godot_asset_integration_report(tmp_path: Path) -> None:
    report = {
        "passed": True,
        "manifest_path": "manifest.json",
        "main_path": "Main.gd",
        "asset_db_path": "AssetDB.gd",
        "checks": [{"name": "ok", "passed": True, "evidence": "file", "detail": "done"}],
        "failed_checks": [],
        "audited_assets": [{"asset_key": "bobber_basic_bite", "status": "ok", "source_type": "runpod_raw", "png_exists": True, "frames": 4}],
    }

    json_path, md_path = write_reports(report, tmp_path / "godot_asset_integration.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    text = md_path.read_text(encoding="utf-8")
    assert "Godot Asset Integration" in text
    assert "bobber_basic_bite" in text
