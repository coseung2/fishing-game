from __future__ import annotations

from pathlib import Path

import pytest

from tools.wait_for_runpod_comfyui import wait_for_comfyui, write_reports


def test_wait_for_comfyui_finds_running_url(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    calls = {"count": 0}

    def fake_discover(env_files: list[Path], timeout: int = 20) -> dict:
        calls["count"] += 1
        if calls["count"] == 1:
            return {"fetched": True, "running_comfyui_urls": [], "pods": [{"id": "pod1", "desired_status": "STARTING"}]}
        return {"fetched": True, "running_comfyui_urls": ["https://pod1-8188.proxy.runpod.net"], "pods": [{"id": "pod1", "desired_status": "RUNNING", "comfyui_url": "https://pod1-8188.proxy.runpod.net"}]}

    monkeypatch.setattr("tools.wait_for_runpod_comfyui.discover_pods", fake_discover)

    report = wait_for_comfyui([tmp_path / "env"], attempts=3, interval=0)
    _, md_path = write_reports(report, tmp_path / "wait.json")

    assert report["found"] is True
    assert report["attempts_used"] == 2
    assert report["comfyui_url"] == "https://pod1-8188.proxy.runpod.net"
    assert "fetch_runpod_object_info.py" in md_path.read_text(encoding="utf-8")


def test_wait_for_comfyui_fetches_object_info_when_requested(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(
        "tools.wait_for_runpod_comfyui.discover_pods",
        lambda env_files, timeout=20: {"fetched": True, "running_comfyui_urls": ["https://pod1-8188.proxy.runpod.net"], "pods": []},
    )
    monkeypatch.setattr(
        "tools.wait_for_runpod_comfyui.refresh_object_info",
        lambda url, timeout=20, validate=True, strict=False: {"fetched": True, "validation": {"passed": True}},
    )
    monkeypatch.setattr(
        "tools.wait_for_runpod_comfyui.write_refresh_reports",
        lambda report, output: (output, output.with_suffix(".md")),
    )

    report = wait_for_comfyui([tmp_path / "env"], attempts=1, interval=0, fetch_object_info=True, strict_object_info=True)

    assert report["object_info_fetched"] is True
    assert report["object_info_validation_passed"] is True
    assert report["snapshots"][0]["object_info_status"] == "PASS"


def test_wait_for_comfyui_keeps_waiting_until_strict_object_info_passes(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    refresh_calls = {"count": 0}

    monkeypatch.setattr(
        "tools.wait_for_runpod_comfyui.discover_pods",
        lambda env_files, timeout=20: {"fetched": True, "running_comfyui_urls": ["https://pod1-8188.proxy.runpod.net"], "pods": []},
    )

    def fake_refresh(url: str, timeout: int = 20, validate: bool = True, strict: bool = False) -> dict:
        refresh_calls["count"] += 1
        if refresh_calls["count"] == 1:
            return {"fetched": False, "error": "HTTP Error 502: Bad Gateway", "validation": {}}
        return {"fetched": True, "validation": {"passed": True}}

    monkeypatch.setattr("tools.wait_for_runpod_comfyui.refresh_object_info", fake_refresh)
    monkeypatch.setattr(
        "tools.wait_for_runpod_comfyui.write_refresh_reports",
        lambda report, output: (output, output.with_suffix(".md")),
    )

    report = wait_for_comfyui([tmp_path / "env"], attempts=3, interval=0, fetch_object_info=True, strict_object_info=True)

    assert report["attempts_used"] == 2
    assert refresh_calls["count"] == 2
    assert report["object_info_fetched"] is True
    assert report["object_info_validation_passed"] is True
    assert report["snapshots"][0]["object_info_status"] == "FETCH_FAILED"
    assert report["snapshots"][1]["object_info_status"] == "PASS"


def test_wait_for_comfyui_reports_not_found(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(
        "tools.wait_for_runpod_comfyui.discover_pods",
        lambda env_files, timeout=20: {"fetched": True, "running_comfyui_urls": [], "pods": [{"id": "pod1", "desired_status": "EXITED"}]},
    )

    report = wait_for_comfyui([tmp_path / "env"], attempts=2, interval=0)

    assert report["found"] is False
    assert report["attempts_used"] == 2
