#!/usr/bin/env python
"""Extract 16 shoreline transition candidates from the generated raster source sheet."""

from __future__ import annotations

import json
from collections import deque
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_sources" / "tileset_samples" / "basemap_shoreline_transition_art_v01.png"
PROMPT = ROOT / "art_sources" / "tileset_samples" / "basemap_shoreline_transition_art_v01.prompt.txt"
OUT = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "basemap_shoreline_transition_v01_16px.png"
META = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "basemap_shoreline_transition_v01_16px.json"
PREVIEW = ROOT / "reports" / "basemap_shoreline_transition_v01_contact.png"
REPORT = ROOT / "reports" / "basemap_shoreline_transition_v01_report.json"
TILE_SIZE = 16
EXPECTED_TILES = 16


TILE_NAMES = [
    "shore_soft_n",
    "shore_soft_n_reed",
    "shore_foam_n",
    "shore_inner_ne",
    "shore_inner_sw",
    "shore_outer_ne",
    "shore_outer_se",
    "shore_diagonal_ne",
    "shore_island_large",
    "shore_island_small",
    "shore_diagonal_sw",
    "shore_diagonal_se",
    "shore_channel_left",
    "shore_curve_bulge",
    "shore_slope_ne",
    "shore_slope_sw",
]


def is_colored(pixel: tuple[int, int, int, int]) -> bool:
    r, g, b, a = pixel
    if a < 32:
        return False
    # Generated checker background is near white/grey; shoreline art is saturated green/teal.
    return max(r, g, b) - min(r, g, b) > 34 and not (r > 218 and g > 218 and b > 218)


def find_components(image: Image.Image) -> list[tuple[int, int, int, int, int]]:
    px = image.load()
    width, height = image.size
    seen: set[tuple[int, int]] = set()
    components: list[tuple[int, int, int, int, int]] = []
    for y in range(height):
        for x in range(width):
            if (x, y) in seen or not is_colored(px[x, y]):
                continue
            queue = deque([(x, y)])
            seen.add((x, y))
            min_x = max_x = x
            min_y = max_y = y
            count = 0
            while queue:
                cx, cy = queue.popleft()
                count += 1
                min_x = min(min_x, cx)
                max_x = max(max_x, cx)
                min_y = min(min_y, cy)
                max_y = max(max_y, cy)
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if nx < 0 or ny < 0 or nx >= width or ny >= height or (nx, ny) in seen:
                        continue
                    if is_colored(px[nx, ny]):
                        seen.add((nx, ny))
                        queue.append((nx, ny))
            if count >= 10_000:
                pad = 3
                components.append(
                    (
                        max(0, min_x - pad),
                        max(0, min_y - pad),
                        min(width, max_x + pad + 1),
                        min(height, max_y + pad + 1),
                        count,
                    )
                )
    return components


def main() -> int:
    source = Image.open(SOURCE).convert("RGBA")
    components = find_components(source)
    components = sorted(components, key=lambda box: (box[1], box[0]))[:EXPECTED_TILES]
    if len(components) != EXPECTED_TILES:
        raise RuntimeError(f"expected {EXPECTED_TILES} tiles, found {len(components)}")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    PREVIEW.parent.mkdir(parents=True, exist_ok=True)
    atlas = Image.new("RGBA", (EXPECTED_TILES * TILE_SIZE, TILE_SIZE), (0, 0, 0, 0))
    contact = Image.new("RGBA", (EXPECTED_TILES * 64, 64), (0, 0, 0, 0))
    tile_entries: dict[str, int] = {}
    boxes = []
    for index, box in enumerate(components):
        x0, y0, x1, y1, count = box
        crop = source.crop((x0, y0, x1, y1))
        tile = crop.resize((TILE_SIZE, TILE_SIZE), Image.Resampling.LANCZOS)
        atlas.alpha_composite(tile, (index * TILE_SIZE, 0))
        contact.alpha_composite(tile.resize((64, 64), Image.Resampling.NEAREST), (index * 64, 0))
        tile_entries[TILE_NAMES[index]] = index
        boxes.append({"name": TILE_NAMES[index], "source_box": [x0, y0, x1, y1], "colored_pixels": count})

    atlas.save(OUT)
    contact.save(PREVIEW)
    prompt_text = PROMPT.read_text(encoding="utf-8") if PROMPT.exists() else ""
    META.write_text(
        json.dumps(
            {
                "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
                "prompt": str(PROMPT.relative_to(ROOT)).replace("\\", "/"),
                "atlas": "res://assets/tilesets/basemap_shoreline_transition_v01_16px.png",
                "tile_size": TILE_SIZE,
                "columns": EXPECTED_TILES,
                "rows": 1,
                "margins": [0, 0],
                "separation": [0, 0],
                "tiles": tile_entries,
                "godot_atlas_properties": {
                    "texture_region_size": [TILE_SIZE, TILE_SIZE],
                    "margins": [0, 0],
                    "separation": [0, 0],
                    "use_texture_padding": True,
                },
                "notes": "Candidate image-generated shoreline transition row; not promoted to runtime atlas yet.",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    REPORT.write_text(
        json.dumps(
            {
                "source_size": list(source.size),
                "output": str(OUT.relative_to(ROOT)).replace("\\", "/"),
                "preview": str(PREVIEW.relative_to(ROOT)).replace("\\", "/"),
                "tile_count": len(components),
                "source_boxes": boxes,
                "prompt_excerpt": prompt_text[:400],
                "accepted_for_runtime": False,
                "next_step": "Inspect contact sheet, then selectively promote compatible masks into basemap_raw_atlas_v09.",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"wrote {OUT}")
    print(f"wrote {META}")
    print(f"wrote {PREVIEW}")
    print(f"wrote {REPORT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
