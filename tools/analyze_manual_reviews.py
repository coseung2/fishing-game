#!/usr/bin/env python
"""Summarize qualitative manual playtest feel reviews."""

from __future__ import annotations

import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path
from statistics import mean


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = ROOT / "reports" / "manual_playtest_reviews.jsonl"
DEFAULT_OUTPUT = ROOT / "reports" / "manual_playtest_review_summary.json"
FEEL_SCORE_KEYS = [
    "input_responsiveness",
    "fishing_readability",
    "fight_tension",
    "reward_clarity",
    "aquarium_motivation",
    "visual_polish",
]
CHECKLIST_KEYS = [
    "cast",
    "hud",
    "tackle",
    "cue",
    "pattern",
    "result",
    "aquarium",
    "reward",
]
REQUIRED_REVIEW_SAMPLES = 5


def read_reviews(path: Path) -> list[dict]:
    if not path.exists():
        return []
    reviews = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        try:
            parsed = json.loads(line)
        except json.JSONDecodeError as exc:
            raise ValueError(f"Invalid JSON on line {line_number}: {exc}") from exc
        if isinstance(parsed, dict):
            reviews.append(parsed)
    return reviews


def visual_score_is_final(review: dict) -> bool:
    state = str(review.get("asset_visual_review_state", "")).strip()
    placeholder_keys = [str(key).strip() for key in review.get("asset_placeholder_keys", []) or [] if str(key).strip()]
    return state != "final_visual_blocked" and not placeholder_keys


def summarize_reviews(reviews: list[dict]) -> dict:
    values: dict[str, list[int]] = defaultdict(list)
    provisional_visual_values: list[int] = []
    check_counts: dict[str, dict[str, int]] = {
        key: {"pass": 0, "fail": 0, "na": 0}
        for key in CHECKLIST_KEYS
    }
    notes = []
    practice_focus_counts: Counter[str] = Counter()
    review_metric_counts: Counter[str] = Counter()
    feedback_action_counts: Counter[str] = Counter()
    asset_visual_state_counts: Counter[str] = Counter()
    asset_placeholder_key_counts: Counter[str] = Counter()
    reviewed_session_indices = []
    duplicate_session_indices = []
    for review in reviews:
        scores = review.get("scores", {})
        if isinstance(scores, dict):
            for key, value in scores.items():
                if key in FEEL_SCORE_KEYS:
                    parsed_value = int(value)
                    if key == "visual_polish" and not visual_score_is_final(review):
                        provisional_visual_values.append(parsed_value)
                    else:
                        values[key].append(parsed_value)
        note = str(review.get("note", "")).strip()
        if note:
            notes.append(note)
        practice_focus = str(review.get("practice_focus", "")).strip()
        if practice_focus:
            practice_focus_counts[practice_focus] += 1
        review_metric = str(review.get("review_metric", "")).strip()
        if review_metric:
            review_metric_counts[review_metric] += 1
        feedback_action = str(review.get("feedback_action_key", "")).strip()
        if feedback_action:
            feedback_action_counts[feedback_action] += 1
        asset_visual_state = str(review.get("asset_visual_review_state", "")).strip()
        if asset_visual_state:
            asset_visual_state_counts[asset_visual_state] += 1
        for key in review.get("asset_placeholder_keys", []) or []:
            placeholder_key = str(key).strip()
            if placeholder_key:
                asset_placeholder_key_counts[placeholder_key] += 1
        checks = review.get("checks", {})
        if isinstance(checks, dict):
            for key, value in checks.items():
                value = str(value)
                if key in check_counts and value in check_counts[key]:
                    check_counts[key][value] += 1
        session_index = review.get("review_session_index")
        if session_index is not None:
            try:
                parsed_index = int(session_index)
            except (TypeError, ValueError):
                parsed_index = 0
            if parsed_index > 0:
                if parsed_index in reviewed_session_indices and parsed_index not in duplicate_session_indices:
                    duplicate_session_indices.append(parsed_index)
                reviewed_session_indices.append(parsed_index)

    averages = {key: round(mean(items), 2) for key, items in values.items() if items}
    low_scores = [
        {"key": key, "average": averages[key], "count": len(values[key])}
        for key in FEEL_SCORE_KEYS
        if key in averages and averages[key] < 3.5
    ]
    low_scores.sort(key=lambda item: (item["average"], item["key"]))
    next_focus = []
    for item in low_scores:
        key = item["key"]
        if key == "input_responsiveness":
            next_focus.append("Check input latency, cast release timing, and reel hold response before tuning difficulty.")
        elif key == "fishing_readability":
            next_focus.append("Improve bite, hookset, tension, slack, and line-out cues before making fish harder.")
        elif key == "fight_tension":
            next_focus.append("Tune burst pressure and recovery windows so the fight has readable peaks.")
        elif key == "reward_clarity":
            next_focus.append("Make result, sell, exhibit, income, and next reward consequence clearer.")
        elif key == "aquarium_motivation":
            next_focus.append("Strengthen aquarium set bonus and exhibit value feedback after catches.")
        elif key == "visual_polish":
            if asset_visual_state_counts.get("final_visual_blocked", 0):
                next_focus.append("Visual polish scores include placeholder sessions; replace RunPod assets before treating visual polish as final.")
            else:
                next_focus.append("Replace placeholder assets and inspect sprite motion/placement before visual polish scoring.")
    failed_checks = [
        {"key": key, "fail": counts["fail"], "pass": counts["pass"], "na": counts["na"]}
        for key, counts in check_counts.items()
        if counts["fail"] > 0
    ]
    failed_checks.sort(key=lambda item: (-item["fail"], item["key"]))
    for item in failed_checks[:3]:
        if item["key"] == "tackle":
            next_focus.append("Tackle HUD failed review; reduce density or improve contrast before deeper balance tuning.")
        elif item["key"] == "cue":
            next_focus.append("Context cue failed review; make bite/tension/slack/result feedback more timely and actionable.")
        elif item["key"] == "pattern":
            next_focus.append("Fish pattern cue failed review; align dash/dive/erratic prompts with visible fish motion.")
        elif item["key"] == "aquarium" or item["key"] == "reward":
            next_focus.append("Aquarium reward flow failed review; clarify exhibit value, income, and next bonus after catch.")

    check_coverage = {}
    missing_check_coverage = []
    for key, counts in check_counts.items():
        total = counts["pass"] + counts["fail"] + counts["na"]
        missing = max(0, REQUIRED_REVIEW_SAMPLES - total)
        check_coverage[key] = {
            "total": total,
            "required": REQUIRED_REVIEW_SAMPLES,
            "missing": missing,
            "pass": counts["pass"],
            "fail": counts["fail"],
            "na": counts["na"],
        }
        if missing:
            missing_check_coverage.append({"key": key, "missing": missing, "total": total})

    if not reviews:
        next_focus.append("No qualitative reviews yet. Run a manual playtest with --score and --review-note.")
    if missing_check_coverage:
        keys = ", ".join(item["key"] for item in missing_check_coverage[:8])
        next_focus.append(f"Checklist coverage incomplete: record {keys} until each reaches {REQUIRED_REVIEW_SAMPLES} reviews.")
    elif not next_focus and reviews:
        next_focus.append("Qualitative scores are acceptable; use notes for targeted polish.")
    if duplicate_session_indices:
        duplicates = ", ".join(str(item) for item in sorted(duplicate_session_indices))
        next_focus.append(f"Duplicate qualitative reviews found for real-input session(s): {duplicates}. Keep one scored review per session when possible.")
    if asset_visual_state_counts.get("final_visual_blocked", 0):
        next_focus.append("Keep fallback/input feel reviews separate from final visual review until placeholder asset keys are gone.")
    if provisional_visual_values:
        next_focus.append(
            f"{len(provisional_visual_values)} placeholder/fallback visual score(s) were excluded from final visual polish coverage."
        )

    score_sample_ready = all(len(values.get(key, [])) >= REQUIRED_REVIEW_SAMPLES for key in FEEL_SCORE_KEYS)
    note_sample_ready = len(notes) >= REQUIRED_REVIEW_SAMPLES
    reviewed_unique_indices = sorted(set(reviewed_session_indices))
    session_link_sample_ready = len(reviewed_unique_indices) >= REQUIRED_REVIEW_SAMPLES and not duplicate_session_indices
    review_gate = {
        "ready": (
            len(reviews) >= REQUIRED_REVIEW_SAMPLES
            and score_sample_ready
            and note_sample_ready
            and not missing_check_coverage
            and session_link_sample_ready
            and not low_scores
            and not failed_checks
        ),
        "reviews": len(reviews),
        "reviews_required": REQUIRED_REVIEW_SAMPLES,
        "reviews_missing": max(0, REQUIRED_REVIEW_SAMPLES - len(reviews)),
        "score_sample_ready": score_sample_ready,
        "note_sample_ready": note_sample_ready,
        "notes": len(notes),
        "notes_required": REQUIRED_REVIEW_SAMPLES,
        "notes_missing": max(0, REQUIRED_REVIEW_SAMPLES - len(notes)),
        "checklist_sample_ready": not missing_check_coverage,
        "session_link_sample_ready": session_link_sample_ready,
        "unique_reviewed_sessions": len(reviewed_unique_indices),
        "unique_reviewed_sessions_required": REQUIRED_REVIEW_SAMPLES,
        "unique_reviewed_sessions_missing": max(0, REQUIRED_REVIEW_SAMPLES - len(reviewed_unique_indices)),
        "has_low_scores": bool(low_scores),
        "has_failed_checks": bool(failed_checks),
        "has_duplicate_session_reviews": bool(duplicate_session_indices),
    }
    next_review_actions = []
    if review_gate["reviews_missing"]:
        next_review_actions.append(f"Record {review_gate['reviews_missing']} more scored qualitative review(s).")
    if not score_sample_ready:
        missing_scores = [
            key
            for key in FEEL_SCORE_KEYS
            if len(values.get(key, [])) < REQUIRED_REVIEW_SAMPLES
        ]
        next_review_actions.append("Fill score samples for: " + ", ".join(missing_scores))
    if not note_sample_ready:
        next_review_actions.append(
            f"Record {max(0, REQUIRED_REVIEW_SAMPLES - len(notes))} more qualitative review note(s)."
        )
    if missing_check_coverage:
        next_review_actions.append(
            "Fill checklist coverage for: "
            + ", ".join(f"{item['key']}({item['total']}/{REQUIRED_REVIEW_SAMPLES})" for item in missing_check_coverage)
        )
    if not session_link_sample_ready:
        next_review_actions.append(
            f"Link reviews to {review_gate['unique_reviewed_sessions_missing']} more unique real-input session index/indices."
        )
    if low_scores:
        next_review_actions.append("Fix low-score polish areas before strict completion.")
    if failed_checks:
        next_review_actions.append("Fix failed checklist items before strict completion.")

    return {
        "reviews": len(reviews),
        "score_counts": {key: len(values.get(key, [])) for key in FEEL_SCORE_KEYS},
        "provisional_visual_score_count": len(provisional_visual_values),
        "provisional_visual_average": round(mean(provisional_visual_values), 2) if provisional_visual_values else None,
        "averages": averages,
        "low_scores": low_scores,
        "check_counts": check_counts,
        "check_coverage": check_coverage,
        "checklist_sample_ready": not missing_check_coverage,
        "missing_check_coverage": missing_check_coverage,
        "reviewed_session_indices": sorted(set(reviewed_session_indices)),
        "duplicate_session_indices": sorted(duplicate_session_indices),
        "failed_checks": failed_checks,
        "practice_focus_counts": dict(practice_focus_counts),
        "review_metric_counts": dict(review_metric_counts),
        "feedback_action_counts": dict(feedback_action_counts),
        "asset_visual_state_counts": dict(asset_visual_state_counts),
        "asset_placeholder_key_counts": dict(asset_placeholder_key_counts),
        "recent_notes": notes[-5:],
        "next_focus": next_focus,
        "review_gate": review_gate,
        "next_review_actions": next_review_actions,
    }


def write_reports(summary: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Manual Playtest Review Summary",
        "",
        f"- Reviews: {summary['reviews']}",
        "",
        "## Average Scores",
        "",
    ]
    if summary["averages"]:
        for key in FEEL_SCORE_KEYS:
            if key in summary["averages"]:
                lines.append(f"- {key}: {summary['averages'][key]:.2f}/5 ({summary['score_counts'].get(key, 0)} reviews)")
    else:
        lines.append("- none")
    lines.extend(["", "## Low Scores", ""])
    if summary["low_scores"]:
        for item in summary["low_scores"]:
            lines.append(f"- {item['key']}: {item['average']:.2f}/5")
    else:
        lines.append("- none")
    lines.extend(["", "## Checklist Failures", ""])
    if summary.get("failed_checks"):
        for item in summary["failed_checks"]:
            lines.append(f"- {item['key']}: fail {item['fail']}, pass {item['pass']}, n/a {item['na']}")
    else:
        lines.append("- none")
    lines.extend(["", "## Checklist Coverage", ""])
    for key in CHECKLIST_KEYS:
        item = summary.get("check_coverage", {}).get(key, {})
        total = item.get("total", 0)
        required = item.get("required", REQUIRED_REVIEW_SAMPLES)
        lines.append(
            f"- {key}: {total}/{required} "
            f"(pass {item.get('pass', 0)}, fail {item.get('fail', 0)}, n/a {item.get('na', 0)})"
        )
    lines.extend(["", "## Session Review Links", ""])
    reviewed = summary.get("reviewed_session_indices", [])
    duplicates = summary.get("duplicate_session_indices", [])
    if reviewed:
        lines.append(f"- reviewed real-input sessions: {', '.join(str(item) for item in reviewed)}")
    else:
        lines.append("- reviewed real-input sessions: none")
    if duplicates:
        lines.append(f"- duplicate session reviews: {', '.join(str(item) for item in duplicates)}")
    else:
        lines.append("- duplicate session reviews: none")
    gate = summary.get("review_gate", {})
    lines.extend(["", "## Review Gate", ""])
    if gate:
        lines.append(f"- ready: {'YES' if gate.get('ready') else 'NO'}")
        lines.append(f"- reviews: {gate.get('reviews', 0)}/{gate.get('reviews_required', REQUIRED_REVIEW_SAMPLES)}")
        lines.append(f"- scores: {'READY' if gate.get('score_sample_ready') else 'INCOMPLETE'}")
        lines.append(f"- notes: {gate.get('notes', 0)}/{gate.get('notes_required', REQUIRED_REVIEW_SAMPLES)}")
        lines.append(f"- checklist: {'READY' if gate.get('checklist_sample_ready') else 'INCOMPLETE'}")
        lines.append(
            f"- session links: {gate.get('unique_reviewed_sessions', 0)}/"
            f"{gate.get('unique_reviewed_sessions_required', REQUIRED_REVIEW_SAMPLES)}"
        )
    actions = summary.get("next_review_actions", [])
    if actions:
        lines.extend(["", "## Next Review Actions", ""])
        for item in actions:
            lines.append(f"- {item}")
    lines.extend(["", "## Coaching Coverage", ""])
    if summary.get("practice_focus_counts") or summary.get("review_metric_counts") or summary.get("feedback_action_counts"):
        if summary.get("practice_focus_counts"):
            lines.append("### Practice Focus")
            for key, value in summary["practice_focus_counts"].items():
                lines.append(f"- {key}: {value}")
        if summary.get("review_metric_counts"):
            lines.append("### Review Metrics")
            for key, value in summary["review_metric_counts"].items():
                lines.append(f"- {key}: {value}")
        if summary.get("feedback_action_counts"):
            lines.append("### Feedback Actions")
            for key, value in summary["feedback_action_counts"].items():
                lines.append(f"- {key}: {value}")
    else:
        lines.append("- none")
    lines.extend(["", "## Visual Review Context", ""])
    provisional_count = int(summary.get("provisional_visual_score_count", 0) or 0)
    if provisional_count:
        lines.append(
            f"- provisional visual scores excluded from final polish coverage: {provisional_count}"
        )
        provisional_average = summary.get("provisional_visual_average")
        if provisional_average is not None:
            lines.append(f"- provisional visual average: {float(provisional_average):.2f}/5")
    if summary.get("asset_visual_state_counts"):
        lines.append("### Asset Visual States")
        for key, value in summary["asset_visual_state_counts"].items():
            lines.append(f"- {key}: {value}")
    else:
        lines.append("- asset visual states: none")
    if summary.get("asset_placeholder_key_counts"):
        lines.append("### Placeholder Keys")
        for key, value in summary["asset_placeholder_key_counts"].items():
            lines.append(f"- {key}: {value}")
    lines.extend(["", "## Recent Notes", ""])
    if summary["recent_notes"]:
        for note in summary["recent_notes"]:
            lines.append(f"- {note}")
    else:
        lines.append("- none")
    lines.extend(["", "## Next Focus", ""])
    for item in summary["next_focus"]:
        lines.append(f"- {item}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Summarize manual qualitative playtest reviews.")
    parser.add_argument("--input", default=str(DEFAULT_INPUT))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    summary = summarize_reviews(read_reviews(Path(args.input)))
    json_path, md_path = write_reports(summary, Path(args.output))
    print(f"manual_review_summary_json={json_path}")
    print(f"manual_review_summary_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
