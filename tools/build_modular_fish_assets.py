#!/usr/bin/env python
"""Build modular fish part sheets from approved runtime sprites."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps


ROOT = Path(__file__).resolve().parents[1]

GROUPS = {
    "carp_like": {
        "display_name": "잉어/붕어형",
        "metadata": "fish_carp_swim_64x32_4f_v06.json",
        "canvas": (128, 96),
        "body": (38, 29, 94, 64),
        "belly": (43, 48, 88, 66),
        "tail": (84, 34, 113, 61),
        "fin_polygons": [[(60, 31), (72, 18), (80, 34)], [(57, 58), (70, 73), (77, 58)]],
        "anchors": {
            "head": [42, 48],
            "body_center": [66, 48],
            "tail_joint": [88, 48],
            "dorsal_fin_joint": [66, 31],
            "pectoral_fin_joint": [62, 56],
            "belly_line": [65, 62],
        },
        "defaults": {"body_color": "gold", "secondary_color": "cream", "pattern": "spots", "tail_type": "round", "fin_type": "short", "shine": "none", "size_scale": 1.0},
        "palettes": {
            "body_color": {"brown": "#9b6a3c", "gold": "#e7a63f", "white": "#f4ead5", "black": "#35302c", "red": "#c9553f", "blue_gray": "#6f8d9d"},
            "secondary_color": {"none": "#ffffff00", "cream": "#f4d99d", "orange": "#d97b35", "charcoal": "#4a4038"},
        },
    },
    "minnow_like": {
        "display_name": "송사리/소형어형",
        "metadata": "fish_minnow_swim_96x64_4f_v01.json",
        "canvas": (96, 64),
        "body": (22, 24, 70, 43),
        "belly": (26, 35, 65, 47),
        "tail": (63, 24, 88, 44),
        "fin_polygons": [[(42, 25), (52, 15), (59, 27)], [(39, 41), (52, 54), (58, 42)]],
        "anchors": {
            "head": [24, 34],
            "body_center": [48, 34],
            "tail_joint": [66, 34],
            "dorsal_fin_joint": [48, 25],
            "pectoral_fin_joint": [43, 41],
            "belly_line": [48, 45],
        },
        "defaults": {"body_color": "silver", "secondary_color": "none", "pattern": "lateral_line", "tail_type": "fork", "fin_type": "short", "shine": "none", "size_scale": 1.0},
        "palettes": {
            "body_color": {"silver": "#c6d0cc", "olive": "#8d9863", "pale_gold": "#d7bd70", "blue": "#5c91c2", "white": "#edf0df"},
            "secondary_color": {"none": "#ffffff00", "cream": "#e8d6ad", "orange": "#d89042", "charcoal": "#3d4540"},
        },
    },
    "catfish_like": {
        "display_name": "메기/바닥어형",
        "metadata": "fish_catfish_swim_96x64_4f_v01.json",
        "canvas": (128, 96),
        "body": (33, 34, 96, 62),
        "belly": (39, 52, 88, 68),
        "tail": (84, 35, 114, 62),
        "fin_polygons": [[(54, 58), (70, 78), (82, 60)], [(49, 36), (63, 24), (74, 37)]],
        "anchors": {
            "head": [39, 50],
            "body_center": [66, 50],
            "tail_joint": [90, 50],
            "dorsal_fin_joint": [62, 36],
            "pectoral_fin_joint": [60, 60],
            "belly_line": [65, 65],
        },
        "defaults": {"body_color": "mud_brown", "secondary_color": "cream", "pattern": "mottle", "tail_type": "paddle", "fin_type": "low", "shine": "none", "size_scale": 1.0},
        "palettes": {
            "body_color": {"mud_brown": "#695b38", "slate": "#586168", "olive": "#687240", "albino": "#e6d5b7", "gold": "#c99b47"},
            "secondary_color": {"none": "#ffffff00", "cream": "#cdbb8b", "orange": "#b9793f", "charcoal": "#373b35"},
        },
    },
}


def res_to_path(path: str) -> Path:
    if path.startswith("res://"):
        return ROOT / "godot_fishing_aquarium" / path.removeprefix("res://")
    return Path(path)


def first_frame(source: Image.Image, metadata: dict) -> Image.Image:
    return source.crop((0, 0, int(metadata["cell_width"]), int(metadata["cell_height"]))).convert("RGBA")


def paste_center(src: Image.Image, size: tuple[int, int]) -> Image.Image:
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.alpha_composite(src, ((size[0] - src.width) // 2, (size[1] - src.height) // 2))
    return canvas


def alpha_mask(image: Image.Image, threshold: int = 12) -> Image.Image:
    return image.getchannel("A").point(lambda value: 255 if value > threshold else 0)


def ellipse_mask(size: tuple[int, int], bbox: tuple[int, int, int, int], blur: float = 0.0) -> Image.Image:
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    draw.ellipse(bbox, fill=255)
    return mask.filter(ImageFilter.GaussianBlur(blur)) if blur else mask


def colored_from_mask(mask: Image.Image, color: tuple[int, int, int, int]) -> Image.Image:
    output = Image.new("RGBA", mask.size, color)
    output.putalpha(mask)
    return output


def build_patterns(body_mask: Image.Image, group_key: str) -> dict[str, Image.Image]:
    size = body_mask.size
    spots = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(spots)
    centers = [(int(size[0] * x), int(size[1] * y), r) for x, y, r in [(0.42, 0.48, 2), (0.52, 0.42, 3), (0.62, 0.52, 2), (0.72, 0.47, 3)]]
    for x, y, r in centers:
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(58, 35, 22, 170))
    spots.putalpha(ImageChops.multiply(spots.getchannel("A"), body_mask))

    stripes = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(stripes)
    for x in [int(size[0] * n) for n in [0.42, 0.52, 0.62, 0.72]]:
        draw.line((x, int(size[1] * 0.30), x - 6, int(size[1] * 0.62)), fill=(62, 43, 28, 135), width=2)
    stripes.putalpha(ImageChops.multiply(stripes.getchannel("A"), body_mask))

    gradient_alpha = Image.new("L", size, 0)
    gdraw = ImageDraw.Draw(gradient_alpha)
    for y in range(size[1]):
        value = max(0, min(150, int((y - size[1] * 0.42) * 7)))
        gdraw.line((0, y, size[0], y), fill=value)
    gradient = Image.new("RGBA", size, (255, 236, 190, 0))
    gradient.putalpha(ImageChops.multiply(gradient_alpha, body_mask))

    lateral = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(lateral)
    draw.line((int(size[0] * 0.25), int(size[1] * 0.50), int(size[0] * 0.82), int(size[1] * 0.50)), fill=(43, 63, 70, 145), width=2)
    lateral.putalpha(ImageChops.multiply(lateral.getchannel("A"), body_mask))

    mottle = ImageChops.multiply(spots.getchannel("A").filter(ImageFilter.MaxFilter(5)), body_mask)
    return {
        "spots": spots,
        "stripes": stripes,
        "gradient": gradient,
        "lateral_line": lateral,
        "mottle": colored_from_mask(mottle, (58, 48, 35, 130)),
        "saddle": stripes,
        "speckles": spots,
    }


def build_group(group_key: str) -> dict:
    cfg = GROUPS[group_key]
    metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / cfg["metadata"]
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    source_path = res_to_path(metadata["path"])
    frame = paste_center(first_frame(Image.open(source_path).convert("RGBA"), metadata), cfg["canvas"])
    mask_all = alpha_mask(frame)
    body_mask = ImageChops.multiply(ellipse_mask(cfg["canvas"], cfg["body"], 0.7), mask_all.filter(ImageFilter.MaxFilter(5)))
    belly_mask = ImageChops.multiply(ellipse_mask(cfg["canvas"], cfg["belly"], 0.8), body_mask)
    tail_mask = ImageChops.multiply(ellipse_mask(cfg["canvas"], cfg["tail"], 0.4), mask_all.filter(ImageFilter.MaxFilter(7)))
    fin_mask = Image.new("L", cfg["canvas"], 0)
    draw = ImageDraw.Draw(fin_mask)
    for polygon in cfg["fin_polygons"]:
        draw.polygon(polygon, fill=255)
    fin_mask = ImageChops.multiply(fin_mask.filter(ImageFilter.GaussianBlur(0.4)), mask_all.filter(ImageFilter.MaxFilter(7)))

    layers = {
        "base_swim": frame,
        "mask_body": colored_from_mask(body_mask, (255, 255, 255, 255)),
        "mask_belly": colored_from_mask(belly_mask, (255, 255, 255, 255)),
        "mask_fins": colored_from_mask(fin_mask, (255, 255, 255, 255)),
        "mask_tail": colored_from_mask(tail_mask, (255, 255, 255, 255)),
        "tail_round": colored_from_mask(tail_mask, (238, 171, 65, 215)),
        "tail_fork": colored_from_mask(tail_mask.filter(ImageFilter.MaxFilter(5)), (223, 137, 55, 205)),
        "tail_fan": colored_from_mask(tail_mask.filter(ImageFilter.MaxFilter(9)), (255, 199, 93, 190)),
        "tail_paddle": colored_from_mask(tail_mask.filter(ImageFilter.MaxFilter(7)), (116, 91, 55, 215)),
        "tail_needle": colored_from_mask(ImageOps.autocontrast(tail_mask.filter(ImageFilter.MinFilter(3))), (174, 181, 141, 205)),
        "fin_short": colored_from_mask(fin_mask, (232, 158, 72, 205)),
        "fin_long": colored_from_mask(fin_mask.filter(ImageFilter.MaxFilter(5)), (235, 173, 92, 190)),
        "fin_veil": colored_from_mask(fin_mask.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(0.8)), (245, 198, 125, 165)),
        "fin_low": colored_from_mask(fin_mask, (98, 82, 56, 205)),
        "fin_broad": colored_from_mask(fin_mask.filter(ImageFilter.MaxFilter(5)), (129, 105, 70, 190)),
        "fin_streamer": colored_from_mask(fin_mask.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(0.6)), (194, 202, 168, 175)),
        "shine_silver": colored_from_mask(body_mask.filter(ImageFilter.MinFilter(5)), (225, 242, 255, 70)),
        "shine_rainbow": colored_from_mask(body_mask.filter(ImageFilter.MinFilter(5)), (196, 225, 255, 82)),
        "shine_pearl": colored_from_mask(body_mask.filter(ImageFilter.MinFilter(5)), (238, 246, 230, 72)),
        "shine_muddy_gold": colored_from_mask(body_mask.filter(ImageFilter.MinFilter(5)), (218, 178, 89, 70)),
    }
    for key, image in build_patterns(body_mask, group_key).items():
        layers[f"patterns_{key}"] = image

    source_dir = ROOT / "art_sources" / "generated" / "fish" / "modular" / group_key
    godot_dir = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "modular" / group_key
    prompt_path = ROOT / "art_sources" / "generated" / "prompts" / f"modular_{group_key}_v01.prompt.txt"
    source_dir.mkdir(parents=True, exist_ok=True)
    godot_dir.mkdir(parents=True, exist_ok=True)
    prompt_path.write_text(
        f"Derived modular {group_key} fish part sheet from approved runtime sprite {cfg['metadata']}.\n"
        "Purpose: breeding system masks and overlays, not new complete offspring PNGs.\n",
        encoding="utf-8",
    )

    layer_manifest = {}
    for key, image in layers.items():
        source_output = source_dir / f"{key}_v01.png"
        godot_output = godot_dir / f"{key}_v01.png"
        image.save(source_output)
        image.save(godot_output)
        layer_manifest[key] = {
            "path": f"res://assets/sprites/fish/modular/{group_key}/{key}_v01.png",
            "source_path": str(source_output.relative_to(ROOT)).replace("\\", "/"),
            "canvas": list(cfg["canvas"]),
        }

    profile = {
        "schema_version": 1,
        "body_group": group_key,
        "display_name": cfg["display_name"],
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "source_sprite": str(source_path.relative_to(ROOT)).replace("\\", "/"),
        "source_metadata": str(metadata_path.relative_to(ROOT)).replace("\\", "/"),
        "prompt_path": str(prompt_path.relative_to(ROOT)).replace("\\", "/"),
        "canvas": list(cfg["canvas"]),
        "anchors": cfg["anchors"],
        "layers": layer_manifest,
        "gene_defaults": cfg["defaults"],
        "gene_to_layer": {
            "pattern": {
                "spots": "patterns_spots",
                "stripes": "patterns_stripes",
                "gradient": "patterns_gradient",
                "lateral_line": "patterns_lateral_line",
                "mottle": "patterns_mottle",
                "saddle": "patterns_saddle",
                "speckles": "patterns_speckles",
            },
            "tail_type": {
                "round": "tail_round",
                "fork": "tail_fork",
                "fan": "tail_fan",
                "paddle": "tail_paddle",
                "needle": "tail_needle",
            },
            "fin_type": {
                "short": "fin_short",
                "long": "fin_long",
                "veil": "fin_veil",
                "low": "fin_low",
                "broad": "fin_broad",
                "streamer": "fin_streamer",
            },
            "shine": {
                "silver": "shine_silver",
                "rainbow": "shine_rainbow",
                "pearl": "shine_pearl",
                "muddy_gold": "shine_muddy_gold",
            },
        },
        "palettes": cfg["palettes"],
    }
    (godot_dir / "modular_profile.json").write_text(json.dumps(profile, ensure_ascii=False, indent=2), encoding="utf-8")
    (source_dir / "modular_profile.json").write_text(json.dumps(profile, ensure_ascii=False, indent=2), encoding="utf-8")
    return {
        "body_group": group_key,
        "layer_count": len(layer_manifest),
        "profile": str((godot_dir / "modular_profile.json").relative_to(ROOT)).replace("\\", "/"),
        "source_profile": str((source_dir / "modular_profile.json").relative_to(ROOT)).replace("\\", "/"),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Build modular fish assets.")
    parser.add_argument("--group", default="all", choices=["all", *GROUPS.keys()])
    parser.add_argument("--report", default=str(ROOT / "reports" / "modular_fish_assets.json"))
    args = parser.parse_args()
    groups = list(GROUPS.keys()) if args.group == "all" else [args.group]
    reports = [build_group(group) for group in groups]
    report = {"generated_at": datetime.now().isoformat(timespec="seconds"), "groups": reports}
    report_path = Path(args.report)
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"modular_fish_assets_report={report_path}")
    print(f"groups={','.join(item['body_group'] for item in reports)}")
    print(f"layer_count={sum(item['layer_count'] for item in reports)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
