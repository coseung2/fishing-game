"""Build and place the first prop atlas for basemap_mid_lake_v01."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS = GODOT / "assets" / "props" / "basemap_props_v01.png"
META = GODOT / "assets" / "props" / "basemap_props_v01.json"


REGIONS = {
    "tree_round": [0, 0, 32, 48],
    "pine_small": [32, 0, 32, 48],
    "boulder": [64, 0, 32, 32],
    "bush": [96, 0, 16, 16],
    "signpost": [112, 0, 16, 24],
    "dock_short": [128, 0, 48, 32],
    "reed_clump": [176, 0, 16, 24],
    "flower_patch": [192, 0, 16, 16],
}


FOOTPRINTS = {
    "tree_round": [[0, 0]],
    "pine_small": [[0, 0]],
    "boulder": [[0, 0]],
    "bush": [[0, 0]],
    "signpost": [[0, 0]],
    "dock_short": [[0, 0], [1, 0], [2, 0]],
    "reed_clump": [],
    "flower_patch": [],
}


def draw_tree(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    trunk = (137, 82, 45, 255)
    dark = (42, 111, 60, 255)
    mid = (66, 154, 78, 255)
    light = (118, 200, 91, 255)
    draw.rectangle((x + 13, y + 30, x + 18, y + 45), fill=trunk)
    draw.ellipse((x + 3, y + 10, x + 28, y + 35), fill=dark)
    draw.ellipse((x + 0, y + 16, x + 23, y + 40), fill=mid)
    draw.ellipse((x + 10, y + 4, x + 31, y + 29), fill=mid)
    draw.ellipse((x + 8, y + 8, x + 21, y + 22), fill=light)


def draw_pine(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    trunk = (119, 73, 42, 255)
    dark = (37, 96, 63, 255)
    mid = (54, 136, 76, 255)
    draw.rectangle((x + 14, y + 31, x + 18, y + 46), fill=trunk)
    draw.polygon([(x + 16, y + 4), (x + 4, y + 25), (x + 28, y + 25)], fill=dark)
    draw.polygon([(x + 16, y + 13), (x + 2, y + 34), (x + 30, y + 34)], fill=mid)
    draw.polygon([(x + 16, y + 23), (x + 5, y + 42), (x + 27, y + 42)], fill=dark)


def draw_boulder(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    draw.ellipse((x + 4, y + 10, x + 27, y + 27), fill=(91, 106, 105, 255), outline=(54, 66, 68, 255))
    draw.polygon([(x + 9, y + 14), (x + 17, y + 10), (x + 25, y + 16), (x + 15, y + 17)], fill=(139, 151, 143, 255))


def draw_bush(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    draw.ellipse((x + 1, y + 6, x + 13, y + 15), fill=(48, 128, 63, 255))
    draw.ellipse((x + 5, y + 3, x + 16, y + 14), fill=(75, 162, 72, 255))
    draw.point((x + 10, y + 7), fill=(239, 218, 86, 255))


def draw_signpost(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    draw.rectangle((x + 7, y + 9, x + 9, y + 23), fill=(114, 74, 43, 255))
    draw.rectangle((x + 2, y + 3, x + 15, y + 11), fill=(205, 158, 88, 255), outline=(95, 61, 39, 255))
    draw.line((x + 5, y + 7, x + 12, y + 7), fill=(95, 61, 39, 255))


def draw_dock(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    plank = (168, 102, 58, 255)
    edge = (100, 65, 43, 255)
    for i in range(3):
        x0 = x + i * 16
        draw.rectangle((x0, y + 6, x0 + 15, y + 25), fill=plank, outline=edge)
        draw.line((x0 + 2, y + 14, x0 + 13, y + 14), fill=(194, 128, 72, 255))
    for px in (x + 3, x + 43):
        draw.rectangle((px, y + 2, px + 3, y + 30), fill=edge)


def draw_reed(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    for ox in (4, 7, 11):
        draw.line((x + ox, y + 23, x + ox + (ox % 3) - 1, y + 5), fill=(57, 123, 65, 255), width=1)
    draw.rectangle((x + 10, y + 4, x + 11, y + 8), fill=(127, 87, 45, 255))


def draw_flower(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    draw.ellipse((x + 2, y + 8, x + 9, y + 15), fill=(60, 144, 67, 255))
    for px, py, color in [(6, 6, (242, 216, 81, 255)), (10, 9, (231, 113, 143, 255)), (4, 10, (240, 238, 203, 255))]:
        draw.point((x + px, y + py), fill=color)
        draw.point((x + px + 1, y + py), fill=color)
        draw.point((x + px, y + py + 1), fill=color)


def build_atlas() -> None:
    img = Image.new("RGBA", (208, 48), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw_tree(draw, 0, 0)
    draw_pine(draw, 32, 0)
    draw_boulder(draw, 64, 0)
    draw_bush(draw, 96, 0)
    draw_signpost(draw, 112, 0)
    draw_dock(draw, 128, 0)
    draw_reed(draw, 176, 0)
    draw_flower(draw, 192, 0)
    ATLAS.parent.mkdir(parents=True, exist_ok=True)
    img.save(ATLAS)
    META.write_text(
        json.dumps(
            {
                "atlas": "res://assets/props/basemap_props_v01.png",
                "atlas_regions": REGIONS,
                "anchor": "bottom-center",
                "tile_size": 16,
                "notes": "First deterministic prop atlas for basemap_mid_lake_v01.",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )


def prop_at(kind: str, tx: int, ty: int, label: str = "", scale: float = 1.0) -> dict:
    x = tx * 16 + 8
    y = ty * 16 + 16
    return {"kind": kind, "position": [float(x), float(y)], "scale": scale, "y_sort": float(y), "label": label or kind}


def solid_cells_for(item: dict) -> list[str]:
    kind = item["kind"]
    x = int((float(item["position"][0]) - 8) // 16)
    y = int((float(item["position"][1]) - 16) // 16)
    cells = []
    for ox, oy in FOOTPRINTS.get(kind, [[0, 0]]):
        cells.append({"x": x + ox, "y": y + oy, "kind": kind})
    return cells


def update_map() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    items = [
        prop_at("tree_round", 14, 28, "entry shade tree"),
        prop_at("pine_small", 18, 31, "south pine"),
        prop_at("tree_round", 58, 30, "east pond tree"),
        prop_at("pine_small", 65, 31, "east pine"),
        prop_at("tree_round", 8, 8, "river west tree"),
        prop_at("boulder", 24, 27, "lake south boulder"),
        prop_at("boulder", 52, 25, "east bank boulder"),
        prop_at("bush", 20, 26, "path bush"),
        prop_at("bush", 49, 28, "pond bush"),
        prop_at("flower_patch", 12, 33, "entry flowers"),
        prop_at("flower_patch", 27, 31, "path flowers"),
        prop_at("signpost", 10, 34, "entry sign"),
        prop_at("dock_short", 31, 23, "south lake fishing dock"),
        prop_at("reed_clump", 28, 22, "lake reeds"),
        prop_at("reed_clump", 46, 22, "lake east reeds"),
        prop_at("reed_clump", 56, 28, "pond reeds"),
    ]
    data["props"] = {
        "atlas": "res://assets/props/basemap_props_v01.png",
        "atlas_regions": REGIONS,
        "items": items,
    }
    solid = []
    for item in items:
        solid.extend(solid_cells_for(item))
    unique_solid = {}
    for cell in solid:
        unique_solid[f"{cell['x']},{cell['y']}"] = cell
    data["collision"] = {
        "solid_props": [unique_solid[key] for key in sorted(unique_solid)],
        "notes": "Prop foot cells use 16px basemap tile coordinates.",
    }
    data["prop_placement_contract"] = {
        "coordinate_space": "pixels",
        "anchor": "bottom-center",
        "formula": "x = tile_x * 16 + 8; y = tile_y * 16 + 16; y_sort = y",
        "builder": "tools/build_basemap_props_v01.py",
    }
    data.setdefault("art_quality_notes", {})["props_v01"] = "Adds y-sorted tree, boulder, bush, sign, dock, reed, and flower props."
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    build_atlas()
    update_map()
    print(f"wrote {ATLAS}")
    print(f"wrote {META}")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
