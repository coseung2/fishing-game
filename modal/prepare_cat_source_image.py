#!/usr/bin/env python
"""Make a clean chroma-key i2v input from a native pixel-art cat export.

Only the largest connected opaque component is retained, so detached guide
marks/hearts are removed without redrawing any cat pixels.
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path

from PIL import Image


KEY_GREEN = (0, 255, 0, 255)


def largest_component(image: Image.Image) -> set[tuple[int, int]]:
    width, height = image.size
    pixels = image.load()
    seen: set[tuple[int, int]] = set()
    largest: set[tuple[int, int]] = set()
    for y in range(height):
        for x in range(width):
            start = (x, y)
            if start in seen or pixels[x, y][3] == 0:
                continue
            component = {start}
            seen.add(start)
            queue = deque([start])
            while queue:
                px, py = queue.popleft()
                for nx, ny in ((px + 1, py), (px - 1, py), (px, py + 1), (px, py - 1)):
                    point = (nx, ny)
                    if not (0 <= nx < width and 0 <= ny < height):
                        continue
                    if point in seen or pixels[nx, ny][3] == 0:
                        continue
                    seen.add(point)
                    component.add(point)
                    queue.append(point)
            if len(component) > len(largest):
                largest = component
    return largest


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--canvas", type=int, default=512)
    args = parser.parse_args()

    source = Image.open(args.input).convert("RGBA")
    keep = largest_component(source)
    cleaned = Image.new("RGBA", source.size, (0, 0, 0, 0))
    source_pixels = source.load()
    cleaned_pixels = cleaned.load()
    for x, y in keep:
        cleaned_pixels[x, y] = source_pixels[x, y]

    scale = min(args.canvas // source.width, args.canvas // source.height)
    if scale < 1:
        raise ValueError("canvas must be at least as large as the source image")
    scaled = cleaned.resize((source.width * scale, source.height * scale), Image.Resampling.NEAREST)
    output = Image.new("RGBA", (args.canvas, args.canvas), KEY_GREEN)
    offset = ((args.canvas - scaled.width) // 2, (args.canvas - scaled.height) // 2)
    output.alpha_composite(scaled, offset)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    output.convert("RGB").save(args.output)
    print(f"Wrote {args.output}")


if __name__ == "__main__":
    main()
