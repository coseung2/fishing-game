from __future__ import annotations

import json
from pathlib import Path

import pytest

from tools.fetch_runpod_object_info import normalize_object_info_url, refresh_object_info, write_reports


def test_normalize_object_info_url_adds_scheme_and_path() -> None:
    assert normalize_object_info_url("abc-8188.proxy.runpod.net") == "https://abc-8188.proxy.runpod.net/object_info"
    assert normalize_object_info_url("https://abc-8188.proxy.runpod.net/") == "https://abc-8188.proxy.runpod.net/object_info"
    assert normalize_object_info_url("https://abc-8188.proxy.runpod.net/object_info") == "https://abc-8188.proxy.runpod.net/object_info"


def test_refresh_object_info_writes_response(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    def fake_fetch(url: str, timeout: int = 20, env_files: list[Path] | None = None) -> dict:
        assert url == "https://example.test/object_info"
        return {"SaveImage": {}, "DenoLTXSequencer": {}}

    monkeypatch.setattr("tools.fetch_runpod_object_info.fetch_json", fake_fetch)
    output = tmp_path / "object_info.json"

    report = refresh_object_info("https://example.test", output, validate=False)

    assert report["fetched"] is True
    assert report["node_type_count"] == 2
    assert json.loads(output.read_text(encoding="utf-8"))["SaveImage"] == {}


def test_refresh_report_records_fetch_failure(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    def fake_fetch(url: str, timeout: int = 20, env_files: list[Path] | None = None) -> dict:
        raise ValueError("bad response")

    monkeypatch.setattr("tools.fetch_runpod_object_info.fetch_json", fake_fetch)

    report = refresh_object_info("example.test", tmp_path / "object_info.json", validate=False)
    json_path, md_path = write_reports(report, tmp_path / "refresh.json")

    assert report["fetched"] is False
    assert "bad response" in json.loads(json_path.read_text(encoding="utf-8"))["error"]
    assert "Fetched: NO" in md_path.read_text(encoding="utf-8")


def test_refresh_report_gives_specific_forbidden_guidance(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    def fake_fetch(url: str, timeout: int = 20, env_files: list[Path] | None = None) -> dict:
        raise ValueError("HTTP Error 403: Forbidden")

    monkeypatch.setattr("tools.fetch_runpod_object_info.fetch_json", fake_fetch)

    report = refresh_object_info("example.test", tmp_path / "object_info.json", validate=False)
    _json_path, md_path = write_reports(report, tmp_path / "refresh.json")

    text = md_path.read_text(encoding="utf-8")
    assert "403 Forbidden" in text
    assert "ComfyUI is actually serving API requests" in text
    assert "custom nodes bundle" in text
