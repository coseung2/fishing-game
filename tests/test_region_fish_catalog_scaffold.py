from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CATALOG_ROOT = ROOT / "godot_fishing_aquarium" / "assets" / "data" / "regions"
PROMPT_ROOT = ROOT / "art_sources" / "generated" / "prompts"
REGIONS = ["equatorial", "mid_latitude", "polar"]


def test_region_fish_catalogs_have_current_catalog_and_gene_fields() -> None:
    manifest = json.loads((ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "ASSET_MANIFEST.json").read_text(encoding="utf-8"))
    seen_species_ids: set[str] = set()
    for region_key in REGIONS:
        path = CATALOG_ROOT / f"{region_key}_fish_catalog_v01.json"
        prompt = PROMPT_ROOT / f"region_{region_key}_fish_catalog_v01.prompt.txt"
        catalog = json.loads(path.read_text(encoding="utf-8"))

        assert catalog["region_key"] == region_key
        assert catalog["status"] == "local_species_scaffold"
        assert len(catalog["species"]) >= 5
        assert prompt.exists()
        assert region_key in prompt.read_text(encoding="utf-8")

        for fish in catalog["species"]:
            assert fish["species_id"] not in seen_species_ids
            seen_species_ids.add(fish["species_id"])
            for field in [
                "name",
                "habitats",
                "baits",
                "rarity",
                "value",
                "appeal",
                "color",
                "speed",
                "difficulty",
                "pattern",
                "depth_min",
                "depth_max",
                "body_group",
                "asset_key",
                "turn_asset_key",
                "fight_asset_key",
            ]:
                assert field in fish
            assert fish["depth_min"] < fish["depth_max"]
            assert fish["body_group"] in {"carp_like", "minnow_like", "catfish_like"}
            assert set(fish["genes"].keys()) >= {"body_color", "pattern", "tail_type", "fin_type", "shine"}
            assert fish["asset_status"] == "local_runtime_sprite_set_generated"
            for key_name in ["asset_key", "turn_asset_key", "fight_asset_key"]:
                asset_key = fish[key_name]
                assert asset_key in manifest
                metadata_path = ROOT / "godot_fishing_aquarium" / manifest[asset_key].removeprefix("res://")
                metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
                png_path = ROOT / "godot_fishing_aquarium" / metadata["path"].removeprefix("res://")
                assert metadata["asset_key"] == asset_key
                assert metadata["species_id"] == fish["species_id"]
                assert png_path.exists()


def test_region_fish_catalogs_are_exposed_to_godot_runtime_smoke() -> None:
    data_db = (ROOT / "godot_fishing_aquarium" / "scripts" / "data" / "DataDB.gd").read_text(encoding="utf-8")
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert "REGION_KEYS" in data_db
    assert "get_region_fish_catalog_data" in data_db
    assert "get_all_region_fish_catalogs" in data_db
    assert "DataDBScript.get_all_region_fish_catalogs" in main
    assert "--region-fish-catalog-smoke" in main
    assert "REGION_FISH_CATALOG_SMOKE_OK" in main
