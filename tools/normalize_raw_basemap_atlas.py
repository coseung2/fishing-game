"""Normalize generated raw basemap atlas art into a 256x96 16px Godot atlas."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = ROOT / "art_sources" / "tileset_samples" / "basemap_raw_atlas_art_v01.png"
OUT_ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v01_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v01_16px.json"
TILE = 16
COLS = 16
ROWS = 6


def tile_names() -> list[str]:
    return [
        # Row 1
        "grass_base", "grass_alt", "flower_grass", "tall_grass", "bush",
        "grass_rock", "sparse_grass", "sand_base", "grass_var_08",
        "grass_var_09", "grass_var_10", "sand_var_11", "sand_var_12",
        "grass_var_13", "grass_var_14", "grass_var_15",
        # Row 2
        "path_base", "path_vertical", "path_horizontal", "path_corner_nw",
        "path_corner_ne", "path_corner_sw", "path_corner_se", "path_t",
        "path_cross", "grass_path_edge_09", "grass_path_edge_10",
        "grass_path_edge_11", "dirt_patch_12", "dirt_patch_13",
        "dirt_patch_14", "dirt_patch_15",
        # Row 3
        *[f"water_base_{i:02d}" for i in range(16)],
        # Row 4
        *[f"grass_water_mask_{i:02d}" for i in range(16)],
        # Row 5
        *[f"shallow_deep_mask_{i:02d}" for i in range(16)],
        # Row 6
        "ripple_ring", "bubble", "foam_line", "reed", "cattail",
        "lily_pad", "flower_overlay", "stone_overlay", "water_grass",
        "visible_fish_shadow", "foam_accent", "water_detail_11",
        "water_detail_12", "water_detail_13", "water_detail_14",
        "water_detail_15",
    ]


def main() -> None:
    image = Image.open(SOURCE).convert("RGBA")
    atlas = image.resize((COLS * TILE, ROWS * TILE), Image.Resampling.NEAREST)
    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_ATLAS)
    names = tile_names()
    OUT_META.write_text(
        json.dumps(
            {
                "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
                "atlas": "res://assets/tilesets/basemap_raw_atlas_v01_16px.png",
                "tile_size": TILE,
                "columns": COLS,
                "rows": ROWS,
                "margins": [0, 0],
                "separation": [0, 0],
                "tiles": {name: index for index, name in enumerate(names)},
                "godot_atlas_properties": {
                    "texture_region_size": [16, 16],
                    "margins": [0, 0],
                    "separation": [0, 0],
                    "use_texture_padding": True,
                },
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"size {atlas.size}")


if __name__ == "__main__":
    main()
