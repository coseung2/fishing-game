#!/usr/bin/env python3
"""Process an image-generated overworld tilesheet into Godot-ready PNG assets."""

from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
OUT = GODOT / "assets/tilesets/imagegen_overworld_v01"
ROWS = 8
COLS = 12
TILE = 32
MAGENTA = (255, 0, 255)

TILE_NAMES = """
grass_base_01 grass_base_02 grass_base_03 grass_dark_01 grass_light_01 grass_detail_small grass_detail_medium grass_detail_dense grass_flower_small grass_flower_small_02 reed_edge_overlay dirt_patch_small
dirt_path_center dirt_path_edge_top dirt_path_edge_bottom dirt_path_edge_left dirt_path_edge_right dirt_path_straight_vertical dirt_path_corner_tl dirt_path_corner_tr dirt_path_corner_bl dirt_path_corner_br dirt_path_round_patch_tl dirt_path_round_patch_br
sand_base_01 sand_base_02 wet_sand_01 wet_edge_top wet_edge_bottom foam_edge_top sand_to_grass_transition_top sand_to_grass_transition_bottom sand_to_grass_transition_left sand_to_grass_transition_right sand_base_03 sand_detail_small
shallow_water_01 shallow_water_02 shallow_water_03 shallow_water_04 deep_water_01 deep_water_02 water_detail_ripple water_detail_wave water_detail_rings water_detail_current water_foam_small water_foam_large
shore_top shore_bottom foam_edge_bottom shore_left shore_right shore_inner_tl shore_inner_tr shore_inner_bl shore_inner_br shore_outer_tl shore_outer_tr shore_outer_bl
shore_outer_br wet_edge_left foam_edge_left foam_edge_right shallow_to_deep_top shallow_to_deep_bottom shallow_to_deep_left shallow_to_deep_right shallow_to_deep_outer_tl shallow_to_deep_outer_tr shallow_to_deep_outer_bl shallow_to_deep_outer_br
cliff_top cliff_face cliff_bottom_shadow cliff_corner_outer_tl cliff_corner_outer_tr cliff_corner_outer_bl cliff_corner_outer_br cliff_corner_inner_tl cliff_corner_inner_tr cliff_corner_inner_bl cliff_corner_inner_br cliff_face_dark
dock_plank_center dock_edge_top dock_edge_bottom dock_edge_left dock_edge_right dock_end pier_post_tile pebble_overlay reed_edge_overlay_02 shoreline_grass_overlay lily_pad_tile small_rock_water_edge mud_edge_overlay spare_variation_01
""".split()

CATEGORIES = {
    "grass": ["grass_", "dirt_patch"],
    "path": ["dirt_path"],
    "sand": ["sand_", "wet_sand"],
    "water": ["shallow_water", "deep_water", "water_"],
    "shoreline": ["shore_", "wet_edge", "foam_edge"],
    "water_transition": ["shallow_to_deep"],
    "cliff": ["cliff_"],
    "dock": ["dock_", "bridge_", "pier_"],
    "overlay": ["pebble", "reed", "shoreline_grass", "lily", "small_rock", "mud_edge"],
}


def category_for(name: str) -> str:
    for category, prefixes in CATEGORIES.items():
        if any(name.startswith(prefix) for prefix in prefixes):
            return category
    return "misc"


def is_magenta(pixel: tuple[int, int, int, int], tolerance: int = 42) -> bool:
    r, g, b, _a = pixel
    exactish = abs(r - MAGENTA[0]) <= tolerance and g <= tolerance and abs(b - MAGENTA[2]) <= tolerance
    antialiased_key = r > 180 and b > 150 and g < 150 and abs(r - b) < 120
    return exactish or antialiased_key


def trim_to_content(image: Image.Image) -> Image.Image:
    rgba = image.convert("RGBA")
    pixels = rgba.load()
    xs: list[int] = []
    ys: list[int] = []
    for y in range(rgba.height):
        for x in range(rgba.width):
            if not is_magenta(pixels[x, y]):
                xs.append(x)
                ys.append(y)
    if not xs:
        return rgba
    box = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
    return rgba.crop(box)


def remove_magenta(image: Image.Image) -> Image.Image:
    rgba = image.convert("RGBA")
    out = Image.new("RGBA", rgba.size, (0, 0, 0, 0))
    src = rgba.load()
    dst = out.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            pixel = src[x, y]
            if is_magenta(pixel):
                continue
            dst[x, y] = pixel
    return out


def repair_grid_edges(image: Image.Image) -> Image.Image:
    out = image.convert("RGBA")
    src = out.load()
    for _pass in range(4):
        copy = out.copy()
        dst = copy.load()
        for y in range(TILE):
            for x in range(TILE):
                r, g, b, a = src[x, y]
                near_edge = x < 4 or y < 4 or x >= TILE - 4 or y >= TILE - 4
                guide_pixel = near_edge and a > 0 and (r < 24 and g < 24 and b < 24 or is_magenta((r, g, b, a), 90))
                empty_pixel = near_edge and a == 0
                if not (guide_pixel or empty_pixel):
                    continue
                replacement = None
                for radius in range(1, 6):
                    for yy in range(max(0, y - radius), min(TILE, y + radius + 1)):
                        for xx in range(max(0, x - radius), min(TILE, x + radius + 1)):
                            rr, gg, bb, aa = src[xx, yy]
                            if aa > 0 and not (rr < 24 and gg < 24 and bb < 24):
                                replacement = (rr, gg, bb, aa)
                                break
                        if replacement is not None:
                            break
                    if replacement is not None:
                        break
                if replacement is not None:
                    dst[x, y] = replacement
        out = copy
        src = out.load()
    return out


def cleanup_chroma_noise(image: Image.Image) -> Image.Image:
    out = image.convert("RGBA")
    px = out.load()
    for y in range(TILE):
        for x in range(TILE):
            r, g, b, a = px[x, y]
            magenta_like = a > 0 and r > 170 and b > 140 and g < 155 and abs(r - b) < 130
            if magenta_like or is_magenta((r, g, b, a), 78):
                px[x, y] = (0, 0, 0, 0)
    return repair_grid_edges(out)


def qc_tile(image: Image.Image) -> dict:
    rgba = image.convert("RGBA")
    px = rgba.load()
    magenta_count = 0
    dark_edge_count = 0
    opaque_count = 0
    for y in range(TILE):
        for x in range(TILE):
            r, g, b, a = px[x, y]
            if a > 0:
                opaque_count += 1
            if a > 0 and r > 220 and b > 220 and g < 125:
                magenta_count += 1
            if a > 0 and (x in (0, 1, 30, 31) or y in (0, 1, 30, 31)) and r < 24 and g < 24 and b < 24:
                dark_edge_count += 1
    return {
        "opaque_pixels": opaque_count,
        "magenta_noise_pixels": magenta_count,
        "dark_edge_pixels": dark_edge_count,
        "passes": magenta_count == 0 and dark_edge_count < 10 and opaque_count > 0,
    }


def make_atlas(raw: Image.Image) -> tuple[Image.Image, list[dict]]:
    content = trim_to_content(raw)
    atlas = Image.new("RGBA", (COLS * TILE, ROWS * TILE), (0, 0, 0, 0))
    metadata: list[dict] = []
    cell_w = content.width / COLS
    cell_h = content.height / ROWS
    for index in range(ROWS * COLS):
        row = index // COLS
        col = index % COLS
        x0 = round(col * cell_w)
        y0 = round(row * cell_h)
        x1 = round((col + 1) * cell_w)
        y1 = round((row + 1) * cell_h)
        inset_x = max(1, round((x1 - x0) * 0.035))
        inset_y = max(1, round((y1 - y0) * 0.035))
        tile = content.crop((x0 + inset_x, y0 + inset_y, x1 - inset_x, y1 - inset_y)).resize((TILE, TILE), Image.Resampling.NEAREST)
        tile = remove_magenta(tile)
        tile = cleanup_chroma_noise(tile)
        atlas.paste(tile, (col * TILE, row * TILE))
        name = TILE_NAMES[index]
        category = category_for(name)
        tile_path = OUT / "tileset" / category / f"{name}.png"
        tile_path.parent.mkdir(parents=True, exist_ok=True)
        tile.save(tile_path)
        qc = qc_tile(tile)
        metadata.append(
            {
                "id": index,
                "name": name,
                "category": category,
                "size": [TILE, TILE],
                "atlas_coord": [col, row],
                "path": "res://" + tile_path.relative_to(GODOT).as_posix(),
                "qc": qc,
            }
        )
    return atlas, metadata


def force_directional_shoreline_tiles(atlas: Image.Image, metadata: list[dict]) -> None:
    by_name = {tile["name"]: tile for tile in metadata}

    def get_tile(name: str) -> Image.Image:
        tile = by_name[name]
        col, row = tile["atlas_coord"]
        return atlas.crop((col * TILE, row * TILE, col * TILE + TILE, row * TILE + TILE))

    def put_tile(name: str, image: Image.Image) -> None:
        tile = by_name[name]
        col, row = tile["atlas_coord"]
        category = tile["category"]
        atlas.paste(image, (col * TILE, row * TILE))
        tile_path = OUT / "tileset" / category / f"{name}.png"
        image.save(tile_path)
        tile["qc"] = qc_tile(image)

    shore_top = get_tile("shore_top")
    outer_tl = get_tile("shore_outer_tl")
    inner_tl = get_tile("shore_inner_tl")

    # Canonical naming for lake-water cells:
    # top = land above water, bottom = land below water,
    # left = land left of water, right = land right of water.
    put_tile("shore_top", shore_top)
    put_tile("shore_bottom", ImageOps.flip(shore_top))
    put_tile("shore_right", shore_top.rotate(-90, expand=False))
    put_tile("shore_left", shore_top.rotate(90, expand=False))

    put_tile("shore_outer_tl", outer_tl)
    put_tile("shore_outer_tr", ImageOps.mirror(outer_tl))
    put_tile("shore_outer_bl", ImageOps.flip(outer_tl))
    put_tile("shore_outer_br", ImageOps.flip(ImageOps.mirror(outer_tl)))

    put_tile("shore_inner_tl", inner_tl)
    put_tile("shore_inner_tr", ImageOps.mirror(inner_tl))
    put_tile("shore_inner_bl", ImageOps.flip(inner_tl))
    put_tile("shore_inner_br", ImageOps.flip(ImageOps.mirror(inner_tl)))


def make_tileable_base(image: Image.Image) -> Image.Image:
    src = image.convert("RGBA")
    out = Image.new("RGBA", (TILE, TILE), (55, 166, 182, 255))
    px = out.load()
    sample = src.load()
    for y in range(TILE):
        for x in range(TILE):
            sx = 6 + ((x * 19 + y * 3) % 20)
            sy = 6 + ((y * 17 + x * 5) % 20)
            r, g, b, a = sample[sx, sy]
            if a == 0 or is_magenta((r, g, b, a), 80):
                r, g, b, a = (55, 166, 182, 255)
            px[x, y] = (r, g, b, 255)
    for y in range(4, TILE, 9):
        for x in range((y * 3) % 7, TILE, 11):
            px[x, y] = (119, 207, 213, 255)
            if x + 1 < TILE:
                px[x + 1, y] = (91, 190, 200, 255)
    return out


def sample_color(image: Image.Image, points: list[tuple[int, int]]) -> tuple[int, int, int, int]:
    rgba = image.convert("RGBA")
    total = [0, 0, 0, 0]
    count = 0
    for x, y in points:
        r, g, b, a = rgba.getpixel((x, y))
        if a == 0 or is_magenta((r, g, b, a), 80):
            continue
        total[0] += r
        total[1] += g
        total[2] += b
        total[3] += a
        count += 1
    if count == 0:
        return (60, 170, 185, 255)
    return tuple(v // count for v in total)  # type: ignore[return-value]


def make_clean_corner(base: Image.Image, shore_top: Image.Image, top_side: bool, left_side: bool) -> Image.Image:
	water = base.copy().convert("RGBA")
	land = sample_color(shore_top, [(x, y) for y in range(1, 9) for x in range(4, 28)])
	wet = sample_color(shore_top, [(x, y) for y in range(10, 17) for x in range(4, 28)])
	foam = (221, 238, 222, 255)
	wet_dark = (min(wet[0] + 12, 255), min(wet[1] + 6, 255), max(wet[2] - 12, 0), 255)
	out = water.copy()
	px = out.load()
	shore = 13
	for y in range(TILE):
		for x in range(TILE):
			side_depth = shore - x if left_side else x - (TILE - shore - 1)
			top_depth = shore - y if top_side else y - (TILE - shore - 1)
			near_side_land = side_depth > 0
			near_top_land = top_depth > 0
			if not near_side_land and not near_top_land:
				continue
			side_component = max(side_depth, 0)
			top_component = max(top_depth, 0)
			dist = (side_component * side_component + top_component * top_component) ** 0.5
			edge_depth = max(side_component, top_component)
			if near_side_land and near_top_land:
				if dist > 13.5:
					px[x, y] = land
				elif dist > 10.5:
					px[x, y] = wet
				elif dist > 8.3:
					px[x, y] = foam if (x + y) % 3 != 1 else wet_dark
			else:
				if edge_depth > 9:
					px[x, y] = land
				elif edge_depth > 6:
					px[x, y] = wet
				elif edge_depth > 4:
					px[x, y] = foam if (x + y) % 3 != 0 else wet_dark
	return out


def force_tileable_water_and_corners(atlas: Image.Image, metadata: list[dict]) -> None:
    by_name = {tile["name"]: tile for tile in metadata}

    def get_tile(name: str) -> Image.Image:
        tile = by_name[name]
        col, row = tile["atlas_coord"]
        return atlas.crop((col * TILE, row * TILE, col * TILE + TILE, row * TILE + TILE))

    def put_tile(name: str, image: Image.Image) -> None:
        tile = by_name[name]
        col, row = tile["atlas_coord"]
        category = tile["category"]
        fixed = cleanup_chroma_noise(image)
        atlas.paste(fixed, (col * TILE, row * TILE))
        tile_path = OUT / "tileset" / category / f"{name}.png"
        image.save(tile_path)
        fixed.save(tile_path)
        tile["qc"] = qc_tile(fixed)

    water_base = make_tileable_base(get_tile("shallow_water_02"))
    for name in ["shallow_water_01", "shallow_water_02", "shallow_water_03", "shallow_water_04"]:
        put_tile(name, water_base)

    shore_top = get_tile("shore_top")
    shore_bottom = get_tile("shore_bottom")
    shore_left = get_tile("shore_left")
    shore_right = get_tile("shore_right")
    put_tile("shore_outer_tl", make_clean_corner(water_base, shore_top, True, True))
    put_tile("shore_outer_tr", make_clean_corner(water_base, shore_top, True, False))
    put_tile("shore_outer_bl", make_clean_corner(water_base, shore_top, False, True))
    put_tile("shore_outer_br", make_clean_corner(water_base, shore_top, False, False))


def terrain_sets(metadata: list[dict]) -> dict:
    groups: dict[str, list[str]] = {}
    for tile in metadata:
        groups.setdefault(tile["category"], []).append(tile["name"])
    return {
        "grass_land": groups.get("grass", []),
        "dirt_path": groups.get("path", []),
        "sand_ground": groups.get("sand", []),
        "water": groups.get("water", []),
        "shoreline": groups.get("shoreline", []),
        "shallow_to_deep": groups.get("water_transition", []),
        "cliff_high_wall": groups.get("cliff", []),
        "dock_bridge": groups.get("dock", []),
        "decorative_overlay": groups.get("overlay", []),
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        raise SystemExit("usage: process_generated_overworld_tileset.py RAW_IMAGE.png")
    raw_path = Path(argv[1])
    if not raw_path.exists():
        raise SystemExit(f"missing raw image: {raw_path}")
    raw = Image.open(raw_path).convert("RGBA")
    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / "raw").mkdir(parents=True, exist_ok=True)
    copied_raw = OUT / "raw" / "imagegen_raw_overworld_tileset_v01.png"
    if raw_path.resolve() != copied_raw.resolve():
        shutil.copy2(raw_path, copied_raw)
    else:
        raw.save(copied_raw)
    atlas, metadata = make_atlas(raw)
    force_directional_shoreline_tiles(atlas, metadata)
    force_tileable_water_and_corners(atlas, metadata)
    atlas_dir = OUT / "atlas"
    atlas_dir.mkdir(parents=True, exist_ok=True)
    atlas_path = atlas_dir / "imagegen_overworld_tileset_v01.png"
    atlas.save(atlas_path)
    meta = {
        "asset_key": "imagegen_overworld_tileset_v01",
        "source_method": "image_gen_chroma_key_processed",
        "raw_source": str(copied_raw),
        "tile_size": [TILE, TILE],
        "atlas_columns": COLS,
        "atlas_rows": ROWS,
        "atlas_path": "res://" + atlas_path.relative_to(GODOT).as_posix(),
        "terrain_sets": terrain_sets(metadata),
        "godot_import": {
            "filter": "nearest",
            "mipmaps": False,
            "compression": "lossless",
            "tilemap_ready": True,
        },
        "tiles": metadata,
        "qc": {
            "tile_count": len(metadata),
            "failed_tiles": [tile["name"] for tile in metadata if not tile["qc"]["passes"]],
            "magenta_noise_pixels": sum(tile["qc"]["magenta_noise_pixels"] for tile in metadata),
            "dark_edge_pixels": sum(tile["qc"]["dark_edge_pixels"] for tile in metadata),
        },
    }
    (OUT / "imagegen_overworld_tileset_v01.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    readme = [
        "# ImageGen Overworld Tileset v01",
        "",
        "Generated with image generation, then processed locally for Godot 4.",
        "",
        f"- Raw image: `{copied_raw}`",
        f"- Atlas: `{atlas_path}`",
        "- Grid: 12x8",
        "- Tile size: 32x32",
        "- Background removal: #FF00FF chroma key to transparency",
        "",
        "## Terrain Sets",
    ]
    for key, names in meta["terrain_sets"].items():
        readme.append(f"- `{key}`: {', '.join(names)}")
    (OUT / "README.md").write_text("\n".join(readme) + "\n", encoding="utf-8")
    print(f"raw={copied_raw}")
    print(f"atlas={atlas_path}")
    print(f"tiles={len(metadata)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
