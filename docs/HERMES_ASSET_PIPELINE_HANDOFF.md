# Hermes Asset Pipeline Handoff

This is the short entry point for the fishing game asset pipeline. It does not replace the detailed docs; it tells the next agent where the source of truth is and which commands are safe to run.

## Source Of Truth

- Master asset plan: `art_sources/PRODUCTION_ASSET_PLAN.json`
- Static/animation pipeline details: `docs/ASSET_PIPELINE.md`
- Godot manifest/integration details: `docs/GODOT_ASSET_INTEGRATION.md`
- Production deliverable context: `docs/MASTER_PRODUCTION_DELIVERABLE_PLAN.md`
- Runtime sprite manifest: `godot_fishing_aquarium/assets/sprites/ASSET_MANIFEST.json`
- Production static manifest: `godot_fishing_aquarium/assets/PRODUCTION_ASSET_MANIFEST.json`

If these disagree, update the plan/manifest first, then regenerate or integrate assets.

## Pipeline Map

```text
Static asset
image_gen source PNG + prompt
-> local postprocess/chroma/tileset or atlas slicing
-> godot_fishing_aquarium/assets/...
-> metadata JSON + manifest entry
-> audit + visual/smoke verification

Animated asset
RunPod/LTX raw PNG frames
-> receive/import raw outputs
-> process_ltx_frames or process_spritesheet
-> Godot sprite sheet + metadata JSON
-> ASSET_MANIFEST entry
-> sprite quality + Godot smoke verification

Modular breeding asset
body-group base/masks/pattern/tail/fin/shine layers
-> modular_profile.json gene metadata
-> Godot ModularFishRenderer preview/runtime path
-> save-compatible FishIndividual gene references
```

## Do Not

- Do not use MP4 previews as sprite production inputs. Use raw PNG frames.
- Do not import `runpod_upload_pack.zip` or upload bundles as generated output.
- Do not treat `outputs/`, `runpod_jobs/`, or `reports/` as source-controlled production assets.
- Do not hand-draw procedural replacement sprites as final production assets. They are fallback only.
- Do not add a new asset key only in code. Register it in the relevant manifest and metadata.

## Static ImageGen Route

Use this for backgrounds, UI parts, tilesets, prop atlases, icons, fish thumbnails, modular layers, and static VFX sheets.

Expected outputs:

- `art_sources/generated/<category>/<asset>.png`
- `art_sources/generated/prompts/<asset>.prompt.txt`
- `godot_fishing_aquarium/assets/.../<asset>.png`
- `<asset>.json` metadata when the runtime needs slicing/context
- manifest entry in `PRODUCTION_ASSET_MANIFEST.json` or `ASSET_MANIFEST.json`

Verify:

```powershell
python tools\audit_godot_assets.py
python tools\inspect_sprite_quality.py --strict
python tools\run_verification.py --strict-assets --assert-targets
```

## RunPod/LTX Route

Use this for fish swim/turn, bobber bite, character action sheets, aquarium prop idle, and any motion where frame quality matters.

Prepare/upload bundle:

```powershell
python tools\export_runpod_job_bundle.py --zip
python tools\export_runpod_custom_nodes_bundle.py
python tools\export_runpod_upload_pack.py
python tools\validate_runpod_upload_pack.py
python tools\build_runpod_operator_checklist.py
```

On RunPod, execute the required `*_v03_runpod_safe.json` workflows and download the raw PNG output folder or zip.

Receive downloaded raw output:

```powershell
python tools\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict
```

If unsure where the download is:

```powershell
python tools\discover_runpod_outputs.py
```

Then verify:

```powershell
python tools\inspect_sprite_quality.py --strict
python tools\run_verification.py --strict-assets --assert-targets
```

## Modular Fish / Breeding Route

The production target is not hundreds of complete offspring PNGs. Use recombinable layers.

Required body-group structure:

```text
godot_fishing_aquarium/assets/sprites/fish/modular/<body_group>/
  base_swim_v01.png
  mask_body_v01.png
  mask_belly_v01.png
  mask_fins_v01.png
  mask_tail_v01.png
  patterns_*.png
  tail_*.png
  fin_*.png
  shine_*.png
  modular_profile.json
```

Rules:

- Keep canvas sizes stable per body group, usually `96x64` or `128x96`.
- Keep anchor points consistent: head, body center, tail joint, fins, belly line.
- Every gene value saved by `FishIndividual` must resolve to a layer asset or shader palette value.
- Offspring preview and aquarium display must use the same renderer path.

Useful command:

```powershell
python tools\build_modular_fish_assets.py
```

## Godot Integration Checklist

For each asset:

- PNG exists in `godot_fishing_aquarium/assets/...`
- Metadata JSON exists if the asset is sliced or animated
- Manifest key is registered
- `AssetDB.gd` can load the metadata
- `Main.gd` or renderer code uses the manifest key in the correct screen/context
- Missing asset fallback does not crash

Focused checks:

```powershell
python tools\verify_godot_asset_integration.py --strict
python tools\audit_godot_assets.py --fail-on-placeholder
python tools\inspect_sprite_quality.py --strict
```

Full non-completion verification:

```powershell
python tools\run_verification.py --strict-assets --assert-targets
```

Use `--strict-completion` only when goal/handoff reports are intentionally ready to close.

## Current Git Policy

This repo is connected to:

```text
https://github.com/coseung2/fishing-game.git
```

Tracked:

- Godot project source
- final runtime PNG assets via Git LFS
- docs, tools, tests, manifests, workflows

Ignored:

- `reports/`
- `outputs/`
- `runpod_jobs/`
- `art_sources/generated/`
- Godot/Python caches

Commit after meaningful pipeline changes:

```powershell
git status
git add .
git commit -m "Describe asset pipeline change"
git push
```

## Quick Recovery

If a generated asset appears wrong:

1. Check the metadata JSON path and cell size.
2. Check manifest key in `ASSET_MANIFEST.json` or `PRODUCTION_ASSET_MANIFEST.json`.
3. Run `python tools\inspect_sprite_quality.py --strict`.
4. Open the contact sheet from `reports/sprite_contact_sheet.png`.
5. If RunPod output is bad, regenerate raw PNG frames; do not patch from MP4.
6. If image_gen static output is bad, regenerate source and rerun the postprocess script.

## Recommended First Read For Hermes

1. Read this file.
2. Read `art_sources/PRODUCTION_ASSET_PLAN.json` only for the asset group being touched.
3. Read the relevant section of `docs/ASSET_PIPELINE.md`.
4. Make the smallest asset/manifest/code change.
5. Run focused checks, then full non-completion verification.
