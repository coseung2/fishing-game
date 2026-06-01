from __future__ import annotations

import csv
import json
from pathlib import Path

from tools.export_playtest_csv import CSV_FIELDS, export_csv, write_reports


def test_export_playtest_csv_filters_real_input(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "real_input", "fish_id": "붕어", "fish_pattern": "steady", "result": "caught", "max_tension": 72, "line_out_warning_time": 0.3, "strike_window_time": 0.5, "risk_cue_time": 1.2, "hookset_quality": "perfect", "hookset_window_remaining": 0.82, "max_fish_depth": 2.1, "max_abs_fish_side": 0.42, "max_abs_rod_aim": 0.7, "max_rod_pitch": 0.8, "min_rod_pitch": -0.2, "avg_depth_match": 0.66, "feedback": "수족관 전시", "feedback_action_key": "aquarium_or_sell", "feedback_controls": "Tab,V,G", "practice_focus": "전시 선택", "review_metric": "보상 이해", "review_hint": "result/aquarium/reward 체크"}, ensure_ascii=False),
                json.dumps({"source": "smoke", "fish_id": "메기", "result": "failed", "max_tension": 120}, ensure_ascii=False),
            ]
        ),
        encoding="utf-8",
    )
    output = tmp_path / "sessions.csv"

    report = export_csv(telemetry, output, "real_input")

    assert report["raw_sessions"] == 2
    assert report["exported_sessions"] == 1
    rows = list(csv.DictReader(output.open("r", encoding="utf-8-sig")))
    assert len(rows) == 1
    assert rows[0]["fish_id"] == "붕어"
    assert rows[0]["feedback"] == "수족관 전시"
    assert rows[0]["feedback_action_key"] == "aquarium_or_sell"
    assert rows[0]["feedback_controls"] == "Tab,V,G"
    assert rows[0]["practice_focus"] == "전시 선택"
    assert rows[0]["review_metric"] == "보상 이해"
    assert rows[0]["review_hint"] == "result/aquarium/reward 체크"
    assert rows[0]["max_tension"] == "72"
    assert rows[0]["fish_pattern"] == "steady"
    assert rows[0]["max_fish_depth"] == "2.1"
    assert rows[0]["hookset_quality"] == "perfect"
    assert rows[0]["hookset_window_remaining"] == "0.82"
    assert rows[0]["line_out_warning_time"] == "0.3"
    assert rows[0]["strike_window_time"] == "0.5"
    assert rows[0]["risk_cue_time"] == "1.2"
    assert rows[0]["max_abs_rod_aim"] == "0.7"
    assert rows[0]["avg_depth_match"] == "0.66"


def test_export_playtest_csv_all_sources_and_report(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    telemetry.write_text(json.dumps({"source": "balance_sim", "fish_id": "메기", "result": "failed"}, ensure_ascii=False), encoding="utf-8")
    output = tmp_path / "sessions.csv"

    report = export_csv(telemetry, output, "all")
    json_path, md_path = write_reports(report, tmp_path / "csv_export.json")

    assert report["fields"] == CSV_FIELDS
    assert json.loads(json_path.read_text(encoding="utf-8"))["exported_sessions"] == 1
    text = md_path.read_text(encoding="utf-8")
    assert "Playtest CSV Export" in text
    assert "`max_line_out_ratio`" in text
    assert "`risk_cue_time`" in text
    assert "`fish_pattern`" in text
    assert "`feedback_action_key`" in text
    assert "`practice_focus`" in text
    assert "`review_metric`" in text
    assert "`review_hint`" in text
    assert "`hookset_quality`" in text
    assert "`avg_depth_match`" in text
