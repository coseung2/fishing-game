#!/usr/bin/env python
"""Audit current production scope against the full game goal."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]


def read_json(path: Path, default: Any) -> Any:
    if not path.exists():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


def exists_any(paths: list[Path]) -> bool:
    return any(path.exists() for path in paths)


def manifest_asset_map(manifest: dict[str, Any]) -> dict[str, str]:
    raw_assets = manifest.get("assets", manifest)
    result: dict[str, str] = {}
    if not isinstance(raw_assets, dict):
        return result
    for key, value in raw_assets.items():
        if isinstance(value, str):
            result[str(key)] = value
        elif isinstance(value, dict):
            path = value.get("path") or value.get("metadata_path") or value.get("resource")
            if path:
                result[str(key)] = str(path)
    return result


def res_path_exists(root: Path, res_path: str) -> bool:
    if not res_path.startswith("res://"):
        return False
    return (root / "godot_fishing_aquarium" / res_path.removeprefix("res://")).exists()


def regional_runtime_asset_status(root: Path, region_keys: list[str], manifest_assets: dict[str, str]) -> dict[str, Any]:
    catalog_root = root / "godot_fishing_aquarium" / "assets" / "data" / "regions"
    required_fields = ["asset_key", "turn_asset_key", "fight_asset_key"]
    species_count = 0
    referenced_keys = 0
    ready_keys = 0
    missing: list[str] = []
    for region_key in region_keys:
        catalog = read_json(catalog_root / f"{region_key}_fish_catalog_v01.json", {})
        for species in catalog.get("species", []):
            if not isinstance(species, dict):
                continue
            species_count += 1
            for field in required_fields:
                key = str(species.get(field, ""))
                if not key:
                    missing.append(f"{region_key}:{species.get('species_id', '?')}:{field}")
                    continue
                referenced_keys += 1
                meta_res = manifest_assets.get(key, "")
                if not meta_res or not res_path_exists(root, meta_res):
                    missing.append(key)
                    continue
                meta_path = root / "godot_fishing_aquarium" / meta_res.removeprefix("res://")
                meta = read_json(meta_path, {})
                png_res = str(meta.get("path", ""))
                if not res_path_exists(root, png_res):
                    missing.append(key)
                    continue
                ready_keys += 1
    return {
        "species_count": species_count,
        "referenced_keys": referenced_keys,
        "ready_keys": ready_keys,
        "missing": missing,
        "complete": referenced_keys > 0 and ready_keys == referenced_keys and not missing,
    }


def production_ui_status(root: Path, main_source: str) -> dict[str, Any]:
    required_paths = [
        "assets/ui/production/title_lake_bg.png",
        "assets/backgrounds/bg_main_menu_lake_v01.png",
        "assets/ui/production/button_normal.png",
        "assets/ui/production/button_focus.png",
        "assets/ui/production/button_disabled.png",
        "assets/ui/production/panel_dark.png",
        "assets/ui/production/panel_light.png",
        "assets/ui/production/hud_panel.png",
        "assets/ui/production/gauge_frame.png",
        "assets/icons/icons_fishing_gear_v01.png",
        "assets/ui/production/ui_hud_parts_v01.png",
        "assets/ui/production/ui_menu_parts_v01.png",
        "assets/ui/production/ui_collection_parts_v04.png",
        "assets/ui/production/ui_global_chrome_v01.png",
        "assets/ui/production/aquarium_tank_parts_v01.png",
        "assets/props/rod_parts_first_person_v01.png",
        "assets/vfx/bobber_hookset_vfx_v01.png",
        "assets/backgrounds/bg_fishing_lake_v01.png",
        "assets/backgrounds/bg_fishing_river_upper_v01.png",
        "assets/backgrounds/bg_fishing_sea_breakwater_v01.png",
        "assets/backgrounds/bg_aquarium_room_v01.png",
        "assets/ui/production/map_world_bg.png",
        "assets/backgrounds/bg_collection_book_v01.png",
        "assets/sprites/map/map_player_walk_v01.png",
    ]
    missing = [
        rel
        for rel in required_paths
        if not (root / "godot_fishing_aquarium" / rel).exists()
    ]
    required_markers = [
        "const UI_ASSET_PATHS := {",
        "func load_production_ui_assets() -> void:",
        "draw_ui_texture(\"title_bg_generated\"",
        "draw_global_chrome_part(\"bottom_bar\"",
        "draw_hud_part(\"cue_badge\"",
        "--ui-text-fit-smoke",
        "UI_TEXT_FIT_SMOKE_OK",
    ]
    missing_markers = [marker for marker in required_markers if marker not in main_source]
    return {
        "required": len(required_paths),
        "missing": missing,
        "missing_markers": missing_markers,
        "complete": not missing and not missing_markers,
    }


def snapshot_status(root: Path) -> dict[str, Any]:
    main_dir = root / "reports" / "visual_snapshots"
    region_dir = root / "reports" / "visual_snapshots_regions"
    required_main = [
        "01_main_menu.png",
        "02_map.png",
        "03_casting.png",
        "03_hookset.png",
        "04_fight.png",
        "04_reward_cue_map.png",
        "05_aquarium.png",
        "06_collection.png",
        "07_asset_review.png",
    ]
    required_regions = [
        "region_equatorial_map.png",
        "region_mid_latitude_map.png",
        "region_polar_map.png",
    ]

    def ready(path: Path) -> bool:
        return path.exists() and path.stat().st_size > 0

    main_ready = [name for name in required_main if ready(main_dir / name)]
    region_ready = [name for name in required_regions if ready(region_dir / name)]
    return {
        "main_ready": len(main_ready),
        "main_required": len(required_main),
        "region_ready": len(region_ready),
        "region_required": len(required_regions),
        "complete": len(main_ready) == len(required_main) and len(region_ready) == len(required_regions),
    }


def modular_profile_status(root: Path, group_keys: list[str]) -> dict[str, Any]:
    required_layers = {
        "base_swim": 1,
        "mask_": 4,
        "tail_": 3,
        "fin_": 3,
        "shine_": 3,
        "patterns_": 5,
    }
    ready_groups: list[str] = []
    incomplete: list[str] = []
    part_count = 0
    source_part_count = 0

    for group_key in group_keys:
        godot_dir = root / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "modular" / group_key
        source_dir = root / "art_sources" / "generated" / "fish" / "modular" / group_key
        profile_path = godot_dir / "modular_profile.json"
        profile = read_json(profile_path, {})
        layers = profile.get("layers", {})
        group_ready = bool(profile.get("body_group") == group_key and layers)
        for layer_key, minimum in required_layers.items():
            if isinstance(layers, dict):
                entries = [
                    value
                    for key, value in layers.items()
                    if key == layer_key or str(key).startswith(layer_key)
                ]
            else:
                entries = []
            if not isinstance(entries, list) or len(entries) < minimum:
                group_ready = False
                continue
            for entry in entries:
                if not isinstance(entry, dict):
                    group_ready = False
                    continue
                path_value = str(entry.get("path", ""))
                source_value = str(entry.get("source_path", ""))
                if not path_value.startswith("res://"):
                    group_ready = False
                    continue
                png_path = root / "godot_fishing_aquarium" / path_value.removeprefix("res://")
                source_path = root / source_value
                if not png_path.exists():
                    group_ready = False
                else:
                    part_count += 1
                if source_path.exists():
                    source_part_count += 1
                else:
                    group_ready = False
        if group_ready:
            ready_groups.append(group_key)
        else:
            incomplete.append(group_key)

    return {
        "ready_groups": ready_groups,
        "incomplete_groups": incomplete,
        "part_count": part_count,
        "source_part_count": source_part_count,
        "required_layers": required_layers,
    }


def map_area(data: dict[str, Any]) -> int:
    try:
        width = int(data.get("width", 0) or 0)
        height = int(data.get("height", 0) or 0)
    except (TypeError, ValueError):
        return 0
    return width * height


def audit_production_goal(root: Path = ROOT) -> dict[str, Any]:
    plan_path = root / "art_sources" / "PRODUCTION_ASSET_PLAN.json"
    plan = read_json(plan_path, {})
    static_assets = plan.get("static_assets", {})
    animated_assets = plan.get("animated_assets", {})
    future_regions = plan.get("future_region_expansion", {}).get("regions", {})
    modular = plan.get("modular_fish_breeding", {})
    body_groups = modular.get("body_groups", {})

    godot_root = root / "godot_fishing_aquarium"
    asset_manifest = read_json(godot_root / "assets" / "sprites" / "ASSET_MANIFEST.json", {})
    sprite_assets = manifest_asset_map(asset_manifest)
    fish_assets = [key for key in sprite_assets.keys() if str(key).startswith("fish_")]
    regional_sprite_keys = [
        key
        for key in fish_assets
        if any(str(key).startswith(f"fish_{region_key}_") for region_key in ["equatorial", "mid_latitude", "polar"])
    ]

    map_jsons = list((godot_root / "assets" / "maps").glob("*.json"))
    tilesets = list((godot_root / "assets" / "tilesets").glob("*.png"))
    visual_snapshots = list((root / "reports").glob("visual_snapshots_generated_pass_*"))
    main_path = godot_root / "scripts" / "Main.gd"
    main_source = main_path.read_text(encoding="utf-8") if main_path.exists() else ""
    ui_status = production_ui_status(root, main_source)
    snapshots = snapshot_status(root)

    requirements: list[dict[str, Any]] = []

    def add(
        key: str,
        status: str,
        evidence: str,
        next_action: str,
        group: str,
    ) -> None:
        requirements.append(
            {
                "key": key,
                "group": group,
                "status": status,
                "evidence": evidence,
                "next_action": next_action,
            }
        )

    add(
        "A01_screen_ui_assets",
        "complete"
        if ui_status["complete"]
        else ("partial" if any(asset.get("category") in {"ui", "background"} for asset in static_assets.values()) else "missing"),
        f"{ui_status['required'] - len(ui_status['missing'])}/{ui_status['required']} production UI/background/chrome assets exist; text-fit smoke wired"
        if ui_status["complete"]
        else "static asset plan contains UI/background assets"
        if static_assets
        else "no static asset plan",
        "" if ui_status["complete"] else "Keep text-fit smoke active and replace remaining production-facing fallback draw surfaces.",
        "A01",
    )
    shore_v2 = godot_root / "assets" / "tilesets" / "map_shore_transition_tiles_v02.png"
    map_v26 = godot_root / "assets" / "maps" / "fishery_overworld_tilemap_v26.json"
    map_v27 = godot_root / "assets" / "maps" / "fishery_overworld_tilemap_v27.json"
    base_map_area = map_area(read_json(map_v27, {}))
    add(
        "A02_world_map_tilemap",
        "complete" if map_v27.exists() and shore_v2.exists() and snapshots["region_ready"] == snapshots["region_required"] else ("partial" if map_jsons and tilesets else "missing"),
        f"{len(map_jsons)} map JSON files, {len(tilesets)} tileset PNG files; v27 map active; {snapshots['region_ready']}/{snapshots['region_required']} regional map snapshots saved"
        if map_v27.exists() and shore_v2.exists()
        else f"{len(map_jsons)} map JSON files, {len(tilesets)} tileset PNG files; v26 32px shore transition sheet active"
        if shore_v2.exists() and map_v26.exists()
        else f"{len(map_jsons)} map JSON files, {len(tilesets)} tileset PNG files",
        "" if map_v27.exists() and shore_v2.exists() and snapshots["region_ready"] == snapshots["region_required"] else "Continue visual review of v26 shore contacts, then broaden terrain/corner placement if no square artifacts return."
        if shore_v2.exists() and map_v26.exists()
        else "Generate true 32px terrain transition sheet and promote the next runtime map after visual review.",
        "A02",
    )
    required_region_keys = {"equatorial", "mid_latitude", "polar"}
    region_keys = sorted(required_region_keys.intersection(set(future_regions.keys())))
    regional_runtime_status = regional_runtime_asset_status(root, region_keys, sprite_assets)
    regional_runtime_complete = (
        len(region_keys) == len(required_region_keys)
        and regional_runtime_status["species_count"] >= len(required_region_keys) * int(plan.get("future_region_expansion", {}).get("shared_requirements", {}).get("minimum_unique_species_per_region", 5) or 5)
        and regional_runtime_status["complete"]
    )

    add(
        "A06_fish_runtime_set",
        "complete" if regional_runtime_complete and len(fish_assets) >= 10 else ("partial" if len(fish_assets) >= 10 else "missing"),
        f"{len(fish_assets)} fish-related manifest assets; {len(regional_sprite_keys)} regional runtime sprite assets; {regional_runtime_status['ready_keys']}/{regional_runtime_status['referenced_keys']} regional catalog references resolve",
        "" if regional_runtime_complete and len(fish_assets) >= 10 else "Extend from current fixed species sheets to production fish groups and fight-visible variants.",
        "A06",
    )
    modular_renderer = godot_root / "scripts" / "assets" / "ModularFishRenderer.gd"
    fish_individual = godot_root / "scripts" / "data" / "FishIndividual.gd"
    breeding_ui_ready = all(
        marker in main_source
        for marker in [
            "func breeding_selection_label() -> String:",
            "func breeding_probability_text() -> String:",
            "func aquarium_breeding_summary_lines() -> Array:",
            "draw_modular_fish_layers(preview_rect",
            "N/M 부모 전환 · B 생성 · O 최근 자식 판매",
            "breeding selection label should expose explicit parent slots",
            "breeding preview should carry recombinable genes",
            "breeding flow should track latest offspring for decision actions",
        ]
    )
    add(
        "A06B_modular_breeding_plan",
        "complete"
        if body_groups and modular_renderer.exists() and fish_individual.exists() and breeding_ui_ready
        else ("partial" if body_groups and modular_renderer.exists() and fish_individual.exists() else ("planned" if body_groups else "missing")),
        f"{len(body_groups)} modular body groups registered; renderer/data scripts present; explicit parent/probability/offspring UI smoke covered"
        if body_groups and modular_renderer.exists() and fish_individual.exists() and breeding_ui_ready
        else f"{len(body_groups)} modular body groups registered; renderer/data scripts present"
        if body_groups and modular_renderer.exists() and fish_individual.exists()
        else (f"{len(body_groups)} modular body groups registered" if body_groups else "no modular breeding plan"),
        ""
        if body_groups and modular_renderer.exists() and fish_individual.exists() and breeding_ui_ready
        else "Connect modular offspring preview to breeding UI and persisted aquarium individuals.",
        "A06B",
    )
    modular_group_keys = list(body_groups.keys())
    modular_asset_roots = [
        godot_root / "assets" / "sprites" / "fish" / "modular" / group_key
        for group_key in modular_group_keys
    ]
    modular_status = modular_profile_status(root, modular_group_keys)
    modular_ready_groups = modular_status["ready_groups"]
    add(
        "A06B_modular_breeding_assets",
        "complete"
        if modular_group_keys and len(modular_ready_groups) == len(modular_group_keys)
        else ("missing" if not exists_any(modular_asset_roots) else "partial"),
        "no modular fish part directories found"
        if not exists_any(modular_asset_roots)
        else "%d/%d modular body groups have complete local/Godot part profiles; %d Godot parts, %d source parts"
        % (len(modular_ready_groups), len(modular_group_keys), modular_status["part_count"], modular_status["source_part_count"]),
        ""
        if modular_group_keys and len(modular_ready_groups) == len(modular_group_keys)
        else "Generate local Comfy/image_gen-compatible modular masks and overlays for carp_like, minnow_like, and catfish_like.",
        "A06B",
    )
    breeding_scripts = [
        godot_root / "scripts" / "data" / "FishSpecies.gd",
        godot_root / "scripts" / "data" / "FishIndividual.gd",
        godot_root / "scripts" / "breeding" / "BreedingManager.gd",
        godot_root / "scripts" / "assets" / "ModularFishRenderer.gd",
    ]
    species_split_ready = (
        (godot_root / "scripts" / "data" / "FishSpecies.gd").exists()
        and (godot_root / "scripts" / "data" / "FishIndividual.gd").exists()
        and main_source.find("--fish-individual-save-smoke") >= 0
    )
    breeding_flow_ready = species_split_ready and main_source.find("--breeding-flow-smoke") >= 0
    add(
        "A11_fish_individual_data",
        "complete"
        if breeding_flow_ready and breeding_ui_ready
        else ("partial" if breeding_flow_ready or species_split_ready else ("missing" if not exists_any(breeding_scripts) else "partial")),
        "FishSpecies/FishIndividual split with save/load, breeding flow smokes, explicit parent selection, probability hints, and offspring decisions"
        if breeding_flow_ready and breeding_ui_ready
        else "FishSpecies/FishIndividual split with save/load and breeding flow smokes"
        if breeding_flow_ready
        else "FishSpecies/FishIndividual split with save/load smoke"
        if species_split_ready
        else "FishSpecies/FishIndividual/BreedingManager/ModularFishRenderer not found"
        if not exists_any(breeding_scripts)
        else "breeding scripts exist",
        ""
        if breeding_flow_ready and breeding_ui_ready
        else "Polish full breeding UI for explicit parent selection, probability hints, and offspring decisions.",
        "A11",
    )
    add(
        "A12_visual_snapshots",
        "complete" if snapshots["complete"] else ("partial" if visual_snapshots else "missing"),
        f"{snapshots['main_ready']}/{snapshots['main_required']} core screen snapshots and {snapshots['region_ready']}/{snapshots['region_required']} regional map snapshots saved; {len(visual_snapshots)} archived pass directories",
        "" if snapshots["complete"] else "Continue saving snapshots for every production asset integration pass.",
        "A12",
    )
    region_plan_asset_cards = [
        key
        for key, asset in static_assets.items()
        if str(key).startswith("region_")
        and asset.get("category") in {"tilemap_json", "fish_catalog_metadata"}
        and asset.get("godot_output")
    ]
    region_plan_ready = required_region_keys.issubset(set(future_regions.keys())) and len(region_plan_asset_cards) >= len(required_region_keys) * 2
    add(
        "A13_region_expansion_plan",
        "complete" if region_plan_ready and ui_status["complete"] and snapshots["complete"] else ("partial" if region_plan_ready else ("planned" if required_region_keys.issubset(set(future_regions.keys())) else "missing")),
        f"{len(future_regions)} future regions registered; {len(region_plan_asset_cards)} region asset cards"
        if region_plan_asset_cards
        else f"{len(future_regions)} future regions registered",
        ""
        if region_plan_ready and ui_status["complete"] and snapshots["complete"]
        else "Keep A13 gated behind core A01-A12 polish, then replace scaffolds with final region-specific assets."
        if region_plan_ready
        else "Do not start full region expansion until core A01-A12 gates are production-ready; prepare asset cards meanwhile.",
        "A13",
    )
    region_asset_dirs = [
        godot_root / "assets" / "maps" / f"region_{region_key}_map_v01.json"
        for region_key in future_regions.keys()
    ]
    regional_maps = [path for path in region_asset_dirs if path.exists()]
    regional_4x_ready = 0
    regional_area_ratios: list[float] = []
    for path in regional_maps:
        data = read_json(path, {})
        expansion = data.get("region_expansion", {})
        region_area = map_area(data)
        area_ratio = (region_area / base_map_area) if base_map_area and region_area else 0.0
        if area_ratio:
            regional_area_ratios.append(area_ratio)
        metadata_4x = int(expansion.get("area_multiplier", 0) or 0) >= 4
        actual_4x = area_ratio >= 4.0 if base_map_area else metadata_4x
        if metadata_4x and actual_4x and data.get("region_key"):
            regional_4x_ready += 1
    regional_catalog_paths = [
        godot_root / "assets" / "data" / "regions" / f"{region_key}_fish_catalog_v01.json"
        for region_key in future_regions.keys()
    ]
    regional_species_ready = 0
    regional_catalogs_ready = 0
    min_species = int(plan.get("future_region_expansion", {}).get("shared_requirements", {}).get("minimum_unique_species_per_region", 5) or 5)
    for path in regional_catalog_paths:
        data = read_json(path, {})
        species = data.get("species", [])
        if data.get("region_key") and len(species) >= min_species:
            regional_catalogs_ready += 1
            regional_species_ready += len(species)
    add(
        "A13_region_expansion_assets",
        "complete" if regional_maps and regional_catalogs_ready == len(future_regions) and regional_4x_ready == len(future_regions) and regional_runtime_complete else ("missing" if not regional_maps else "partial"),
        "no 4x regional map assets found"
        if not regional_maps
        else f"{regional_4x_ready}/{len(future_regions)} regional 4x maps, min area ratio {min(regional_area_ratios) if regional_area_ratios else 4.0:.2f}x, {regional_catalogs_ready}/{len(future_regions)} regional fish catalogs, and {regional_runtime_status['ready_keys']}/{regional_runtime_status['referenced_keys']} catalog sprite references resolve",
        ""
        if regional_maps and regional_catalogs_ready == len(future_regions) and regional_4x_ready == len(future_regions) and regional_runtime_complete
        else "After core production pass, replace local scaffolds with final region-specific maps, sprite sheets, and first-person backgrounds."
        if regional_maps and regional_catalogs_ready
        else "After core production pass, create mid-latitude 4x map first, then equatorial and polar.",
        "A13",
    )

    status_order = {"missing": 0, "planned": 1, "partial": 2, "complete": 3}
    blockers = [item for item in requirements if item["status"] in {"missing", "planned", "partial"}]
    next_actions = sorted(blockers, key=lambda item: (status_order[item["status"]], item["group"], item["key"]))

    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "plan_path": str(plan_path),
        "complete": not blockers,
        "requirements": requirements,
        "next_actions": next_actions[:8],
        "summary": {
            "static_assets": len(static_assets),
            "animated_assets": len(animated_assets),
            "fish_manifest_assets": len(fish_assets),
            "regional_fish_sprite_assets": len(regional_sprite_keys),
            "map_jsons": len(map_jsons),
            "tilesets": len(tilesets),
            "modular_body_groups": len(body_groups),
            "modular_body_groups_ready": len(modular_ready_groups),
            "modular_part_assets": modular_status["part_count"],
            "modular_source_part_assets": modular_status["source_part_count"],
            "future_regions": len(future_regions),
            "future_region_asset_cards": len(region_plan_asset_cards),
            "regional_base_map_area": base_map_area,
            "regional_4x_scaffold_maps": regional_4x_ready,
            "regional_min_area_multiplier": round(min(regional_area_ratios), 2) if regional_area_ratios else 0,
            "regional_species_catalogs": regional_catalogs_ready,
            "regional_species_scaffold_count": regional_species_ready,
            "regional_catalog_sprite_references": regional_runtime_status["referenced_keys"],
            "regional_catalog_sprite_references_ready": regional_runtime_status["ready_keys"],
            "production_ui_assets_ready": ui_status["required"] - len(ui_status["missing"]),
            "production_ui_assets_required": ui_status["required"],
            "core_visual_snapshots_ready": snapshots["main_ready"],
            "core_visual_snapshots_required": snapshots["main_required"],
            "regional_visual_snapshots_ready": snapshots["region_ready"],
            "regional_visual_snapshots_required": snapshots["region_required"],
        },
    }


def write_reports(audit: dict[str, Any], reports_dir: Path) -> tuple[Path, Path]:
    reports_dir.mkdir(parents=True, exist_ok=True)
    json_path = reports_dir / "production_goal_gap_audit.json"
    md_path = reports_dir / "production_goal_gap_audit.md"
    json_path.write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding="utf-8")

    lines = [
        "# Production Goal Gap Audit",
        "",
        f"- Generated: {audit['generated_at']}",
        f"- Complete: {'YES' if audit['complete'] else 'NO'}",
        "",
        "## Summary",
        "",
    ]
    for key, value in audit["summary"].items():
        lines.append(f"- {key}: {value}")
    lines.extend(
        [
            "",
            "## Requirements",
            "",
            "| Group | Key | Status | Evidence | Next Action |",
            "|---|---|---|---|---|",
        ]
    )
    for item in audit["requirements"]:
        lines.append(
            f"| {item['group']} | {item['key']} | {item['status']} | {item['evidence']} | {item['next_action']} |"
        )
    lines.extend(["", "## Next Actions", ""])
    for index, item in enumerate(audit["next_actions"], start=1):
        lines.append(f"{index}. {item['group']} {item['key']}: {item['next_action']}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return json_path, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit production goal gaps.")
    parser.add_argument("--reports", default=str(ROOT / "reports"))
    args = parser.parse_args()
    audit = audit_production_goal(ROOT)
    json_path, md_path = write_reports(audit, Path(args.reports))
    print(f"production_goal_gap_audit_json={json_path}")
    print(f"production_goal_gap_audit_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
