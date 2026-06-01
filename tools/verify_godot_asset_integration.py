#!/usr/bin/env python
"""Verify that required vertical-slice sprite assets are wired into Godot runtime code."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.audit_godot_assets import DEFAULT_MANIFEST, audit_asset
from tools.verify_vertical_slice_assets import REQUIRED_ASSETS, OPTIONAL_ASSETS


GODOT_ROOT = ROOT / "godot_fishing_aquarium"
MAIN_GD = GODOT_ROOT / "scripts" / "Main.gd"
ASSET_DB_GD = GODOT_ROOT / "scripts" / "assets" / "AssetDB.gd"
DEFAULT_OUTPUT = ROOT / "reports" / "godot_asset_integration.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    parsed = json.loads(path.read_text(encoding="utf-8"))
    return parsed if isinstance(parsed, dict) else {}


def quoted_keys_from_gd_array(source: str, function_name: str) -> set[str]:
    pattern = rf"func\s+{re.escape(function_name)}\s*\([^)]*\)\s*->\s*Array:\s*return\s*\[(.*?)\]"
    match = re.search(pattern, source, flags=re.S)
    if not match:
        return set()
    return set(re.findall(r'"([^"]+)"', match.group(1)))


def default_manifest_keys(asset_db_source: str) -> set[str]:
    match = re.search(r"const\s+DEFAULT_MANIFEST\s*:=\s*\{(.*?)\}\s*const\s+MANIFEST_PATH", asset_db_source, flags=re.S)
    if not match:
        return set()
    return set(re.findall(r'"([^"]+)"\s*:', match.group(1)))


def add_check(checks: list[dict], name: str, passed: bool, evidence: str, detail: str = "") -> None:
    checks.append(
        {
            "name": name,
            "passed": bool(passed),
            "evidence": evidence,
            "detail": detail,
        }
    )


def build_report(manifest_path: Path = DEFAULT_MANIFEST, main_path: Path = MAIN_GD, asset_db_path: Path = ASSET_DB_GD) -> dict:
    manifest = load_json(manifest_path)
    main_source = main_path.read_text(encoding="utf-8") if main_path.exists() else ""
    asset_db_source = asset_db_path.read_text(encoding="utf-8") if asset_db_path.exists() else ""
    required_keys = set(REQUIRED_ASSETS)
    vertical_keys = quoted_keys_from_gd_array(main_source, "vertical_slice_asset_keys")
    asset_db_keys = default_manifest_keys(asset_db_source)
    manifest_keys = set(manifest.keys())
    checks: list[dict] = []

    add_check(
        checks,
        "manifest_contains_required_vertical_assets",
        required_keys.issubset(manifest_keys),
        str(manifest_path),
        f"missing={sorted(required_keys - manifest_keys)}",
    )
    add_check(
        checks,
        "main_vertical_slice_keys_contain_required_assets",
        required_keys.issubset(vertical_keys),
        str(main_path),
        f"missing={sorted(required_keys - vertical_keys)} keys={sorted(vertical_keys)}",
    )
    add_check(
        checks,
        "assetdb_default_manifest_contains_required_assets",
        required_keys.issubset(asset_db_keys),
        str(asset_db_path),
        f"missing={sorted(required_keys - asset_db_keys)} keys={sorted(asset_db_keys)}",
    )
    add_check(
        checks,
        "assetdb_loads_external_manifest",
        'MANIFEST_PATH := "res://assets/sprites/ASSET_MANIFEST.json"' in asset_db_source
        and "FileAccess.file_exists(MANIFEST_PATH)" in asset_db_source,
        str(asset_db_path),
        "AssetDB should prefer the external asset manifest when present.",
    )
    render_needles = {
        "bobber_basic_bite": 'asset_db.get_asset("bobber_basic_bite")',
        "aquarium_plant_idle": 'asset_db.get_asset("aquarium_plant_idle")',
        "fish_runtime_asset_key": 'asset_db.get_asset(String(fish.get("asset_key", "")))',
        "placeholder_telemetry": "asset_placeholder_keys()",
    }
    for name, needle in render_needles.items():
        add_check(
            checks,
            f"main_uses_{name}",
            needle in main_source,
            str(main_path),
            needle,
        )

    audited_assets = []
    for key in sorted(required_keys | set(OPTIONAL_ASSETS)):
        if key in manifest:
            audited_assets.append(audit_asset(key, manifest[key]))
    add_check(
        checks,
        "required_metadata_and_pngs_load",
        all(item.get("metadata_exists") and item.get("png_exists") for item in audited_assets if item.get("asset_key") in required_keys),
        str(manifest_path),
        ", ".join(
            f"{item.get('asset_key')}:{item.get('status')}/{item.get('source_type')}"
            for item in audited_assets
            if item.get("asset_key") in required_keys
        ),
    )

    return {
        "passed": all(item["passed"] for item in checks),
        "required_assets": sorted(required_keys),
        "optional_assets": OPTIONAL_ASSETS,
        "manifest_path": str(manifest_path),
        "main_path": str(main_path),
        "asset_db_path": str(asset_db_path),
        "checks": checks,
        "failed_checks": [item for item in checks if not item["passed"]],
        "audited_assets": audited_assets,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Godot Asset Integration",
        "",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        f"- Manifest: `{report['manifest_path']}`",
        f"- Main: `{report['main_path']}`",
        f"- AssetDB: `{report['asset_db_path']}`",
        "",
        "| check | result | evidence | detail |",
        "|---|---|---|---|",
    ]
    for item in report["checks"]:
        lines.append(
            f"| {item['name']} | {'PASS' if item['passed'] else 'FAIL'} | `{item['evidence']}` | {item.get('detail', '') or '-'} |"
        )
    lines.extend(["", "## Audited Assets", "", "| asset | status | source | png | frames |", "|---|---|---|---|---:|"])
    for item in report["audited_assets"]:
        lines.append(
            f"| {item.get('asset_key', '')} | {item.get('status', '')} | {item.get('source_type', '')} | "
            f"{item.get('png_exists', False)} | {item.get('frames', 0)} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify Godot code and manifest wiring for vertical-slice sprite assets.")
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--main", default=str(MAIN_GD))
    parser.add_argument("--asset-db", default=str(ASSET_DB_GD))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if integration checks fail.")
    args = parser.parse_args()

    report = build_report(Path(args.manifest), Path(args.main), Path(args.asset_db))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"godot_asset_integration_json={json_path}")
    print(f"godot_asset_integration_md={md_path}")
    if args.strict and not report["passed"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
