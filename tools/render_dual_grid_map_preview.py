"""Render the 16px dual-grid prototype map JSON to a preview PNG."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP_PATH = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
OUT_PATH = ROOT / "reports" / "basemap_mid_lake_preview_v01.png"


def godot_path_to_fs(path: str) -> Path:
    if not path.startswith("res://"):
        raise ValueError(f"expected res:// path, got {path}")
    return GODOT / path.removeprefix("res://")


def draw_props(canvas: Image.Image, data: dict) -> None:
    props = data.get("props", {})
    if not isinstance(props, dict) or not props.get("atlas"):
        return
    atlas = Image.open(godot_path_to_fs(props["atlas"])).convert("RGBA")
    regions = props.get("atlas_regions", {})
    items = props.get("items", [])
    for item in sorted(items, key=lambda p: float(p.get("y_sort", p.get("position", [0, 0])[1]))):
        kind = item.get("kind", "")
        region = regions.get(kind)
        if not region or len(region) < 4:
            continue
        sx, sy, sw, sh = [int(v) for v in region[:4]]
        sprite = atlas.crop((sx, sy, sx + sw, sy + sh))
        scale = float(item.get("scale", 1.0))
        if scale != 1.0:
            sprite = sprite.resize((max(1, int(sw * scale)), max(1, int(sh * scale))), Image.Resampling.NEAREST)
        x, y = [float(v) for v in item.get("position", [0, 0])[:2]]
        px = int(round(x - sprite.width / 2))
        py = int(round(y - sprite.height))
        canvas.alpha_composite(sprite, (px, py))


def apply_repeated_texture_overlay(canvas: Image.Image, layer: dict) -> None:
    overlay_path = layer.get("overlay_texture")
    if not overlay_path:
        return
    overlay = Image.open(godot_path_to_fs(overlay_path)).convert("RGBA")
    strength = float(layer.get("overlay_strength", 0.20))
    scale = layer.get("overlay_world_scale", [overlay.width, overlay.height])
    scale_x = max(1, int(scale[0])) if isinstance(scale, list) and scale else overlay.width
    scale_y = max(1, int(scale[1])) if isinstance(scale, list) and len(scale) > 1 else overlay.height
    px = canvas.load()
    opx = overlay.load()
    for y, row in enumerate(layer.get("cells", [])):
        for x, tile_index in enumerate(row):
            if int(tile_index) < 0:
                continue
            for py in range(16):
                for pxl in range(16):
                    cx = x * 16 + pxl
                    cy = y * 16 + py
                    base = px[cx, cy]
                    ox = int((cx / scale_x) * overlay.width) % overlay.width
                    oy = int((cy / scale_y) * overlay.height) % overlay.height
                    over = opx[ox, oy]
                    alpha = (over[3] / 255.0) * strength
                    if alpha <= 0.0:
                        continue
                    px[cx, cy] = tuple(
                        int(round(base[i] * (1.0 - alpha) + over[i] * alpha)) for i in range(3)
                    ) + (base[3],)


def main() -> None:
    data = json.loads(MAP_PATH.read_text(encoding="utf-8"))
    tile_size = int(data["tile_size"])
    width = int(data["width"])
    height = int(data["height"])
    tileset = Image.open(godot_path_to_fs(data["tileset"])).convert("RGBA")
    columns = tileset.width // tile_size

    canvas = Image.new("RGBA", (width * tile_size, height * tile_size), (0, 0, 0, 0))
    for layer in sorted(data["layers"], key=lambda item: int(item.get("z_index", 0))):
        cells = layer["cells"]
        for y, row in enumerate(cells):
            for x, tile_index in enumerate(row):
                tile_index = int(tile_index)
                if tile_index < 0:
                    continue
                sx = (tile_index % columns) * tile_size
                sy = (tile_index // columns) * tile_size
                tile = tileset.crop((sx, sy, sx + tile_size, sy + tile_size))
                canvas.alpha_composite(tile, (x * tile_size, y * tile_size))
        if layer.get("material") in {"repeated_water_overlay", "repeated_texture_overlay"}:
            apply_repeated_texture_overlay(canvas, layer)

    draw_props(canvas, data)
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(OUT_PATH)
    print(f"wrote {OUT_PATH}")
    print(f"size {canvas.width}x{canvas.height}")


if __name__ == "__main__":
    main()
