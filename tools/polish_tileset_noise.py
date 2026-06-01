from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageStat


DEFAULT_CALM_TILES = {
    0: "grass_a",
    1: "grass_b",
    2: "grass_flower",
    7: "water_a",
    8: "water_b",
    9: "deep_water_a",
    10: "deep_water_b",
    20: "dark_grass",
}


def parse_tile_map(value: str) -> dict[int, str]:
    if not value:
        return DEFAULT_CALM_TILES.copy()
    result: dict[int, str] = {}
    for item in value.split(","):
        if not item.strip():
            continue
        index, _, label = item.partition(":")
        result[int(index.strip())] = label.strip() or f"tile_{index.strip()}"
    return result


def tile_rect(index: int, columns: int, cell: int) -> tuple[int, int, int, int]:
    x = (index % columns) * cell
    y = (index // columns) * cell
    return x, y, x + cell, y + cell


def calm_tile(tile: Image.Image, passes: int, mode: str) -> Image.Image:
    if mode == "average":
        stat = ImageStat.Stat(tile.convert("RGBA"))
        r, g, b, a = [int(round(v)) for v in stat.mean]
        return Image.new("RGBA", tile.size, (r, g, b, a))
    result = tile.copy()
    alpha = result.getchannel("A")
    for _ in range(max(1, passes)):
        rgb = result.convert("RGB").filter(ImageFilter.MedianFilter(size=3))
        result = Image.merge("RGBA", (*rgb.split(), alpha))
    return result


def rms_delta(before: Image.Image, after: Image.Image) -> float:
    diff = ImageChops.difference(before.convert("RGB"), after.convert("RGB"))
    stat = ImageStat.Stat(diff)
    return float(sum(v * v for v in stat.rms) ** 0.5)


def polish_tileset(
    input_path: Path,
    output_path: Path,
    metadata_path: Path,
    columns: int,
    cell: int,
    calm_tiles: dict[int, str],
    passes: int,
    mode: str,
) -> dict:
    source = Image.open(input_path).convert("RGBA")
    output = source.copy()
    changed = []
    for index, label in calm_tiles.items():
        rect = tile_rect(index, columns, cell)
        tile = source.crop(rect)
        polished = calm_tile(tile, passes, mode)
        output.paste(polished, rect)
        changed.append(
            {
                "index": index,
                "label": label,
                "rect": list(rect),
                "rms_delta": round(rms_delta(tile, polished), 3),
            }
        )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output.save(output_path)
    metadata = {
        "source": str(input_path.as_posix()),
        "output": str(output_path.as_posix()),
        "cell_width": cell,
        "cell_height": cell,
        "columns": columns,
        "rows": source.height // cell,
        "operation": f"{mode}_noise_calm_postprocess",
        "passes": passes,
        "changed_tiles": changed,
        "note": "Postprocess of image_gen tileset to reduce repeated high-frequency grass/water noise while preserving tile index order.",
    }
    metadata_path.parent.mkdir(parents=True, exist_ok=True)
    metadata_path.write_text(json.dumps(metadata, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return metadata


def main() -> int:
    parser = argparse.ArgumentParser(description="Calm high-frequency noise in selected tiles of an image-generated tileset.")
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--metadata", required=True)
    parser.add_argument("--columns", type=int, default=8)
    parser.add_argument("--cell", type=int, default=32)
    parser.add_argument("--passes", type=int, default=1)
    parser.add_argument("--mode", choices=["median", "average"], default="median")
    parser.add_argument("--tiles", default="", help="Comma list like 0:grass_a,1:grass_b. Defaults to common grass/water tiles.")
    args = parser.parse_args()

    metadata = polish_tileset(
        Path(args.input),
        Path(args.output),
        Path(args.metadata),
        args.columns,
        args.cell,
        parse_tile_map(args.tiles),
        args.passes,
        args.mode,
    )
    print(f"Wrote {metadata['output']}")
    print(f"Changed {len(metadata['changed_tiles'])} tiles")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
