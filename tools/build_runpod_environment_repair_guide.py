#!/usr/bin/env python
"""Build a RunPod ComfyUI environment repair guide from missing workflow node types."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_VALIDATION = REPORTS / "runpod_environment_validation.json"
DEFAULT_OUTPUT = REPORTS / "runpod_environment_repair_guide.json"
DEFAULT_LOCAL_CUSTOM_NODES = Path(r"F:\AI\ComfyUI\custom_nodes")
TEXT_SUFFIXES = {".py", ".js", ".json", ".md", ".txt", ".toml", ".yaml", ".yml"}


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def iter_text_files(root: Path):
    if not root.exists():
        return
    for path in root.rglob("*"):
        if path.is_file() and path.suffix.lower() in TEXT_SUFFIXES:
            yield path


def find_node_candidates(node_type: str, custom_nodes_root: Path) -> dict:
    candidates: dict[str, dict] = {}
    index_matches: dict[str, dict] = {}
    if not custom_nodes_root.exists():
        return {"providers": [], "index_matches": []}
    for path in iter_text_files(custom_nodes_root):
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        if node_type not in text:
            continue
        try:
            plugin_dir = path.relative_to(custom_nodes_root).parts[0]
        except (IndexError, ValueError):
            plugin_dir = path.parent.name
        is_index_only = plugin_dir.lower() == "comfyui-manager"
        bucket = index_matches if is_index_only else candidates
        entry = bucket.setdefault(
            plugin_dir,
            {
                "plugin": plugin_dir,
                "path": display_path(custom_nodes_root / plugin_dir),
                "matches": [],
            },
        )
        entry["matches"].append(display_path(path))
    return {
        "providers": sorted(candidates.values(), key=lambda item: item["plugin"]),
        "index_matches": sorted(index_matches.values(), key=lambda item: item["plugin"]),
    }


def build_guide(validation_path: Path, custom_nodes_root: Path) -> dict:
    validation = load_json(validation_path)
    missing = list(validation.get("blocking_missing_node_types", []))
    rows = []
    local_hit_count = 0
    missing_local_count = 0
    for node_type in missing:
        found = find_node_candidates(node_type, custom_nodes_root)
        candidates = found["providers"]
        index_matches = found["index_matches"]
        if candidates:
            local_hit_count += 1
            status = "local_candidate_found"
            action = "Install or copy the matching local custom node plugin into the RunPod ComfyUI custom_nodes folder, restart ComfyUI, then refresh /object_info."
        else:
            missing_local_count += 1
            status = "no_local_candidate"
            if index_matches:
                action = "ComfyUI-Manager knows this node name, but no local provider plugin was found. Use Manager on RunPod to install the mapped provider, or replace/bypass this node in a new workflow variant."
            else:
                action = "Do not spend generation time yet. Find/install the missing node provider or replace/bypass this node in a new workflow variant."
        rows.append(
            {
                "node_type": node_type,
                "status": status,
                "candidate_plugins": [candidate["plugin"] for candidate in candidates],
                "candidates": candidates,
                "index_plugins": [candidate["plugin"] for candidate in index_matches],
                "index_matches": index_matches,
                "recommended_action": action,
            }
        )

    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "validation_report": str(validation_path),
        "custom_nodes_root": str(custom_nodes_root),
        "custom_nodes_root_exists": custom_nodes_root.exists(),
        "blocking_missing_count": len(missing),
        "local_candidate_count": local_hit_count,
        "no_local_candidate_count": missing_local_count,
        "nodes": rows,
        "next_commands": [
            "python tools\\start_runpod_pod.py --pod-id <pod_id> --apply",
            "python tools\\wait_for_runpod_comfyui.py --fetch-object-info --strict-object-info",
            "python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict",
        ],
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Environment Repair Guide",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Validation report: `{report['validation_report']}`",
        f"- Local custom_nodes root: `{report['custom_nodes_root']}`",
        f"- Local custom_nodes exists: {'YES' if report['custom_nodes_root_exists'] else 'NO'}",
        f"- Blocking missing node types: {report['blocking_missing_count']}",
        f"- Local candidates found: {report['local_candidate_count']}",
        f"- No local candidate: {report['no_local_candidate_count']}",
        "",
        "## Node Repair Matrix",
        "",
        "| node type | status | provider plugins | index-only matches | action |",
        "|---|---|---|---|---|",
    ]
    for item in report["nodes"]:
        plugins = ", ".join(f"`{plugin}`" for plugin in item.get("candidate_plugins", [])) or "-"
        index_plugins = ", ".join(f"`{plugin}`" for plugin in item.get("index_plugins", [])) or "-"
        lines.append(f"| `{item['node_type']}` | {item['status']} | {plugins} | {index_plugins} | {item['recommended_action']} |")
    lines.extend(["", "## Candidate Files", ""])
    for item in report["nodes"]:
        lines.append(f"### {item['node_type']}")
        if not item.get("candidates"):
            lines.append("- none found locally")
        for candidate in item.get("candidates", []):
            lines.append(f"- plugin `{candidate['plugin']}` at `{candidate['path']}`")
            for match in candidate.get("matches", [])[:5]:
                lines.append(f"  - `{match}`")
        if item.get("index_matches"):
            lines.append("- index-only references:")
            for candidate in item["index_matches"]:
                lines.append(f"  - `{candidate['plugin']}` at `{candidate['path']}`")
    lines.extend(["", "## Next Commands", ""])
    for command in report["next_commands"]:
        lines.append(f"- `{command}`")
    lines.extend(
        [
            "",
            "## Notes",
            "",
            "- This guide does not start RunPod and does not copy files. It is a preflight map for the operator.",
            "- If `LTXFloatToInt` or `RAMCleanup` has no provider, prefer creating a new workflow variant that removes or bypasses the node instead of editing the original workflow in place.",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a repair guide for missing RunPod ComfyUI node types.")
    parser.add_argument("--validation", default=str(DEFAULT_VALIDATION))
    parser.add_argument("--custom-nodes", default=str(DEFAULT_LOCAL_CUSTOM_NODES))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_guide(Path(args.validation), Path(args.custom_nodes))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_environment_repair_guide_json={json_path}")
    print(f"runpod_environment_repair_guide_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
