from __future__ import annotations

from pathlib import Path

import pytest

from tools.start_runpod_pod import choose_pod_id, start_pod, write_reports


def test_choose_pod_prefers_exited_pod() -> None:
    discovery = {
        "pods": [
            {"id": "running", "desired_status": "RUNNING"},
            {"id": "exited", "desired_status": "EXITED"},
        ]
    }

    assert choose_pod_id(discovery) == "exited"


def test_start_pod_dry_run_does_not_call_api(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    env_file = tmp_path / "env.local"
    env_file.write_text("RUNPOD_API_KEY=secret-token\n", encoding="utf-8")
    monkeypatch.setattr(
        "tools.start_runpod_pod.discover_pods",
        lambda env_files, timeout=30: {"pods": [{"id": "pod1", "desired_status": "EXITED"}]},
    )
    called = {"value": False}

    def fake_start(token: str, pod_id: str, timeout: int = 30) -> dict:
        called["value"] = True
        return {}

    monkeypatch.setattr("tools.start_runpod_pod.start_pod_request", fake_start)

    report = start_pod("", False, [env_file])
    json_path, md_path = write_reports(report, tmp_path / "start.json")

    assert report["selected_pod_id"] == "pod1"
    assert report["started"] is False
    assert called["value"] is False
    assert "secret-token" not in json_path.read_text(encoding="utf-8")
    assert "Dry-run only" in md_path.read_text(encoding="utf-8")


def test_start_pod_apply_requires_cost_confirmation(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    env_file = tmp_path / "env.local"
    env_file.write_text("RUNPOD_API_KEY=secret-token\n", encoding="utf-8")
    monkeypatch.setattr(
        "tools.start_runpod_pod.discover_pods",
        lambda env_files, timeout=30: {"pods": [{"id": "pod1", "desired_status": "EXITED"}]},
    )
    called = {"value": False}

    def fake_start(token: str, pod_id: str, timeout: int = 30) -> dict:
        called["value"] = True
        return {"id": pod_id}

    monkeypatch.setattr("tools.start_runpod_pod.start_pod_request", fake_start)

    report = start_pod("", True, [env_file])

    assert report["requested_apply"] is True
    assert report["applied"] is False
    assert report["started"] is False
    assert report["cost_confirmed"] is False
    assert "confirm-cost" in report["error"]
    assert called["value"] is False


def test_start_pod_apply_calls_api_after_cost_confirmation(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    env_file = tmp_path / "env.local"
    env_file.write_text("RUNPOD_API_KEY=secret-token\n", encoding="utf-8")
    monkeypatch.setattr(
        "tools.start_runpod_pod.discover_pods",
        lambda env_files, timeout=30: {"pods": [{"id": "pod1", "desired_status": "EXITED"}]},
    )
    monkeypatch.setattr(
        "tools.start_runpod_pod.start_pod_request",
        lambda token, pod_id, timeout=30: {"id": pod_id, "desiredStatus": "RUNNING"},
    )

    report = start_pod("", True, [env_file], confirm_cost=True)

    assert report["applied"] is True
    assert report["cost_confirmed"] is True
    assert report["started"] is True
    assert report["response"]["desiredStatus"] == "RUNNING"
