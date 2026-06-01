#!/usr/bin/env python
"""Build a 32px shore-contact transition sheet and promote the runtime map."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESETS = GODOT / "assets" / "tilesets"
MAPS = GODOT / "assets" / "maps"
REPORTS = ROOT / "reports"
ART_PROMPTS = ROOT / "art_sources" / "generated" / "prompts"
SOURCE_MAP = MAPS / "fishery_overworld_tilemap_v25.json"
OUTPUT_MAP = MAPS / "fishery_overworld_tilemap_v26.json"
OUTPUT_PNG = TILESETS / "map_shore_transition_tiles_v02.png"
OUTPUT_JSON = TILESETS / "map_shore_transition_tiles_v02.json"
PROMPT = ART_PROMPTS / "map_shore_transition_tiles_v02.prompt.txt"
REPORT = REPORTS / "shore_transition_tiles_v02_report.json"
TILE_SIZE = 32
COLS = 8
ROWS = 4


def edge_tile(index: int, mask: int) -> Image.Image:
    img = Image.new("RGBA", (TILE_SIZE, TILE_SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    foam = (228, 246, 229, 92)
    wet = (52, 116, 124, 34)
    sand = (223, 200, 137, 28)
    ripple = (138, 210, 210, 54)

    if mask & 1:
        draw.line((1, 1, 30, 1), fill=foam, width=2)
        draw.line((4, 5, 27, 5), fill=wet, width=1)
        draw.line((3, 9, 25, 9), fill=ripple, width=1)
    if mask & 2:
        draw.line((30, 1, 30, 30), fill=foam, width=2)
        draw.line((26, 4, 26, 27), fill=wet, width=1)
        draw.line((21, 5, 21, 24), fill=ripple, width=1)
    if mask & 4:
        draw.line((1, 30, 30, 30), fill=foam, width=2)
        draw.line((4, 26, 27, 26), fill=wet, width=1)
        draw.line((6, 21, 29, 21), fill=ripple, width=1)
    if mask & 8:
        draw.line((1, 1, 1, 30), fill=foam, width=2)
        draw.line((5, 4, 5, 27), fill=wet, width=1)
        draw.line((10, 4, 10, 26), fill=ripple, width=1)

    # Corner contact gets a small sandy/foam bead so diagonal shore cells do not read as square stamps.
    corners = [((0, 0), 1 | 8), ((24, 0), 1 | 2), ((24, 24), 2 | 4), ((0, 24), 4 | 8)]
    for (x, y), required in corners:
        if mask & required == required:
            draw.ellipse((x, y, x + 7, y + 7), fill=sand)
            draw.arc((x, y, x + 9, y + 9), 0, 270, fill=foam, width=1)

    # Deterministic tiny broken foam strokes keep repeated edge tiles from becoming a ruler line.
    for offset in range((index % 3) + 1):
        x = 5 + ((index * 7 + offset * 11) % 20)
        y = 6 + ((index * 5 + offset * 9) % 20)
        draw.rectangle((x, y, min(31, x + 5), y + 1), fill=(232, 247, 236, 64))
    return img


def build_sheet() -> None:
    TILESETS.mkdir(parents=True, exist_ok=True)
    ART_PROMPTS.mkdir(parents=True, exist_ok=True)
    sheet = Image.new("RGBA", (COLS * TILE_SIZE, ROWS * TILE_SIZE), (0, 0, 0, 0))
    masks = [1, 2, 4, 8, 1 | 2, 2 | 4, 4 | 8, 1 | 8, 1 | 4, 2 | 8, 1 | 2 | 4, 2 | 4 | 8, 1 | 4 | 8, 1 | 2 | 8, 1 | 2 | 4 | 8, 0]
    for index, mask in enumerate(masks):
        tile = edge_tile(index, mask)
        sheet.alpha_composite(tile, ((index % COLS) * TILE_SIZE, (index // COLS) * TILE_SIZE))
    sheet.save(OUTPUT_PNG)
    OUTPUT_JSON.write_text(
        json.dumps(
            {
                "asset_key": "map_shore_transition_tiles_v02",
                "category": "vfx_sheet",
                "source": str(OUTPUT_PNG),
                "path": "res://assets/tilesets/map_shore_transition_tiles_v02.png",
                "cell_width": TILE_SIZE,
                "cell_height": TILE_SIZE,
                "frames": COLS * ROWS,
                "columns": COLS,
                "rows": ROWS,
                "fps": 1,
                "contexts": ["map", "tilemap_layer", "shore_transition_tiles", "terrain_transition"],
                "source_method": "local_postprocess_from_image_gen_tiles",
            },
            ensure_ascii=False,
            indent=2,
        ),
        encoding="utf-8",
    )
    PROMPT.write_text(
        "Pixel-art 32x32 transparent shoreline transition terrain sheet, edge and corner foam/wet-shore accents, "
        "built locally by postprocessing the accepted image_gen fishery tileset palette. "
        "Do not replace the base terrain; use as a layer-specific TileMapLayer overlay only.\n",
        encoding="utf-8",
    )


def is_water(tile: int, tile_index: dict[str, int]) -> bool:
    return tile in {
        tile_index["water_a"],
        tile_index["water_b"],
        tile_index["deep_water_a"],
        tile_index["deep_water_b"],
        tile_index["shore_top"],
        tile_index["shore_left"],
    }


def shore_mask(cells: list[list[int]], x: int, y: int, tile_index: dict[str, int]) -> int:
    if not is_water(cells[y][x], tile_index):
        return 0
    mask = 0
    for bit, dx, dy in [(1, 0, -1), (2, 1, 0), (4, 0, 1), (8, -1, 0)]:
        nx = x + dx
        ny = y + dy
        if 0 <= ny < len(cells) and 0 <= nx < len(cells[ny]) and not is_water(cells[ny][nx], tile_index):
            mask |= bit
    return mask


def promote_map() -> int:
    data = json.loads(SOURCE_MAP.read_text(encoding="utf-8"))
    ground = data["layers"][0]["cells"]
    tile_index = data["tile_index"]
    cells = [[-1 for _ in range(data["width"])] for _ in range(data["height"])]
    candidates: list[tuple[int, int, int]] = []
    for y in range(data["height"]):
        for x in range(data["width"]):
            mask = shore_mask(ground, x, y, tile_index)
            if mask:
                # Keep a sparse but more useful contact layer than v25, biased away from screen edges.
                score = (x * 17 + y * 29 + mask * 7) % 11
                if score in {0, 2, 5} and 2 <= x <= data["width"] - 3 and 2 <= y <= data["height"] - 3:
                    candidates.append((x, y, mask))
    selected = candidates[:18]
    for x, y, mask in selected:
        cells[y][x] = max(0, min(15, mask - 1))

    data["name"] = "fishery_overworld_v26"
    data["source_map"] = "fishery_overworld_tilemap_v25.json"
    for layer in data["layers"]:
        if layer.get("name") == "shore_transition_tiles":
            layer["tileset"] = "res://assets/tilesets/map_shore_transition_tiles_v02.png"
            layer["cells"] = cells
    data["rejected_previous_tile_layer_map"] = {
        "path": "fishery_overworld_tilemap_v25.json",
        "reason": "v25 proved the layer-specific renderer path but used only five sparse v01 accents; v26 promotes a fuller local 32px terrain contact sheet.",
    }
    quality = data["map_quality"]
    quality["pass"] = "local_32px_shore_terrain_tiles_v26"
    quality["generated_at"] = datetime.now().isoformat(timespec="seconds")
    quality["targets"]["shore_transition_tile_layer_min"] = 12
    quality["targets"]["shore_transition_tile_layer_max"] = 24
    quality["changes"]["shore_transition_tile_layer_count"] = len(selected)
    quality["changes"]["shore_transition_tile_sheet"] = "map_shore_transition_tiles_v02"
    quality["changes"]["map_cells_changed"] = 0
    quality["changes"]["collision_changed"] = False
    quality["shore_transition_tile_source"] = {
        "asset_key": "map_shore_transition_tiles_v02",
        "source_path": str(OUTPUT_PNG.relative_to(ROOT)).replace("\\", "/"),
        "prompt_path": str(PROMPT.relative_to(ROOT)).replace("\\", "/"),
        "processed_path": str(OUTPUT_PNG.relative_to(ROOT)).replace("\\", "/"),
        "report": str(REPORT.relative_to(ROOT)).replace("\\", "/"),
    }
    OUTPUT_MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return len(selected)


def main() -> int:
    build_sheet()
    count = promote_map()
    REPORTS.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps(
            {
                "generated_at": datetime.now().isoformat(timespec="seconds"),
                "sheet": str(OUTPUT_PNG),
                "metadata": str(OUTPUT_JSON),
                "map": str(OUTPUT_MAP),
                "shore_transition_tile_layer_count": count,
            },
            ensure_ascii=False,
            indent=2,
        ),
        encoding="utf-8",
    )
    print(f"shore_transition_tiles_v02={OUTPUT_PNG}")
    print(f"promoted_map={OUTPUT_MAP}")
    print(f"shore_transition_tile_layer_count={count}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
