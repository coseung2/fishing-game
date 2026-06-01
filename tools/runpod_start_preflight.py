#!/usr/bin/env python
"""Check whether the RunPod handoff is ready for an explicit billable Pod start."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "runpod_start_preflight.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def add_check(checks: list[dict], name: str, passed: bool, severity: str, evidence: str, detail: str = "") -> None:
    checks.append(
        {
            "name": name,
            "passed": bool(passed),
            "severity": severity,
            "evidence": evidence,
            "detail": detail,
        }
    )


def workflow_names(operator: dict) -> list[str]:
    return [str(item.get("workflow", "")) for item in operator.get("jobs", []) if str(item.get("workflow", ""))]


def selected_pod(pods: dict, selected_id: str) -> dict:
    for item in pods.get("pods", []):
        if str(item.get("id", "")) == selected_id:
            return item if isinstance(item, dict) else {}
    return {}


def build_preflight(reports_dir: Path = REPORTS) -> dict:
    operator = load_json(reports_dir / "runpod_operator_checklist.json")
    upload_validation = load_json(reports_dir / "runpod_upload_pack_validation.json")
    upload_pack = load_json(reports_dir / "runpod_upload_pack.json")
    pod_start = load_json(reports_dir / "runpod_pod_start.json")
    pods = load_json(reports_dir / "runpod_pods.json")
    orchestrator = load_json(reports_dir / "runpod_goal_orchestrator.json")

    checks: list[dict] = []
    selected_id = str(operator.get("selected_pod_id") or pod_start.get("selected_pod_id") or orchestrator.get("resolved_pod_id", ""))
    pod = selected_pod(pods, selected_id)
    operator_next_command = str(operator.get("operator_phase", {}).get("next_command", ""))
    pod_running = bool(pod.get("running", False))
    operator_phase = str(operator.get("operator_phase", {}).get("phase", ""))
    operator_status = str(operator.get("operator_phase", {}).get("status", ""))
    start_phase_satisfied = pod_running and operator_phase in {
        "repair_runpod_environment",
        "generate_required_assets",
        "import_and_verify",
    }
    names = workflow_names(operator)
    billable_start_command = (
        "python tools\\runpod_goal_orchestrator.py "
        f"--pod-id {selected_id or '<pod_id>'} --apply-start --confirm-cost "
        "--wait-attempts 12 --wait-interval 10 --strict-object-info"
    )

    add_check(checks, "runpod_token_found", bool(pod_start.get("token_found") or pods.get("token_found")), "S0", "reports/runpod_pod_start.json + reports/runpod_pods.json")
    add_check(checks, "selected_pod_id_present", bool(selected_id), "S0", "operator/pod reports", selected_id)
    add_check(
        checks,
        "selected_pod_is_known",
        bool(pod),
        "S0",
        "reports/runpod_pods.json",
        str(pod.get("name", "")),
    )
    add_check(
        checks,
        "pod_is_not_already_running",
        not bool(pod.get("running", False)),
        "S2",
        "reports/runpod_pods.json",
        str(pod.get("desired_status", "")),
    )
    add_check(
        checks,
        "upload_pack_validation_passed",
        bool(upload_validation.get("passed", False)),
        "S0",
        "reports/runpod_upload_pack_validation.json",
    )
    pack_path = Path(str(upload_pack.get("output_zip", ""))) if upload_pack.get("output_zip") else Path()
    add_check(
        checks,
        "upload_pack_zip_exists",
        bool(pack_path and pack_path.exists()),
        "S0",
        "reports/runpod_upload_pack.json output_zip",
        str(pack_path),
    )
    add_check(
        checks,
        "operator_phase_needs_approval",
        start_phase_satisfied
        or (operator_phase == "start_runpod_environment" and operator_status == "NEEDS APPROVAL"),
        "S1",
        "reports/runpod_operator_checklist.json operator_phase",
        str(operator.get("operator_phase", {})),
    )
    add_check(
        checks,
        "billable_command_has_cost_flags",
        "--apply-start" in billable_start_command and "--confirm-cost" in billable_start_command,
        "S0",
        "synthesized billable RunPod start command",
        billable_start_command,
    )
    add_check(
        checks,
        "required_workflows_are_clean_v03",
        bool(names)
        and all(name.endswith("_v03_runpod_safe.json") for name in names)
        and all("_v03_runpod_safe_v03_runpod_safe" not in name for name in names),
        "S0",
        "reports/runpod_operator_checklist.json jobs",
        ", ".join(names),
    )
    add_check(
        checks,
        "upload_pack_start_here_includes_preflight",
        bool(upload_validation.get("checks", {}).get("start_here_runs_preflight_after_receive", False)),
        "S1",
        "reports/runpod_upload_pack_validation.json checks.start_here_runs_preflight_after_receive",
    )
    add_check(
        checks,
        "receive_step_includes_manual_preflight",
        any(
            "manual_playtest_preflight.py --refresh" in str(command)
            for block in operator.get("copy_paste_sequence", [])
            for command in block.get("commands", [])
        ),
        "S1",
        "reports/runpod_operator_checklist.json copy_paste_sequence",
    )

    blocking = [item for item in checks if not item["passed"] and item["severity"] in {"S0", "S1"}]
    warnings = [item for item in checks if not item["passed"] and item["severity"] not in {"S0", "S1"}]
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "passed": not blocking,
        "ready_for_cost_approval": not blocking,
        "start_phase_satisfied": start_phase_satisfied,
        "selected_pod_id": selected_id,
        "selected_pod_name": str(pod.get("name", "")),
        "next_billable_command": billable_start_command,
        "operator_next_command": operator_next_command,
        "upload_pack_zip": str(pack_path),
        "blocking_checks": blocking,
        "warning_checks": warnings,
        "checks": checks,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Start Preflight",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        f"- Ready for cost approval: {'YES' if report['ready_for_cost_approval'] else 'NO'}",
        f"- Start phase satisfied: {'YES' if report.get('start_phase_satisfied') else 'NO'}",
        f"- Selected Pod: `{report.get('selected_pod_id', '')}` {report.get('selected_pod_name', '')}",
        f"- Upload pack: `{report.get('upload_pack_zip', '')}`",
        f"- Billable command: `{report.get('next_billable_command', '')}`",
        "",
        "| check | result | severity | detail |",
        "|---|---|---|---|",
    ]
    for item in report["checks"]:
        lines.append(
            f"| {item['name']} | {'PASS' if item['passed'] else 'FAIL'} | {item['severity']} | {item.get('detail', '') or item.get('evidence', '')} |"
        )
    if report["blocking_checks"]:
        lines.extend(["", "## Blocking Checks", ""])
        for item in report["blocking_checks"]:
            lines.append(f"- {item['name']}: {item.get('detail', '') or item.get('evidence', '')}")
    if report["warning_checks"]:
        lines.extend(["", "## Warnings", ""])
        for item in report["warning_checks"]:
            lines.append(f"- {item['name']}: {item.get('detail', '') or item.get('evidence', '')}")
    lines.extend(
        [
            "",
            "## Next",
            "",
            "- This report does not start RunPod.",
            "- If start phase is already satisfied, continue with the RunPod operator checklist repair/generation phase.",
            "- Otherwise, start only after explicit approval for the billable command above.",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate the RunPod start handoff before cost approval.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_preflight(Path(args.reports))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_start_preflight_json={json_path}")
    print(f"runpod_start_preflight_md={md_path}")
    print(f"ready_for_cost_approval={'YES' if report['ready_for_cost_approval'] else 'NO'}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
