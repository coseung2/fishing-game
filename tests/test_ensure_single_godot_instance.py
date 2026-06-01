from __future__ import annotations

from tools.ensure_single_godot_instance import build_report, choose_keep_pid


def test_choose_keep_pid_uses_newest_or_oldest() -> None:
    processes = [
        {"pid": 10, "creation_date": "1"},
        {"pid": 20, "creation_date": "2"},
    ]

    assert choose_keep_pid(processes, "oldest") == 10
    assert choose_keep_pid(processes, "newest") == 20


def test_build_report_dry_run_keeps_duplicates_visible(monkeypatch, tmp_path) -> None:
    rows = [
        {"pid": 10, "command_line": "Godot --path project", "creation_date": "1"},
        {"pid": 20, "command_line": "Godot --path project", "creation_date": "2"},
    ]

    monkeypatch.setattr("tools.ensure_single_godot_instance.running_godot_processes", lambda project: rows)

    report = build_report(tmp_path / "project", apply=False, keep="newest")

    assert report["mode"] == "dry_run"
    assert report["keep_pid"] == 20
    assert report["duplicate_pids"] == [10]
    assert report["passed"] is False
    assert "ensure_single_godot_instance.py --apply" in report["next_action"]


def test_build_report_apply_stops_duplicates(monkeypatch, tmp_path) -> None:
    before = [
        {"pid": 10, "command_line": "Godot --path project", "creation_date": "1"},
        {"pid": 20, "command_line": "Godot --path project", "creation_date": "2"},
    ]
    after = [before[1]]
    calls = {"scan": 0, "stopped": []}

    def fake_scan(project):
        calls["scan"] += 1
        return before if calls["scan"] == 1 else after

    def fake_stop(pid):
        calls["stopped"].append(pid)
        return {"pid": pid, "stopped": True}

    monkeypatch.setattr("tools.ensure_single_godot_instance.running_godot_processes", fake_scan)
    monkeypatch.setattr("tools.ensure_single_godot_instance.stop_process", fake_stop)

    report = build_report(tmp_path / "project", apply=True, keep="newest")

    assert calls["stopped"] == [10]
    assert report["passed"] is True
    assert report["after"] == after
