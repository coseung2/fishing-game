#!/usr/bin/env python
"""Build one prioritized polish plan from telemetry and qualitative review summaries."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_TELEMETRY = ROOT / "reports" / "playtest_telemetry_summary.json"
DEFAULT_REVIEWS = ROOT / "reports" / "manual_playtest_review_summary.json"
DEFAULT_ASSETS = ROOT / "reports" / "completion_audit.json"
DEFAULT_OUTPUT = ROOT / "reports" / "polish_priority_plan.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def add_unique(items: list[dict], item: dict) -> None:
    if not any(existing["title"] == item["title"] for existing in items):
        items.append(item)


def pattern_polish_priorities(telemetry: dict) -> list[dict]:
    priorities: list[dict] = []
    for pattern, item in telemetry.get("patterns", {}).items():
        sessions = int(item.get("sessions", 0) or 0)
        if sessions <= 0:
            continue
        pattern_name = str(pattern)
        catch_rate = float(item.get("catch_rate", 0.0) or 0.0)
        avg_tension = float(item.get("avg_max_tension", 0.0) or 0.0)
        line_out = float(item.get("avg_max_line_out_ratio", 0.0) or 0.0)
        side = float(item.get("avg_max_abs_fish_side", 0.0) or 0.0)
        depth = float(item.get("avg_max_fish_depth", 0.0) or 0.0)
        reasons = []
        actions = []
        severity = "P2"
        if catch_rate < 0.4 and sessions >= 2:
            severity = "P1"
            reasons.append(f"catch rate {catch_rate * 100.0:.1f}% across {sessions} session(s)")
            actions.append("soften pressure or extend recovery windows before raising difficulty")
        if avg_tension > 105.0:
            severity = "P1"
            reasons.append(f"avg max tension {avg_tension:.1f}")
            actions.append("reduce burst tension or drag multiplier for this pattern")
        if line_out > 0.75:
            severity = "P1"
            reasons.append(f"avg max line-out {line_out * 100.0:.1f}%")
            actions.append("make drag/line-out cue earlier or reduce low-drag line gain")
        if side > 0.92 and pattern_name in {"dash", "erratic"}:
            reasons.append(f"side displacement {side:.2f}")
            actions.append("check whether A/D side matching is readable and not constantly pinned")
        if depth > 4.0 and pattern_name == "dive":
            reasons.append(f"max depth {depth:.1f}m")
            actions.append("verify rod-lift and depth cue timing before increasing dive force")
        if reasons:
            priorities.append(
                {
                    "severity": severity,
                    "title": f"Pattern feel: {pattern_name}",
                    "why": "; ".join(reasons),
                    "action": "; ".join(actions),
                }
            )
    return priorities


def telemetry_flag_priority(flag: dict, telemetry: dict) -> dict:
    name = str(flag.get("name", "risk"))
    severity = "P1" if str(flag.get("severity", "S2")) == "S1" else "P2"
    title = f"Telemetry: {name}"
    why = str(flag.get("message", ""))
    action = "Use telemetry tuning notes and replay the relevant fight scenario."
    if name == "repeated_feedback_action":
        action_counts = telemetry.get("feedback_action_counts", {})
        top_action = max(action_counts.items(), key=lambda item: int(item[1]))[0] if action_counts else "unknown"
        severity = "P1"
        title = f"Repeated next-action hint: {top_action}"
        action = (
            "In the next real-input review, mark whether the hint was noticed before tuning numbers: "
            "if missed, improve cue placement/contrast; if understood, tune fish pressure or drag response."
        )
    elif name == "reeling_through_danger":
        severity = "P1"
        title = "Handfeel: reeling through danger"
        action = "Review danger-cue timing and release response; players should see tension drop when releasing before line-break spikes."
    elif name == "low_release_rhythm":
        severity = "P1"
        title = "Handfeel: low reel release rhythm"
        action = "Make reel release visibly useful before tuning fish difficulty; check whether release lowers tension without instant slack punishment."
    elif name == "rod_lift_underused":
        severity = "P1"
        title = "Handfeel: rod lift underused"
        action = "Strengthen dive/depth cue and rod-lift feedback; verify right-click, mouse-up, and W input are discoverable in FIGHT."
    return {
        "severity": severity,
        "title": title,
        "why": why,
        "action": action,
    }


def failure_diagnostic_priority(item: dict) -> dict:
    reason = str(item.get("fail_reason", "unknown"))
    count = int(item.get("count", 0) or 0)
    action = str(item.get("tuning_action", "")) or "Review the linked session note before changing balance values."
    top_action = str(item.get("top_feedback_action", ""))
    top_controls = str(item.get("top_feedback_controls", ""))
    metrics = item.get("metrics", {})
    why_parts = [f"{count} failed session(s) with `{reason}`"]
    if top_action:
        why_parts.append(f"top hint `{top_action}`")
    if top_controls:
        why_parts.append(f"controls `{top_controls}`")
    why_parts.append(
        "avg tension "
        f"{float(metrics.get('avg_max_tension', 0.0)):.1f}, "
        f"slack {float(metrics.get('avg_slack_time', 0.0)):.2f}s, "
        f"danger reel {float(metrics.get('avg_danger_reel_time', 0.0)):.2f}s"
    )
    severity = "P1" if count >= 2 else "P2"
    if reason in {"line_break", "missed_hookset", "slack_lost", "overdrag"} and count >= 1:
        severity = "P1"
    return {
        "severity": severity,
        "title": f"Failure tuning: {reason}",
        "why": "; ".join(why_parts),
        "action": action,
    }


def build_plan(telemetry: dict, reviews: dict, completion: dict) -> dict:
    priorities: list[dict] = []
    progress = telemetry.get("target_progress", {})
    if not bool(progress.get("sample_ready", False)):
        remaining = int(progress.get("remaining_sessions", 5) or 0)
        add_unique(
            priorities,
            {
                "severity": "P0",
                "title": "Collect real-input playtest sample",
                "why": f"{remaining} real-input session(s) remain before balance targets are trustworthy.",
                "action": "Run manual playtests with score/review notes until the sample reaches 5 sessions.",
            },
        )

    placeholder_assets = completion.get("placeholder_assets", [])
    if placeholder_assets:
        add_unique(
            priorities,
            {
                "severity": "P0",
                "title": "Replace placeholder vertical-slice assets",
                "why": ", ".join(placeholder_assets),
                "action": "Run the validated RunPod bundle, import outputs, and rerun strict asset/quality checks.",
            },
        )

    review_gate = reviews.get("review_gate", {})
    if review_gate and not bool(review_gate.get("ready", False)):
        reviews_missing = int(review_gate.get("reviews_missing", 0) or 0)
        unique_missing = int(review_gate.get("unique_reviewed_sessions_missing", 0) or 0)
        notes_missing = int(review_gate.get("notes_missing", 0) or 0)
        checklist_missing = reviews.get("missing_check_coverage", [])
        reason_parts = []
        if reviews_missing:
            reason_parts.append(f"{reviews_missing} scored review(s) missing")
        if unique_missing:
            reason_parts.append(f"{unique_missing} linked session review(s) missing")
        if notes_missing:
            reason_parts.append(f"{notes_missing} review note(s) missing")
        if checklist_missing:
            labels = ", ".join(
                f"{item.get('key', '')}({int(item.get('total', 0) or 0)}/5)"
                for item in checklist_missing[:4]
            )
            suffix = "" if len(checklist_missing) <= 4 else f" +{len(checklist_missing) - 4} more"
            reason_parts.append(f"checklist coverage incomplete: {labels}{suffix}")
        add_unique(
            priorities,
            {
                "severity": "P0",
                "title": "Record linked qualitative review coverage",
                "why": "; ".join(reason_parts) or "review gate is not ready",
                "action": "After each watched real-input run, use tools\\record_suggested_review.py --note \"<플레이 후 관찰>\" so the suggested session index, score seed, and checklist seed are recorded before launching another session.",
            },
        )

    if reviews.get("duplicate_session_indices"):
        add_unique(
            priorities,
            {
                "severity": "P1",
                "title": "Fix duplicate manual review links",
                "why": "duplicate session review indices: " + ", ".join(str(item) for item in reviews.get("duplicate_session_indices", [])),
                "action": "Replace or remove duplicate reviews so each qualitative review maps to a unique real-input session.",
            },
        )

    failed_checks = reviews.get("failed_checks", [])
    if failed_checks:
        labels = ", ".join(str(item.get("key", "unknown")) for item in failed_checks[:5])
        add_unique(
            priorities,
            {
                "severity": "P1",
                "title": "Fix failed manual review checks",
                "why": labels,
                "action": "Treat failed checklist items as observed UX defects before strict completion; tune UI/cues/balance, then rerun a linked session review.",
            },
        )

    for flag in telemetry.get("risk_flags", []):
        add_unique(priorities, telemetry_flag_priority(flag, telemetry))

    for item in telemetry.get("failure_diagnostics", []):
        add_unique(priorities, failure_diagnostic_priority(item))

    for item in pattern_polish_priorities(telemetry):
        add_unique(priorities, item)

    for item in reviews.get("low_scores", []):
        key = str(item.get("key", "unknown"))
        add_unique(
            priorities,
            {
                "severity": "P1",
                "title": f"Feel score low: {key}",
                "why": f"Average {float(item.get('average', 0.0)):.2f}/5 across {int(item.get('count', 0))} review(s).",
                "action": next(iter(reviews.get("next_focus", [])), "Review qualitative notes and tune the weakest feel area."),
            },
        )

    if not priorities:
        priorities.append(
            {
                "severity": "P2",
                "title": "Run qualitative polish pass",
                "why": "No urgent blockers in the current summaries.",
                "action": "Use recent notes for small visual, UI, and timing refinements.",
            }
        )

    order = {"P0": 0, "P1": 1, "P2": 2, "P3": 3}
    priorities.sort(key=lambda item: (order.get(str(item["severity"]), 9), str(item["title"])))
    return {
        "telemetry_sessions": int(telemetry.get("sessions", 0) or 0),
        "review_count": int(reviews.get("reviews", 0) or 0),
        "completion_complete": bool(completion.get("complete", False)),
        "priorities": priorities,
        "telemetry_focus": telemetry.get("next_playtest_focus", []),
        "failure_diagnostics": telemetry.get("failure_diagnostics", []),
        "review_focus": reviews.get("next_focus", []),
    }


def write_reports(plan: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Polish Priority Plan",
        "",
        f"- Telemetry sessions: {plan['telemetry_sessions']}",
        f"- Qualitative reviews: {plan['review_count']}",
        f"- Completion complete: {'YES' if plan['completion_complete'] else 'NO'}",
        "",
        "## Priorities",
        "",
    ]
    for item in plan["priorities"]:
        lines.append(f"- {item['severity']} {item['title']}")
        lines.append(f"  - why: {item['why']}")
        lines.append(f"  - action: {item['action']}")
    lines.extend(["", "## Telemetry Focus", ""])
    for item in plan.get("telemetry_focus", []) or ["none"]:
        lines.append(f"- {item}")
    lines.extend(["", "## Failure Diagnostics", ""])
    if plan.get("failure_diagnostics"):
        lines.append("| fail reason | count | top action | controls | next tuning action |")
        lines.append("|---|---:|---|---|---|")
        for item in plan["failure_diagnostics"]:
            lines.append(
                f"| {item.get('fail_reason', '')} | {int(item.get('count', 0) or 0)} | "
                f"{item.get('top_feedback_action', '') or '-'} | {item.get('top_feedback_controls', '') or '-'} | "
                f"{item.get('tuning_action', '')} |"
            )
    else:
        lines.append("- none")
    lines.extend(["", "## Review Focus", ""])
    for item in plan.get("review_focus", []) or ["none"]:
        lines.append(f"- {item}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a combined polish priority plan.")
    parser.add_argument("--telemetry", default=str(DEFAULT_TELEMETRY))
    parser.add_argument("--reviews", default=str(DEFAULT_REVIEWS))
    parser.add_argument("--completion", default=str(DEFAULT_ASSETS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    plan = build_plan(load_json(Path(args.telemetry)), load_json(Path(args.reviews)), load_json(Path(args.completion)))
    json_path, md_path = write_reports(plan, Path(args.output))
    print(f"polish_priority_plan_json={json_path}")
    print(f"polish_priority_plan_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
