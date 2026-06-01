from __future__ import annotations

import json
from pathlib import Path

import pytest

from tools.discover_runpod_pods import discover_pods, parse_env_file, summarize_pod, write_reports


def test_parse_env_file_reads_runpod_key_without_exposing_value(tmp_path: Path) -> None:
    env_file = tmp_path / "env.local"
    env_file.write_text("Runpod apikey=secret-token\nOTHER=value\n", encoding="utf-8")

    values = parse_env_file(env_file)

    assert values["Runpod apikey"] == "secret-token"


def test_summarize_pod_builds_proxy_urls() -> None:
    pod = summarize_pod(
        {
            "id": "abc123",
            "name": "comfy",
            "desiredStatus": "RUNNING",
            "ports": ["8188/http", "8888/http", "22/tcp"],
        }
    )

    assert pod["running"] is True
    assert pod["comfyui_url"] == "https://abc123-8188.proxy.runpod.net"
    assert any(item["role"] == "jupyter" for item in pod["ports"])


def test_discover_pods_redacts_token_and_reports_running_url(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    env_file = tmp_path / "env.local"
    env_file.write_text("RUNPOD_API_KEY=secret-token\n", encoding="utf-8")

    def fake_fetch(token: str, timeout: int = 20) -> list[dict]:
        assert token == "secret-token"
        return [{"id": "abc123", "name": "comfy", "desiredStatus": "RUNNING", "ports": ["8188/http"]}]

    monkeypatch.setattr("tools.discover_runpod_pods.fetch_pods", fake_fetch)

    report = discover_pods([env_file])
    json_path, md_path = write_reports(report, tmp_path / "pods.json")

    assert report["token_value"] == "<redacted>"
    assert report["running_comfyui_urls"] == ["https://abc123-8188.proxy.runpod.net"]
    assert "secret-token" not in json_path.read_text(encoding="utf-8")
    assert "fetch_runpod_object_info.py" in md_path.read_text(encoding="utf-8")


def test_discover_pods_reports_no_running_pod(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    env_file = tmp_path / "env.local"
    env_file.write_text("RUNPOD_API_KEY=secret-token\n", encoding="utf-8")
    monkeypatch.setattr(
        "tools.discover_runpod_pods.fetch_pods",
        lambda token, timeout=20: [{"id": "abc123", "name": "comfy", "desiredStatus": "EXITED", "ports": ["8188/http"]}],
    )

    report = discover_pods([env_file])

    assert report["fetched"] is True
    assert report["running_comfyui_urls"] == []
