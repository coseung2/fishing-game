#!/usr/bin/env python
"""Export local ComfyUI custom node plugins needed by the RunPod LTX workflow bundle."""

from __future__ import annotations

import argparse
import json
import zipfile
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CUSTOM_NODES_ROOT = Path(r"F:\AI\ComfyUI\custom_nodes")
DEFAULT_REPAIR_GUIDE = ROOT / "reports" / "runpod_environment_repair_guide.json"
DEFAULT_OUTPUT_DIR = ROOT / "runpod_jobs" / "custom_nodes"
DEFAULT_REPORT = ROOT / "reports" / "runpod_custom_nodes_bundle.json"
EXCLUDED_DIRS = {".git", "__pycache__", ".pytest_cache", "tests"}
EXCLUDED_SUFFIXES = {".pyc", ".pyo"}
DEFAULT_REQUIRED_PLUGINS = ["comfyui-deno-custom-nodes"]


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


def candidate_plugins(repair_guide: dict) -> list[str]:
    plugins: set[str] = set()
    for item in repair_guide.get("nodes", []):
        for plugin in item.get("candidate_plugins", []):
            if plugin:
                plugins.add(str(plugin))
    if not plugins:
        plugins.update(DEFAULT_REQUIRED_PLUGINS)
    return sorted(plugins)


def should_include(path: Path, plugin_root: Path) -> bool:
    rel_parts = path.relative_to(plugin_root).parts
    if any(part in EXCLUDED_DIRS for part in rel_parts):
        return False
    if path.suffix.lower() in EXCLUDED_SUFFIXES:
        return False
    return path.is_file()


def plugin_file_rows(plugin_root: Path) -> list[Path]:
    if not plugin_root.exists():
        return []
    return sorted(path for path in plugin_root.rglob("*") if should_include(path, plugin_root))


def export_bundle(
    custom_nodes_root: Path = DEFAULT_CUSTOM_NODES_ROOT,
    repair_guide_path: Path = DEFAULT_REPAIR_GUIDE,
    output_dir: Path = DEFAULT_OUTPUT_DIR,
) -> dict:
    repair_guide = load_json(repair_guide_path)
    plugins = candidate_plugins(repair_guide)
    output_dir.mkdir(parents=True, exist_ok=True)
    plugin_reports = []
    total_files = 0
    for plugin in plugins:
        plugin_root = custom_nodes_root / plugin
        files = plugin_file_rows(plugin_root)
        total_files += len(files)
        plugin_reports.append(
            {
                "plugin": plugin,
                "source": str(plugin_root),
                "source_exists": plugin_root.exists(),
                "included_files": len(files),
                "requirements": [
                    display_path(path)
                    for path in [plugin_root / "requirements.txt", plugin_root / "requirements_ltx.txt"]
                    if path.exists()
                ],
            }
        )

    zip_path = output_dir / "runpod_custom_nodes.zip"
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for plugin in plugins:
            plugin_root = custom_nodes_root / plugin
            for path in plugin_file_rows(plugin_root):
                archive.write(path, Path(plugin) / path.relative_to(plugin_root))
        readme = build_readme(plugins)
        archive.writestr("RUNPOD_CUSTOM_NODES_README.md", readme)

    install_readme = output_dir / "README.md"
    install_readme.write_text(build_readme(plugins), encoding="utf-8")
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "repair_guide": str(repair_guide_path),
        "custom_nodes_root": str(custom_nodes_root),
        "output_dir": str(output_dir),
        "zip": str(zip_path),
        "plugins": plugin_reports,
        "plugin_count": len(plugin_reports),
        "included_files": total_files,
        "passed": bool(plugin_reports) and all(item["source_exists"] and item["included_files"] > 0 for item in plugin_reports),
        "install_readme": str(install_readme),
    }


def build_readme(plugins: list[str]) -> str:
    plugin_lines = "\n".join(f"- `{plugin}`" for plugin in plugins) or "- none"
    return "\n".join(
        [
            "# RunPod Custom Nodes Bundle",
            "",
            "이 zip은 Godot 낚시게임 LTX sprite workflow 실행에 필요한 로컬 ComfyUI custom node 후보를 묶은 것입니다.",
            "",
            "## Included Plugins",
            "",
            plugin_lines,
            "",
            "## Install On RunPod",
            "",
            "1. RunPod ComfyUI를 시작한다.",
            "2. 이 zip을 RunPod에 업로드한다.",
            "3. zip 안의 플러그인 폴더를 ComfyUI `custom_nodes/` 아래에 풀어 넣는다.",
            "4. 필요하면 각 플러그인의 `requirements.txt`를 RunPod Python 환경에 설치한다.",
            "5. ComfyUI를 재시작한다.",
            "6. 로컬에서 `python tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict`를 실행해 missing node가 사라졌는지 확인한다.",
            "",
            "원본 RunPod asset workflow bundle은 `runpod_jobs/vertical_slice_assets.zip`입니다.",
        ]
    ) + "\n"


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Custom Nodes Bundle",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Repair guide: `{report['repair_guide']}`",
        f"- Custom nodes root: `{report['custom_nodes_root']}`",
        f"- Output dir: `{report['output_dir']}`",
        f"- Zip: `{report['zip']}`",
        f"- Plugin count: {report['plugin_count']}",
        f"- Included files: {report['included_files']}",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        "",
        "| plugin | source exists | files | requirements |",
        "|---|---|---:|---|",
    ]
    for item in report["plugins"]:
        requirements = ", ".join(f"`{path}`" for path in item.get("requirements", [])) or "-"
        lines.append(
            f"| `{item['plugin']}` | {'YES' if item['source_exists'] else 'NO'} | "
            f"{item['included_files']} | {requirements} |"
        )
    lines.extend(
        [
            "",
            "## RunPod Install",
            "",
            "```text",
            "Upload runpod_jobs/custom_nodes/runpod_custom_nodes.zip to RunPod.",
            "Extract the plugin folders into ComfyUI/custom_nodes/.",
            "Restart ComfyUI, then refresh /object_info.",
            "```",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Export local custom node plugins needed by the RunPod workflows.")
    parser.add_argument("--custom-nodes-root", default=str(DEFAULT_CUSTOM_NODES_ROOT))
    parser.add_argument("--repair-guide", default=str(DEFAULT_REPAIR_GUIDE))
    parser.add_argument("--output-dir", default=str(DEFAULT_OUTPUT_DIR))
    parser.add_argument("--report", default=str(DEFAULT_REPORT))
    args = parser.parse_args()

    report = export_bundle(Path(args.custom_nodes_root), Path(args.repair_guide), Path(args.output_dir))
    json_path, md_path = write_reports(report, Path(args.report))
    print(f"runpod_custom_nodes_bundle_json={json_path}")
    print(f"runpod_custom_nodes_bundle_md={md_path}")
    print(f"runpod_custom_nodes_bundle_zip={report['zip']}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
