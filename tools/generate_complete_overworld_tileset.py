#!/usr/bin/env python3
"""Generate a complete Godot-ready 32x32 overworld tileset PNG package.

The output is real raster pixel-art tile assets: individual 32x32 PNG files,
atlas PNG sheets, and JSON metadata for Godot TileSet/Terrain setup.
"""

from __future__ import annotations

import json
import math
import shutil
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
OUT = GODOT / "assets/tilesets/production_overworld_v01"
ATLAS = OUT / "atlas"
INDIVIDUAL_ROOT = OUT / "tileset"
TILE = 32
ATLAS_COLS = 12


@dataclass(frozen=True)
class TileSpec:
    name: str
    category: str
    role: str
    terrain_set: str


TILE_SPECS: list[TileSpec] = [
    TileSpec("grass_base_01", "grass", "base", "grass"),
    TileSpec("grass_base_02", "grass", "base", "grass"),
    TileSpec("grass_base_03", "grass", "base", "grass"),
    TileSpec("grass_dark_01", "grass", "variant", "grass"),
    TileSpec("grass_light_01", "grass", "variant", "grass"),
    TileSpec("grass_detail_small", "grass", "overlay", "overlay"),
    TileSpec("grass_flower_small", "grass", "overlay", "overlay"),
    TileSpec("dirt_patch_small", "grass", "overlay", "overlay"),
    TileSpec("dirt_path_center", "path", "base", "path"),
    TileSpec("dirt_path_edge_top", "path", "edge_top", "path"),
    TileSpec("dirt_path_edge_bottom", "path", "edge_bottom", "path"),
    TileSpec("dirt_path_edge_left", "path", "edge_left", "path"),
    TileSpec("dirt_path_edge_right", "path", "edge_right", "path"),
    TileSpec("dirt_path_corner_tl", "path", "corner_tl", "path"),
    TileSpec("dirt_path_corner_tr", "path", "corner_tr", "path"),
    TileSpec("dirt_path_corner_bl", "path", "corner_bl", "path"),
    TileSpec("dirt_path_corner_br", "path", "corner_br", "path"),
    TileSpec("sand_base_01", "sand", "base", "sand"),
    TileSpec("sand_base_02", "sand", "base", "sand"),
    TileSpec("wet_sand_01", "sand", "base_wet", "wet_shore"),
    TileSpec("wet_sand_02", "sand", "base_wet", "wet_shore"),
    TileSpec("sand_to_grass_transition_top", "sand", "transition_top", "grass_sand"),
    TileSpec("sand_to_grass_transition_bottom", "sand", "transition_bottom", "grass_sand"),
    TileSpec("sand_to_grass_transition_left", "sand", "transition_left", "grass_sand"),
    TileSpec("sand_to_grass_transition_right", "sand", "transition_right", "grass_sand"),
    TileSpec("shallow_water_01", "water", "base", "shallow_water"),
    TileSpec("shallow_water_02", "water", "base", "shallow_water"),
    TileSpec("shallow_water_03", "water", "base", "shallow_water"),
    TileSpec("deep_water_01", "water", "base", "deep_water"),
    TileSpec("deep_water_02", "water", "base", "deep_water"),
    TileSpec("water_detail_ripple", "water", "overlay", "overlay"),
    TileSpec("water_detail_wave", "water", "overlay", "overlay"),
    TileSpec("water_foam_small", "water", "overlay", "overlay"),
    TileSpec("shore_top", "shoreline", "edge_top", "shore"),
    TileSpec("shore_bottom", "shoreline", "edge_bottom", "shore"),
    TileSpec("shore_left", "shoreline", "edge_left", "shore"),
    TileSpec("shore_right", "shoreline", "edge_right", "shore"),
    TileSpec("shore_inner_tl", "shoreline", "inner_tl", "shore"),
    TileSpec("shore_inner_tr", "shoreline", "inner_tr", "shore"),
    TileSpec("shore_inner_bl", "shoreline", "inner_bl", "shore"),
    TileSpec("shore_inner_br", "shoreline", "inner_br", "shore"),
    TileSpec("shore_outer_tl", "shoreline", "outer_tl", "shore"),
    TileSpec("shore_outer_tr", "shoreline", "outer_tr", "shore"),
    TileSpec("shore_outer_bl", "shoreline", "outer_bl", "shore"),
    TileSpec("shore_outer_br", "shoreline", "outer_br", "shore"),
    TileSpec("wet_edge_top", "shoreline", "wet_edge_top", "wet_edge"),
    TileSpec("wet_edge_bottom", "shoreline", "wet_edge_bottom", "wet_edge"),
    TileSpec("wet_edge_left", "shoreline", "wet_edge_left", "wet_edge"),
    TileSpec("wet_edge_right", "shoreline", "wet_edge_right", "wet_edge"),
    TileSpec("foam_edge_top", "shoreline", "foam_edge_top", "foam_edge"),
    TileSpec("foam_edge_bottom", "shoreline", "foam_edge_bottom", "foam_edge"),
    TileSpec("foam_edge_left", "shoreline", "foam_edge_left", "foam_edge"),
    TileSpec("foam_edge_right", "shoreline", "foam_edge_right", "foam_edge"),
    TileSpec("shallow_to_deep_top", "water_transition", "edge_top", "shallow_deep"),
    TileSpec("shallow_to_deep_bottom", "water_transition", "edge_bottom", "shallow_deep"),
    TileSpec("shallow_to_deep_left", "water_transition", "edge_left", "shallow_deep"),
    TileSpec("shallow_to_deep_right", "water_transition", "edge_right", "shallow_deep"),
    TileSpec("shallow_to_deep_inner_tl", "water_transition", "inner_tl", "shallow_deep"),
    TileSpec("shallow_to_deep_inner_tr", "water_transition", "inner_tr", "shallow_deep"),
    TileSpec("shallow_to_deep_inner_bl", "water_transition", "inner_bl", "shallow_deep"),
    TileSpec("shallow_to_deep_inner_br", "water_transition", "inner_br", "shallow_deep"),
    TileSpec("shallow_to_deep_outer_tl", "water_transition", "outer_tl", "shallow_deep"),
    TileSpec("shallow_to_deep_outer_tr", "water_transition", "outer_tr", "shallow_deep"),
    TileSpec("shallow_to_deep_outer_bl", "water_transition", "outer_bl", "shallow_deep"),
    TileSpec("shallow_to_deep_outer_br", "water_transition", "outer_br", "shallow_deep"),
    TileSpec("cliff_top", "cliff", "top", "cliff"),
    TileSpec("cliff_face", "cliff", "face", "cliff"),
    TileSpec("cliff_bottom_shadow", "cliff", "shadow", "cliff"),
    TileSpec("cliff_corner_outer_tl", "cliff", "outer_tl", "cliff"),
    TileSpec("cliff_corner_outer_tr", "cliff", "outer_tr", "cliff"),
    TileSpec("cliff_corner_outer_bl", "cliff", "outer_bl", "cliff"),
    TileSpec("cliff_corner_outer_br", "cliff", "outer_br", "cliff"),
    TileSpec("cliff_corner_inner_tl", "cliff", "inner_tl", "cliff"),
    TileSpec("cliff_corner_inner_tr", "cliff", "inner_tr", "cliff"),
    TileSpec("cliff_corner_inner_bl", "cliff", "inner_bl", "cliff"),
    TileSpec("cliff_corner_inner_br", "cliff", "inner_br", "cliff"),
    TileSpec("dock_plank_center", "dock", "base", "dock"),
    TileSpec("dock_edge_top", "dock", "edge_top", "dock"),
    TileSpec("dock_edge_bottom", "dock", "edge_bottom", "dock"),
    TileSpec("dock_edge_left", "dock", "edge_left", "dock"),
    TileSpec("dock_edge_right", "dock", "edge_right", "dock"),
    TileSpec("dock_end", "dock", "end", "dock"),
    TileSpec("bridge_horizontal", "dock", "bridge_horizontal", "bridge"),
    TileSpec("bridge_vertical", "dock", "bridge_vertical", "bridge"),
    TileSpec("bridge_corner_connection", "dock", "corner", "bridge"),
    TileSpec("pier_post_tile", "dock", "post", "dock"),
    TileSpec("dock_shadow_tile", "dock", "shadow", "overlay"),
    TileSpec("pebble_overlay", "overlay", "overlay", "overlay"),
    TileSpec("reed_edge_overlay", "overlay", "overlay", "overlay"),
    TileSpec("shoreline_grass_overlay", "overlay", "overlay", "overlay"),
    TileSpec("lily_pad_tile", "overlay", "overlay", "overlay"),
    TileSpec("small_rock_water_edge", "overlay", "overlay", "overlay"),
    TileSpec("mud_edge_overlay", "overlay", "overlay", "overlay"),
]


PAL = {
    "grass_dark": (42, 104, 49),
    "grass": (69, 145, 67),
    "grass_light": (111, 181, 83),
    "grass_tip": (156, 211, 101),
    "dirt_dark": (102, 71, 38),
    "dirt": (149, 104, 55),
    "dirt_light": (209, 159, 84),
    "sand_dark": (142, 121, 74),
    "sand": (201, 174, 104),
    "sand_light": (232, 208, 139),
    "wet": (117, 105, 76),
    "water_dark": (27, 92, 130),
    "water": (44, 143, 173),
    "water_light": (119, 205, 209),
    "water_deep": (18, 64, 112),
    "foam": (219, 245, 236),
    "cliff_dark": (75, 58, 42),
    "cliff": (118, 88, 55),
    "cliff_light": (168, 128, 76),
    "wood_dark": (78, 47, 24),
    "wood": (137, 83, 39),
    "wood_light": (196, 133, 70),
    "shadow": (20, 28, 31),
    "outline": (42, 34, 26),
    "flower": (237, 120, 116),
}


def n(x: int, y: int, seed: int) -> int:
    value = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    value ^= value >> 13
    value = (value * 1274126177) & 0xFFFFFFFF
    return (value ^ (value >> 16)) & 0xFFFF


def img(fill: tuple[int, int, int, int] | None = None) -> Image.Image:
    return Image.new("RGBA", (TILE, TILE), fill or (0, 0, 0, 0))


def px(image: Image.Image, x: int, y: int, color: tuple[int, int, int], alpha: int = 255) -> None:
    if 0 <= x < TILE and 0 <= y < TILE:
        image.putpixel((x, y), (*color, alpha))


def grass_tile(seed: int = 1, tint: int = 0) -> Image.Image:
    image = img((*PAL["grass"], 255))
    for y in range(TILE):
        for x in range(TILE):
            value = n(x, y, seed) % 100
            color = PAL["grass"]
            if value < 14:
                color = PAL["grass_light"]
            elif value > 86:
                color = PAL["grass_dark"]
            if tint > 0 and value < 38:
                color = PAL["grass_light"]
            if tint < 0 and value > 55:
                color = PAL["grass_dark"]
            px(image, x, y, color)
            if (x * 3 + y + seed) % 29 == 0:
                px(image, x, y, PAL["grass_tip"])
            if (x + y * 5 + seed) % 37 == 0:
                px(image, x, y, PAL["grass_dark"])
    return image


def dirt_tile(seed: int = 1) -> Image.Image:
    image = img((*PAL["dirt"], 255))
    for y in range(TILE):
        for x in range(TILE):
            value = n(x, y, 100 + seed) % 100
            color = PAL["dirt"]
            if value < 20:
                color = PAL["dirt_light"]
            elif value > 84:
                color = PAL["dirt_dark"]
            px(image, x, y, color)
    return image


def sand_tile(seed: int = 1, wet: bool = False) -> Image.Image:
    base = PAL["wet"] if wet else PAL["sand"]
    light = PAL["sand"] if wet else PAL["sand_light"]
    dark = PAL["sand_dark"] if wet else PAL["sand_dark"]
    image = img((*base, 255))
    for y in range(TILE):
        for x in range(TILE):
            value = n(x, y, 180 + seed) % 100
            color = base
            if value < 18:
                color = light
            elif value > 82:
                color = dark
            px(image, x, y, color)
    return image


def water_tile(seed: int = 1, deep: bool = False) -> Image.Image:
    base = PAL["water_deep"] if deep else PAL["water"]
    dark = (12, 48, 94) if deep else PAL["water_dark"]
    light = (69, 151, 192) if deep else PAL["water_light"]
    image = img((*base, 255))
    for y in range(TILE):
        for x in range(TILE):
            wave = int(2 * math.sin((x + seed) * 0.55) + 1 * math.sin((y + seed) * 0.37))
            value = n(x + wave, y, 300 + seed) % 100
            color = base
            if value < 14 or (x * 2 + y + seed) % 17 == 0:
                color = light
            elif value > 86:
                color = dark
            px(image, x, y, color)
    return image


def overlay_lines(image: Image.Image, color: tuple[int, int, int], seed: int, alpha: int = 255) -> None:
    draw = ImageDraw.Draw(image)
    for y in range(5, TILE, 9):
        x0 = n(y, seed, 77) % 8
        draw.arc((x0, y - 3, x0 + 12, y + 5), 15, 165, fill=(*color, alpha), width=1)


def transition(base: Image.Image, over: Image.Image, side: str, width: int = 10, wobble_seed: int = 1) -> Image.Image:
    out = base.copy()
    base_px = base.load()
    over_px = over.load()
    for y in range(TILE):
        for x in range(TILE):
            wobble = (n(x, y, wobble_seed) % 5) - 2
            mask = False
            if side == "top":
                mask = y < width + wobble
            elif side == "bottom":
                mask = y >= TILE - width + wobble
            elif side == "left":
                mask = x < width + wobble
            elif side == "right":
                mask = x >= TILE - width + wobble
            if mask:
                out.putpixel((x, y), over_px[x, y])
            elif abs((y if side in ["top", "bottom"] else x) - (width if side in ["top", "left"] else TILE - width)) < 2:
                br, bg, bb, ba = base_px[x, y]
                or_, og, ob, oa = over_px[x, y]
                out.putpixel((x, y), ((br + or_) // 2, (bg + og) // 2, (bb + ob) // 2, max(ba, oa)))
    return out


def path_edge(side: str) -> Image.Image:
    return transition(grass_tile(2), dirt_tile(3), side, 16, 80)


def path_corner(corner: str) -> Image.Image:
    out = grass_tile(4)
    dirt = dirt_tile(5)
    dpx = dirt.load()
    for y in range(TILE):
        for x in range(TILE):
            if corner == "tl":
                mask = x < 19 or y < 19
            elif corner == "tr":
                mask = x > 12 or y < 19
            elif corner == "bl":
                mask = x < 19 or y > 12
            else:
                mask = x > 12 or y > 12
            if mask:
                out.putpixel((x, y), dpx[x, y])
    return out


def shore_edge(side: str) -> Image.Image:
    base = water_tile(4)
    wet = sand_tile(5, True)
    sand = sand_tile(6)
    out = transition(base, wet, side, 14, 110)
    out = transition(out, sand, side, 7, 111)
    foam_side = "bottom" if side == "top" else "top" if side == "bottom" else "right" if side == "left" else "left"
    foam = transition(img((0, 0, 0, 0)), img((*PAL["foam"], 210)), foam_side, 3, 120)
    out.alpha_composite(foam)
    return out


def corner_mask(x: int, y: int, corner: str, inner: bool) -> bool:
    if corner == "tl":
        d = math.hypot(x, y)
    elif corner == "tr":
        d = math.hypot(TILE - 1 - x, y)
    elif corner == "bl":
        d = math.hypot(x, TILE - 1 - y)
    else:
        d = math.hypot(TILE - 1 - x, TILE - 1 - y)
    return d < (20 if inner else 14)


def shore_corner(corner: str, inner: bool) -> Image.Image:
    out = water_tile(8)
    wet = sand_tile(8, True)
    sand = sand_tile(9)
    for y in range(TILE):
        for x in range(TILE):
            if corner_mask(x, y, corner, inner):
                out.putpixel((x, y), wet.getpixel((x, y)))
            if corner_mask(x, y, corner, inner) and n(x, y, 131) % 100 < 45:
                out.putpixel((x, y), sand.getpixel((x, y)))
            if abs((x + y) % 11) == 0 and corner_mask(x, y, corner, inner):
                px(out, x, y, PAL["foam"], 220)
    return out


def shallow_deep(side_or_corner: str) -> Image.Image:
    shallow = water_tile(12)
    deep = water_tile(13, True)
    if side_or_corner in ["top", "bottom", "left", "right"]:
        return transition(shallow, deep, side_or_corner, 15, 150)
    corner = side_or_corner.split("_")[-1]
    inner = side_or_corner.startswith("inner")
    out = shallow.copy()
    for y in range(TILE):
        for x in range(TILE):
            if corner_mask(x, y, corner, inner):
                out.putpixel((x, y), deep.getpixel((x, y)))
    return out


def cliff_tile(role: str) -> Image.Image:
    out = img((*PAL["cliff"], 255))
    draw = ImageDraw.Draw(out)
    if role == "top":
        out = grass_tile(21)
        draw = ImageDraw.Draw(out)
        draw.rectangle((0, 23, 31, 31), fill=(*PAL["cliff_light"], 255))
        draw.line((0, 23, 31, 23), fill=(*PAL["outline"], 255), width=1)
    elif role == "face":
        for y in range(TILE):
            color = PAL["cliff_light"] if y < 8 else PAL["cliff"] if y < 24 else PAL["cliff_dark"]
            draw.line((0, y, 31, y), fill=(*color, 255))
        for x in range(2, 32, 7):
            draw.line((x, 2, max(0, x - 4), 30), fill=(*PAL["cliff_dark"], 255), width=1)
    elif role == "shadow":
        out = img((0, 0, 0, 0))
        draw = ImageDraw.Draw(out)
        draw.rectangle((0, 0, 31, 9), fill=(*PAL["shadow"], 120))
    else:
        out = cliff_tile("face")
        grass = grass_tile(22)
        gpx = grass.load()
        for y in range(TILE):
            for x in range(TILE):
                mask = corner_mask(x, y, role[-2:], role.startswith("inner"))
                if mask:
                    out.putpixel((x, y), gpx[x, y])
    return out


def dock_tile(role: str) -> Image.Image:
    out = img((*PAL["wood"], 255))
    draw = ImageDraw.Draw(out)
    for y in range(0, TILE, 8):
        draw.rectangle((0, y, 31, y + 6), fill=(*PAL["wood"], 255))
        draw.line((0, y + 7, 31, y + 7), fill=(*PAL["wood_dark"], 255))
        for x in range(6, 32, 12):
            px(out, x, y + 3, PAL["wood_light"])
    if role.endswith("top"):
        draw.rectangle((0, 0, 31, 4), fill=(*PAL["wood_light"], 255))
    elif role.endswith("bottom") or role == "end":
        draw.rectangle((0, 27, 31, 31), fill=(*PAL["wood_dark"], 255))
    elif role.endswith("left"):
        draw.rectangle((0, 0, 4, 31), fill=(*PAL["wood_dark"], 255))
    elif role.endswith("right"):
        draw.rectangle((27, 0, 31, 31), fill=(*PAL["wood_dark"], 255))
    elif role == "bridge_horizontal":
        draw.rectangle((0, 7, 31, 24), fill=(*PAL["wood"], 255))
        draw.line((0, 6, 31, 6), fill=(*PAL["wood_light"], 255))
        draw.line((0, 25, 31, 25), fill=(*PAL["wood_dark"], 255))
    elif role == "bridge_vertical":
        draw.rectangle((7, 0, 24, 31), fill=(*PAL["wood"], 255))
        draw.line((6, 0, 6, 31), fill=(*PAL["wood_light"], 255))
        draw.line((25, 0, 25, 31), fill=(*PAL["wood_dark"], 255))
    elif role == "corner":
        draw.rectangle((7, 7, 31, 24), fill=(*PAL["wood"], 255))
        draw.rectangle((7, 7, 24, 31), fill=(*PAL["wood"], 255))
    elif role == "post":
        out = img((0, 0, 0, 0))
        draw = ImageDraw.Draw(out)
        draw.ellipse((7, 2, 24, 9), fill=(*PAL["wood_light"], 255), outline=(*PAL["outline"], 255))
        draw.rectangle((8, 6, 23, 30), fill=(*PAL["wood"], 255), outline=(*PAL["outline"], 255))
    elif role == "shadow":
        out = img((0, 0, 0, 0))
        draw = ImageDraw.Draw(out)
        draw.rectangle((0, 0, 31, 8), fill=(*PAL["shadow"], 120))
    return out


def overlay_tile(name: str) -> Image.Image:
    out = img((0, 0, 0, 0))
    draw = ImageDraw.Draw(out)
    if name == "pebble_overlay":
        for i in range(9):
            x = n(i, 2, 400) % 28 + 2
            y = n(i, 5, 401) % 24 + 4
            draw.ellipse((x, y, x + 3, y + 2), fill=(128, 132, 111, 230))
    elif name == "reed_edge_overlay":
        for x in [8, 12, 17, 21]:
            draw.line((x, 28, x - 2, 8), fill=(67, 128, 70, 230), width=2)
            draw.ellipse((x - 3, 6, x + 1, 12), fill=(145, 100, 49, 240))
    elif name == "shoreline_grass_overlay":
        for x in range(4, 30, 4):
            draw.line((x, 29, x + (n(x, 1, 410) % 5 - 2), 16), fill=(*PAL["grass_dark"], 230), width=1)
    elif name == "lily_pad_tile":
        draw.ellipse((7, 11, 25, 23), fill=(67, 151, 83, 245), outline=(32, 91, 54, 255))
        draw.pieslice((7, 11, 25, 23), 300, 340, fill=(0, 0, 0, 0))
        draw.ellipse((14, 13, 18, 17), fill=(238, 159, 180, 255))
    elif name == "small_rock_water_edge":
        draw.ellipse((8, 11, 24, 24), fill=(128, 132, 121, 255), outline=(65, 72, 71, 255))
        draw.polygon([(10, 14), (16, 10), (23, 15), (18, 16)], fill=(170, 176, 161, 255))
    else:
        for x in range(0, 32, 5):
            draw.line((x, 25, x + 4, 30), fill=(*PAL["wet"], 210), width=2)
    return out


def named_tile(spec: TileSpec) -> Image.Image:
    name = spec.name
    if name.startswith("grass_base"):
        return grass_tile(int(name[-2:]))
    if name == "grass_dark_01":
        return grass_tile(10, -1)
    if name == "grass_light_01":
        return grass_tile(11, 1)
    if name == "grass_detail_small":
        return overlay_tile("shoreline_grass_overlay")
    if name == "grass_flower_small":
        out = overlay_tile("shoreline_grass_overlay")
        ImageDraw.Draw(out).ellipse((13, 13, 17, 17), fill=(*PAL["flower"], 255))
        return out
    if name == "dirt_patch_small":
        out = img((0, 0, 0, 0))
        ImageDraw.Draw(out).ellipse((6, 12, 25, 23), fill=(*PAL["dirt"], 220))
        return out
    if name == "dirt_path_center":
        return dirt_tile(1)
    if "dirt_path_edge" in name:
        return path_edge(name.split("_")[-1])
    if "dirt_path_corner" in name:
        return path_corner(name.split("_")[-1])
    if name.startswith("sand_base"):
        return sand_tile(int(name[-2:]))
    if name.startswith("wet_sand"):
        return sand_tile(int(name[-2:]), True)
    if name.startswith("sand_to_grass_transition"):
        return transition(grass_tile(6), sand_tile(7), name.split("_")[-1], 13, 210)
    if name.startswith("shallow_water"):
        return water_tile(int(name[-2:]))
    if name.startswith("deep_water"):
        return water_tile(int(name[-2:]), True)
    if name == "water_detail_ripple":
        out = img((0, 0, 0, 0))
        overlay_lines(out, PAL["water_light"], 1, 230)
        return out
    if name == "water_detail_wave":
        out = img((0, 0, 0, 0))
        overlay_lines(out, PAL["foam"], 2, 220)
        return out
    if name == "water_foam_small":
        out = img((0, 0, 0, 0))
        ImageDraw.Draw(out).arc((8, 10, 23, 20), 20, 190, fill=(*PAL["foam"], 230), width=2)
        return out
    if name.startswith("shore_") and any(name.endswith(s) for s in ["top", "bottom", "left", "right"]):
        return shore_edge(name.split("_")[-1])
    if name.startswith("shore_inner"):
        return shore_corner(name.split("_")[-1], True)
    if name.startswith("shore_outer"):
        return shore_corner(name.split("_")[-1], False)
    if name.startswith("wet_edge"):
        return transition(sand_tile(1), sand_tile(2, True), name.split("_")[-1], 9, 240)
    if name.startswith("foam_edge"):
        out = img((0, 0, 0, 0))
        side = name.split("_")[-1]
        return transition(out, img((*PAL["foam"], 220)), side, 4, 250)
    if name.startswith("shallow_to_deep"):
        suffix = name.replace("shallow_to_deep_", "")
        return shallow_deep(suffix)
    if name.startswith("cliff_"):
        return cliff_tile(name.replace("cliff_", ""))
    if name.startswith("dock_"):
        return dock_tile(name.replace("dock_", ""))
    if name.startswith("bridge_"):
        return dock_tile(name.replace("bridge_", "bridge_"))
    if name in ["pier_post_tile", "dock_shadow_tile"]:
        return dock_tile("post" if name.startswith("pier") else "shadow")
    return overlay_tile(name)


def write_png(path: Path, image: Image.Image) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path)


def build_atlas(tiles: list[Image.Image]) -> Image.Image:
    rows = math.ceil(len(tiles) / ATLAS_COLS)
    atlas = img((0, 0, 0, 0)).resize((ATLAS_COLS * TILE, rows * TILE))
    for index, tile in enumerate(tiles):
        x = (index % ATLAS_COLS) * TILE
        y = (index // ATLAS_COLS) * TILE
        atlas.paste(tile, (x, y))
    return atlas


def terrain_sets() -> dict:
    groups: dict[str, list[str]] = {}
    for spec in TILE_SPECS:
        groups.setdefault(spec.terrain_set, []).append(spec.name)
    return {
        "grass_land": groups.get("grass", []),
        "dirt_path": groups.get("path", []),
        "sand_ground": groups.get("sand", []),
        "wet_shore": groups.get("wet_shore", []),
        "shoreline_grass_sand_water": groups.get("shore", []) + groups.get("wet_edge", []) + groups.get("foam_edge", []),
        "shallow_water": groups.get("shallow_water", []),
        "deep_water": groups.get("deep_water", []),
        "shallow_to_deep": groups.get("shallow_deep", []),
        "cliff_high_wall": groups.get("cliff", []),
        "dock_bridge": groups.get("dock", []) + groups.get("bridge", []),
        "decorative_overlay": groups.get("overlay", []),
    }


def main() -> int:
    if OUT.exists():
        shutil.rmtree(OUT)
    tile_images = []
    metadata_tiles = []
    for index, spec in enumerate(TILE_SPECS):
        tile = named_tile(spec)
        tile_images.append(tile)
        rel = Path("tileset") / spec.category / f"{spec.name}.png"
        write_png(OUT / rel, tile)
        metadata_tiles.append(
            {
                "id": index,
                "name": spec.name,
                "category": spec.category,
                "role": spec.role,
                "terrain_set": spec.terrain_set,
                "size": [TILE, TILE],
                "atlas_coord": [index % ATLAS_COLS, index // ATLAS_COLS],
                "path": "res://" + (OUT / rel).relative_to(GODOT).as_posix(),
            }
        )
    atlas = build_atlas(tile_images)
    write_png(ATLAS / "overworld_tileset_complete_v01.png", atlas)
    metadata = {
        "asset_key": "overworld_tileset_complete_v01",
        "category": "tileset",
        "style": "top-down cozy pixel-art fishing RPG",
        "tile_size": [TILE, TILE],
        "atlas_columns": ATLAS_COLS,
        "atlas_path": "res://" + (ATLAS / "overworld_tileset_complete_v01.png").relative_to(GODOT).as_posix(),
        "individual_tiles_root": "res://" + INDIVIDUAL_ROOT.relative_to(GODOT).as_posix(),
        "godot_import": {
            "filter": "nearest",
            "mipmaps": False,
            "compression": "lossless",
            "tilemap_ready": True,
            "seams": "32x32 grid aligned, no vector/SVG assets",
        },
        "terrain_sets": terrain_sets(),
        "tiles": metadata_tiles,
    }
    (OUT / "overworld_tileset_complete_v01.json").write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    summary_lines = [
        "# Overworld Tileset Complete v01",
        "",
        "- Tile size: 32x32 px",
        "- Output: PNG atlas + individual PNG tiles",
        "- Godot 4: TileSet/TileMap ready, nearest filter, lossless PNG",
        "- Vector/SVG/CSS/HTML output: none",
        "",
        "## Terrain Sets",
    ]
    for terrain, names in metadata["terrain_sets"].items():
        summary_lines.append(f"- `{terrain}`: {', '.join(names)}")
    summary_lines.extend(["", "## Tile List"])
    for tile in metadata_tiles:
        summary_lines.append(f"- `{tile['id']:03d}` `{tile['name']}` ({tile['category']}, {tile['role']})")
    (OUT / "README.md").write_text("\n".join(summary_lines) + "\n", encoding="utf-8")
    print(f"tiles={len(tile_images)}")
    print(f"atlas={ATLAS / 'overworld_tileset_complete_v01.png'}")
    print(f"metadata={OUT / 'overworld_tileset_complete_v01.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
