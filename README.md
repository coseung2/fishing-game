# Fishing Game

Production target for a Godot fishing aquarium game.

## Current Root

- Active project root: `C:\Users\심보승\Desktop\Projects\fishing game`
- Godot project: `godot_fishing_aquarium`
- GitHub backup: https://github.com/coseung2/fishing-game
- Old Obsidian Vault copy: `C:\Users\심보승\Desktop\Obsidian Vault\fishing game` should be treated as obsolete/archive unless explicitly re-verified.

## Read First

1. `README.md` - current root, source of truth, and document map.
2. `docs/HERMES_ASSET_PIPELINE_HANDOFF.md` - asset pipeline handoff for Hermes and future agents.
3. `docs/PROP_PLACEMENT_WORKFLOW.md` - prop placement coordinate contract, builder tool, and Godot debug cursor.
4. `NEXT_SESSION_HANDOFF.md` - compact session-start state.
5. `TODO.md` - next executable actions.

## Source Of Truth

- `godot_fishing_aquarium/` is the playable game project.
- Current overworld runtime map: `godot_fishing_aquarium/assets/maps/fishery_overworld_tilemap_v31.json`.
- Prop placement is bottom-center anchored. Use `tools/prop_placement.py` or the in-game `Ctrl+P` placement cursor; do not hand-type guessed pixel coordinates.
- `art_sources/PRODUCTION_ASSET_PLAN.json` is the production asset manifest.
- `docs/HERMES_ASSET_PIPELINE_HANDOFF.md` describes image generation, postprocessing, RunPod/LTX, and modular fish/breeding asset flow.
- `docs/PROP_PLACEMENT_WORKFLOW.md` describes tile-to-pixel prop placement, prop collision footprints, and placement verification.
- Generated or local-only work folders such as `reports/`, `outputs/`, `runpod_jobs/`, and `art_sources/generated/` are intentionally ignored by git.

## Current Bottleneck

Production work should focus on gameplay polish, fishing UX clarity, modular fish/breeding assets, and verification discipline.

Use this command for non-completion verification:

```powershell
python tools\run_verification.py --strict-assets --assert-targets
```

Use strict completion only when handoff and goal documents are intentionally updated:

```powershell
python tools\run_verification.py --strict-completion
```

## Document Roles

- `CHANGELOG.md` records factual project history.
- `TODO.md` should contain only current next actions.
- `NEXT_SESSION_HANDOFF.md` is the compressed startup brief for the next session.
- Asset production details belong in `docs/HERMES_ASSET_PIPELINE_HANDOFF.md` or the asset manifest, not duplicated across every handoff note.
