"""Budget-only checks. Run with the fish tools' Pillow/NumPy/OpenCV environment."""
import argparse
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


FILE = Path(__file__).resolve().parents[1] / "fishing_3d" / "tools" / "fish" / "produce.py"
SPEC = importlib.util.spec_from_file_location("fish_produce", FILE)
produce = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(produce)


class AssetBudget(unittest.TestCase):
    def test_bad_reasons_refused(self):
        self.assertEqual(produce.size_exception_reason("  fin rays  "), "fin rays")
        for reason in (" ", "one\ntwo", "x" * 241):
            with self.subTest(reason=reason), self.assertRaises(argparse.ArgumentTypeError):
                produce.size_exception_reason(reason)

    def test_cli_status_and_no_exception_proposal(self):
        cases = (
            (999_999, None, "within_target", True),
            (1_000_000, None, "within_target", True),
            (1_000_001, None, "hold_reason_required", False),
            (1_000_001, "fin rays", "exception_candidate", False),
            (1_500_000, "fin rays", "exception_candidate", False),
            (1_500_000, None, "hold_reason_required", False),
            (1_500_001, "fin rays", "hold_over_hard_cap", False),
            (1_000_000, "fin rays", "within_target", True),
        )
        with tempfile.TemporaryDirectory() as name:
            work = Path(name)
            photo = work / "fixture.jpg"
            photo.write_bytes(b"Budget-only fixture; pixel work is mocked.")
            measured = work / "measured.json"
            source = work / "source.json"
            row = work / "row.json"
            measured.write_text("{}")
            source.write_text(json.dumps({"file": "fixture.jpg", "author": "fixture",
                                         "url": "https://example.org", "license": "CC BY 4.0", "use": "fixture"}))
            row.write_text(json.dumps({"species_id": "qa_new_species", "name": "fixture",
                                      "nominal_cm": 20, "grams_per_cm3": .01, "looks": {}, "vary": {}}))
            for index, (size, reason, status, may_propose) in enumerate(cases):
                with self.subTest(size=size, reason=reason):
                    dest = work / f"out-{index}"
                    argv = [str(FILE), str(photo), str(dest), "--name", "qa_new_species",
                            "--preset", "minnow", "--measurements", str(measured),
                            "--row", str(row), "--source", str(source)]
                    if reason:
                        argv += ["--size-exception-reason", reason]

                    def structural_fixture(args, out, species, report):
                        report["bytes"] = size
                        report["runtime_budget"] = produce.runtime_budget(size, args.size_exception_reason)

                    with (patch.object(sys, "argv", argv), patch.object(produce, "profile"),
                          patch.object(produce.Image, "fromarray"),
                          patch.object(produce, "prepare", return_value={"bright_before": 0.0}),
                          patch.object(produce, "build", side_effect=structural_fixture),
                          patch("builtins.print")):
                        produce.main()
                    info = json.loads((dest / "qa.json").read_text())
                    budget = info["runtime_budget"]
                    self.assertEqual(budget["status"], status)
                    self.assertEqual(budget["bytes"], size)
                    self.assertEqual(budget["over_target_bytes"], max(0, size - 1_000_000))
                    self.assertEqual(budget.get("reason"), reason if status == "exception_candidate" else None)
                    self.assertEqual(info["status"], "size_hold" if status.startswith("hold_") else "needs_visual_review")
                    self.assertEqual((dest / "catalog.proposed.json").is_file(), may_propose)
                    self.assertEqual((dest / "credits.proposed.txt").is_file(), may_propose)


if __name__ == "__main__":
    unittest.main()
