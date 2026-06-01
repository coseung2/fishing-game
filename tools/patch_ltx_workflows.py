#!/usr/bin/env python
"""Patch LTX workflow variants into sprite-production copies without overwriting originals."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from ltx_workflow_utils import (
    REPORTS_DIR,
    find_nodes,
    find_nodes_containing,
    get_ui_input,
    link_origin,
    load_json,
    load_manifest,
    node_title,
    node_type,
    raw_prefix_for_variant,
    remove_input_link,
    set_last_ids,
    set_ui_widget,
    sprite_filename,
    ui_widget_map,
    variant_items,
    workflow_path,
    write_json,
)


PROMPT_PATCHES = {
    "ltx_character_walk_i2v_v01.json": {
        "positive_add": " Fixed ground baseline, feet stay on the same ground line, no sliding, no change in scale, no camera drift, full body remains visible.",
        "negative_add": " sliding feet, drifting ground line, changing scale, camera drift, cropped body",
    },
    "ltx_character_cast_i2v_v01.json": {
        "positive_replace": {
            "loopable action preview": "short game action animation with a clear start pose and clear end pose",
            "loopable": "one-shot",
        },
        "positive_add": " Starts from idle stance and ends in stable fishing stance.",
        "negative_add": " looping idle, unclear start pose, unclear end pose",
    },
    "ltx_fish_swim_i2v_v01.json": {
        "positive_add": " The fish does not move across the canvas, background remains perfectly static, same fish silhouette, loopable short swim cycle.",
        "negative_add": " fish translates across canvas, drifting fish, moving background, changing silhouette",
    },
    "ltx_bobber_bite_i2v_v01.json": {
        "negative_add": " changing waterline, moving camera, bobber changes size, extra bobbers",
    },
    "ltx_reel_spin_i2v_v01.json": {
        "note": "reel_spin은 AI I2V보다 reel_body/reel_handle 파츠 분리 후 Godot rotation 또는 수작업 4프레임이 더 안정적일 수 있다.",
    },
}


def append_unique(text: str, addition: str) -> str:
    if not addition or addition.strip() in text:
        return text
    spacer = "" if text.endswith(" ") else " "
    return text + spacer + addition.strip()


def patch_prompt_node(node: dict, variant_file: str, warnings: list[str]) -> None:
    patch = PROMPT_PATCHES.get(variant_file)
    if not patch:
        return
    values = node.get("widgets_values")
    if not isinstance(values, list):
        warnings.append(f"prompt_widget_not_list: node {node.get('id')}")
        return
    text_indices = [i for i, value in enumerate(values) if isinstance(value, str) and len(value) > 30]
    if not text_indices:
        warnings.append(f"prompt_text_not_found: node {node.get('id')}")
        return
    positive_index = text_indices[0]
    original_positive = values[positive_index]
    node.setdefault("properties", {})["tvl_original_positive_prompt"] = original_positive
    updated = original_positive
    for old, new in patch.get("positive_replace", {}).items():
        updated = updated.replace(old, new)
    updated = append_unique(updated, patch.get("positive_add", ""))
    values[positive_index] = updated

    negative_indices = [i for i in text_indices[1:] if i != positive_index]
    if negative_indices and patch.get("negative_add"):
        negative_index = negative_indices[-1]
        node.setdefault("properties", {})["tvl_original_negative_prompt"] = values[negative_index]
        values[negative_index] = append_unique(values[negative_index], patch["negative_add"])


def output_link_index(node: dict, output_slot: int = 0) -> int | None:
    outputs = node.get("outputs", [])
    if output_slot >= len(outputs):
        return None
    links = outputs[output_slot].get("links") if isinstance(outputs[output_slot], dict) else None
    if isinstance(links, list) and links:
        return links[0]
    return None


def source_for_vhs_images(workflow: dict) -> tuple[int, int, str] | None:
    preferred = []
    fallback = []
    for node in find_nodes(workflow, "VHS_VideoCombine"):
        images_input = get_ui_input(node, "images")
        origin = link_origin(workflow, images_input.get("link") if images_input else None)
        if not origin:
            continue
        widgets = ui_widget_map(node)
        prefix = str(widgets.get("filename_prefix", ""))
        item = (origin[0], origin[1], prefix)
        if prefix and not any(key in prefix.lower() for key in ("rife", "rtx", "upscale", "interpol")):
            preferred.append(item)
        else:
            fallback.append(item)
    return preferred[0] if preferred else (fallback[0] if fallback else None)


def add_raw_save_node(workflow: dict, variant_file: str, warnings: list[str]) -> bool:
    prefix = raw_prefix_for_variant(variant_file)
    for node in find_nodes(workflow, "SaveImage"):
        if ui_widget_map(node).get("filename_prefix") == prefix:
            return False
    source = source_for_vhs_images(workflow)
    if not source:
        warnings.append("manual patch required: could not find decoded image source before VHS_VideoCombine")
        return False
    origin_id, origin_slot, _ = source
    new_node_id = max([node.get("id", 0) for node in workflow.get("nodes", []) if isinstance(node.get("id"), int)] or [0]) + 1
    new_link_id = max([link[0] for link in workflow.get("links", []) if isinstance(link, list) and link] or [0]) + 1
    node = {
        "id": new_node_id,
        "type": "SaveImage",
        "pos": [1200, 1200],
        "size": [315, 58],
        "flags": {},
        "order": 999,
        "mode": 0,
        "inputs": [
            {"localized_name": "images", "name": "images", "type": "IMAGE", "link": new_link_id},
            {"localized_name": "filename_prefix", "name": "filename_prefix", "type": "STRING", "widget": {"name": "filename_prefix"}, "link": None},
        ],
        "outputs": [],
        "title": f"Sprite raw PNG - {variant_file}",
        "properties": {"Node name for S&R": "SaveImage", "tvl_sprite_path": True},
        "widgets_values": [prefix],
    }
    workflow.setdefault("nodes", []).append(node)
    workflow.setdefault("links", []).append([new_link_id, origin_id, origin_slot, new_node_id, 0, "IMAGE"])
    for source_node in workflow.get("nodes", []):
        if source_node.get("id") == origin_id:
            outputs = source_node.get("outputs", [])
            if origin_slot < len(outputs) and isinstance(outputs[origin_slot], dict):
                outputs[origin_slot].setdefault("links", [])
                if new_link_id not in outputs[origin_slot]["links"]:
                    outputs[origin_slot]["links"].append(new_link_id)
    set_last_ids(workflow)
    return True


def patch_workflow(workflow: dict, variant_file: str, meta: dict) -> tuple[dict, dict]:
    patched = json.loads(json.dumps(workflow))
    warnings: list[str] = []
    actions: list[str] = []

    frames = int(meta.get("frames", 0) or 0)
    fps = meta.get("fps")
    image_name = meta.get("input")

    for node in find_nodes(patched, "EmptyLTXVLatentVideo"):
        if frames and set_ui_widget(node, "length", frames):
            actions.append(f"set latent length {node.get('id')} -> {frames}")
        if remove_input_link(patched, node, "length"):
            actions.append(f"removed linked length input from node {node.get('id')}")

    for node in find_nodes(patched, "DenoMultiImageLoader"):
        if image_name:
            if set_ui_widget(node, "image_paths", image_name):
                actions.append(f"set input image {node.get('id')} -> {image_name}")
            else:
                warnings.append(f"could not set image_paths on DenoMultiImageLoader node {node.get('id')}")

    for node in find_nodes(patched, "DenoLTXSequencer"):
        if fps is not None and set_ui_widget(node, "frame_rate", int(fps)):
            actions.append(f"set sequencer fps {node.get('id')} -> {fps}")

    for node in find_nodes(patched, "VHS_VideoCombine"):
        if fps is not None and set_ui_widget(node, "frame_rate", float(fps)):
            actions.append(f"set preview fps {node.get('id')} -> {fps}")
        set_ui_widget(node, "trim_to_audio", False)
        if remove_input_link(patched, node, "audio"):
            actions.append(f"removed preview audio input from node {node.get('id')}")

    for node in find_nodes(patched, "DenoLTXPromptGuide"):
        patch_prompt_node(node, variant_file, warnings)

    if add_raw_save_node(patched, variant_file, warnings):
        actions.append(f"added raw PNG SaveImage -> {raw_prefix_for_variant(variant_file)}")

    interpolation_nodes = find_nodes_containing(patched)
    if interpolation_nodes:
        warnings.append("RIFE/RTX/interpolation/upscale nodes remain for preview path only; sprite raw SaveImage is separated from VHS source when detectable.")

    note = PROMPT_PATCHES.get(variant_file, {}).get("note")
    if note:
        warnings.append(note)

    return patched, {"actions": actions, "warnings": warnings}


def write_patch_reports(results: list[dict]) -> None:
    REPORTS_DIR.mkdir(parents=True, exist_ok=True)
    (REPORTS_DIR / "ltx_patch_report.json").write_text(json.dumps({"variants": results}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = ["# LTX Patch Report", ""]
    for item in results:
        lines.extend(
            [
                f"## {item['variant_file']}",
                "",
                f"- Source: `{item['source']}`",
                f"- Output: `{item.get('output')}`",
                f"- Applied: `{item.get('applied')}`",
                f"- Patch possible: `{item.get('patch_possible')}`",
                f"- Actions: `{item.get('actions')}`",
                f"- Warnings: `{item.get('warnings')}`",
                f"- Manual action required: `{item.get('manual_action_required')}`",
                "",
            ]
        )
    (REPORTS_DIR / "ltx_patch_report.md").write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", default="MANIFEST.json")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--apply", action="store_true")
    args = parser.parse_args()

    manifest_path, manifest = load_manifest(args.manifest)
    results = []
    for variant_file, meta in variant_items(manifest):
        source = workflow_path(manifest_path, variant_file)
        workflow = load_json(source)
        patched, report = patch_workflow(workflow, variant_file, meta)
        output = source.with_name(sprite_filename(variant_file))
        manual = []
        if any("manual patch required" in warning for warning in report["warnings"]):
            manual.append("Review graph manually before using sprite output.")
        if args.apply:
            write_json(output, patched)
        results.append(
            {
                "variant_file": variant_file,
                "source": str(source),
                "output": str(output),
                "applied": bool(args.apply),
                "patch_possible": not manual,
                "actions": report["actions"],
                "warnings": report["warnings"],
                "manual_action_required": manual,
            }
        )

    write_patch_reports(results)
    print(f"patch_report_json={REPORTS_DIR / 'ltx_patch_report.json'}")
    print(f"patch_report_md={REPORTS_DIR / 'ltx_patch_report.md'}")
    if args.dry_run:
        print("dry_run=true")


if __name__ == "__main__":
    main()
