from __future__ import annotations

import json
from pathlib import Path

from tools.production_goal_gap_audit import audit_production_goal, write_reports


def test_production_goal_gap_audit_tracks_modular_and_region_scope(tmp_path: Path) -> None:
    plan = {
        "static_assets": {
            "ui_hud": {"category": "ui"},
            "bg_menu": {"category": "background"},
        },
        "animated_assets": {"fish_carp_swim": {"category": "fish_sprite"}},
        "modular_fish_breeding": {
            "body_groups": {
                "carp_like": {},
                "minnow_like": {},
                "catfish_like": {},
            }
        },
        "future_region_expansion": {
            "regions": {
                "equatorial": {},
                "mid_latitude": {},
                "polar": {},
            }
        },
    }
    (tmp_path / "art_sources").mkdir(parents=True)
    (tmp_path / "art_sources" / "PRODUCTION_ASSET_PLAN.json").write_text(
        json.dumps(plan), encoding="utf-8"
    )
    sprites_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites"
    sprites_dir.mkdir(parents=True)
    (sprites_dir / "ASSET_MANIFEST.json").write_text(
        json.dumps(
            {
                "assets": {
                    **{f"fish_asset_{index}": f"res://assets/sprites/fish/fish_asset_{index}.json" for index in range(11)},
                    **{f"fish_mid_latitude_species_{index}_swim": f"res://assets/sprites/fish/fish_mid_latitude_species_{index}_swim.json" for index in range(2)},
                }
            }
        ),
        encoding="utf-8",
    )
    maps_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "maps"
    tiles_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "tilesets"
    maps_dir.mkdir(parents=True)
    tiles_dir.mkdir(parents=True)
    (maps_dir / "fishery_overworld_tilemap_v01.json").write_text("{}", encoding="utf-8")
    (tiles_dir / "map_tiles.png").write_bytes(b"png")

    audit = audit_production_goal(tmp_path)
    by_key = {item["key"]: item for item in audit["requirements"]}

    assert by_key["A06B_modular_breeding_plan"]["status"] == "planned"
    assert by_key["A06B_modular_breeding_assets"]["status"] == "missing"
    assert by_key["A11_fish_individual_data"]["status"] == "missing"
    assert by_key["A13_region_expansion_plan"]["status"] == "planned"
    assert by_key["A13_region_expansion_assets"]["status"] == "missing"
    assert "2 regional runtime sprite assets" in by_key["A06_fish_runtime_set"]["evidence"]
    assert audit["complete"] is False

    json_path, md_path = write_reports(audit, tmp_path / "reports")
    assert json_path.exists()
    assert "A06B_modular_breeding_assets" in md_path.read_text(encoding="utf-8")


def test_production_goal_gap_audit_recognizes_4x_region_scaffolds(tmp_path: Path) -> None:
    plan = {
        "static_assets": {
            **{
                f"region_{region_key}_map_v01": {
                    "category": "tilemap_json",
                    "godot_output": f"godot_fishing_aquarium/assets/maps/region_{region_key}_map_v01.json",
                }
                for region_key in ["equatorial", "mid_latitude", "polar"]
            },
            **{
                f"region_{region_key}_fish_catalog_v01": {
                    "category": "fish_catalog_metadata",
                    "godot_output": f"godot_fishing_aquarium/assets/data/regions/{region_key}_fish_catalog_v01.json",
                }
                for region_key in ["equatorial", "mid_latitude", "polar"]
            },
        },
        "animated_assets": {},
        "future_region_expansion": {
            "regions": {
                "equatorial": {},
                "mid_latitude": {},
                "polar": {},
            }
        },
    }
    (tmp_path / "art_sources").mkdir(parents=True)
    (tmp_path / "art_sources" / "PRODUCTION_ASSET_PLAN.json").write_text(json.dumps(plan), encoding="utf-8")
    sprites_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites"
    maps_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "maps"
    sprites_dir.mkdir(parents=True)
    maps_dir.mkdir(parents=True)
    (sprites_dir / "ASSET_MANIFEST.json").write_text(json.dumps({"assets": {}}), encoding="utf-8")
    (maps_dir / "fishery_overworld_tilemap_v27.json").write_text(
        json.dumps({"width": 72, "height": 29}),
        encoding="utf-8",
    )
    for region_key in ["equatorial", "mid_latitude", "polar"]:
        (maps_dir / f"region_{region_key}_map_v01.json").write_text(
            json.dumps(
                {
                    "region_key": region_key,
                    "width": 144,
                    "height": 58,
                    "region_expansion": {"area_multiplier": 4},
                }
            ),
            encoding="utf-8",
        )
    catalog_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "data" / "regions"
    catalog_dir.mkdir(parents=True)
    for region_key in ["equatorial", "mid_latitude", "polar"]:
        (catalog_dir / f"{region_key}_fish_catalog_v01.json").write_text(
            json.dumps(
                {
                    "region_key": region_key,
                    "species": [{"species_id": f"{region_key}_{index}"} for index in range(5)],
                }
            ),
            encoding="utf-8",
        )

    audit = audit_production_goal(tmp_path)
    by_key = {item["key"]: item for item in audit["requirements"]}

    assert by_key["A13_region_expansion_plan"]["status"] == "partial"
    assert "6 region asset cards" in by_key["A13_region_expansion_plan"]["evidence"]
    assert by_key["A13_region_expansion_assets"]["status"] == "partial"
    assert "3/3 regional 4x maps" in by_key["A13_region_expansion_assets"]["evidence"]
    assert "min area ratio 4.00x" in by_key["A13_region_expansion_assets"]["evidence"]
    assert "3/3 regional fish catalogs" in by_key["A13_region_expansion_assets"]["evidence"]
    assert audit["summary"]["regional_base_map_area"] == 2088
    assert audit["summary"]["regional_4x_scaffold_maps"] == 3
    assert audit["summary"]["regional_min_area_multiplier"] == 4.0
    assert audit["summary"]["future_region_asset_cards"] == 6
    assert audit["summary"]["regional_species_catalogs"] == 3
    assert audit["summary"]["regional_species_scaffold_count"] == 15
    assert audit["summary"]["regional_catalog_sprite_references"] == 0


def test_production_goal_gap_audit_recognizes_complete_regional_runtime_assets(tmp_path: Path) -> None:
    regions = ["equatorial", "mid_latitude", "polar"]
    plan = {
        "static_assets": {
            **{
                f"region_{region_key}_map_v01": {
                    "category": "tilemap_json",
                    "godot_output": f"godot_fishing_aquarium/assets/maps/region_{region_key}_map_v01.json",
                }
                for region_key in regions
            },
            **{
                f"region_{region_key}_fish_catalog_v01": {
                    "category": "fish_catalog_metadata",
                    "godot_output": f"godot_fishing_aquarium/assets/data/regions/{region_key}_fish_catalog_v01.json",
                }
                for region_key in regions
            },
        },
        "animated_assets": {},
        "future_region_expansion": {
            "shared_requirements": {"minimum_unique_species_per_region": 5},
            "regions": {region_key: {} for region_key in regions},
        },
    }
    (tmp_path / "art_sources").mkdir(parents=True)
    (tmp_path / "art_sources" / "PRODUCTION_ASSET_PLAN.json").write_text(json.dumps(plan), encoding="utf-8")
    sprites_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites"
    fish_dir = sprites_dir / "fish"
    maps_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "maps"
    catalog_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "data" / "regions"
    fish_dir.mkdir(parents=True)
    maps_dir.mkdir(parents=True)
    catalog_dir.mkdir(parents=True)
    manifest = {}
    (maps_dir / "fishery_overworld_tilemap_v27.json").write_text(
        json.dumps({"width": 72, "height": 29}),
        encoding="utf-8",
    )
    for region_key in regions:
        (maps_dir / f"region_{region_key}_map_v01.json").write_text(
            json.dumps({"region_key": region_key, "width": 144, "height": 58, "region_expansion": {"area_multiplier": 4}}),
            encoding="utf-8",
        )
        species = []
        for index in range(5):
            species_id = f"{region_key}_{index}"
            species.append(
                {
                    "species_id": species_id,
                    "asset_key": f"fish_{species_id}_swim",
                    "turn_asset_key": f"fish_{species_id}_turn",
                    "fight_asset_key": f"fish_{species_id}_fight",
                }
            )
            for suffix in ["swim", "turn", "fight"]:
                key = f"fish_{species_id}_{suffix}"
                meta_name = f"{key}.json"
                png_name = f"{key}.png"
                manifest[key] = f"res://assets/sprites/fish/{meta_name}"
                (fish_dir / meta_name).write_text(
                    json.dumps({"path": f"res://assets/sprites/fish/{png_name}"}),
                    encoding="utf-8",
                )
                (fish_dir / png_name).write_bytes(b"png")
        (catalog_dir / f"{region_key}_fish_catalog_v01.json").write_text(
            json.dumps({"region_key": region_key, "species": species}),
            encoding="utf-8",
        )
    (sprites_dir / "ASSET_MANIFEST.json").write_text(json.dumps(manifest), encoding="utf-8")

    audit = audit_production_goal(tmp_path)
    by_key = {item["key"]: item for item in audit["requirements"]}

    assert by_key["A06_fish_runtime_set"]["status"] == "complete"
    assert by_key["A13_region_expansion_assets"]["status"] == "complete"
    assert "45/45 catalog sprite references resolve" in by_key["A13_region_expansion_assets"]["evidence"]
    assert audit["summary"]["regional_catalog_sprite_references_ready"] == 45


def test_production_goal_gap_audit_recognizes_complete_modular_part_profiles(tmp_path: Path) -> None:
    groups = ["carp_like", "minnow_like", "catfish_like"]
    plan = {
        "static_assets": {},
        "animated_assets": {},
        "modular_fish_breeding": {"body_groups": {group: {} for group in groups}},
        "future_region_expansion": {"regions": {}},
    }
    (tmp_path / "art_sources").mkdir(parents=True)
    (tmp_path / "art_sources" / "PRODUCTION_ASSET_PLAN.json").write_text(json.dumps(plan), encoding="utf-8")
    sprites_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites"
    sprites_dir.mkdir(parents=True)
    (sprites_dir / "ASSET_MANIFEST.json").write_text(json.dumps({"assets": {}}), encoding="utf-8")

    def entries(group: str, layer: str, count: int) -> list[dict[str, str]]:
        result = []
        for index in range(count):
            name = f"{layer}_{index}_v01.png"
            godot_file = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "modular" / group / name
            source_file = tmp_path / "art_sources" / "generated" / "fish" / "modular" / group / name
            godot_file.parent.mkdir(parents=True, exist_ok=True)
            source_file.parent.mkdir(parents=True, exist_ok=True)
            godot_file.write_bytes(b"png")
            source_file.write_bytes(b"png")
            result.append(
                {
                    "path": f"res://assets/sprites/fish/modular/{group}/{name}",
                    "source_path": f"art_sources/generated/fish/modular/{group}/{name}",
                }
            )
        return result

    for group in groups:
        profile = {
            "body_group": group,
            "layers": {
                **{f"base_swim_{index}": item for index, item in enumerate(entries(group, "base_swim", 1))},
                **{f"mask_{index}": item for index, item in enumerate(entries(group, "mask", 4))},
                **{f"tail_{index}": item for index, item in enumerate(entries(group, "tail", 3))},
                **{f"fin_{index}": item for index, item in enumerate(entries(group, "fin", 3))},
                **{f"shine_{index}": item for index, item in enumerate(entries(group, "shine", 3))},
                **{f"patterns_{index}": item for index, item in enumerate(entries(group, "patterns", 5))},
            },
        }
        profile_path = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "modular" / group / "modular_profile.json"
        profile_path.write_text(json.dumps(profile), encoding="utf-8")

    audit = audit_production_goal(tmp_path)
    by_key = {item["key"]: item for item in audit["requirements"]}

    assert by_key["A06B_modular_breeding_assets"]["status"] == "complete"
    assert "3/3 modular body groups" in by_key["A06B_modular_breeding_assets"]["evidence"]
    assert audit["summary"]["modular_body_groups_ready"] == 3
    assert audit["summary"]["modular_part_assets"] == 57
    assert audit["summary"]["modular_source_part_assets"] == 57


def test_production_goal_gap_audit_recognizes_complete_breeding_ui_flow(tmp_path: Path) -> None:
    plan = {
        "static_assets": {},
        "animated_assets": {},
        "modular_fish_breeding": {"body_groups": {"carp_like": {}, "minnow_like": {}, "catfish_like": {}}},
        "future_region_expansion": {"regions": {}},
    }
    (tmp_path / "art_sources").mkdir(parents=True)
    (tmp_path / "art_sources" / "PRODUCTION_ASSET_PLAN.json").write_text(json.dumps(plan), encoding="utf-8")
    sprites_dir = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites"
    scripts_dir = tmp_path / "godot_fishing_aquarium" / "scripts"
    (scripts_dir / "assets").mkdir(parents=True)
    (scripts_dir / "data").mkdir(parents=True)
    sprites_dir.mkdir(parents=True)
    (sprites_dir / "ASSET_MANIFEST.json").write_text(json.dumps({"assets": {}}), encoding="utf-8")
    (scripts_dir / "assets" / "ModularFishRenderer.gd").write_text("", encoding="utf-8")
    (scripts_dir / "data" / "FishIndividual.gd").write_text("", encoding="utf-8")
    (scripts_dir / "data" / "FishSpecies.gd").write_text("", encoding="utf-8")
    (scripts_dir / "breeding").mkdir(parents=True)
    (scripts_dir / "breeding" / "BreedingManager.gd").write_text("", encoding="utf-8")
    (scripts_dir / "Main.gd").write_text(
        "\n".join(
            [
                "--fish-individual-save-smoke",
                "--breeding-flow-smoke",
                "func breeding_selection_label() -> String:",
                "func breeding_probability_text() -> String:",
                "func aquarium_breeding_summary_lines() -> Array:",
                "draw_modular_fish_layers(preview_rect",
                "N/M 부모 전환 · B 생성 · O 최근 자식 판매",
                "breeding selection label should expose explicit parent slots",
                "breeding preview should carry recombinable genes",
                "breeding flow should track latest offspring for decision actions",
            ]
        ),
        encoding="utf-8",
    )

    audit = audit_production_goal(tmp_path)
    by_key = {item["key"]: item for item in audit["requirements"]}

    assert by_key["A06B_modular_breeding_plan"]["status"] == "complete"
    assert by_key["A11_fish_individual_data"]["status"] == "complete"
    assert "explicit parent/probability/offspring UI smoke covered" in by_key["A06B_modular_breeding_plan"]["evidence"]
