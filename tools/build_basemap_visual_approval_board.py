#!/usr/bin/env python
"""Build a standalone HTML board for reviewing current basemap snapshots."""

from __future__ import annotations

import html
import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
CHECKLIST = REPORTS / "basemap_visual_approval_checklist.json"
OUTPUT = REPORTS / "basemap_visual_approval_board.html"


def load_json(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    parsed = json.loads(path.read_text(encoding="utf-8"))
    return parsed if isinstance(parsed, dict) else {}


def rel_from_reports(path: str) -> str:
    if path.startswith("reports/"):
        return path.removeprefix("reports/")
    return path


def main() -> int:
    checklist = load_json(CHECKLIST)
    if not checklist:
        raise FileNotFoundError(f"missing checklist: {CHECKLIST}")
    cards = []
    for item in checklist.get("checklist", []):
        key = html.escape(str(item.get("key", "")))
        label = html.escape(str(item.get("label", "")))
        look_at = str(item.get("look_at", ""))
        img_src = html.escape(rel_from_reports(look_at))
        cards.append(
            f"""
      <section class="card">
        <header>
          <label><input type="checkbox" /> <span>{key}</span></label>
          <p>{label}</p>
        </header>
        <img src="{img_src}" alt="{key}" />
      </section>"""
        )

    approve = html.escape(str(checklist.get("approve_command", "")))
    reject = html.escape(str(checklist.get("reject_command", "")))
    contact = html.escape(rel_from_reports(str(checklist.get("contact_sheet", ""))))
    generated = datetime.now().isoformat(timespec="seconds")
    document = f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Basemap Visual Approval Board</title>
  <style>
    :root {{
      color-scheme: dark;
      --bg: #141a17;
      --panel: #1e2923;
      --ink: #f1f5e7;
      --muted: #aeb8a6;
      --accent: #e4b84f;
      --line: #344238;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      background: var(--bg);
      color: var(--ink);
      font-family: Arial, sans-serif;
      line-height: 1.45;
    }}
    main {{
      width: min(1440px, calc(100vw - 32px));
      margin: 0 auto;
      padding: 24px 0 40px;
    }}
    h1 {{ margin: 0 0 6px; font-size: 28px; }}
    .meta {{ color: var(--muted); margin: 0 0 18px; }}
    .commands {{
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 12px;
      margin: 18px 0 22px;
    }}
    pre {{
      margin: 0;
      padding: 12px;
      overflow: auto;
      border: 1px solid var(--line);
      background: #0f1512;
      color: #f7e7a5;
      border-radius: 6px;
      font-size: 13px;
    }}
    .contact {{
      margin: 0 0 20px;
      border: 1px solid var(--line);
      background: var(--panel);
      padding: 10px;
      border-radius: 6px;
    }}
    .contact img, .card img {{
      display: block;
      width: 100%;
      height: auto;
      image-rendering: auto;
    }}
    .grid {{
      display: grid;
      grid-template-columns: repeat(2, minmax(0, 1fr));
      gap: 14px;
    }}
    .card {{
      border: 1px solid var(--line);
      background: var(--panel);
      border-radius: 6px;
      overflow: hidden;
    }}
    .card header {{ padding: 10px 12px; border-bottom: 1px solid var(--line); }}
    label {{ display: flex; gap: 8px; align-items: center; font-weight: 700; color: var(--accent); }}
    input {{ width: 18px; height: 18px; }}
    p {{ margin: 6px 0 0; color: var(--muted); }}
    @media (max-width: 900px) {{
      .commands, .grid {{ grid-template-columns: 1fr; }}
      main {{ width: min(100vw - 18px, 760px); padding-top: 12px; }}
    }}
  </style>
</head>
<body>
  <main>
    <h1>Basemap Visual Approval Board</h1>
    <p class="meta">Generated {html.escape(generated)} · status {html.escape(str(checklist.get("status", "")))}</p>
    <section class="commands">
      <pre>{approve}</pre>
      <pre>{reject}</pre>
    </section>
    <section class="contact">
      <img src="{contact}" alt="contact sheet" />
    </section>
    <section class="grid">
      {''.join(cards)}
    </section>
  </main>
</body>
</html>
"""
    OUTPUT.write_text(document, encoding="utf-8")
    print(f"basemap_visual_approval_board={OUTPUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
