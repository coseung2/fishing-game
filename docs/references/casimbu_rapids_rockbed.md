# Casimbu riffle continuous low rock bed

Exact base: `c2a7eadbf9ab6e11194bf5f59a2b2fb1eadb6d96`. Scoped scanned-only rapids visual from z −36 to −17, raised low shelves mainly z −36 to −20, fading into the existing pool. The original pedral, 230 source-rock samples, construction RNG order, underlying terrain, colliders, cast/walk, shelf and turtle support remain authoritative. Local explicitly approved only visual rock move/scale/omission after the original rock surfaces proved to form a dry cross-river barrier.

## Actual geometry

Use the existing WornStone.lie/seated/of/river material and model shapes, with the exact source index retaining its six-way variant. A fixed offline plan, derived from rasterizing the actual transformed WornStone triangles, has four separated chute bands aligned at the original upstream chutes (local −9.5/−2/4.5/10.5 relative to river center at FALL_Z; world starts −14.579/−6.503/1.294/5.471). The plan validates all 230 source origins and the grid before drawing anything. If actual terrain or retained/moved triangles close a required corridor, fall back to the original formation.

Original projected wet flood fill reached only row13/58 in the old c432 diagnostic: no end-to-end route before additions. The c2a7 wider/actual-depth plan is locally irreducible under single visual instance add-back. Rather than omit all 72 affected visual pieces, retain 158 exact source transforms, move 59 of the affected (36 also scaled), omit only 13; 217/230 original visual meshes retained. Max shift 2.846m. Seven affected originals straddled the approved source z bounds; none of the moved pieces expanded beyond its original extent or approved interval, and no new above-foot samples were found. The added bed is one closed indexed low mass with warped geological strata, uneven flat broken lips, no direct bank-to-bank exposed connection, original water depth/cast/collision retained. Each lane is carved below original ground instead of replacing the depth field.

Designed minimum clear groove core is 5 grid samples (actual span 1.114 m); local radius varies, giving approximately 1.114–1.72m nominal clear core, wider transition faces and preserved existing pools. A measured contiguous open-water span is not the same as the width of the carved groove; do not artificially fill the pre-existing deeper or wider pools. WornStone.river uses existing world-space triplanar albedo/normal/ARM and wetness; no asset or shared material changes. Foam uses only the original RiffleFoam shader at actual local drop/rock-lee events, width approximately 0.41–0.65m, and original broad patch UV/normal/model fragments outside the approved reach are preserved.

## Pinned actual Godot 4.6.1 tests

The original c2a7 and candidate full scanned maps were constructed in the same diagnostic forced-tier mode (temporary Fidelity.photoreal override restored afterward; no shared product edit). The original project key was already stale at c2a7, so these source runs recomputed the unchanged terrain. The tracked ground bake is untouched; a reviewer can rebake/update the shared key independently. No claimed Windows entry or RTX time.

Both exact source snapshots match: 139 collider shape/transform digests, 12,321 actual height/drawn-height/cast samples, construction RNG −7759329902428928261, turtle support, snags, spawn, radius78 and wade .04. Full baseline map+snapshot 37.317s, new map+geometry/actual fine raster/physical checks 39.284s (not a controlled entry-time or GPU comparison). Full candidate test 47,953/47,953, exit0, no script errors/warnings.

Actual render mesh 15,318 vertices; 30,632 nondegenerate triangles; 45,948 closed two-face edges; positive volume 260.257m³. Actual visible crest 0.48052m (entire top including hidden vertices ≤0.5m). 1,874 visible coarse vertices and 29,008 finer exposed samples, zero unsafe above-foot samples. Fine actual transformed triangle and surface raster 441×273; 4/4 wet end-to-end flood routes and no dry cross-river component. Wet contiguous pool widths and original rendered water sample depths:

| Lane | Wet width min–max (m) | Water depth min–max (m) |
|---|---:|---:|
| West | 1.323–3.481 | .168–.244 |
| Center-west | 1.323–8.076 | .368–1.167 |
| Center-east | 2.506–8.354 | .190–.981 |
| East | 1.880–8.354 | .150–.888 |

The wider/deeper actual surroundings are retained rather than changing original bathymetry. Thirty actual drop/lee foam ribbons with 720 rendered mesh vertices; zero vertices on dry samples. Existing 11 fixed cameras and walk/cast code unchanged, with pedral/upstream_riffle first for real RTX review. Visual continuity and performance remain HOLD until Local captures these actual camera views; CPU/geometry checks are not visual approval.
