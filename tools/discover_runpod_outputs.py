#!/usr/bin/env python
"""Find likely RunPod/ComfyUI raw PNG output folders for the vertical slice assets."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path

try:
    from import_runpod_outputs import VARIANTS, discover_pngs, source_diagnosis
except ModuleNotFoundError:
    from tools.import_runpod_outputs import VARIANTS, discover_pngs, source_diagnosis


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_output_discovery.json"


def default_roots() -> list[Path]:
    home = Path.home()
    return [
        ROOT / "runpod_downloads",
        ROOT / "outputs",
        ROOT / "runpod_jobs",
        home / "Downloads",
        Path("F:/AI/ComfyUI/output"),
        Path("F:/AI/ComfyUI/outputs"),
    ]


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def top_png_directories(root: Path, limit: int = 8) -> list[dict]:
    if not root.exists():
        return []
    counts: dict[Path, int] = {}
    for png in root.rglob("*.png"):
        relative = str(png.relative_to(root)).replace("\\", "/").lower()
        if "/source_images/" in f"/{relative}" or Path(relative).name.startswith("source_"):
            continue
        counts[png.parent] = counts.get(png.parent, 0) + 1
    ranked = sorted(counts.items(), key=lambda item: item[1], reverse=True)
    return [
        {
            "directory": display_path(path),
            "count": count,
            "sample": display_path(next(path.glob("*.png"))),
        }
        for path, count in ranked[:limit]
    ]


def directory_keyword_score(text: str, keywords: list[str]) -> int:
    lowered = text.lower().replace("\\", "/")
    score = 0
    for keyword in keywords:
        normalized = keyword.lower()
        if normalized in lowered:
            score += 4
        for part in normalized.split("_"):
            if part and part in lowered:
                score += 1
    return score


def nearest_asset_candidates(root: Path, limit: int = 3) -> dict[str, list[dict]]:
    directories = top_png_directories(root, limit=24)
    result: dict[str, list[dict]] = {}
    for asset_key, config in VARIANTS.items():
        if not bool(config.get("required", True)):
            continue
        keywords = list(config.get("keywords", []))
        ranked = []
        for item in directories:
            searchable = f"{item.get('directory', '')} {item.get('sample', '')}"
            score = directory_keyword_score(searchable, keywords)
            if score <= 0:
                continue
            ranked.append(
                {
                    "directory": item.get("directory", ""),
                    "count": int(item.get("count", 0) or 0),
                    "sample": item.get("sample", ""),
                    "score": score,
                    "missing_keywords": [
                        keyword for keyword in keywords
                        if keyword.lower() not in searchable.lower().replace("\\", "/")
                    ],
                }
            )
        ranked.sort(key=lambda item: (int(item["score"]), int(item["count"])), reverse=True)
        result[asset_key] = ranked[:limit]
    return result


def score_source(root: Path) -> dict:
    diagnosis = source_diagnosis(root)
    items = []
    ready_required = 0
    matched_required = 0
    for asset_key, config in VARIANTS.items():
        files = discover_pngs(root, list(config["keywords"]))
        min_frames = int(config.get("min_frames", 1))
        required = bool(config.get("required", True))
        matched = len(files)
        if matched >= min_frames and required:
            ready_required += 1
        if matched > 0 and required:
            matched_required += 1
        status = "ready" if matched >= min_frames else "missing"
        if 0 < matched < min_frames:
            status = "insufficient_frames"
        items.append(
            {
                "asset_key": asset_key,
                "required": required,
                "status": status,
                "matched": matched,
                "min_frames": min_frames,
                "workflow": str(config.get("workflow", "")),
                "expected_output": str(config.get("expected_output", "")),
                "matched_files": [display_path(path) for path in files[:8]],
            }
        )
    total_pngs = 0
    if root.exists():
        total_pngs = sum(1 for _ in root.rglob("*.png"))
    return {
        "root": str(root),
        "exists": root.exists(),
        "diagnosis": diagnosis,
        "total_pngs": total_pngs,
        "ready_required": ready_required,
        "matched_required": matched_required,
        "top_png_directories": top_png_directories(root),
        "nearest_asset_candidates": nearest_asset_candidates(root),
        "items": items,
        "recommended": ready_required > 0 or matched_required > 0,
    }


def discover(roots: list[Path]) -> dict:
    unique_roots = []
    seen = set()
    for root in roots:
        key = str(root.resolve()) if root.exists() else str(root)
        if key in seen:
            continue
        seen.add(key)
        unique_roots.append(root)
    sources = [score_source(root) for root in unique_roots]
    sources.sort(
        key=lambda item: (
            int(item.get("ready_required", 0)),
            int(item.get("matched_required", 0)),
            int(item.get("total_pngs", 0)),
        ),
        reverse=True,
    )
    best = next((item for item in sources if item.get("recommended")), None)
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "roots": [str(root) for root in unique_roots],
        "best_source": best["root"] if best else "",
        "found_any_required": bool(best),
        "sources": sources,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Output Discovery",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Found required candidates: {'YES' if report.get('found_any_required') else 'NO'}",
        f"- Best source: `{report.get('best_source') or 'none'}`",
        "",
        "## Recommended Command",
        "",
    ]
    if report.get("best_source"):
        lines.append(
            f"```powershell\npython tools\\runpod_to_godot_assets.py --source \"{report['best_source']}\" --apply --strict\n```"
        )
    else:
        lines.append("- No downloaded required raw PNG candidates were found. Run the RunPod jobs from `reports/runpod_operator_checklist.md` first.")
    lines.extend(
        [
            "",
            "## Sources",
            "",
            "| root | exists | diagnosis | ready required | matched required | pngs |",
            "|---|---:|---|---:|---:|---:|",
        ]
    )
    for source in report["sources"]:
        diagnosis = source.get("diagnosis", {}).get("status", "unknown")
        lines.append(
            f"| `{source['root']}` | {'YES' if source['exists'] else 'NO'} | {diagnosis} | {source['ready_required']} | {source['matched_required']} | {source['total_pngs']} |"
        )
    lines.extend(["", "## Asset Matches", ""])
    for source in report["sources"]:
        if not source.get("recommended"):
            continue
        lines.append(f"### {source['root']}")
        lines.append("| asset | status | matched/min | workflow |")
        lines.append("|---|---|---:|---|")
        for item in source["items"]:
            if item["required"] or item["matched"] > 0:
                lines.append(
                    f"| {item['asset_key']} | {item['status']} | {item['matched']}/{item['min_frames']} | `{item['workflow']}` |"
                )
        lines.append("")
    lines.extend(["", "## PNG Folders That Did Not Match Required Keywords", ""])
    any_unmatched = False
    for source in report["sources"]:
        if source.get("recommended") or not source.get("top_png_directories"):
            continue
        any_unmatched = True
        lines.append(f"### {source['root']}")
        lines.append("| png folder | pngs | sample |")
        lines.append("|---|---:|---|")
        for item in source.get("top_png_directories", []):
            lines.append(f"| `{item.get('directory', '')}` | {item.get('count', 0)} | `{item.get('sample', '')}` |")
        lines.append("")
    if not any_unmatched:
        lines.append("- none")
    lines.extend(["", "## Nearest Required-Asset Candidates", ""])
    any_nearest = False
    for source in report["sources"]:
        candidates = source.get("nearest_asset_candidates", {})
        if not candidates:
            continue
        source_has_candidates = any(bool(items) for items in candidates.values())
        if not source_has_candidates:
            continue
        any_nearest = True
        lines.append(f"### {source['root']}")
        lines.append("| required asset | candidate folder | pngs | score | missing keywords |")
        lines.append("|---|---|---:|---:|---|")
        for asset_key, items in candidates.items():
            for item in items:
                missing = ", ".join(item.get("missing_keywords", [])) or "-"
                lines.append(
                    f"| {asset_key} | `{item.get('directory', '')}` | {item.get('count', 0)} | "
                    f"{item.get('score', 0)} | {missing} |"
                )
        lines.append("")
    if not any_nearest:
        lines.append("- No plausible near-miss candidates were found. Existing PNG folders do not resemble the required asset names.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Discover likely RunPod raw PNG output folders.")
    parser.add_argument("--root", action="append", default=[], help="Root folder to scan. Can be passed multiple times.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    roots = [Path(item) for item in args.root] if args.root else default_roots()
    report = discover(roots)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_output_discovery_json={json_path}")
    print(f"runpod_output_discovery_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
