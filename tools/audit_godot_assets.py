#!/usr/bin/env python
"""Audit Godot sprite metadata and report placeholder/RunPod asset status."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT_ROOT = ROOT / "godot_fishing_aquarium"
DEFAULT_MANIFEST = GODOT_ROOT / "assets" / "sprites" / "ASSET_MANIFEST.json"


def res_to_path(res_path: str) -> Path:
    if res_path.startswith("res://"):
        return GODOT_ROOT / res_path.removeprefix("res://")
    return Path(res_path)


def classify_source(metadata: dict) -> str:
    sources = [str(item).replace("\\", "/").lower() for item in metadata.get("source_frames", [])]
    if any("generated_placeholder" in item for item in sources):
        return "placeholder"
    if any("outputs/runpod" in item or "outputs/ltx" in item for item in sources):
        return "runpod_raw"
    if sources:
        return "raw_frames"
    return "unknown"


def audit_asset(asset_key: str, metadata_res_path: str) -> dict:
    metadata_path = res_to_path(metadata_res_path)
    item = {
        "asset_key": asset_key,
        "metadata": metadata_res_path,
        "metadata_exists": metadata_path.exists(),
        "png_exists": False,
        "expected_size": None,
        "actual_size": None,
        "frames": 0,
        "columns": 0,
        "fps": 0,
        "source_type": "missing",
        "status": "missing_metadata",
        "warnings": [],
    }
    if not metadata_path.exists():
        return item

    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    png_path = res_to_path(str(metadata.get("path", "")))
    item["png_exists"] = png_path.exists()
    item["frames"] = int(metadata.get("frames", 0))
    item["columns"] = int(metadata.get("columns", 0))
    item["fps"] = int(metadata.get("fps", 0))
    item["source_type"] = classify_source(metadata)
    cell_width = int(metadata.get("cell_width", 0))
    cell_height = int(metadata.get("cell_height", 0))
    rows = int(metadata.get("rows", 1))
    columns = int(metadata.get("columns", max(1, item["frames"])))
    item["expected_size"] = [cell_width * columns, cell_height * rows]

    if not png_path.exists():
        item["status"] = "missing_png"
        return item

    with Image.open(png_path) as image:
        item["actual_size"] = list(image.size)
    if item["actual_size"] != item["expected_size"]:
        item["warnings"].append("png size does not match metadata cell/columns/rows")
    if item["source_type"] == "placeholder":
        item["warnings"].append("placeholder asset; replace with RunPod raw frame output")
    item["status"] = "ok" if not item["warnings"] else "warning"
    return item


def write_reports(items: list[dict], report_dir: Path) -> tuple[Path, Path]:
    report_dir.mkdir(parents=True, exist_ok=True)
    json_path = report_dir / "godot_asset_audit.json"
    md_path = report_dir / "godot_asset_audit.md"
    json_path.write_text(json.dumps({"assets": items}, ensure_ascii=False, indent=2), encoding="utf-8")

    lines = ["# Godot Asset Audit", "", "| asset_key | status | source | png | warnings |", "|---|---|---|---|---|"]
    for item in items:
        warning_text = "<br>".join(item["warnings"]) if item["warnings"] else "-"
        lines.append(
            f"| {item['asset_key']} | {item['status']} | {item['source_type']} | {item['png_exists']} | {warning_text} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return json_path, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit Godot sprite assets and metadata.")
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--reports", default=str(ROOT / "reports"))
    parser.add_argument("--fail-on-placeholder", action="store_true", help="Exit non-zero when any manifest asset is still a placeholder.")
    args = parser.parse_args()

    manifest_path = Path(args.manifest)
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    items = [audit_asset(key, value) for key, value in manifest.items()]
    json_path, md_path = write_reports(items, Path(args.reports))
    print(f"asset_audit_json={json_path}")
    print(f"asset_audit_md={md_path}")
    if any(item["status"].startswith("missing") for item in items):
        return 1
    if args.fail_on_placeholder and any(item["source_type"] == "placeholder" for item in items):
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
