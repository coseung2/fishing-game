#!/usr/bin/env python
"""Create RunPod-safe workflow copies by removing unavailable utility nodes from the handoff bundle."""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.export_runpod_job_bundle import make_zip, write_readme

DEFAULT_BUNDLE = ROOT / "runpod_jobs" / "vertical_slice_assets"
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_safe_workflow_patch.json"
REMOVABLE_NODE_TYPES = {"LTXFloatToInt", "RAMCleanup"}


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def fallback_source_for_safe_workflow(source: Path, asset_key: str) -> Path:
    if source.exists() and load_json(source).get("nodes"):
        return source
    fallback_names = {
        "bobber_basic_bite": "ltx_bobber_bite_i2v_v02_sprite.json",
        "aquarium_plant_idle": "ltx_aquarium_prop_i2v_v02_sprite.json",
        "char_player_cast": "ltx_character_cast_i2v_v02_sprite.json",
    }
    fallback = ROOT / "comfyui_workflows" / "ltx" / fallback_names.get(asset_key, "")
    return fallback if fallback.exists() else source


def set_widget_value(node: dict, input_name: str, value) -> bool:
    widget_index = 0
    for input_item in node.get("inputs", []):
        if not isinstance(input_item, dict) or "widget" not in input_item:
            continue
        if input_item.get("name") == input_name:
            values = node.setdefault("widgets_values", [])
            while len(values) <= widget_index:
                values.append(None)
            values[widget_index] = value
            return True
        widget_index += 1
    return False


def remove_links(data: dict, removed_node_ids: set[int], removed_link_ids: set[int]) -> None:
    links = []
    for link in data.get("links", []):
        if len(link) >= 4 and (link[1] in removed_node_ids or link[3] in removed_node_ids):
            removed_link_ids.add(int(link[0]))
            continue
        if int(link[0]) in removed_link_ids:
            continue
        links.append(link)
    data["links"] = links
    for node in data.get("nodes", []):
        for input_item in node.get("inputs", []) or []:
            if isinstance(input_item, dict) and input_item.get("link") in removed_link_ids:
                input_item["link"] = None
        for output_item in node.get("outputs", []) or []:
            if not isinstance(output_item, dict) or output_item.get("links") is None:
                continue
            output_item["links"] = [link_id for link_id in output_item.get("links", []) if link_id not in removed_link_ids]
            if not output_item["links"]:
                output_item["links"] = None


def patch_workflow(source: Path, destination: Path, intended_fps: int) -> dict:
    data = load_json(source)
    nodes = data.get("nodes", []) if isinstance(data.get("nodes", []), list) else []
    node_by_id = {int(node.get("id")): node for node in nodes if isinstance(node, dict) and node.get("id") is not None}
    removed_node_ids: set[int] = set()
    removed_link_ids: set[int] = set()
    prompt_frame_rate_widgets = 0
    removed_types: list[str] = []

    for node in nodes:
        if not isinstance(node, dict) or node.get("type") != "LTXFloatToInt":
            continue
        node_id = int(node.get("id"))
        removed_node_ids.add(node_id)
        removed_types.append("LTXFloatToInt")
        for link in data.get("links", []):
            if len(link) < 4 or int(link[1]) != node_id:
                continue
            target = node_by_id.get(int(link[3]))
            if target and target.get("type") == "DenoLTXPromptGuide":
                for input_item in target.get("inputs", []) or []:
                    if input_item.get("name") == "frame_rate" and input_item.get("link") == link[0]:
                        input_item["link"] = None
                        if set_widget_value(target, "frame_rate", intended_fps):
                            prompt_frame_rate_widgets += 1
            removed_link_ids.add(int(link[0]))

    for node in nodes:
        if not isinstance(node, dict) or node.get("type") != "RAMCleanup":
            continue
        removed_node_ids.add(int(node.get("id")))
        removed_types.append("RAMCleanup")

    remove_links(data, removed_node_ids, removed_link_ids)
    data["nodes"] = [node for node in nodes if int(node.get("id", -1)) not in removed_node_ids]
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return {
        "source": display_path(source),
        "destination": display_path(destination),
        "removed_node_ids": sorted(removed_node_ids),
        "removed_link_ids": sorted(removed_link_ids),
        "removed_types": sorted(set(removed_types)),
        "prompt_frame_rate_widgets": prompt_frame_rate_widgets,
        "passed": destination.exists() and not any(node.get("type") in REMOVABLE_NODE_TYPES for node in data.get("nodes", [])),
    }


def safe_name(workflow_name: str) -> str:
    path = Path(workflow_name)
    stem = path.stem
    if stem.endswith("_v03_runpod_safe"):
        return path.name
    if stem.endswith("_v02_sprite"):
        stem = stem.removesuffix("_v02_sprite") + "_v03_runpod_safe"
    else:
        stem = stem + "_v03_runpod_safe"
    return stem + path.suffix


def patch_bundle(bundle_dir: Path, create_zip: bool = False) -> dict:
    manifest_path = bundle_dir / "RUNPOD_JOB_MANIFEST.json"
    manifest = load_json(manifest_path)
    jobs = manifest.get("jobs", []) if isinstance(manifest.get("jobs", []), list) else []
    workflows_dir = bundle_dir / "workflows"
    results = []
    copied_workflows = set(manifest.get("copied_workflows", []))
    for job in jobs:
        workflow_name = Path(str(job.get("workflow", ""))).name
        source = workflows_dir / workflow_name
        if not source.exists():
            source = ROOT / str(job.get("workflow", ""))
        source = fallback_source_for_safe_workflow(source, str(job.get("asset_key", "")))
        destination = workflows_dir / safe_name(workflow_name)
        result = patch_workflow(source, destination, int(job.get("intended_fps", 10) or 10))
        result["asset_key"] = str(job.get("asset_key", ""))
        results.append(result)
        if result["passed"]:
            job["source_workflow"] = job.get("workflow", "")
            job["workflow"] = display_path(destination)
            job["runpod_safe_workflow"] = True
            copied_workflows.add(display_path(destination))
    manifest["purpose"] = "Run these ComfyUI LTX v03 runpod-safe sprite workflows on RunPod, then copy raw PNG frames back into the listed local folders."
    manifest["runpod_safe_patch"] = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "removed_node_types": sorted(REMOVABLE_NODE_TYPES),
    }
    manifest["copied_workflows"] = sorted(copied_workflows)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    write_readme(manifest, bundle_dir)
    zip_path = make_zip(bundle_dir) if create_zip else None
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "bundle": display_path(bundle_dir),
        "manifest": display_path(manifest_path),
        "zip": display_path(zip_path) if zip_path is not None else "",
        "patched_count": sum(1 for item in results if item["passed"]),
        "failed_count": sum(1 for item in results if not item["passed"]),
        "workflows": results,
        "passed": bool(results) and all(item["passed"] for item in results),
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Safe Workflow Patch",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Bundle: `{report['bundle']}`",
        f"- Manifest: `{report['manifest']}`",
        f"- Zip: `{report.get('zip', '')}`",
        f"- Patched workflows: {report['patched_count']}",
        f"- Failed workflows: {report['failed_count']}",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        "",
        "| asset | source | safe workflow | removed types | fps widgets | result |",
        "|---|---|---|---|---:|---|",
    ]
    for item in report["workflows"]:
        lines.append(
            f"| {item.get('asset_key', '')} | `{item['source']}` | `{item['destination']}` | "
            f"{', '.join(item.get('removed_types', [])) or '-'} | {item.get('prompt_frame_rate_widgets', 0)} | "
            f"{'PASS' if item['passed'] else 'FAIL'} |"
        )
    lines.extend(
        [
            "",
            "## Notes",
            "",
            "- Original v02 workflows are preserved.",
            "- `LTXFloatToInt` is removed after copying its intended FPS into the Deno prompt guide frame-rate widget.",
            "- `RAMCleanup` is removed from the bundle workflow because it only follows the preview output and is not part of the raw PNG sprite path.",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Patch exported RunPod workflows into v03 runpod-safe copies.")
    parser.add_argument("--bundle", default=str(DEFAULT_BUNDLE))
    parser.add_argument("--zip", action="store_true", help="Refresh the bundle zip after patching.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = patch_bundle(Path(args.bundle), args.zip)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_safe_workflow_patch_json={json_path}")
    print(f"runpod_safe_workflow_patch_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
