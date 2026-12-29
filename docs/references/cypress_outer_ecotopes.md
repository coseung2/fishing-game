# Cypress outer habitats: sparse infill, not more walking space

Baseline: `356d33645ff16fe13c9f194cbb4089677daf1c88`. Requires the common Ecotope API from `589140bc`. Only the Cypress wet-cover and forest-floor passes append instances. No asset downloads, new meshes, collision objects, shared-file changes or replacement of the original terrain bake. The old map still stops walking at 71 m; only existing terrain 73–97 m from map origin is dressed.

## Where the 40 pieces go

The water-wood uses the 110 existing flooded cypresses as parents instead of adding duplicate trunks that would change casts. Their quiet water carries small groups of 3D lily leaves. Sedge follows the actual wet lip. Ferns take scattered gaps under the real stand and herbs occupy two open hummocks. The static compiler uses `Ecotope.accepts` on signed shore distance, terrain height/slope, local tree proximity and a smooth 9 m cluster field. The original terrain, tree and fishing RNG streams are not used. The private seed is 49136087 with a separate deterministic offset per habitat.

| Habitat | Existing corresponding poses, whole pass | Added | Nearest existing/new standing-cover centre in the pass (m) |
| --- | ---: | ---: | ---: |
| Flooded cypress / lily | 368 | 10 | 2.17 |
| Wet lip / sedge | 155 | 16 | 2.00 |
| Shaded floor / fern | 6,215 | 12 | 1.55 |
| Open hummock / herb | 1,635 | 2 | 1.88 |

The 73–97 m ring already contained 147 aquatic/emergent and 6,112 understory transforms before infill (counts from the two source placement passes, **not** individual blades or every piece of scenery). The compile ran against those exact legacy poses and the dry/wet tree bases, including planted pines. All original transforms keep their order. The four shortlists are pinned as (x, z, yaw, scale) text; elevation comes from the drawn ground at load, lilies from the original water level. The trial recomputes them against the game's actual map. A failing row after a future geography change means to regenerate and inspect the layout, not relax the test.

## Verified on Godot 4.8.0 Linux headless (no raster)

- `godot --headless --audio-driver Dummy --path fishing_3d -s res://tests/CypressOuterEcotopeTrial.gd -- --cpu-profile`: **260/260**. Builds the real scan-tier map and checks compiled versus shipped rows, old-array prefixes, parent/gap eligibility, ground and channel clearance, the base bake and map RNG.
- `godot --headless --audio-driver Dummy --path fishing_3d -s res://tests/CypressThreeRodsTrial.gd`: **267/267**. Actual Lake.travel, casts, edge/sunken/deep rod positions and bite tables. Normal headless play uses the plain tier. The trial reported pre-existing exit leak warnings; no script errors.
- A/B scan-tier CPU scene build: 71 m walking radius, 110 wet trunks (hash 3836360898), original tree poses (3750795671), final construction RNG (7014235832027313255) and `ground_0` bake unchanged. All 9,409 sampled (height, shore, blocked, spot) rows hashed identically (2804051793); 331 collision-shape nodes, same name/local-position/type signature (717234032).
- Ordinary cold-map placement uses neither a tree census nor candidate generation. Appending the 40 transforms in both replay passes: 201 samples, median 0.117 ms, p95 0.139 ms on this cloud host; excludes mesh upload and the rest of map loading. A/B whole-scene tiled MultiMesh nodes 11,706→11,730; LOD instance references 57,365→57,471. These are **not** draw calls, visible instances or GPU time.

## Local RTX gate (not yet run)

Four fixed 1080p Forward+ eyes are in `res://tools/scenery/cypress/outer_ecotope_views.json`. A headless 1 m physics flood from the real spawn, using the existing look harness footing rules and a 70 m safety boundary, found 5,327 connected cells. Each eye has a clear physics ray to an actual added plant; this does not establish the visibility of non-colliding foliage. In water-wood, wet lip, shaded floor and hummock order the target distances are 16.16, 7.13, 3.71, 4.36 m. Use the same file for both versions by copying it outside either branch; run the existing hidden look harness with `at:<absolute-json-path>` and `day:clear`. Also capture a normal walk to those positions and the pier cast.

Compare A versus B with identical renderer settings/sky/time. Reject a blocked fishing sightline, floating/sunken vegetation or a new repeated strip. Take PresentMon samples on the same walking path/camera plus VRAM; reject a p95 regression over +1.5 ms. No GPU timings, visual approval or Windows packaging are claimed by this candidate.
