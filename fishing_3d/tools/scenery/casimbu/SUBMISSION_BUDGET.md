# Casimbu submission budget candidate

Exact base 0ead85e0270169c050fbebdae96cc0440a445b34. Map-only optimisation: no shared code, LFS, new art or existing placement/cast/collision/RNG changes. User target 20M rendered triangles and ≤25ms on 1080p RTX; those remain hardware validation gates.

## Measured Godot 4.6.1 headless submission proxy

Actual generated geometry, original MultiMesh poses, conservative AABB/frustum/visibility range, 70° vertical FOV. 72m single-radius shadow bounds estimated separately for eye and reflection; not actual cascades, occlusion or GPU timings. Main draw candidates rise in some views, mirror candidates fall. Layer-eligible mirror shadow is reported in the separate JSON as diagnostic only; the conservative total does not assume a shadow-layer cull.

| View | Before total M | After total M | Change | After main / mirror / shadow eye / shadow mirror M | Main draw nodes before→after | Mirror draw nodes before→after |
|---|---:|---:|---:|---|---|---|
| camp_across | 26.896 | 19.618 | -27.1% | 6.931 / 4.168 / 4.342 / 4.177 | 1517→1650 | 1360→1242 |
| canoe_edge | 26.990 | 19.661 | -27.2% | 6.769 / 4.410 / 4.300 / 4.182 | 1446→1559 | 1366→1232 |
| downstream_islands | 26.600 | 19.933 | -25.1% | 6.551 / 4.470 / 4.515 / 4.398 | 1323→1489 | 1183→1097 |
| east_gallery | 29.777 | 20.630 | -30.7% | 7.281 / 4.381 / 4.610 / 4.358 | 1052→1100 | 981→811 |
| left | 29.239 | 20.188 | -31.0% | 7.444 / 4.560 / 4.235 / 3.949 | 1456→1619 | 1308→1182 |
| pedral | 26.532 | 17.738 | -33.1% | 6.051 / 3.910 / 3.997 / 3.779 | 1139→1221 | 996→878 |
| pool_near | 23.548 | 15.842 | -32.7% | 3.040 / 4.727 / 4.159 / 3.915 | 544→639 | 1420→1291 |
| right | 24.974 | 17.525 | -29.8% | 5.658 / 3.683 / 4.235 / 3.949 | 1302→1402 | 1203→1086 |
| sight_cast | 26.677 | 18.604 | -30.3% | 6.332 / 4.162 / 4.146 / 3.964 | 1344→1470 | 1374→1226 |
| spawn | 27.107 | 18.452 | -31.9% | 6.122 / 4.146 / 4.235 / 3.949 | 1443→1534 | 1348→1217 |
| upstream_riffle | 26.367 | 18.595 | -29.5% | 6.010 / 4.500 / 4.198 / 3.888 | 1264→1346 | 1238→1135 |

CPU proxy 9/11 below 20M; east_gallery 20.630M and left 20.188M exceed by a small amount. This is not the actual RTX triangle target. Generated geometry nodes 12,006→15,911, so draw/CPU cost needs independent RTX test. Headless construction 33.108s baseline vs 28.597s combined is an observed cloud run, not a controlled benchmark.

## Implementation

- Tree: original near wood/leaf/frond arrays and all sockets verified equal (51/51); far wood simplified (regular levels 3360/2520/528/468 → 3360/1368/448/264; tall 2640/1980/456/396 → 2640/1116/376/240). Dense near leaf batches 12m split, tighter static root-to-AABB radius plus guard. Shared single-surface mesh with same node material override (80/80); no dynamic per-frame buffer updates. Original near shadow preserved, distant shadow proxy and far wood shadow off. Exact geometry range trial 719340/719340, wood 32/32.
- Floor: all 3356 fern, 2938 shrub and 2228 herb transforms, variants, original near/mid scanned meshes and materials retained. Shoreline mirror 463/357/284; conservative footprint; near shrub contact shadows retained, far shade capped 34m. Rejected 11 far simplification candidates (extent/projected area) rather than thin vegetation. Actual FloorBudgetTrial 31587/31587.
- Grass: original near/mid geometry and placement, original wind and main transition; 382/706 shoreline poses mirror using mid only; map surface y=0 reflection camera below surface. Actual GrassTrial 346877/346877, same original source count/placed/skips.
- Bed: same 546 original rock transforms, materials, geometry and shadows; 315 provably fully submerged (actual transformed top ≤−0.06m) main-only; exposed/marginal 231 still mirrored. 120 spatial tiles, global reflection eligible 594048→251328 triangles, actual BedBudgetTrial 3170/3170. No rapid/terrain modification.

## Hardware hold

Use identical 11 fixed 1080p RTX gameplay-camera positions to compare actual rendered triangles, median, p95, VRAM, visual near plants/tree silhouette and reflections/shadow. Reject if conspicuous shape or lighting regressions. No merge/deploy; local ownership of bake/keys/desktop CI.
