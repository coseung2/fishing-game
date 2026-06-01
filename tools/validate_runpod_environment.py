#!/usr/bin/env python
"""Compare bundled ComfyUI workflows with a RunPod/ComfyUI object_info snapshot."""

from __future__ import annotations

import argparse
import json
import re
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OBJECT_INFO = ROOT / "outputs" / "runpod_object_info.json"
DEFAULT_WORKFLOWS = ROOT / "runpod_jobs" / "vertical_slice_assets" / "workflows"
DEFAULT_MANIFEST = ROOT / "runpod_jobs" / "vertical_slice_assets" / "RUNPOD_JOB_MANIFEST.json"
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_environment_validation.json"
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.IGNORECASE)
IGNORED_NODE_TYPES = {
    "Note",
    "MarkdownNote",
    "PrimitiveBoolean",
    "PrimitiveFloat",
    "INTConstant",
}
WARNING_ONLY_NODE_TYPES = {
    "Fast Groups Bypasser (rgthree)",
    "GetNode",
    "SetNode",
    "RIFEInterpolation",
    "RTXVideoSuperResolution",
    "VHS_LoadVideo",
    "VHS_VideoInfoSource",
}


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def workflow_node_types(path: Path) -> list[str]:
    data = load_json(path)
    nodes = data.get("nodes", [])
    if not isinstance(nodes, list):
        return []
    types = []
    for node in nodes:
        if isinstance(node, dict) and node.get("type"):
            types.append(str(node["type"]))
    return sorted(set(types))


def manifest_workflows(manifest_path: Path, workflows_dir: Path) -> list[Path]:
    manifest = load_json(manifest_path)
    jobs = manifest.get("jobs", []) if isinstance(manifest.get("jobs", []), list) else []
    paths = []
    for job in jobs:
        workflow = str(job.get("workflow", ""))
        if not workflow:
            continue
        workflow_path = Path(workflow)
        if not workflow_path.is_absolute():
            workflow_path = ROOT / workflow_path
        if not workflow_path.exists():
            workflow_path = workflows_dir / Path(workflow).name
        paths.append(workflow_path)
    return paths


def workflow_paths(workflows_dir: Path, manifest_path: Path | None = None) -> list[Path]:
    if manifest_path is not None and manifest_path.exists():
        paths = manifest_workflows(manifest_path, workflows_dir)
        if paths:
            return paths
    return sorted(workflows_dir.glob("*.json"))


def validate_environment(object_info: Path, workflows_dir: Path, manifest_path: Path | None = None) -> dict:
    available = set(load_json(object_info).keys())
    workflow_reports = []
    all_missing_blocking: set[str] = set()
    all_warning_missing: set[str] = set()
    all_ignored_missing: set[str] = set()
    workflows = workflow_paths(workflows_dir, manifest_path)
    for workflow in workflows:
        types = workflow_node_types(workflow)
        missing = [node_type for node_type in types if node_type not in available]
        uuid_types = [node_type for node_type in missing if UUID_RE.match(node_type)]
        ignored = [
            node_type
            for node_type in missing
            if node_type in IGNORED_NODE_TYPES or UUID_RE.match(node_type)
        ]
        warning_only = [
            node_type
            for node_type in missing
            if node_type in WARNING_ONLY_NODE_TYPES and node_type not in ignored
        ]
        blocking = [
            node_type
            for node_type in missing
            if node_type not in ignored and node_type not in warning_only
        ]
        all_missing_blocking.update(blocking)
        all_warning_missing.update(warning_only)
        all_ignored_missing.update(ignored)
        workflow_reports.append(
            {
                "workflow": str(workflow),
                "node_type_count": len(types),
                "available_count": len([node_type for node_type in types if node_type in available]),
                "missing_count": len(missing),
                "blocking_missing": blocking,
                "warning_missing": warning_only,
                "ignored_missing": ignored,
                "uuid_proxy_types": uuid_types,
                "passed": len(blocking) == 0,
            }
        )
    passed = bool(available) and bool(workflow_reports) and not all_missing_blocking
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "object_info": str(object_info),
        "object_info_exists": object_info.exists(),
        "available_node_types": len(available),
        "workflows_dir": str(workflows_dir),
        "manifest": str(manifest_path) if manifest_path is not None else "",
        "manifest_exists": bool(manifest_path and manifest_path.exists()),
        "workflow_count": len(workflow_reports),
        "passed": passed,
        "blocking_missing_node_types": sorted(all_missing_blocking),
        "warning_missing_node_types": sorted(all_warning_missing),
        "ignored_missing_node_types": sorted(all_ignored_missing),
        "workflows": workflow_reports,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Environment Validation",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Object info: `{report['object_info']}`",
        f"- Object info exists: {'YES' if report['object_info_exists'] else 'NO'}",
        f"- Available node types: {report['available_node_types']}",
        f"- Workflows checked: {report['workflow_count']}",
        f"- Manifest: `{report.get('manifest', '')}`",
        f"- Manifest exists: {'YES' if report.get('manifest_exists') else 'NO'}",
        f"- Overall: {'PASS' if report['passed'] else 'NEEDS ATTENTION'}",
        "",
        "## Blocking Missing Node Types",
        "",
    ]
    if report.get("blocking_missing_node_types"):
        for node_type in report["blocking_missing_node_types"]:
            lines.append(f"- `{node_type}`")
    else:
        lines.append("- none")
    lines.extend(["", "## Warning Missing Node Types", ""])
    if report.get("warning_missing_node_types"):
        for node_type in report["warning_missing_node_types"]:
            lines.append(f"- `{node_type}`")
    else:
        lines.append("- none")
    lines.extend(
        [
            "",
            "## Workflows",
            "",
            "| workflow | node types | available | missing | blocking | warning | result |",
            "|---|---:|---:|---:|---|---|---|",
        ]
    )
    for item in report["workflows"]:
        workflow = Path(str(item["workflow"])).name
        blocking = ", ".join(f"`{node}`" for node in item.get("blocking_missing", [])) or "-"
        warning = ", ".join(f"`{node}`" for node in item.get("warning_missing", [])) or "-"
        lines.append(
            f"| `{workflow}` | {item['node_type_count']} | {item['available_count']} | {item['missing_count']} | {blocking} | {warning} | {'PASS' if item['passed'] else 'REVIEW'} |"
        )
    lines.extend(["", "## Next Action", ""])
    if report.get("blocking_missing_node_types"):
        lines.append("- Refresh `/object_info` from the active RunPod ComfyUI instance after installing Deno LTX custom nodes, then rerun this validation.")
        lines.append("- If the active RunPod object_info still misses these nodes, install or enable the missing custom nodes before spending generation time.")
    else:
        lines.append("- Environment snapshot contains all blocking workflow node types. Continue with the RunPod operator checklist.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate bundled workflow node types against RunPod object_info.")
    parser.add_argument("--object-info", default=str(DEFAULT_OBJECT_INFO))
    parser.add_argument("--workflows", default=str(DEFAULT_WORKFLOWS))
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if blocking node types are missing.")
    args = parser.parse_args()

    report = validate_environment(Path(args.object_info), Path(args.workflows), Path(args.manifest))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_environment_validation_json={json_path}")
    print(f"runpod_environment_validation_md={md_path}")
    if args.strict and not report["passed"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
