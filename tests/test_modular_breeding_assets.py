from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MODULAR_ROOT = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "modular"
BODY_GROUPS = ["carp_like", "minnow_like", "catfish_like"]
FISH_INDIVIDUAL = ROOT / "godot_fishing_aquarium" / "scripts" / "data" / "FishIndividual.gd"
FISH_SPECIES = ROOT / "godot_fishing_aquarium" / "scripts" / "data" / "FishSpecies.gd"
MODULAR_RENDERER = ROOT / "godot_fishing_aquarium" / "scripts" / "assets" / "ModularFishRenderer.gd"
BREEDING_MANAGER = ROOT / "godot_fishing_aquarium" / "scripts" / "breeding" / "BreedingManager.gd"
MAIN = ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd"


def test_modular_profiles_have_required_layers_and_gene_mapping() -> None:
    for body_group in BODY_GROUPS:
        profile = json.loads((MODULAR_ROOT / body_group / "modular_profile.json").read_text(encoding="utf-8"))

        assert profile["body_group"] == body_group
        assert profile["canvas"] in ([128, 96], [96, 64])
        for anchor in ["head", "body_center", "tail_joint", "dorsal_fin_joint", "pectoral_fin_joint", "belly_line"]:
            assert anchor in profile["anchors"]

        required_layers = [
            "base_swim",
            "mask_body",
            "mask_belly",
            "mask_fins",
            "mask_tail",
            "patterns_spots",
            "patterns_stripes",
            "patterns_gradient",
            "tail_round",
            "tail_fork",
            "tail_fan",
            "fin_short",
            "fin_long",
            "fin_veil",
            "shine_silver",
            "shine_rainbow",
        ]
        for layer_key in required_layers:
            layer = profile["layers"][layer_key]
            assert (ROOT / "godot_fishing_aquarium" / layer["path"].removeprefix("res://")).exists()
            assert (ROOT / layer["source_path"]).exists()

        assert profile["gene_to_layer"]["pattern"]["spots"] == "patterns_spots"
        assert profile["gene_to_layer"]["tail_type"]["fan"] == "tail_fan"
        assert profile["gene_to_layer"]["fin_type"]["veil"] == "fin_veil"
        assert profile["gene_to_layer"]["shine"]["rainbow"] == "shine_rainbow"
        assert len(profile["palettes"]["body_color"]) >= 5


def test_fish_individual_and_renderer_define_breeding_contract() -> None:
    fish_source = FISH_INDIVIDUAL.read_text(encoding="utf-8")
    species_source = FISH_SPECIES.read_text(encoding="utf-8")
    renderer_source = MODULAR_RENDERER.read_text(encoding="utf-8")
    breeding_source = BREEDING_MANAGER.read_text(encoding="utf-8")
    main_source = MAIN.read_text(encoding="utf-8")

    assert "class_name FishIndividual" in fish_source
    assert "func offspring_with(other: RefCounted" in fish_source
    assert "mutation_flags" in fish_source
    assert "rarity_score" in fish_source
    assert "aquarium_appeal" in fish_source
    assert "func to_dict() -> Dictionary:" in fish_source
    assert "static func from_dict(data: Dictionary) -> RefCounted:" in fish_source

    assert "class_name FishSpecies" in species_source
    assert "const CATALOG_FIELDS" in species_source
    assert "const INDIVIDUAL_FIELDS" in species_source
    assert "static func individual_save_record(fish: Dictionary) -> Dictionary:" in species_source
    assert "static func hydrate_individual(record: Dictionary, catalog: Array) -> Dictionary:" in species_source
    assert "FishSpeciesScript.ensure_catalog_species_ids(fish_catalog)" in main_source
    assert "func ensure_fish_individual_fields(fish: Dictionary) -> Dictionary:" in main_source
    assert "return FishSpeciesScript.individual_save_record(ensure_fish_individual_fields(fish))" in main_source
    assert "return ensure_fish_individual_fields(FishSpeciesScript.hydrate_individual(data, fish_catalog))" in main_source
    assert "--fish-individual-save-smoke" in main_source
    assert "FISH_INDIVIDUAL_SAVE_SMOKE_OK" in main_source
    assert "class_name BreedingManager" in breeding_source
    assert "func compatible_pair(aquarium: Array) -> Array:" in breeding_source
    assert "func selected_pair(aquarium: Array, parent_a_index: int, parent_b_index: int) -> Array:" in breeding_source
    assert "func pair_is_compatible(aquarium: Array, left: int, right: int) -> bool:" in breeding_source
    assert "func offspring_hint(parent_a: Dictionary, parent_b: Dictionary, seed: int) -> Dictionary:" in breeding_source
    assert "func preview_offspring(aquarium: Array, seed: int = 0) -> Dictionary:" in breeding_source
    assert "func preview_selected_offspring(aquarium: Array, parent_a_index: int, parent_b_index: int" in breeding_source
    assert "func breed_pair(parent_a: Dictionary, parent_b: Dictionary" in breeding_source
    assert "var breeding_parent_a_index := 0" in main_source
    assert "var breeding_parent_b_index := 1" in main_source
    assert "func cycle_breeding_parent(slot: int, direction: int) -> void:" in main_source
    assert "func breeding_selection_label() -> String:" in main_source
    assert "func breeding_hint_text() -> String:" in main_source
    assert "func breeding_probability_text() -> String:" in main_source
    assert "func breeding_gene_summary(fish: Dictionary) -> String:" in main_source
    assert "func sell_latest_offspring() -> void:" in main_source
    assert "func offspring_sell_value(fish: Dictionary) -> int:" in main_source
    assert "elif key == KEY_N and view_mode == ViewMode.AQUARIUM:" in main_source
    assert "elif key == KEY_M and view_mode == ViewMode.AQUARIUM:" in main_source
    assert "elif key == KEY_O and view_mode == ViewMode.AQUARIUM:" in main_source
    assert "func aquarium_breeding_summary_lines() -> Array:" in main_source
    assert "부모A %s · 부모B %s" in main_source
    assert "자식 preview %s · 세대 %d · 매력 %.1f+" in main_source
    assert "N/M 부모 전환 · B 생성 · O 최근 자식 판매" in main_source
    assert 'draw_ui_texture("panel_light", rect' in main_source
    assert "func breed_first_compatible_pair() -> void:" in main_source
    assert "--breeding-flow-smoke" in main_source
    assert "BREEDING_FLOW_SMOKE_OK" in main_source

    assert "class_name ModularFishRenderer" in renderer_source
    assert "func get_profile(body_group: String) -> Dictionary:" in renderer_source
    assert "func layer_plan(body_group: String, genes: Dictionary) -> Array:" in renderer_source
    assert "mask_body" in renderer_source
    assert "gene_to_layer" in renderer_source
    assert "func texture_for_layer(body_group: String, layer_key: String) -> Texture2D:" in renderer_source
