#!/usr/bin/env python3
"""Generate region-specific map tile and prop atlas variants.

The map schema stays unchanged: regional maps keep the same tile ids and prop
kinds, but point their existing `tileset` / `props.atlas` paths at image
variants with latitude-specific palettes.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILE_SRC = GODOT / "assets/tilesets/map_tiles_fishery_generated_v08.png"
PROP_SRC = GODOT / "assets/props/map_props_fishery_generated_v01.png"
MAPS = {
    "equatorial": GODOT / "assets/maps/region_equatorial_map_v01.json",
    "mid_latitude": GODOT / "assets/maps/region_mid_latitude_map_v01.json",
    "polar": GODOT / "assets/maps/region_polar_map_v01.json",
}

TILE_OUT = {
    "equatorial": GODOT / "assets/tilesets/map_tiles_fishery_equatorial_v01.png",
    "mid_latitude": GODOT / "assets/tilesets/map_tiles_fishery_mid_latitude_v01.png",
    "polar": GODOT / "assets/tilesets/map_tiles_fishery_polar_v01.png",
}
PROP_OUT = {
    "equatorial": GODOT / "assets/props/map_props_fishery_equatorial_v01.png",
    "mid_latitude": GODOT / "assets/props/map_props_fishery_mid_latitude_v01.png",
    "polar": GODOT / "assets/props/map_props_fishery_polar_v01.png",
}


PALETTES = {
    "equatorial": {
        "grass": ((28, 128, 45), (36, 166, 55), (80, 218, 72)),
        "water": ((8, 101, 125), (20, 156, 164), (83, 225, 201)),
        "path": ((128, 92, 46), (176, 130, 63), (224, 178, 91)),
        "wood": ((86, 55, 25), (129, 82, 37), (185, 121, 56)),
        "accent": ((255, 224, 80), (255, 114, 158), (170, 255, 110)),
        "stone": ((91, 103, 82), (123, 135, 104), (170, 184, 139)),
    },
    "mid_latitude": {
        "grass": ((44, 118, 55), (76, 157, 72), (131, 193, 90)),
        "water": ((31, 86, 129), (57, 137, 171), (129, 202, 205)),
        "path": ((141, 101, 62), (185, 143, 83), (226, 188, 116)),
        "wood": ((92, 59, 32), (143, 91, 49), (196, 133, 75)),
        "accent": ((241, 186, 77), (216, 101, 85), (246, 237, 174)),
        "stone": ((93, 100, 96), (135, 143, 135), (181, 191, 178)),
    },
    "polar": {
        "grass": ((133, 166, 170), (179, 204, 202), (224, 238, 230)),
        "water": ((24, 76, 119), (55, 135, 179), (173, 230, 238)),
        "path": ((137, 148, 143), (176, 188, 183), (218, 226, 220)),
        "wood": ((74, 75, 77), (111, 113, 116), (160, 164, 165)),
        "accent": ((239, 250, 255), (167, 224, 241), (210, 226, 237)),
        "stone": ((93, 111, 119), (139, 158, 165), (200, 215, 218)),
    },
}


def rel_res(path: Path) -> str:
    return "res://" + path.relative_to(GODOT).as_posix()


def lum(pixel: tuple[int, int, int, int]) -> float:
    r, g, b, _a = pixel
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0


def pick_ramp(ramp: tuple[tuple[int, int, int], ...], t: float) -> tuple[int, int, int]:
    if t < 0.34:
        return ramp[0]
    if t < 0.68:
        return ramp[1]
    return ramp[2]


def classify(r: int, g: int, b: int) -> str:
    if b > g and b > r:
        return "water"
    if g > r + 10 and g >= b:
        return "grass"
    if r > 150 and g > 115 and b < 130:
        return "path"
    if r > 80 and g > 45 and b < 80:
        return "wood"
    if r > 210 or g > 210 or b > 210:
        return "accent"
    return "stone"


def _tile_origin(idx: int) -> tuple[int, int]:
    return (idx % 8) * 32, (idx // 8) * 32


def soften_tileset_transition_slots(image: Image.Image, palette: dict[str, tuple[tuple[int, int, int], ...]]) -> None:
    px = image.load()
    grass_dark, grass_mid, grass_light = palette["grass"]
    water_dark, water_mid, water_light = palette["water"]
    path_dark, path_mid, path_light = palette["path"]
    for idx in (3, 17, 18, 19):
        ox, oy = _tile_origin(idx)
        for y in range(32):
            for x in range(32):
                wave = 16 + int(3 * math.sin((x + idx * 3) / 5.5)) + ((x * 7 + y * 11 + idx) % 3) - 1
                if idx == 3:
                    land = y < wave
                elif idx == 17:
                    land = y > wave
                elif idx == 18:
                    land = x < wave
                else:
                    land = (x + y) < 32 + ((x * 3 + y * 5 + idx) % 9) - 4
                if land:
                    r = (x * 13 + y * 17 + idx * 19) % 100
                    base = grass_light if r < 7 else (grass_dark if r < 18 else grass_mid)
                else:
                    r = (x * 5 + y * 19 + idx * 23) % 100
                    base = water_light if r < 18 else water_mid
                px[ox + x, oy + y] = (*base, 255)
        for i in range(10):
            x = (i * 5 + idx * 3) % 32
            y = (i * 7 + idx * 11) % 32
            px[ox + x, oy + y] = (*water_light, 255)

    for idx in (6, 7, 8, 9, 10, 11, 22, 23):
        ox, oy = _tile_origin(idx)
        for y in range(32):
            for x in range(32):
                n = (x * 17 + y * 31 + idx * 43) % 100
                if n < 9:
                    px[ox + x, oy + y] = (*path_light, 255)
                elif n < 22:
                    px[ox + x, oy + y] = (*path_mid, 255)
                elif n < 28:
                    px[ox + x, oy + y] = (*path_dark, 255)


def polar_snow_postprocess(image: Image.Image, palette: dict[str, tuple[tuple[int, int, int], ...]]) -> None:
    px = image.load()
    snow_dark, snow_mid, snow_light = palette["grass"]
    ice_dark, ice_mid, ice_light = palette["path"]
    for idx in (0, 1, 2, 6, 22, 26):
        ox, oy = _tile_origin(idx)
        for y in range(32):
            for x in range(32):
                n = (x * 37 + y * 19 + idx * 53) % 100
                vein = abs(((x * 3 + y * 5 + idx * 7) % 29) - 14)
                if idx in (6, 22, 26):
                    base = ice_light if n < 58 else ice_mid
                    if vein <= 1 and n < 70:
                        base = ice_dark
                else:
                    base = snow_mid
                    if n < 12:
                        base = snow_light
                    elif n < 24:
                        base = snow_dark
                    if vein == 0 and n < 42:
                        base = tuple(int((base[i] + ice_dark[i]) * 0.5) for i in range(3))
                grain = ((x * 11 + y * 23 + idx) & 3) - 1
                px[ox + x, oy + y] = (
                    max(0, min(255, base[0] + grain)),
                    max(0, min(255, base[1] + grain)),
                    max(0, min(255, base[2] + grain)),
                    255,
                )
        for i in range(5):
            sx = (idx * 9 + i * 7) % 32
            sy = (idx * 13 + i * 5) % 32
            px[ox + sx, oy + sy] = (*snow_light, 255)


def recolor_image(src: Path, dst: Path, palette: dict[str, tuple[tuple[int, int, int], ...]], *, tileset: bool = False) -> None:
    image = Image.open(src).convert("RGBA")
    out = Image.new("RGBA", image.size)
    src_px = image.load()
    out_px = out.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = src_px[x, y]
            if a == 0:
                out_px[x, y] = (0, 0, 0, 0)
                continue
            group = classify(r, g, b)
            base = pick_ramp(palette[group], lum((r, g, b, a)))
            grain = ((x * 17 + y * 31) & 7) - 3
            out_px[x, y] = (
                max(0, min(255, base[0] + grain)),
                max(0, min(255, base[1] + grain)),
                max(0, min(255, base[2] + grain)),
                a,
            )
    if tileset:
        soften_tileset_transition_slots(out, palette)
        if dst == TILE_OUT["polar"]:
            polar_snow_postprocess(out, palette)
    dst.parent.mkdir(parents=True, exist_ok=True)
    out.save(dst)


def write_manifest(kind: str, image_path: Path, source_path: Path) -> None:
    manifest = {
        "asset_key": image_path.stem,
        "category": kind,
        "path": rel_res(image_path),
        "source": rel_res(source_path),
        "source_method": "palette_variant",
        "cell_width": 32 if kind == "tileset" else 96,
        "cell_height": 32 if kind == "tileset" else 96,
    }
    image_path.with_suffix(".json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def update_region_maps() -> None:
    for region, map_path in MAPS.items():
        data = json.loads(map_path.read_text(encoding="utf-8"))
        data["tileset"] = rel_res(TILE_OUT[region])
        props = data.get("props", {})
        if isinstance(props, dict):
            props["atlas"] = rel_res(PROP_OUT[region])
        map_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    for region, palette in PALETTES.items():
        recolor_image(TILE_SRC, TILE_OUT[region], palette, tileset=True)
        recolor_image(PROP_SRC, PROP_OUT[region], palette)
        write_manifest("tileset", TILE_OUT[region], TILE_SRC)
        write_manifest("prop_atlas", PROP_OUT[region], PROP_SRC)
        print(f"[assets] {region}: {rel_res(TILE_OUT[region])}, {rel_res(PROP_OUT[region])}")
    update_region_maps()
    print("[maps] regional tileset/prop atlas paths updated")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
