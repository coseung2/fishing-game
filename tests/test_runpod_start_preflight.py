from __future__ import annotations

import json
from pathlib import Path

from tools.runpod_start_preflight import build_preflight, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def base_reports(tmp_path: Path) -> Path:
    reports = tmp_path / "reports"
    pack = tmp_path / "runpod_upload_pack.zip"
    pack.write_text("zip", encoding="utf-8")
    write_json(
        reports / "runpod_operator_checklist.json",
        {
            "selected_pod_id": "pod1",
            "operator_phase": {
                "phase": "start_runpod_environment",
                "status": "NEEDS APPROVAL",
                "next_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
            },
            "jobs": [
                {"workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json"},
                {"workflow": "ltx_aquarium_prop_i2v_v03_runpod_safe.json"},
            ],
            "copy_paste_sequence": [
                {"commands": ["python tools\\receive_runpod_assets.py", "python tools\\manual_playtest_preflight.py --refresh"]}
            ],
        },
    )
    write_json(
        reports / "runpod_upload_pack_validation.json",
        {
            "passed": True,
            "checks": {"start_here_runs_preflight_after_receive": True},
        },
    )
    write_json(reports / "runpod_upload_pack.json", {"output_zip": str(pack)})
    write_json(
        reports / "runpod_pod_start.json",
        {"token_found": True, "selected_pod_id": "pod1"},
    )
    write_json(
        reports / "runpod_pods.json",
        {
            "token_found": True,
            "pods": [{"id": "pod1", "name": "fishing-pod", "desired_status": "EXITED", "running": False}],
        },
    )
    write_json(reports / "runpod_goal_orchestrator.json", {"resolved_pod_id": "pod1"})
    return reports


def test_runpod_start_preflight_passes_ready_cost_approval_state(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)

    report = build_preflight(reports)

    assert report["passed"] is True
    assert report["ready_for_cost_approval"] is True
    assert report["selected_pod_id"] == "pod1"
    assert "--confirm-cost" in report["next_billable_command"]


def test_runpod_start_preflight_fails_without_cost_flags(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    pods = json.loads((reports / "runpod_pods.json").read_text(encoding="utf-8"))
    pods["pods"][0]["id"] = ""
    write_json(reports / "runpod_pods.json", pods)
    operator = json.loads((reports / "runpod_operator_checklist.json").read_text(encoding="utf-8"))
    operator["selected_pod_id"] = ""
    write_json(reports / "runpod_operator_checklist.json", operator)
    write_json(reports / "runpod_goal_orchestrator.json", {"resolved_pod_id": ""})
    write_json(reports / "runpod_pod_start.json", {"token_found": True, "selected_pod_id": ""})

    report = build_preflight(reports)

    assert report["passed"] is False
    assert any(item["name"] == "selected_pod_id_present" for item in report["blocking_checks"])


def test_runpod_start_preflight_fails_on_doubled_workflow_suffix(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    operator = json.loads((reports / "runpod_operator_checklist.json").read_text(encoding="utf-8"))
    operator["jobs"][0]["workflow"] = "ltx_bobber_bite_i2v_v03_runpod_safe_v03_runpod_safe.json"
    write_json(reports / "runpod_operator_checklist.json", operator)

    report = build_preflight(reports)

    assert report["passed"] is False
    assert any(item["name"] == "required_workflows_are_clean_v03" for item in report["blocking_checks"])


def test_runpod_start_preflight_write_reports(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    report = build_preflight(reports)

    json_path, md_path = write_reports(report, tmp_path / "preflight.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Start Preflight" in text
    assert "Ready for cost approval: YES" in text
    assert "Start phase satisfied: NO" in text
    assert "pod1" in text


def test_runpod_start_preflight_passes_when_pod_already_running_and_phase_advanced(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    operator = json.loads((reports / "runpod_operator_checklist.json").read_text(encoding="utf-8"))
    operator["operator_phase"] = {
        "phase": "repair_runpod_environment",
        "status": "NEEDS ACTION",
        "next_command": "Upload custom nodes, restart ComfyUI, fetch object_info.",
    }
    write_json(reports / "runpod_operator_checklist.json", operator)
    pods = json.loads((reports / "runpod_pods.json").read_text(encoding="utf-8"))
    pods["pods"][0]["desired_status"] = "RUNNING"
    pods["pods"][0]["running"] = True
    write_json(reports / "runpod_pods.json", pods)

    report = build_preflight(reports)

    assert report["passed"] is True
    assert report["ready_for_cost_approval"] is True
    assert report["start_phase_satisfied"] is True
    assert "--apply-start" in report["next_billable_command"]
    assert "Upload custom nodes" in report["operator_next_command"]
    assert not any(item["name"] == "billable_command_has_cost_flags" for item in report["blocking_checks"])
