#!/usr/bin/env python
"""Utilities for inspecting and patching ComfyUI LTX workflow JSON files."""

from __future__ import annotations

import copy
import json
import re
from pathlib import Path
from typing import Any


LTX_DIR = Path("comfyui_workflows") / "ltx"
REPORTS_DIR = Path("reports")

INTERPOLATION_TYPES = (
    "rife",
    "rife",
    "interpolat",
    "upscale",
    "rtx",
    "vfi",
    "frameinterpolation",
    "frame_interpolation",
)


def resolve_manifest_path(path: str | Path) -> Path:
    candidate = Path(path)
    if candidate.exists():
        return candidate
    ltx_candidate = LTX_DIR / candidate
    if ltx_candidate.exists():
        return ltx_candidate
    raise FileNotFoundError(f"Manifest not found: {path}")


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def load_manifest(path: str | Path) -> tuple[Path, dict[str, Any]]:
    manifest_path = resolve_manifest_path(path)
    return manifest_path, load_json(manifest_path)


def variant_items(manifest: dict[str, Any]) -> list[tuple[str, dict[str, Any]]]:
    variants = manifest.get("variants", {})
    return [(name, dict(meta)) for name, meta in variants.items()]


def workflow_path(manifest_path: Path, variant_file: str) -> Path:
    candidate = manifest_path.parent / variant_file
    if candidate.exists():
        return candidate
    raise FileNotFoundError(f"Workflow not found: {candidate}")


def is_ui_workflow(workflow: Any) -> bool:
    return isinstance(workflow, dict) and isinstance(workflow.get("nodes"), list)


def nodes(workflow: dict[str, Any]) -> list[dict[str, Any]]:
    if is_ui_workflow(workflow):
        return workflow.get("nodes", [])
    return [
        {"id": node_id, "type": node.get("class_type"), "api_node": node}
        for node_id, node in workflow.items()
        if isinstance(node, dict) and "class_type" in node
    ]


def node_type(node: dict[str, Any]) -> str:
    return str(node.get("type") or node.get("class_type") or "")


def node_title(node: dict[str, Any]) -> str:
    return str(node.get("title") or node.get("_meta", {}).get("title") or "")


def find_nodes(workflow: dict[str, Any], *types: str) -> list[dict[str, Any]]:
    wanted = set(types)
    return [node for node in nodes(workflow) if node_type(node) in wanted]


def find_nodes_containing(workflow: dict[str, Any], patterns: tuple[str, ...] = INTERPOLATION_TYPES) -> list[dict[str, Any]]:
    found = []
    for node in nodes(workflow):
        haystack = f"{node_type(node)} {node_title(node)}".lower()
        if any(pattern.lower() in haystack for pattern in patterns):
            found.append(node)
    return found


def ui_widget_names(node: dict[str, Any]) -> list[str]:
    names = []
    for item in node.get("inputs", []):
        widget = item.get("widget") if isinstance(item, dict) else None
        if isinstance(widget, dict) and widget.get("name"):
            names.append(str(widget["name"]))
    return names


def ui_widget_map(node: dict[str, Any]) -> dict[str, Any]:
    values = node.get("widgets_values", [])
    if isinstance(values, dict):
        return dict(values)
    if not isinstance(values, list):
        return {}
    names = ui_widget_names(node)
    offset = max(0, len(values) - len(names))
    return {name: values[index + offset] for index, name in enumerate(names) if index + offset < len(values)}


def set_ui_widget(node: dict[str, Any], name: str, value: Any) -> bool:
    values = node.get("widgets_values", [])
    if isinstance(values, dict):
        values[name] = value
        return True
    if not isinstance(values, list):
        return False
    names = ui_widget_names(node)
    if name not in names:
        return False
    offset = max(0, len(values) - len(names))
    index = names.index(name) + offset
    if index >= len(values):
        return False
    values[index] = value
    return True


def get_ui_input(node: dict[str, Any], name: str) -> dict[str, Any] | None:
    for item in node.get("inputs", []):
        if isinstance(item, dict) and item.get("name") == name:
            return item
    return None


def link_origin(workflow: dict[str, Any], link_id: int | None) -> tuple[int, int] | None:
    if link_id is None:
        return None
    for link in workflow.get("links", []):
        if isinstance(link, list) and len(link) >= 6 and link[0] == link_id:
            return int(link[1]), int(link[2])
    return None


def remove_input_link(workflow: dict[str, Any], node: dict[str, Any], input_name: str) -> bool:
    target = get_ui_input(node, input_name)
    if not target or target.get("link") is None:
        return False
    link_id = target.get("link")
    node_id = node.get("id")
    target_slot = None
    for index, item in enumerate(node.get("inputs", [])):
        if item is target:
            target_slot = index
            break
    workflow["links"] = [
        link
        for link in workflow.get("links", [])
        if not (
            isinstance(link, list)
            and len(link) >= 6
            and link[0] == link_id
            and link[3] == node_id
            and (target_slot is None or link[4] == target_slot)
        )
    ]
    target["link"] = None
    return True


def next_node_id(workflow: dict[str, Any]) -> int:
    existing = [int(node.get("id", 0)) for node in workflow.get("nodes", []) if isinstance(node.get("id"), int)]
    return max(existing or [0]) + 1


def next_link_id(workflow: dict[str, Any]) -> int:
    existing = [int(link[0]) for link in workflow.get("links", []) if isinstance(link, list) and link]
    return max(existing or [0]) + 1


def set_last_ids(workflow: dict[str, Any]) -> None:
    if "last_node_id" in workflow:
        workflow["last_node_id"] = max(workflow.get("last_node_id", 0), next_node_id(workflow) - 1)
    if "last_link_id" in workflow:
        workflow["last_link_id"] = max(workflow.get("last_link_id", 0), next_link_id(workflow) - 1)


def variant_key_from_filename(filename: str) -> str:
    name = Path(filename).stem
    name = re.sub(r"^ltx_", "", name)
    name = re.sub(r"_i2v_v\d+.*$", "", name)
    return name


def raw_prefix_for_variant(filename: str) -> str:
    return f"outputs/ltx/raw/{variant_key_from_filename(filename)}/frame"


def sprite_filename(filename: str) -> str:
    return re.sub(r"_v\d+.*\.json$", "_v02_sprite.json", filename)


def clone_workflow(workflow: dict[str, Any]) -> dict[str, Any]:
    return copy.deepcopy(workflow)

