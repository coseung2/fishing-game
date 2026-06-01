#!/usr/bin/env python
"""Convert bundled ComfyUI UI workflows to API prompts and queue them on RunPod."""

from __future__ import annotations

import argparse
import json
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

try:
    from fetch_runpod_object_info import runpod_proxy_headers
except ModuleNotFoundError:
    from tools.fetch_runpod_object_info import runpod_proxy_headers


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BASE_URL = "https://tt1byoynu1iadf-8188.proxy.runpod.net"
DEFAULT_MANIFEST = ROOT / "runpod_jobs" / "vertical_slice_assets" / "RUNPOD_JOB_MANIFEST.json"
DEFAULT_REPORT = ROOT / "reports" / "runpod_workflow_queue.json"


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def normalize_base_url(base_url: str) -> str:
    value = base_url.strip().rstrip("/")
    if not value.startswith(("http://", "https://")):
        value = "https://" + value
    return value


def widget_values(node: dict) -> dict[str, Any]:
    node_class = str(node.get("type", ""))
    values = node.get("widgets_values", [])
    if isinstance(values, dict):
        return dict(values)
    if not isinstance(values, list):
        return {}
    if node_class == "DenoLTX23PresetLoader" and len(values) >= 11:
        return {
            "pipeline_mode": "Checkpoint Style",
            "checkpoint_name": "ltx-2.3-22b-dev-fp8.safetensors",
            "diffusion_model_name": values[3],
            "gguf_unet_name": values[4],
            "video_vae_name": values[5],
            "audio_vae_name": values[6],
            "text_encoder_name": "gemma_3_12B_it_fp8_e4m3fn.safetensors",
            "text_projection_name": values[8],
            "clip_device": values[9],
            "weight_dtype": values[10],
        }
    if node_class == "DenoLTXPromptGuide" and len(values) >= 7:
        language_value = values[3]
        language = "English"
        if isinstance(language_value, str) and language_value:
            language = language_value
        return {
            "positive_prompt": values[1],
            "language": language,
            "frame_rate": values[2],
            "show_negative_prompt": values[5],
            "negative_prompt": values[6],
        }
    if node_class == "DenoMultiImageLoader" and len(values) >= 10:
        return {
            "image_paths": values[1],
            "mode": "Preset Ratio",
            "ratio_preset": values[2],
            "megapixels": values[3],
            "width": values[4],
            "height": values[5],
            "divisible_by": values[6],
            "interpolation": values[7],
            "resize_method": values[8],
        }
    if node_class == "DenoLTXMultiLoraLoader":
        packed: dict[str, Any] = {"active_loras": 0}
        for index in range(1, 9):
            packed[f"enabled_{index}"] = False
            packed[f"lora_{index}"] = "__none__"
            packed[f"strength_{index}"] = 1.0
            packed[f"audio_{index}"] = 1.0
            packed[f"video_{index}"] = 1.0
            packed[f"trigger_{index}"] = ""
            packed[f"description_{index}"] = ""
        return packed
    if node_class == "RandomNoise" and values:
        return {"noise_seed": values[0]}
    names = [
        item.get("widget", {}).get("name")
        for item in node.get("inputs", [])
        if isinstance(item, dict) and isinstance(item.get("widget"), dict) and item.get("widget", {}).get("name")
    ]
    offset = max(0, len(values) - len(names))
    return {str(name): values[index + offset] for index, name in enumerate(names) if index + offset < len(values)}


def subgraph_definitions(workflow: dict) -> dict[str, dict]:
    definitions = workflow.get("definitions", {})
    subgraphs = definitions.get("subgraphs", []) if isinstance(definitions, dict) else []
    return {str(item.get("id", "")): item for item in subgraphs if isinstance(item, dict) and item.get("id")}


def expand_subgraphs(workflow: dict) -> dict:
    subgraphs = subgraph_definitions(workflow)
    if not subgraphs:
        return workflow
    data = json.loads(json.dumps(workflow))
    nodes = [node for node in data.get("nodes", []) if isinstance(node, dict)]
    links = [list(link) for link in data.get("links", []) if isinstance(link, list) and len(link) >= 6]
    max_node_id = max([int(node.get("id", 0)) for node in nodes] + [0])
    max_link_id = max([int(link[0]) for link in links] + [0])
    expanded_nodes: list[dict] = []
    expanded_links: list[list[Any]] = []
    replaced_node_ids: set[int] = set()

    for instance in nodes:
        graph = subgraphs.get(str(instance.get("type", "")))
        if not graph:
            continue
        instance_id = int(instance["id"])
        replaced_node_ids.add(instance_id)
        offset = max_node_id + 10000 + instance_id * 100
        link_offset = max_link_id + 10000 + instance_id * 100
        internal_nodes = [node for node in graph.get("nodes", []) if isinstance(node, dict)]
        node_map = {int(node["id"]): int(node["id"]) + offset for node in internal_nodes if "id" in node}
        output_sources: dict[int, tuple[int, int, str]] = {}

        external_input_sources: dict[int, tuple[int, int, str]] = {}
        for input_slot, input_item in enumerate(instance.get("inputs", [])):
            link_id = input_item.get("link") if isinstance(input_item, dict) else None
            if link_id is None:
                continue
            for link in links:
                if int(link[0]) == int(link_id):
                    external_input_sources[input_slot] = (int(link[1]), int(link[2]), str(link[5] if len(link) > 5 else ""))
                    break

        for node in internal_nodes:
            copied = json.loads(json.dumps(node))
            copied["id"] = node_map[int(node["id"])]
            for input_item in copied.get("inputs", []) or []:
                if isinstance(input_item, dict) and input_item.get("link") is not None:
                    input_item["link"] = int(input_item["link"]) + link_offset
            for output_item in copied.get("outputs", []) or []:
                if isinstance(output_item, dict) and output_item.get("links"):
                    output_item["links"] = [int(link_id) + link_offset for link_id in output_item.get("links", [])]
            expanded_nodes.append(copied)

        for raw_link in graph.get("links", []):
            link = list(raw_link.values()) if isinstance(raw_link, dict) else list(raw_link)
            if isinstance(raw_link, dict):
                origin_id = int(raw_link["origin_id"])
                origin_slot = int(raw_link["origin_slot"])
                target_id = int(raw_link["target_id"])
                target_slot = int(raw_link["target_slot"])
                link_type = str(raw_link.get("type", ""))
                link_id = int(raw_link["id"])
            else:
                if len(link) < 6:
                    continue
                link_id, origin_id, origin_slot, target_id, target_slot, link_type = int(link[0]), int(link[1]), int(link[2]), int(link[3]), int(link[4]), str(link[5])
            if target_id == -20:
                output_sources[target_slot] = (node_map[origin_id], origin_slot, link_type)
                continue
            if origin_id == -10:
                if origin_slot not in external_input_sources or target_id not in node_map:
                    continue
                source_id, source_slot, source_type = external_input_sources[origin_slot]
                expanded_links.append([link_id + link_offset, source_id, source_slot, node_map[target_id], target_slot, link_type or source_type])
                continue
            if origin_id not in node_map or target_id not in node_map:
                continue
            expanded_links.append([link_id + link_offset, node_map[origin_id], origin_slot, node_map[target_id], target_slot, link_type])

        for link in links:
            if int(link[1]) == instance_id:
                source = output_sources.get(int(link[2]))
                if source:
                    link[1], link[2], link[5] = source[0], source[1], source[2] or link[5]

    if not replaced_node_ids:
        return data
    data["nodes"] = [node for node in nodes if int(node.get("id", -1)) not in replaced_node_ids] + expanded_nodes
    data["links"] = [
        link
        for link in links
        if int(link[1]) not in replaced_node_ids and int(link[3]) not in replaced_node_ids
    ] + expanded_links
    return data


def patch_get_set_links(workflow: dict) -> dict[int, list[Any]]:
    nodes = {int(node["id"]): node for node in workflow.get("nodes", []) if isinstance(node, dict) and "id" in node}
    links = {int(link[0]): list(link) for link in workflow.get("links", []) if isinstance(link, list) and len(link) >= 6}
    set_sources: dict[str, tuple[int, int]] = {}
    for node in nodes.values():
        if node.get("type") != "SetNode":
            continue
        values = node.get("widgets_values", [])
        name = str(values[0]) if isinstance(values, list) and values else ""
        if not name:
            continue
        input_link = next((item.get("link") for item in node.get("inputs", []) if isinstance(item, dict) and item.get("link") is not None), None)
        if input_link in links:
            source = links[int(input_link)]
            set_sources[name] = (int(source[1]), int(source[2]))
    for link_id, link in list(links.items()):
        source_node = nodes.get(int(link[1]))
        if not source_node or source_node.get("type") != "GetNode":
            continue
        values = source_node.get("widgets_values", [])
        name = str(values[0]) if isinstance(values, list) and values else ""
        if name in set_sources:
            link[1], link[2] = set_sources[name]
            links[link_id] = link
    return links


def ancestors_for_outputs(workflow: dict, links: dict[int, list[Any]], output_types: set[str]) -> set[int]:
    nodes = {int(node["id"]): node for node in workflow.get("nodes", []) if isinstance(node, dict) and "id" in node}
    stack = [node_id for node_id, node in nodes.items() if node.get("type") in output_types]
    seen: set[int] = set()
    while stack:
        node_id = stack.pop()
        if node_id in seen:
            continue
        seen.add(node_id)
        node = nodes[node_id]
        for item in node.get("inputs", []):
            if not isinstance(item, dict) or item.get("link") is None:
                continue
            link = links.get(int(item["link"]))
            if link:
                stack.append(int(link[1]))
    return seen


def ui_to_api_prompt(workflow: dict, output_types: set[str] | None = None) -> dict[str, Any]:
    output_types = output_types or {"SaveImage"}
    workflow = expand_subgraphs(workflow)
    nodes = {int(node["id"]): node for node in workflow.get("nodes", []) if isinstance(node, dict) and "id" in node}
    links = patch_get_set_links(workflow)
    wanted = ancestors_for_outputs(workflow, links, output_types)
    prompt: dict[str, Any] = {}
    skipped_types = {"GetNode", "SetNode"}
    for node_id in sorted(wanted):
        node = nodes[node_id]
        class_type = str(node.get("type", ""))
        if not class_type or class_type in skipped_types:
            continue
        inputs: dict[str, Any] = {}
        widgets = widget_values(node)
        for item in node.get("inputs", []):
            if not isinstance(item, dict):
                continue
            name = str(item.get("name", ""))
            if not name:
                continue
            link_id = item.get("link")
            if link_id is not None and int(link_id) in links:
                link = links[int(link_id)]
                inputs[name] = [str(link[1]), int(link[2])]
            elif name in widgets:
                inputs[name] = widgets[name]
        if class_type == "DenoLTXMultiLoraLoader":
            for name, value in widgets.items():
                inputs.setdefault(name, value)
        prompt[str(node_id)] = {
            "class_type": class_type,
            "inputs": inputs,
            "_meta": {"title": str(node.get("title") or class_type)},
        }
    return prompt


def post_json(url: str, payload: dict, timeout: int = 60) -> dict:
    headers, _source = runpod_proxy_headers()
    headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers=headers, method="POST")
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return json.loads(response.read().decode("utf-8"))


def get_json(url: str, timeout: int = 60) -> dict:
    headers, _source = runpod_proxy_headers()
    request = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return json.loads(response.read().decode("utf-8"))


def queue_prompt(base_url: str, prompt: dict) -> dict:
    return post_json(f"{base_url}/prompt", {"prompt": prompt, "client_id": uuid.uuid4().hex}, timeout=120)


def wait_for_prompt(base_url: str, prompt_id: str, timeout: int = 1800, interval: float = 5.0) -> dict:
    deadline = time.monotonic() + timeout
    last_queue = {}
    while time.monotonic() < deadline:
        history = get_json(f"{base_url}/history/{prompt_id}", timeout=60)
        if prompt_id in history:
            return {"done": True, "history": history[prompt_id], "queue": last_queue}
        last_queue = get_json(f"{base_url}/queue", timeout=60)
        time.sleep(interval)
    return {"done": False, "history": {}, "queue": last_queue}


def queue_jobs(manifest_path: Path, base_url: str, wait: bool, only: list[str], limit: int) -> dict:
    manifest = load_json(manifest_path)
    jobs = manifest.get("jobs", [])
    results = []
    for job in jobs:
        asset_key = str(job.get("asset_key", ""))
        if only and asset_key not in only:
            continue
        if limit and len(results) >= limit:
            break
        workflow_path = ROOT / str(job.get("workflow", ""))
        workflow = load_json(workflow_path)
        prompt = ui_to_api_prompt(workflow)
        result = {
            "asset_key": asset_key,
            "workflow": str(workflow_path),
            "api_nodes": len(prompt),
            "queued": False,
            "prompt_id": "",
            "done": False,
            "error": "",
            "history": {},
        }
        try:
            response = queue_prompt(base_url, prompt)
            result["queued"] = True
            result["prompt_id"] = str(response.get("prompt_id", ""))
            result["response"] = response
            if wait and result["prompt_id"]:
                waited = wait_for_prompt(base_url, result["prompt_id"])
                result["done"] = bool(waited.get("done"))
                result["history"] = waited.get("history", {})
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="ignore")
            result["error"] = f"{exc}; {body[:2000]}"
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError) as exc:
            result["error"] = str(exc)
        results.append(result)
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "base_url": base_url,
        "manifest": str(manifest_path),
        "wait": wait,
        "jobs": results,
        "queued_count": sum(1 for item in results if item.get("queued")),
        "done_count": sum(1 for item in results if item.get("done")),
        "error_count": sum(1 for item in results if item.get("error")),
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Workflow Queue",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Base URL: `{report['base_url']}`",
        f"- Queued: {report['queued_count']}",
        f"- Done: {report['done_count']}",
        f"- Errors: {report['error_count']}",
        "",
        "| asset | api nodes | queued | done | prompt | error |",
        "|---|---:|---|---|---|---|",
    ]
    for item in report.get("jobs", []):
        lines.append(
            f"| {item.get('asset_key')} | {item.get('api_nodes')} | {'YES' if item.get('queued') else 'NO'} | "
            f"{'YES' if item.get('done') else 'NO'} | `{item.get('prompt_id', '')}` | {item.get('error', '')} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Queue RunPod-safe ComfyUI workflows through the API.")
    parser.add_argument("--base-url", default=DEFAULT_BASE_URL)
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--wait", action="store_true")
    parser.add_argument("--only", action="append", default=[])
    parser.add_argument("--limit", type=int, default=0)
    parser.add_argument("--output", default=str(DEFAULT_REPORT))
    args = parser.parse_args()
    report = queue_jobs(Path(args.manifest), normalize_base_url(args.base_url), args.wait, args.only, args.limit)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_workflow_queue_json={json_path}")
    print(f"runpod_workflow_queue_md={md_path}")
    return 0 if report.get("error_count", 0) == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
