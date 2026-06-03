#!/usr/bin/env python3
"""Enhanced map renderer including props, water overlays, simulated water FX, and decor placement."""
import json, math, random, os
from PIL import Image, ImageDraw

WORKROOT = "/mnt/c/Users/심보승/Desktop/Projects/fishing game/.worktrees/map-polish-9phases/godot_fishing_aquarium"
TILEMAP_V28 = f"{WORKROOT}/assets/maps/fishery_overworld_tilemap_v28.json"
TILESET_V08 = f"{WORKROOT}/assets/tilesets/map_tiles_fishery_generated_v08.png"
DECOR_ATLAS = f"{WORKROOT}/assets/decor/map_decor_v01.png"
DECOR_JSON = f"{WORKROOT}/assets/decor/map_decor_v01.json"
OUTPUT_DIR = f"{WORKROOT}/../reports/map_previews"
TILE = 32

# Tile indices (v08)
WATER_TILES = {7, 8, 9, 10, 16}  # water_a/b, deep_water_a/b, water_foam
WATER_TILES_NO_FOAM = {7, 8, 9, 10}
GRASS_TILES = {0, 1, 2, 4, 5, 24}
SAND_TILES = {17}
PATH_TILES = {3, 4, 6, 19}


def load_json(path):
    with open(path) as f:
        return json.load(f)


def render_tile_layer(tileset_img, cells, w_tiles, h_tiles, ts_cols):
    """Render a tile layer from cells[][] to an RGBA image."""
    img = Image.new("RGBA", (w_tiles * TILE, h_tiles * TILE), (0, 0, 0, 0))
    for y in range(min(len(cells), h_tiles)):
        row = cells[y]
        for x in range(min(len(row), w_tiles)):
            val = row[x]
            if val <= 0:
                continue
            sx = (val % ts_cols) * TILE
            sy = (val // ts_cols) * TILE
            tile_px = tileset_img.crop((sx, sy, sx + TILE, sy + TILE))
            img.paste(tile_px, (x * TILE, y * TILE), tile_px)
    return img


def render_full_map():
    """Render the complete map with all layers."""
    tilemap = load_json(TILEMAP_V28)
    tileset = Image.open(TILESET_V08).convert("RGBA")
    decor_atlas = Image.open(DECOR_ATLAS).convert("RGBA")

    w, h = tilemap["width"], tilemap["height"]
    ts_w, ts_h = tileset.size
    ts_cols = ts_w // TILE

    # Layer order: ground -> shore_transition -> transition -> detail
    layers = {l["name"]: l["cells"] for l in tilemap["layers"]}
    ground = layers.get("ground", [])
    shore_trans = layers.get("shore_transition_tiles", [])
    transition = layers.get("transition_tiles", [])
    detail = layers.get("detail_tiles", [])

    # Get ground cell values for reference
    ground_vals = [[ground[y][x] for x in range(w)] for y in range(h)]

    # Build canvas
    canvas = Image.new("RGBA", (w * TILE, h * TILE), (0, 0, 0, 0))

    # 1. Ground layer
    ground_img = render_tile_layer(tileset, ground, w, h, ts_cols)
    canvas = Image.alpha_composite(canvas, ground_img)

    # 2. Shore transition (subtle)
    st_img = render_tile_layer(tileset, shore_trans, w, h, ts_cols)
    # Darken overlay for transitions
    st_img = st_img.point(lambda p: int(p * 0.7) if p > 0 else 0)
    canvas = Image.alpha_composite(canvas, st_img)

    # 3. Transition tiles
    tr_img = render_tile_layer(tileset, transition, w, h, ts_cols)
    tr_img = tr_img.point(lambda p: int(p * 0.65) if p > 0 else 0)
    canvas = Image.alpha_composite(canvas, tr_img)

    # 4. Detail tiles (overlay)
    dt_img = render_tile_layer(tileset, detail, w, h, ts_cols)
    canvas = Image.alpha_composite(canvas, dt_img)

    # 5. Water overlays from tilemap data
    draw_water_overlays(canvas, tilemap)

    # 6. Props from tilemap data
    draw_props(canvas, tilemap)

    # 7. Procedural decor placement based on terrain
    draw_procedural_decor(canvas, ground_vals, decor_atlas)

    return canvas, tilemap


def draw_water_overlays(canvas, tilemap):
    """Draw water overlay sprites from tilemap data."""
    water_overlays = tilemap.get("water_overlays", {})
    if not water_overlays or not isinstance(water_overlays, dict):
        return

    overlay_atlas_path = None
    atlas_regions = {}
    items = []

    if "atlas" in water_overlays:
        overlay_atlas_path = water_overlays["atlas"]
    if "atlas_regions" in water_overlays:
        atlas_regions = water_overlays["atlas_regions"]
    if "items" in water_overlays:
        items = water_overlays["items"]
    elif "overlays" in water_overlays:
        items = water_overlays["overlays"]

    if not overlay_atlas_path or not items:
        return

    # Load overlay atlas from res path
    atlas_file = os.path.basename(overlay_atlas_path)
    atlas_full = f"{WORKROOT}/assets/tilesets/{atlas_file}"
    if not os.path.exists(atlas_full):
        # Try other locations
        atlas_full = f"{WORKROOT}/assets/{atlas_file}"
    if not os.path.exists(atlas_full):
        print(f"  Water overlay atlas not found: {atlas_file}")
        return

    overlay_img = Image.open(atlas_full).convert("RGBA")

    # Parse regions
    regions = {}
    for name, rect in atlas_regions.items():
        regions[name] = (rect[0], rect[1], rect[0] + rect[2], rect[1] + rect[3])

    for item in items:
        kind = item.get("kind", "")
        pos = item.get("position", [0, 0])
        alpha_val = item.get("alpha", 1.0)
        scale = item.get("scale", 1.0)
        z = item.get("z_index", -200)

        if kind not in regions:
            continue

        sx, sy, ex, ey = regions[kind]
        sprite = overlay_img.crop((sx, sy, ex, ey))

        # Apply alpha
        if alpha_val < 1.0:
            r2, g2, b2, a2 = sprite.split()
            a2 = a2.point(lambda p, a=alpha_val: int(p * a))
            sprite = Image.merge("RGBA", (r2, g2, b2, a2))

        # Scale if needed
        if abs(scale - 1.0) > 0.01:
            newsize = (int(sprite.width * scale), int(sprite.height * scale))
            sprite = sprite.resize(newsize, Image.Resampling.NEAREST)

        px, py = pos
        canvas.paste(sprite, (px, py), sprite)


def draw_props(canvas, tilemap):
    """Draw prop sprites from tilemap data."""
    props_data = tilemap.get("props", {})
    if not props_data or not isinstance(props_data, dict):
        return

    atlas_path = props_data.get("atlas", "")
    regions = props_data.get("atlas_regions", {})
    items = props_data.get("items", [])

    if not atlas_path or not items:
        return

    # Load props atlas - handle res:// prefix
    atlas_file = atlas_path.replace("res://", "")
    atlas_full = f"{WORKROOT}/{atlas_file}"
    if not os.path.exists(atlas_full):
        print(f"  Props atlas not found at {atlas_full}, trying assets/...")
        atlas_full = f"{WORKROOT}/assets/{os.path.basename(atlas_path)}"
    if not os.path.exists(atlas_full):
        print(f"  Props atlas NOT FOUND: {atlas_file}")
        return

    props_img = Image.open(atlas_full).convert("RGBA")

    for item in items:
        kind = item.get("kind", "")
        pos = item.get("position", [0, 0])
        scale = item.get("scale", 1.0)

        if kind not in regions:
            continue

        # JSON stores (x, y, w, h) - convert to (x1, y1, x2, y2) for PIL
        sx, sy, sw, sh = regions[kind]
        ex, ey = sx + sw, sy + sh
        if sw <= 0 or sh <= 0:
            print(f"  WARNING: prop '{kind}' has invalid region: {sx},{sy},{sw},{sh}")
            continue
        sprite = props_img.crop((sx, sy, ex, ey))

        if abs(scale - 1.0) > 0.01:
            newsize = (int(sprite.width * scale), int(sprite.height * scale))
            sprite = sprite.resize(newsize, Image.Resampling.NEAREST)

        px, py = pos
        canvas.paste(sprite, (px, py), sprite)


def draw_procedural_decor(canvas, ground_vals, decor_atlas):
    """Place decor sprites on the map based on terrain type and edges."""
    h, w = len(ground_vals), len(ground_vals[0])

    # Build edge mask: cells adjacent to water (N/S/E/W)
    is_water = [[v in WATER_TILES_NO_FOAM for v in row] for row in ground_vals]
    is_grass = [[v in GRASS_TILES for v in row] for row in ground_vals]
    is_path = [[v in PATH_TILES for v in row] for row in ground_vals]

    # Water edge cells (grass/land next to water)
    water_edge = set()
    for y in range(h):
        for x in range(w):
            if is_grass[y][x]:
                for dx, dy in [(0, -1), (0, 1), (-1, 0), (1, 0)]:
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and is_water[ny][nx]:
                        water_edge.add((x, y))
                        break

    # Place shoreline decor on water edge cells
    random.seed(42)
    decor_atlas = decor_atlas.convert("RGBA")
    # small_32x32 section: cols=8, grid starts at (0,0)
    # shoreline props indices 0-14 in the atlas (small section)
    shoreline_props = [
        {"name": "lily_pad", "idx": 0, "w": 32, "h": 32},
        {"name": "lily_pad_flower", "idx": 1, "w": 32, "h": 32},
        {"name": "reed_cluster", "idx": 2, "w": 32, "h": 32},
        {"name": "cattail", "idx": 4, "w": 32, "h": 32},
        {"name": "shore_rock_small", "idx": 6, "w": 32, "h": 32},
        {"name": "waterlily_white", "idx": 9, "w": 32, "h": 32},
        {"name": "waterlily_pink", "idx": 10, "w": 32, "h": 32},
    ]
    grass_props = [
        {"name": "grass_tuft", "idx": 15, "w": 32, "h": 32},
        {"name": "flower_yellow", "idx": 16, "w": 32, "h": 32},
        {"name": "flower_pink", "idx": 17, "w": 32, "h": 32},
        {"name": "flower_white", "idx": 18, "w": 32, "h": 32},
        {"name": "mushroom_red", "idx": 20, "w": 32, "h": 32},
        {"name": "small_bush", "idx": 22, "w": 32, "h": 32},
    ]

    def get_small_sprite(idx, w=32, h=32):
        """Get sprite from decor atlas small section (8 cols)."""
        col = idx % 8
        row = idx // 8
        sx, sy = col * w, row * h
        return decor_atlas.crop((sx, sy, sx + w, sy + h))

    # Place shoreline decor (target ~50 placements on shore edges)
    edge_list = list(water_edge)
    random.shuffle(edge_list)
    placed = 0
    for x, y in edge_list[:80]:
        if random.random() > 0.6:
            continue
        prop = random.choice(shoreline_props)
        sprite = get_small_sprite(prop["idx"])
        px = x * TILE + random.randint(-4, 4)
        py = y * TILE + random.randint(-4, 4)
        canvas.paste(sprite, (px, py), sprite)
        placed += 1
    print(f"  Placed {placed} shoreline decor sprites")

    # Place grass decor (~60 placements)
    grass_cells = [(x, y) for y in range(h) for x in range(w) if is_grass[y][x] and (x, y) not in water_edge]
    random.shuffle(grass_cells)
    placed2 = 0
    for x, y in grass_cells[:150]:
        if random.random() > 0.6:
            continue
        prop = random.choice(grass_props)
        sprite = get_small_sprite(prop["idx"])
        px = x * TILE + random.randint(-4, 4)
        py = y * TILE + random.randint(-4, 4)
        canvas.paste(sprite, (px, py), sprite)
        placed2 += 1
    print(f"  Placed {placed2} grass decor sprites")


def simulate_water_surface(canvas, ground_vals, tilemap):
    """Simulate water surface effects (foam edges, ripple, highlight)."""
    h, w = len(ground_vals), len(ground_vals[0])
    draw = ImageDraw.Draw(canvas, "RGBA")

    is_water = [[v in WATER_TILES for v in row] for row in ground_vals]

    # Foam edges: where grass meets water
    for y in range(h):
        for x in range(w):
            if not is_water[y][x]:
                continue
            # Draw subtle foam stripes on water edges
            for dx, dy in [(0, -1), (0, 1), (-1, 0), (1, 0)]:
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    if ground_vals[ny][nx] in GRASS_TILES or ground_vals[ny][nx] == 3:
                        # Draw foam line at water edge
                        if dy == -1:  # water below grass - top edge
                            draw.rectangle(
                                [x * TILE, y * TILE, (x + 1) * TILE - 1, y * TILE + 3],
                                fill=(224, 250, 244, 140)
                            )
                        elif dy == 1:  # water above grass - bottom edge
                            draw.rectangle(
                                [x * TILE, (y + 1) * TILE - 3, (x + 1) * TILE - 1, (y + 1) * TILE],
                                fill=(224, 250, 244, 120)
                            )
                        if dx == -1:  # water right of grass - left edge
                            draw.rectangle(
                                [x * TILE, y * TILE, x * TILE + 2, (y + 1) * TILE],
                                fill=(224, 250, 244, 100)
                            )
                        elif dx == 1:
                            draw.rectangle(
                                [(x + 1) * TILE - 3, y * TILE, (x + 1) * TILE - 1, (y + 1) * TILE],
                                fill=(224, 250, 244, 100)
                            )

    # Water highlights (diagonal light reflections)
    random.seed(42)
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if not is_water[y][x] or random.random() > 0.15:
                continue
            # Draw small diagonal highlight
            hl_x = x * TILE + random.randint(4, 24)
            hl_y = y * TILE + random.randint(4, 24)
            draw.line(
                [(hl_x, hl_y), (hl_x + 6, hl_y + 6)],
                fill=(255, 255, 255, random.randint(30, 80)),
                width=1
            )

    # Ripple marks (horizontal banding on water)
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if not is_water[y][x] or random.random() > 0.25:
                continue
            rx = x * TILE + random.randint(2, 26)
            ry = y * TILE + random.randint(8, 24)
            draw.line(
                [(rx, ry), (rx + random.randint(12, 24), ry)],
                fill=(255, 255, 255, random.randint(20, 50)),
                width=1
            )


def render_scenes():
    """Render multiple scene views."""
    print("=== Rendering enhanced map composite...")
    canvas, tilemap = render_full_map()

    # Floor water surface effects on top
    ground_vals = [[tilemap["layers"][0]["cells"][y][x] for x in range(tilemap["width"])] for y in range(tilemap["height"])]
    simulate_water_surface(canvas, ground_vals, tilemap)

    os.makedirs(OUTPUT_DIR, exist_ok=True)

    # --- SCENE 1: Full map ---
    full_path = f"{OUTPUT_DIR}/10_full_map_enhanced.png"
    canvas.save(full_path)
    print(f"Full enhanced map: {full_path} ({canvas.size})")

    # --- SCENE 2: Reference view (camera at 1120,480, 1366x768) ---
    cx, cy = 1120, 480
    vw, vh = 1366, 768
    left = max(0, cx - vw // 2)
    top = max(0, cy - vh // 2)
    right = min(canvas.width, left + vw)
    bottom = min(canvas.height, top + vh)
    ref_view = canvas.crop((left, top, right, bottom))

    # 2x upscale for clarity
    ref_big = ref_view.resize((ref_view.width * 2, ref_view.height * 2), Image.Resampling.NEAREST)

    ref_path = f"{OUTPUT_DIR}/11_reference_view_enhanced.png"
    ref_big.save(ref_path)
    print(f"Reference view: {ref_path} ({ref_big.size})")

    # --- SCENE 3: Dock/Pier area (around where pier/dock is) ---
    # The dock is around (150, 120) from props or around tile (4,4) 
    # Let's capture the dock/pier area
    dock_views = [
        # Dock area (props show tackle_stall at 150,120)
        {"name": "12_dock_area", "center": (500, 350), "size": (600, 400)},
        # River/water scene with bridge area
        {"name": "13_river_scene", "center": (1800, 300), "size": (600, 400)},
        # Grassland/path area
        {"name": "14_grassland_path", "center": (700, 150), "size": (600, 400)},
        # Deep water fishing area
        {"name": "15_deep_water", "center": (1700, 700), "size": (600, 400)},
    ]

    for v in dock_views:
        cx2, cy2 = v["center"]
        hs = v["size"][0] // 2
        vs = v["size"][1] // 2
        l = max(0, cx2 - hs)
        t = max(0, cy2 - vs)
        r = min(canvas.width, cx2 + hs)
        b = min(canvas.height, cy2 + vs)
        scene = canvas.crop((l, t, r, b))
        scene_big = scene.resize((scene.width * 2, scene.height * 2), Image.Resampling.NEAREST)
        path = f"{OUTPUT_DIR}/{v['name']}.png"
        scene_big.save(path)
        print(f"{v['name']}: {path} ({scene_big.size})")

    # --- SCENE 4: Overview with viewport overlay ---
    overview = canvas.copy()
    draw = ImageDraw.Draw(overview)
    draw.rectangle([left, top, right, bottom], outline=(255, 255, 0, 255), width=3)
    draw.line([cx - 20, cy, cx + 20, cy], fill=(255, 0, 0, 255), width=2)
    draw.line([cx, cy - 20, cx, cy + 20], fill=(255, 0, 0, 255), width=2)
    ov_path = f"{OUTPUT_DIR}/16_overview_viewport.png"
    overview.save(ov_path)
    print(f"Overview with viewport: {ov_path}")

    print("\n=== All scenes rendered! ===")


if __name__ == "__main__":
    render_scenes()
