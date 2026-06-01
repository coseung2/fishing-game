#!/usr/bin/env python
"""Clean purple/magenta spill from transparent water overlay atlas pixels."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]


def clean_pixel(r: int, g: int, b: int, a: int) -> tuple[int, int, int, int, bool]:
    if a == 0:
        return r, g, b, a, False
    if r >= 210 and g <= 95 and b >= 210:
        return r, g, b, 0, True
    purple_spill = r > 95 and b > 120 and g < 135 and b >= r - 25
    if not purple_spill:
        return r, g, b, a, False
    brightness = max(r, g, b)
    if brightness > 210:
        nr, ng, nb = 214, 245, 248
    elif brightness > 160:
        nr, ng, nb = 118, 212, 224
    else:
        nr, ng, nb = 48, 128, 164
    return nr, ng, nb, min(a, 150), True


def clean_image(input_path: Path, output_path: Path) -> dict:
    with Image.open(input_path) as raw:
        image = raw.convert("RGBA")
    pixels = image.load()
    changed = 0
    removed = 0
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = pixels[x, y]
            nr, ng, nb, na, did_change = clean_pixel(r, g, b, a)
            if did_change:
                changed += 1
                if na == 0:
                    removed += 1
                pixels[x, y] = (nr, ng, nb, na)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(output_path)
    return {
        "input": input_path.as_posix(),
        "output": output_path.as_posix(),
        "changed_pixels": changed,
        "removed_pixels": removed,
        "generated_at": datetime.now().isoformat(timespec="seconds"),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Clean purple/magenta spill from water overlay atlas.")
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--report", default=str(ROOT / "reports" / "water_overlay_spill_cleanup.json"))
    args = parser.parse_args()

    report = clean_image(Path(args.input), Path(args.output))
    report_path = Path(args.report)
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"water_overlay_spill_report={report_path}")
    print(f"changed_pixels={report['changed_pixels']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
