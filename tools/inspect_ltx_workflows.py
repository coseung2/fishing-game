#!/usr/bin/env python
"""Inspect LTX 2.3 ComfyUI workflow variants for sprite-production readiness."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from ltx_workflow_utils import (
    REPORTS_DIR,
    find_nodes,
    find_nodes_containing,
    get_ui_input,
    is_ui_workflow,
    link_origin,
    load_json,
    load_manifest,
    node_title,
    node_type,
    raw_prefix_for_variant,
    ui_widget_map,
    variant_items,
    workflow_path,
)


def first_widget_value(nodes, key):
    for node in nodes:
        mapping = ui_widget_map(node)
        if key in mapping:
            return mapping[key]
    return None


def inspect_variant(manifest_path: Path, variant_file: str, meta: dict) -> dict:
    result = {
        "variant_file": variant_file,
        "variant_id": meta.get("id"),
        "workflow_path": None,
        "intended_fps": meta.get("fps"),
        "intended_frames": meta.get("frames"),
        "input_image_source": meta.get("input"),
        "actual_fps_values": [],
        "actual_latent_lengths": [],
        "seconds_based_nodes": [],
        "deno_ltx_sequencer": [],
        "mp4_preview_nodes": [],
        "raw_png_nodes": [],
        "interpolation_nodes": [],
        "sprite_raw_prefix": raw_prefix_for_variant(variant_file),
        "warnings": [],
        "manual_action_required": [],
    }
    try:
        path = workflow_path(manifest_path, variant_file)
        result["workflow_path"] = str(path)
        workflow = load_json(path)
    except Exception as exc:  # noqa: BLE001
        result["warnings"].append(f"workflow_open_failed: {exc}")
        result["manual_action_required"].append("Open or restore the missing workflow JSON.")
        return result

    if not is_ui_workflow(workflow):
        result["warnings"].append("workflow_is_not_ui_json; limited inspection only")

    loaders = find_nodes(workflow, "DenoMultiImageLoader", "LoadImage")
    for loader in loaders:
        widgets = ui_widget_map(loader)
        result.setdefault("detected_input_nodes", []).append(
            {
                "id": loader.get("id"),
                "type": node_type(loader),
                "title": node_title(loader),
                "image_paths": widgets.get("image_paths") or widgets.get("image"),
            }
        )
    if not loaders:
        result["warnings"].append("no_input_image_loader_detected")

    latent_nodes = find_nodes(workflow, "EmptyLTXVLatentVideo")
    for node in latent_nodes:
        widgets = ui_widget_map(node)
        length_link = get_ui_input(node, "length")
        result["actual_latent_lengths"].append(
            {
                "id": node.get("id"),
                "title": node_title(node),
                "widget_length": widgets.get("length"),
                "length_link": length_link.get("link") if length_link else None,
                "length_link_origin": link_origin(workflow, length_link.get("link")) if length_link else None,
            }
        )
        if length_link and length_link.get("link") is not None:
            result["warnings"].append(f"latent_length_is_linked: node {node.get('id')}")

    for node in find_nodes(workflow, "DenoLTXSequencer"):
        widgets = ui_widget_map(node)
        result["deno_ltx_sequencer"].append(
            {
                "id": node.get("id"),
                "title": node_title(node),
                "num_images": widgets.get("num_images"),
                "insert_mode": widgets.get("insert_mode"),
                "frame_rate": widgets.get("frame_rate"),
                "strength_sync": widgets.get("strength_sync"),
                "strength_values": {k: v for k, v in widgets.items() if k.startswith("strength")},
            }
        )

    for node in find_nodes(workflow, "PrimitiveInt", "PrimitiveFloat", "JWInteger", "MathExpression", "CR Integer Multiple"):
        title = node_title(node).lower()
        if "second" in title or "fps" in title or "duration" in title:
            result["seconds_based_nodes"].append({"id": node.get("id"), "type": node_type(node), "title": node_title(node)})
    for node in workflow.get("nodes", []):
        haystack = f"{node_type(node)} {node_title(node)}".lower()
        if "second" in haystack or "duration" in haystack:
            result["seconds_based_nodes"].append({"id": node.get("id"), "type": node_type(node), "title": node_title(node)})

    for node in find_nodes(workflow, "VHS_VideoCombine"):
        widgets = ui_widget_map(node)
        result["mp4_preview_nodes"].append(
            {
                "id": node.get("id"),
                "title": node_title(node),
                "filename_prefix": widgets.get("filename_prefix"),
                "format": widgets.get("format"),
                "frame_rate": widgets.get("frame_rate"),
                "has_audio_link": bool(get_ui_input(node, "audio") and get_ui_input(node, "audio").get("link")),
            }
        )
        fps = widgets.get("frame_rate")
        if fps is not None:
            result["actual_fps_values"].append(fps)

    for node in find_nodes(workflow, "SaveImage"):
        widgets = ui_widget_map(node)
        result["raw_png_nodes"].append(
            {
                "id": node.get("id"),
                "title": node_title(node),
                "filename_prefix": widgets.get("filename_prefix"),
            }
        )

    for node in find_nodes_containing(workflow):
        result["interpolation_nodes"].append({"id": node.get("id"), "type": node_type(node), "title": node_title(node)})

    if not result["raw_png_nodes"]:
        result["warnings"].append("missing_raw_png_saveimage_node")
    if result["interpolation_nodes"]:
        result["warnings"].append("preview_interpolation_or_upscale_nodes_present")

    return result


def write_reports(results: list[dict]) -> None:
    REPORTS_DIR.mkdir(parents=True, exist_ok=True)
    json_path = REPORTS_DIR / "ltx_workflow_inspection.json"
    md_path = REPORTS_DIR / "ltx_workflow_inspection.md"
    json_path.write_text(json.dumps({"variants": results}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    lines = ["# LTX Workflow Inspection", ""]
    for item in results:
        lines.extend(
            [
                f"## {item['variant_file']}",
                "",
                f"- Variant ID: `{item.get('variant_id')}`",
                f"- Workflow: `{item.get('workflow_path')}`",
                f"- Intended FPS/Frames: `{item.get('intended_fps')}` / `{item.get('intended_frames')}`",
                f"- Input image: `{item.get('input_image_source')}`",
                f"- Latent lengths: `{item.get('actual_latent_lengths')}`",
                f"- MP4 preview nodes: `{len(item.get('mp4_preview_nodes', []))}`",
                f"- Raw PNG SaveImage nodes: `{len(item.get('raw_png_nodes', []))}`",
                f"- RIFE/RTX/Interpolation/UpScale nodes: `{len(item.get('interpolation_nodes', []))}`",
                f"- Warnings: `{item.get('warnings')}`",
                f"- Manual action required: `{item.get('manual_action_required')}`",
                "",
            ]
        )
    md_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", default="MANIFEST.json", help="Path to MANIFEST.json or filename under comfyui_workflows/ltx")
    args = parser.parse_args()

    manifest_path, manifest = load_manifest(args.manifest)
    results = [inspect_variant(manifest_path, name, meta) for name, meta in variant_items(manifest)]
    write_reports(results)
    print(f"inspection_json={REPORTS_DIR / 'ltx_workflow_inspection.json'}")
    print(f"inspection_md={REPORTS_DIR / 'ltx_workflow_inspection.md'}")


if __name__ == "__main__":
    main()

