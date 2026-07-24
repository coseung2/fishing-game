# Tilemap Art Direction

This document is the production gate for overworld tile art. A tile source is not allowed into the runtime map just because it exists or looks acceptable in isolation.

## Current Decision

- Runtime tile size stays `32x32` until a separate migration plan proves that `16x16` improves the game enough to pay for coordinate, collision, camera, and prop-placement churn.
- The production `v31` map data is preserved while tile art is replaced or extended.
- AI-generated tile art is treated as draft material only. Final tiles must pass the test map and vision review.
- A single coherent source style wins over a larger mixed set.
- Procedural image generation scripts are not an acceptable production path for map-type tilesets. Do not create Pillow/vector/noise-based tile atlases and then promote them as assets.

## Pipeline Veto

The following approaches are explicitly rejected for production tilemap work:

- generating tile pixels with Pillow, SVG, canvas, or code-driven noise patterns
- making one generic atlas and palette-swapping it for lake, river, coast, marsh, or mountain maps
- adding tests that only prove generated placeholder files exist
- treating a contact sheet as proof that tiles work in a real `TileMapLayer`
- replacing art direction with a script that manufactures "good enough" terrain stamps

Allowed automation is limited to non-creative asset handling:

- slicing an approved source sheet into grid-aligned tiles
- writing or validating metadata from an approved tile index
- checking tile dimensions, alpha, freshness, and Godot import paths
- cleaning crop seams or guide marks from image-authored source material
- rendering Godot snapshots for review

When in doubt, the source of the visual pixels must be an authored raster source sheet, approved external art, or a reviewed AI draft that is manually selected and normalized. The script may package the art; it must not invent the art.

## Style Target

- Top-down fishing village map with quiet pixel-art readability.
- Camera readability matters more than close-up texture detail.
- Water, walkable land, raised banks, paths, and props must be distinguishable at normal gameplay zoom.
- Edges and corners must connect cleanly before decorative detail is added.

## Hard Rules

- One tile size per tileset.
- One palette family per tileset.
- One shadow direction per tileset.
- No painterly gradients that ignore the 32px grid.
- No photographic texture fragments.
- No mixed-resolution pixels.
- No isolated high-detail tile surrounded by low-detail neighbors.
- No shore, cliff, or path transition that only works in one hand-picked arrangement.

## Required Tile Groups

Minimum terrain set for a candidate replacement:

| Group | Required Tiles |
|---|---|
| Water | deep base, shallow base, still variation, ripple overlay |
| Land | grass base, dirt base, sparse detail, dense detail |
| Shore | water-to-land north/south/east/west, inner corners, outer corners |
| Raised bank | top/bottom/left/right edges, bottom corners, inner corner, wet shadow |
| Path | straight, turn, T-junction, crossing, grass/path edge |
| Detail | reeds, stones, cracked bank, grass overhang, foam line |

The first approval pass may omit some path variants, but it cannot omit shore and raised-bank transitions.

## Failure Patterns

Reject the tileset if any of these appear in the test map:

- Checkerboard water or land variation.
- Square stamps visible at shore or cliff corners.
- Water edge reads as pasted foam rather than terrain contact.
- Raised bank corners stair-step without intentional pixel logic.
- Paths look like separate stickers instead of ground material.
- Adjacent tiles differ in lighting, scale, outline thickness, or saturation.
- Important gameplay zones become harder to read than they were before.

## Vision Review Rubric

Each candidate gets a 1-5 score per category:

| Category | Pass Threshold | What To Judge |
|---|---:|---|
| Cohesion | 4 | Same palette, scale, outline, and lighting across all tiles |
| Transition quality | 4 | Straight edges and corners join without square artifacts |
| Gameplay readability | 4 | Water, land, bank, and path are obvious at gameplay zoom |
| Repetition control | 3 | No obvious checkerboard or repeated loud motif |
| Pixel discipline | 4 | Pixels read as intentional tile art, not resampled texture |

A tileset cannot enter `v31` unless every category meets the threshold.

## Test Map Contract

The isolated test map must include:

- straight shore in all four directions
- inner and outer shore corners
- a one-tile river run
- a small pond
- a large lake edge
- raised-bank rectangle with corners
- dirt island and path crossing
- detail overlays on waterline and land

The test map lives outside production runtime:

- Map: `godot_fishing_aquarium/assets/maps/tile_quality_testmap_v01.json`
- Builder: `tools/build_tile_quality_testmap.py`
- Snapshot command: see `docs/TILESET_VISION_VERIFICATION.md`

Only after the test map passes vision review should the same tiles be tested against production map snapshots.
