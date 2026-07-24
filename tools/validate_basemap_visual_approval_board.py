#!/usr/bin/env python
"""Validate that the basemap visual approval HTML board references usable images."""

from __future__ import annotations

import json
import re
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
BOARD = REPORTS / "basemap_visual_approval_board.html"
OUTPUT_JSON = REPORTS / "basemap_visual_approval_board_validation.json"
OUTPUT_MD = REPORTS / "basemap_visual_approval_board_validation.md"


IMG_RE = re.compile(r'<img\s+[^>]*src="([^"]+)"', re.IGNORECASE)


def main() -> int:
    if not BOARD.exists():
        raise FileNotFoundError(f"missing board: {BOARD}")
    source = BOARD.read_text(encoding="utf-8")
    refs = IMG_RE.findall(source)
    images = []
    failures = []
    for ref in refs:
        path = (BOARD.parent / ref).resolve()
        exists = path.exists()
        size = [0, 0]
        if exists:
            with Image.open(path) as image:
                size = [image.width, image.height]
        if not exists:
            failures.append(f"missing image: {ref}")
        elif ref.startswith("basemap_windowed_snapshots/") and size != [1366, 768]:
            failures.append(f"unexpected snapshot size for {ref}: {size}")
        elif ref == "basemap_visual_review_contact.png" and size[0] < 1200:
            failures.append(f"contact sheet too small: {size}")
        images.append({"src": ref, "exists": exists, "size": size})

    required_commands = [
        "record_basemap_visual_approval.py --approve",
        "record_basemap_visual_approval.py --reject",
    ]
    for command in required_commands:
        if command not in source:
            failures.append(f"missing command: {command}")

    payload = {
        "board": str(BOARD.relative_to(ROOT)).replace("\\", "/"),
        "passed": not failures,
        "images": images,
        "failures": failures,
    }
    OUTPUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# Basemap Visual Approval Board Validation",
        "",
        f"- Board: `{payload['board']}`",
        f"- Result: {'PASS' if payload['passed'] else 'FAIL'}",
        "",
        "| Image | Size |",
        "|---|---:|",
    ]
    for item in images:
        lines.append(f"| `{item['src']}` | `{item['size'][0]}x{item['size'][1]}` |")
    if failures:
        lines.extend(["", "## Failures", ""])
        lines.extend(f"- {failure}" for failure in failures)
    OUTPUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"basemap_visual_approval_board_validation_json={OUTPUT_JSON}")
    print(f"basemap_visual_approval_board_validation_md={OUTPUT_MD}")
    print(f"result={'PASS' if payload['passed'] else 'FAIL'}")
    return 0 if payload["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
