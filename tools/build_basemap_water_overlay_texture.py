"""Build a small raster overlay texture from generated water-detail atlas art."""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.png"
OUT = GODOT / "assets" / "tilesets" / "basemap_water_overlay_v02.png"


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    overlay = Image.new("RGBA", (192, 192), (255, 255, 255, 0))
    detail_tiles = [
        atlas.crop((0, 80, 16, 96)),
        atlas.crop((16, 80, 32, 96)),
        atlas.crop((32, 80, 48, 96)),
        atlas.crop((128, 80, 144, 96)),
        atlas.crop((144, 80, 160, 96)),
        atlas.crop((160, 80, 176, 96)),
    ]
    placements = [
        (7, 10, 0), (47, 21, 1), (128, 15, 2), (163, 49, 3),
        (24, 75, 4), (92, 91, 5), (143, 111, 0), (61, 139, 2),
        (171, 162, 1), (13, 170, 5), (111, 174, 3), (130, 66, 4),
    ]
    for x, y, index in placements:
        tile = detail_tiles[index].copy()
        alpha = tile.getchannel("A")
        tile = ImageEnhance.Contrast(tile).enhance(1.35)
        tile.putalpha(alpha.point(lambda a: int(a * 0.24)))
        overlay.alpha_composite(tile, (x, y))
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius=0.35))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    overlay.save(OUT)
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
