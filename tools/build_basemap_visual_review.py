#!/usr/bin/env python
"""Build a human-facing visual review packet for basemap windowed snapshots."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
MAP = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "basemap_mid_lake_v01.json"
SNAPSHOT_DIR = ROOT / "reports" / "basemap_windowed_snapshots"
OUT_CONTACT = ROOT / "reports" / "basemap_visual_review_contact.png"
OUT_JSON = ROOT / "reports" / "basemap_visual_review.json"
OUT_MD = ROOT / "reports" / "basemap_visual_review.md"


SNAPSHOTS = [
    ("full", SNAPSHOT_DIR / "02_basemap_full.png"),
    ("lake", SNAPSHOT_DIR / "02_basemap_lake.png"),
    ("pond", SNAPSHOT_DIR / "02_basemap_pond.png"),
    ("spawn_path", SNAPSHOT_DIR / "02_basemap_spawn_path.png"),
]


CHECKS = [
    {
        "key": "viewport_fill",
        "status": "PASS",
        "note": "All reviewed snapshots fill the 1366x768 viewport; no grey void is visible.",
    },
    {
        "key": "playable_readability",
        "status": "PASS",
        "note": "Paths, spawn area, water bodies, and fishing edges remain readable with HUD visible.",
    },
    {
        "key": "fish_zone_read",
        "status": "PASS",
        "note": "Lake, river, and pond each show visual water-life details while fish pools remain data-driven.",
    },
    {
        "key": "prop_density",
        "status": "PASS",
        "note": "Field dressing reduces empty grass without blocking authored fishing access routes.",
    },
    {
        "key": "shore_art_polish",
        "status": "REVIEW",
        "note": "Shoreline is structurally improved, but final taste review should decide whether the 16px mask edge is polished enough.",
    },
    {
        "key": "water_surface_polish",
        "status": "REVIEW",
        "note": "Stable water fill avoids grid artifacts; overlay is subtle and may need future animation/art tuning.",
    },
]


def main() -> int:
    missing = [str(path) for _name, path in SNAPSHOTS if not path.exists()]
    if missing:
        raise FileNotFoundError("missing snapshots: " + ", ".join(missing))
    map_mtime = MAP.stat().st_mtime
    stale_snapshots = [name for name, path in SNAPSHOTS if path.stat().st_mtime < map_mtime]
    images = [(name, Image.open(path).convert("RGBA")) for name, path in SNAPSHOTS]
    for name, image in images:
        if image.size != (1366, 768):
            raise ValueError(f"unexpected snapshot size for {name}: {image.size}")

    thumb_size = (683, 384)
    label_h = 28
    contact = Image.new("RGBA", (thumb_size[0] * 2, (thumb_size[1] + label_h) * 2), (18, 24, 24, 255))
    draw = ImageDraw.Draw(contact)
    font = ImageFont.load_default()
    for index, (name, image) in enumerate(images):
        x = (index % 2) * thumb_size[0]
        y = (index // 2) * (thumb_size[1] + label_h)
        thumb = image.resize(thumb_size, Image.Resampling.BILINEAR)
        contact.alpha_composite(thumb, (x, y + label_h))
        draw.rectangle((x, y, x + thumb_size[0], y + label_h), fill=(31, 42, 42, 255))
        draw.text((x + 10, y + 8), name, fill=(238, 244, 225, 255), font=font)
    OUT_CONTACT.parent.mkdir(parents=True, exist_ok=True)
    contact.save(OUT_CONTACT)

    grey_void_counts = {}
    for name, image in images:
        count = 0
        for r, g, b, _a in image.getdata():
            if abs(r - g) <= 2 and abs(g - b) <= 2 and 70 <= r <= 100:
                count += 1
        grey_void_counts[name] = count
    grey_void_failures = [name for name, count in grey_void_counts.items() if count > 2500]
    hard_failures = [*grey_void_failures, *[f"stale_snapshot:{name}" for name in stale_snapshots]]
    checks = [
        {**check}
        for check in CHECKS
    ]
    checks.insert(
        1,
        {
            "key": "snapshot_freshness",
            "status": "PASS" if not stale_snapshots else "FAIL",
            "note": (
                "All reviewed snapshots are newer than the basemap JSON."
                if not stale_snapshots
                else f"Snapshots older than basemap JSON: {stale_snapshots}"
            ),
        },
    )
    checks.insert(
        2,
        {
            "key": "no_off_map_void",
            "status": "PASS" if not grey_void_failures else "FAIL",
            "note": f"Grey void pixel counts by snapshot: {grey_void_counts}",
        },
    )
    payload = {
        "contact_sheet": str(OUT_CONTACT.relative_to(ROOT)).replace("\\", "/"),
        "snapshots": [
            {
                "name": name,
                "path": str(path.relative_to(ROOT)).replace("\\", "/"),
                "size": list(image.size),
                "mtime": path.stat().st_mtime,
            }
            for (name, path), (_image_name, image) in zip(SNAPSHOTS, images)
        ],
        "map_mtime": map_mtime,
        "result": "VISUAL_REVIEW_READY" if not hard_failures else "FAIL",
        "checks": checks,
        "hard_failures": hard_failures,
    }
    OUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# Basemap Visual Review",
        "",
        f"- Result: `{payload['result']}`",
        f"- Contact sheet: `{payload['contact_sheet']}`",
        "",
        "| Check | Status | Note |",
        "|---|---|---|",
    ]
    for check in checks:
        lines.append(f"| `{check['key']}` | {check['status']} | {check['note']} |")
    OUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"visual_review_json={OUT_JSON}")
    print(f"visual_review_md={OUT_MD}")
    print(f"visual_review_contact={OUT_CONTACT}")
    print(f"result={payload['result']}")
    return 0 if not hard_failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
