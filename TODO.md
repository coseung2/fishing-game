# TODO

## Current priorities — 2026-10-03

1. Repair v29 enlarged-map edge repetition. Start with `reports/repaired_map_20261003/02_map.png`; matching atlas bindings are repaired, but edge tiles repeat across wide strips.
2. Verify real-spawn walking/free-shore fishing across regions. Current startup now initializes actual map collision/detection; previous fallback behavior was not proof.
3. Finish management: individual fish selection/retrieval, existing decor systems, compelling operating progression/economy. Reuse existing state owners.
4. Finish player-facing collection/reward/gear controls and verify longer play at multiple sizes.
5. Investigate legacy immediate-quit Godot resource warnings; build and test Windows distribution. `Play.cmd` currently runs the source project with installed Godot.

Goal remains active. Automated engine events and snapshots are not human play-feel validation.

## Historical priorities

## Role Of This File

This file contains only current executable work.
- Keep it action-oriented.
- Keep pass-by-pass history in `CHANGELOG.md`.
- Keep startup context in `NEXT_SESSION_HANDOFF.md`.

## Current Priorities

### P0. A02 World Map Transition Sheet

Goal:
- Replace the current derived/freeform-feeling shore transition solution with a true 32px terrain transition set.

Do:
- Generate or assemble a directional transition atlas for shore/path/water edges and corners.
- Integrate it through the existing layer-specific tileset path in `WorldTileMapRenderer.gd`.
- Apply conservative placements to the runtime map.
- Re-run tilemap snapshot review and QA note update.

Evidence target:
- Runtime map remains `fishery_overworld_tilemap_v25+` lineage.
- New snapshot under `reports/visual_snapshots_generated_pass_*`.
- New QA note under `reports/tilemap_*`.

### P1. First-Person Fishing Phase Readability Review

Goal:
- Confirm that rod/line/bobber/fish visibility works in actual gameplay context, not only in fixed snapshots.

Do:
- Review AIMING / WAITING / HOOK / FIGHT / LANDING visibility.
- Check whether fish scale/opacity and danger/strike cue frequency feel fair.
- If needed, tune HUD density before adding more art.

Evidence target:
- Updated phase snapshot pass and/or visible play notes.
- No regression in `--fishing-phase-snapshot-smoke` and related smokes.

### P2. Reward Handoff Visible Review

Goal:
- Verify that `Tab / V / G` is immediately understandable after a catch.

Do:
- Review the reward badge during visible/manual play.
- If it is readable, close this as a play-review issue.
- If not, adjust placement/copy/density before more tuning.

Evidence target:
- Visible/manual review note linked to the reward flow.

## Verification Commands

Use non-completion verification during normal work:

```powershell
python tools\run_verification.py --strict-assets --assert-targets
```

Use strict completion only when goal/handoff docs are intentionally updated to close a phase:

```powershell
python tools\run_verification.py --strict-completion
```

## Reference Docs

- `README.md`
- `NEXT_SESSION_HANDOFF.md`
- `CHANGELOG.md`
- `docs/HERMES_ASSET_PIPELINE_HANDOFF.md`
- `docs/MASTER_PRODUCTION_DELIVERABLE_PLAN.md`
- `docs/ALL_OUTPUTS_PRODUCTION_EXECUTION_PLAN.md`
- `docs/ALL_DELIVERABLES_ROADMAP.md`
