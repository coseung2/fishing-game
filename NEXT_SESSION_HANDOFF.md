# Next Session Handoff

Generated: 2026-06-02

## Role Of This File

This file is the compressed startup brief for the next session.
- Keep it short.
- Keep only current truth, current bottlenecks, and read order.
- Move factual pass-by-pass history to `CHANGELOG.md`.
- Move executable work items to `TODO.md`.

## Project Path

Use this folder as the real project root:

`C:\Users\심보승\Desktop\Projects\fishing game`

Treat this old path as obsolete/archive unless explicitly re-verified:

`C:\Users\심보승\Desktop\Obsidian Vault\fishing game`

## Read Order

1. `README.md`
2. `docs/HERMES_ASSET_PIPELINE_HANDOFF.md`
3. `docs/MASTER_PRODUCTION_DELIVERABLE_PLAN.md`
4. `docs/ALL_OUTPUTS_PRODUCTION_EXECUTION_PLAN.md`
5. `docs/ALL_DELIVERABLES_ROADMAP.md`
6. `TODO.md`

## Current Truth

- This project is a playable systems prototype plus a strong production asset pipeline, not a visually finished game.
- Source-of-truth deliverable planning is based on A01~A13 in `docs/ALL_OUTPUTS_PRODUCTION_EXECUTION_PLAN.md` and D1~D11 in `docs/ALL_DELIVERABLES_ROADMAP.md`.
- Success is not "first asset generated". Success is `asset plan -> generation/postprocess -> Godot integration -> snapshot -> gameplay smoke -> play review`.

## Current Runtime Snapshot

- Godot project: `godot_fishing_aquarium/`
- Current overworld runtime map: `godot_fishing_aquarium/assets/maps/fishery_overworld_tilemap_v25.json`
- Current latest accepted map snapshot: `reports/visual_snapshots_generated_pass_81/02_map.png`
- Current latest map QA note: `reports/tilemap_layer_specific_shore_tiles_v25.md`

## Current Bottlenecks

1. **A02 world map**
   - The renderer now supports layer-specific tilesets.
   - The next real step is not more freeform overlay reuse.
   - Generate a true 32px terrain transition sheet for shore/path/water edges and corners.

2. **A03/A04/A05 first-person fishing readability**
   - Re-check phase-specific rod/line/bobber/fish visibility.
   - Validate that cues remain readable during actual play, not only snapshots.

3. **Reward handoff visible review**
   - `Tab / V / G` reward actions are mechanically wired.
   - The remaining question is whether they are immediately legible in visible/manual play.

## Current Policy Reminders

- Do not treat verification PASS as visual quality PASS.
- Do not use MP4 previews as sprite production inputs; use raw PNG frames.
- Do not use `char_player_cast` as the map player sprite; it is for casting context only.
- Keep production changes grounded in the correct gameplay context.

## Where History Lives

- Pass-by-pass implementation history: `CHANGELOG.md`
- Current executable next steps: `TODO.md`
- Asset pipeline operating details: `docs/HERMES_ASSET_PIPELINE_HANDOFF.md`
