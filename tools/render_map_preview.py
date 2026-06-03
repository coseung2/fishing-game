#!/usr/bin/env python3
"""Render the v28 tilemap + decor + overlays as a composite screenshot."""

import json, math, os
from PIL import Image, ImageDraw

# Paths
WORKROOT = "/mnt/c/Users/심보승/Desktop/Projects/fishing game/.worktrees/map-polish-9phases/godot_fishing_aquarium"
TILEMAP_PATH = f"{WORKROOT}/assets/maps/fishery_overworld_tilemap_v28.json"
TILESET_PATH = f"{WORKROOT}/assets/tilesets/map_tiles_fishery_generated_v08.png"
DECOR_ATLAS_PATH = f"{WORKROOT}/assets/decor/map_decor_v01.png"
DECOR_JSON_PATH = f"{WORKROOT}/assets/decor/map_decor_v01.json"
OUTPUT_DIR = f"{WORKROOT}/../reports/map_previews"
TILE = 32

# Palette (v08, from reference-screen-spec.md)
PALETTE = {
    "GRASS_LIGHT": (0x52, 0xC9, 0x4A),
    "GRASS_MID": (0x2F, 0xA8, 0x3A),
    "GRASS_DARK": (0x1F, 0x7A, 0x32),
    "GRASS_LIME": (0x86, 0xE3, 0x5C),
    "GRASS_DEEP": (0x15, 0x60, 0x26),
    "WATER_LIGHT": (0x74, 0xD7, 0xC7),
    "WATER_MID": (0x38, 0xAE, 0xB5),
    "WATER_DEEP": (0x1B, 0x72, 0x8D),
    "WATER_FOAM": (0xE0, 0xFA, 0xF4),
    "PATH_LIGHT": (0xEA, 0xD1, 0x9A),
    "PATH_DARK": (0xB8, 0x9B, 0x6A),
    "PATH_BROWN": (0x8B, 0x6B, 0x42),
    "BRIDGE_WOOD": (0x9B, 0x76, 0x53),
    "BRIDGE_RAIL": (0xC4, 0xA2, 0x78),
    "PLAZA": (0xD9, 0xC7, 0xA6),
    "SHADOW": (0x00, 0x00, 0x00),
}
PALETTE_RGB = set(PALETTE.values())

# Water tile indices
WATER_TILES = {7, 8, 9, 10, 16}  # water_a, water_b, deep_water_a, deep_water_b, water_foam
# Decor-friendly water tiles
WATER_DECOR_TILES = {7, 8, 9, 10}  # exclude foam for decor placement


def load_tilemap():
    with open(TILEMAP_PATH) as f:
        return json.load(f)


def load_tileset():
    return Image.open(TILESET_PATH)


def load_decor_atlas():
    return Image.open(DECOR_ATLAS_PATH)


def load_decor_json():
    with open(DECOR_JSON_PATH) as f:
        return json.load(f)


def get_tile_rect(tile_idx, atlas_w):
    """Get pixel rect for a tile in the tileset atlas (8 columns)."""
    cols = atlas_w // TILE
    x = (tile_idx % cols) * TILE
    y = (tile_idx // cols) * TILE
    return (x, y, x + TILE, y + TILE)


def render_full_map(tilemap, tileset_img, decor_atlas, decor_json):
    """Render the complete tilemap to a full image."""
    w_tiles = tilemap["width"]
    h_tiles = tilemap["height"]
    tile_idx = tilemap["tile_index"]
    idx_to_name = {v: k for k, v in tile_idx.items()}

    # Create canvas
    img_w = w_tiles * TILE
    img_h = h_tiles * TILE
    canvas = Image.new("RGBA", (img_w, img_h), (0, 0, 0, 0))

    # Build tile lookup: name -> index
    name_to_idx = tile_idx

    # Collect all layers
    layers = {l["name"]: l["cells"] for l in tilemap["layers"]}

    ts_w, ts_h = tileset_img.size
    ts_cols = ts_w // TILE  # Should be 8

    def draw_layer(layer_name, cells, alpha=255):
        nonlocal canvas
        layer_img = Image.new("RGBA", (img_w, img_h), (0, 0, 0, 0))
        for y in range(min(len(cells), h_tiles)):
            row = cells[y]
            for x in range(min(len(row), w_tiles)):
                val = row[x]
                if val <= 0:
                    continue
                # Get tile rect from tileset
                sx = (val % ts_cols) * TILE
                sy = (val // ts_cols) * TILE
                if sx + TILE > ts_w or sy + TILE > ts_h:
                    continue
                tile_px = tileset_img.crop((sx, sy, sx + TILE, sy + TILE))
                if alpha < 255:
                    r, g, b, a = tile_px.split()
                    
                    a = a.point(lambda p, a=alpha: int(p * a / 255))
                    tile_px = Image.merge("RGBA", (r, g, b, a))
                layer_img.paste(tile_px, (x * TILE, y * TILE), tile_px)
        canvas = Image.alpha_composite(canvas, layer_img)

    # Draw layers in order (back to front)
    draw_layer("ground", layers.get("ground", []))
    draw_layer("shore_transition_tiles", layers.get("shore_transition_tiles", []), alpha=200)
    draw_layer("transition_tiles", layers.get("transition_tiles", []), alpha=180)
    draw_layer("detail_tiles", layers.get("detail_tiles", []), alpha=220)

    return canvas


def render_reference_view(canvas, tilemap):
    """Crop to the reference view area centered on (1120, 480)."""
    view_w = 1366
    view_h = 768
    cx, cy = 1120, 480

    left = cx - view_w // 2
    top = cy - view_h // 2
    right = left + view_w
    bottom = top + view_h

    # Clamp to canvas bounds
    left = max(0, left)
    top = max(0, top)
    right = min(canvas.width, right)
    bottom = min(canvas.height, bottom)

    return canvas.crop((left, top, right, bottom)), (left, top)


def add_decor_to_view(view_img, decor_img, decor_data, view_origin):
    """Add decor sprites from Phase 4/5 atlas on top of the view."""
    # The decor_json has sections for small_32x32 and large_64x64
    # We need the decor PLACEMENT data... which isn't in this JSON.
    # The decor JSON only describes the atlas, not placement.
    # Placement is in the GDScript (DecorV01.gd) as world coordinates.
    # Let's look for any decor placement data...
    pass
    return view_img


def add_ui_chrome(canvas, tilemap):
    """Add mockup UI elements to show what the final scene looks like."""
    # Create a semi-transparent overlay for UI positions
    pass


def describe_tilemap(tilemap):
    """Print analysis of tilemap composition."""
    layers = {l["name"]: l["cells"] for l in tilemap["layers"]}
    total = 0
    for name, cells in layers.items():
        non_zero = sum(1 for row in cells for v in row if v > 0)
        total_cells = len(cells) * len(cells[0])
        print(f"  Layer '{name}': {non_zero}/{total_cells} non-zero ({non_zero*100//total_cells}%)")
        total += non_zero

    # Ground tile distribution
    ground = layers.get("ground", [])
    tile_counts = {}
    for row in ground:
        for v in row:
            tile_counts[v] = tile_counts.get(v, 0) + 1
    
    print(f"\n  Ground tile distribution (top 15):")
    for val, count in sorted(tile_counts.items(), key=lambda x: -x[1])[:15]:
        print(f"    tile {val}: {count} cells")


def main():
    print("=== Loading data...")
    tilemap = load_tilemap()
    tileset_img = load_tileset()
    decor_atlas = load_decor_atlas()
    decor_json = load_decor_json()

    print(f"Map: {tilemap['width']}x{tilemap['height']} tiles ({tilemap['width']*TILE}x{tilemap['height']*TILE}px)")
    print(f"Tileset: {tileset_img.size}")
    print(f"Decor atlas: {decor_atlas.size}")

    print("\n=== Layer analysis:")
    describe_tilemap(tilemap)

    print("\n=== Rendering full map...")
    canvas = render_full_map(tilemap, tileset_img, decor_atlas, decor_json)
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    full_path = f"{OUTPUT_DIR}/01_full_map.png"
    canvas.save(full_path)
    print(f"Full map saved: {full_path} ({canvas.size})")

    print("\n=== Cropping reference view (center 2180,1400, 1366x768)...")
    view, origin = render_reference_view(canvas, tilemap)
    view_path = f"{OUTPUT_DIR}/02_reference_view.png"
    view.save(view_path)
    print(f"Reference view saved: {view_path} ({view.size}, origin={origin})")

    # Also save a 2x upscaled view for clarity
    view_big = view.resize((view.width * 2, view.height * 2), Image.Resampling.NEAREST)
    view_big_path = f"{OUTPUT_DIR}/03_reference_view_2x.png"
    view_big.save(view_big_path)
    print(f"2x view saved: {view_big_path}")

    # Also render just the 'interesting' area - the main fishing area with water
    # The reference view is at (2180, 1400) - check if that's in bounds
    print(f"\\nMap world size: {canvas.size}")
    print(f"Reference camera center: (1120, 480)")
    
    # Alternative: show a wider overview with reference area highlighted
    overview = canvas.copy()
    draw = ImageDraw.Draw(overview)
    # Draw reference viewport rectangle
    cx, cy = 1120, 480
    vw, vh = 1366, 768
    draw.rectangle([cx-vw//2, cy-vh//2, cx+vw//2, cy+vh//2], outline=(255, 255, 0, 255), width=3)
    # Draw center crosshair
    draw.line([cx-20, cy, cx+20, cy], fill=(255, 0, 0, 255), width=2)
    draw.line([cx, cy-20, cx, cy+20], fill=(255, 0, 0, 255), width=2)
    overview_path = f"{OUTPUT_DIR}/04_overview_with_viewport.png"
    overview.save(overview_path)
    print(f"Overview with viewport: {overview_path}")

    print("\n=== Done! ===")

if __name__ == "__main__":
    main()
