"""Normalize the generated basemap tileset art sheet into a 16px Godot atlas."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = ROOT / "art_sources" / "tileset_samples" / "basemap_tileset_art_sheet_v01.png"
OUT_ATLAS = GODOT / "assets" / "tilesets" / "basemap_tileset_art_v01_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_tileset_art_v01_16px.json"

COLS = 16
ROWS = 6
TILE = 16


def is_dark(pixel: tuple[int, int, int]) -> bool:
    r, g, b = pixel
    return r < 45 and g < 45 and b < 45


def detect_tile_boxes(image: Image.Image) -> list[tuple[int, int, int, int]]:
    """Detect black-bordered tile rectangles in row-major order."""
    rgb = image.convert("RGB")
    w, h = rgb.size
    pix = rgb.load()
    visited: set[tuple[int, int]] = set()
    boxes: list[tuple[int, int, int, int]] = []

    for y in range(h):
        for x in range(w):
            if (x, y) in visited or not is_dark(pix[x, y]):
                continue
            stack = [(x, y)]
            visited.add((x, y))
            xs: list[int] = []
            ys: list[int] = []
            while stack:
                cx, cy = stack.pop()
                xs.append(cx)
                ys.append(cy)
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if not (0 <= nx < w and 0 <= ny < h) or (nx, ny) in visited:
                        continue
                    if is_dark(pix[nx, ny]):
                        visited.add((nx, ny))
                        stack.append((nx, ny))
            if len(xs) < 160:
                continue
            x0, y0, x1, y1 = min(xs), min(ys), max(xs) + 1, max(ys) + 1
            bw, bh = x1 - x0, y1 - y0
            if 35 <= bw <= 120 and 35 <= bh <= 120:
                boxes.append((x0, y0, x1, y1))

    boxes = sorted(boxes, key=lambda box: (box[1], box[0]))
    # Keep the main tile grid and ignore tiny black markers under generated rows.
    boxes = [box for box in boxes if (box[2] - box[0]) > 50 and (box[3] - box[1]) > 50]
    if len(boxes) < COLS * ROWS:
        return fallback_regular_grid_boxes(image)
    return boxes[: COLS * ROWS]


def fallback_regular_grid_boxes(image: Image.Image) -> list[tuple[int, int, int, int]]:
    """Fallback for generated sheets whose black borders are broken by antialiasing."""
    _w, _h = image.size
    x_starts = [24 + i * 96 for i in range(COLS)]
    y_starts = [57, 193, 331, 477, 639, 795]
    boxes: list[tuple[int, int, int, int]] = []
    for y in y_starts:
        for x in x_starts:
            boxes.append((x, y, min(x + 92, image.width), min(y + 110, image.height)))
    return boxes


def tile_names() -> list[str]:
    names: list[str] = []
    names += [
        "grass_base",
        "grass_tuft",
        "grass_flower_white",
        "grass_flower_yellow",
        "grass_tall",
        "grass_daisies",
        "grass_flower_pink",
        "grass_bush",
        "grass_rock",
        "grass_sparse_white",
        "grass_sparse_yellow",
        "grass_flower_cluster",
        "grass_reed_edge",
        "grass_plain_alt",
        "grass_strip",
        "sand_base",
    ]
    names += [
        "dirt_base",
        "dirt_stone",
        "dirt_sprout",
        "path_vertical_left_edge",
        "path_vertical",
        "path_corner_nw",
        "path_corner_ne",
        "path_curve_01",
        "path_curve_02",
        "path_curve_03",
        "path_curve_04",
        "path_curve_05",
        "path_curve_06",
        "path_curve_07",
        "path_strip",
        "path_patch",
    ]
    names += [f"water_shallow_{i:02d}" for i in range(16)]
    names += [f"grass_water_mask_{i:02d}" for i in range(16)]
    names += [f"shallow_deep_mask_{i:02d}" for i in range(16)]
    names += [
        "ripple_ring",
        "bubble",
        "ripple_slash",
        "foam_shore",
        "reed_cluster",
        "cattail_cluster",
        "lily_cluster",
        "flower_white_overlay",
        "flower_pink_overlay",
        "flower_yellow_overlay",
        "rock_overlay",
        "water_rocks_overlay",
        "water_reed_overlay",
        "visible_fish_shadow",
        "foam_line_overlay",
        "lily_pad",
    ]
    return names


def main() -> None:
    source = Image.open(SOURCE).convert("RGBA")
    boxes = detect_tile_boxes(source)
    atlas = Image.new("RGBA", (COLS * TILE, ROWS * TILE), (0, 0, 0, 0))
    for index, box in enumerate(boxes):
        # Crop inside the black border.
        x0, y0, x1, y1 = box
        crop = source.crop((x0 + 3, y0 + 3, x1 - 3, y1 - 3))
        tile = crop.resize((TILE, TILE), Image.Resampling.LANCZOS)
        atlas.alpha_composite(tile, ((index % COLS) * TILE, (index // COLS) * TILE))

    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_ATLAS)

    names = tile_names()
    OUT_META.write_text(
        json.dumps(
            {
                "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
                "atlas": "res://assets/tilesets/basemap_tileset_art_v01_16px.png",
                "tile_size": TILE,
                "columns": COLS,
                "rows": ROWS,
                "tiles": {name: i for i, name in enumerate(names)},
                "notes": "Normalized from generated art sheet; inspect manually before treating as production-ready.",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"tiles {len(boxes)}")


if __name__ == "__main__":
    main()
