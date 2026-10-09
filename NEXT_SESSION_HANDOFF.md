# Next Session Handoff

## Current authoritative update — 2026-10-03 KST

The full game goal is ACTIVE, not complete. Current root is `C:\Users\coseung2\Desktop\Projects\fishing game`. Old Korean profile paths below and in legacy tools are stale. No commits/pushes. Initial worktree was clean.

Implemented this pass:
- Restored startup: literal truncated Main source, invalid constant expression, invalid string-based renderer class checks. New-game now initializes the real region, collision/free-fishing detector and the catalog land spawn. See `docs/incidents/`.
- Textured rod bend and cast windup/throw; synchronized charge gauge; velocity-Verlet lure landing independent of frame rate; reset mouse gestures after results.
- Original nautical raster panels across menu/HUD/aquarium, new original looping music/water audio, cast/bite/reel/catch/failure sound cues. F10 mute, F11 fullscreen. Source launch: `Play.cmd`. Normal navigation hides asset debugging.
- Aquarium click controls for exhibit, sell, expand (4 slots, max 24), breed. Fish/capacity persist. See `docs/ASSET_CREDITS_20261003.md`.

Current evidence:
- Full Python suite 351 passed (`Python312 -m pytest --disable-plugin-autoload tests -q`). The global xonsh pytest plugin otherwise crashes without a Windows console. Use `C:\Users\coseung2\AppData\Local\Programs\Python\Python312\python.exe`; `py` points to an obsolete profile.
- RENDERED `tools/client_acceptance.gd` passed after map initialization: region ready, walkable spawn, two mouse/key catches without forcing fight state, one missed-hook failure, click exhibition/expansion, price debit, save/reload, mute. Telemetry uses `engine_input_acceptance`, never human playtest. Headless GUI click checks fail; run this GUI acceptance rendered.
- Captures: `reports/final_acceptance_20261003/`; menu/aquarium at 720p: `reports/polish_720_20261003/`.
- Lure check passed at 30/60/144fps: landing x=678.75/678.96/679.01, target 680. Run `godot-console --headless --path godot_fishing_aquarium --script res://tools/lure_physics_check.gd`.
- Main-menu, input-loop, screen-asset-context, UI-text-fit, phase and vertical-slice smokes passed markers. Some legacy immediate-quit checks still emit ObjectDB/resource teardown warnings; lifecycle cleanup is unresolved.

NEXT BOTTLENECK: world map, not more status reports.
- Runtime `fishery_overworld_tilemap_v29.json`, 256×144, spawn (28,65).
- Legacy tile IDs had been paired with an incompatible v08 image sheet, rendering water as road stripes. Rebound terrain to matching v07 raster art and shoreline layer to `map_shore_transition_tiles_v02.png`, preserving geometry/collision/props.
- Latest `reports/repaired_map_20261003/02_map.png` is NOT visually accepted: nearest-neighbor enlargement also repeats path/shore edges and pier shadows across wide strips. Normalize terrain interiors/boundaries by adjacency or author a properly scaled map. Do not merely swap another atlas or claim snapshot-marker PASS means visual quality.
- Full remaining scope includes exploration/shore fishing across regions, management depth and individual fish choices, player-facing collection/reward/gear UX, long-session economy/play feel, clean lifecycle and a tested Windows distributable. Do not redefine success around this pass.
- Godot import generated .uid/.import sidecars and normalized existing imports. These were produced this pass, not pre-existing dirty user work.

Rendered acceptance command (create the report parent first; always isolate saves):
```
rtk proxy godot-console --path godot_fishing_aquarium --script res://tools/client_acceptance.gd -- --client-acceptance --snapshot-dir=../reports/acceptance_next --save-path=../reports/test-save.json --telemetry-path=../reports/test-input.jsonl
```

## Historical handoff (superseded where it conflicts with the update above)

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
