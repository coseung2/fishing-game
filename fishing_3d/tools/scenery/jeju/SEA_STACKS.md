# Jeju offshore basalt bundles

Scope: the four YEO and two STACKS meshes only. Existing coastal columns,
terrain/height, movement/cast policy, seeds, material and surf are not owned by
this helper. No new external asset or LFS payload.

`JejuSeaStacks.yeo(r,index)` and `stack(s,index)` produce ArrayMesh arrays
for the existing Columns.put call. The mesh key must be a new versioned key
so previous cached pyramid meshes cannot be reused.

The geometry is a cluster of separate 5–6 sided solid basalt columns, with
lobed irregular footprints, stepped and inclined fracture tops, lateral
axis displacement, lower eroded notches/heel rings, closed bottom/top
caps, and nonplanar side normals. Small fallen fragments are placed only
on measured ray-supporting lower shoulders; the support samples reject
steep/unsupported bases. The explicit y=0 ring radius is measured
independently of the oblique upper geometry, preserving 3.7m YEO and
1.2× STACKS radius. Nominal skyline maxima are 2.7/2.4/2.1/1.8/19/12m.
Actual pine root seats replay the original private RNG seed 6411 and
preserve all 22 root XZ and y=.9H. Existing deterministic pine orientation
and scale draws are consumed identically. No global RNG changes or collision
bodies are introduced. Existing underwater base elevation -3/-4m is retained;
visual lakebed continuity and mirroring still need actual RTX inspection.

Godot 4.6.1 isolated trial:
`godot --headless --path fishing_3d --script tools/scenery/jeju/SeaStacksTrial.gd`
verifies all 6 accepted ArrayMesh surfaces, no degenerate triangles,
opposite edge incidence two, outward CW positive volume, exact y=0
edge intersections, nominal summit height, cast envelope, and all
22 pine socket ray intersections.

| cluster | shells | triangles | actual water radius (m) | max above-water radius (m) | seated fragments |
|---|---:|---:|---:|---:|---:|
| YEO0 | 113 | 8534 | 3.7000003 | 3.7000 | 6 |
| YEO1 | 113 | 8450 | 3.7000000 | 3.7000 | 6 |
| YEO2 | 108 | 8376 | 3.6999998 | 3.7672 | 1 |
| YEO3 | 112 | 8482 | 3.6999998 | 3.7136 | 6 |
| STACK0 | 136 | 10240 | 7.1999998 | 7.2744 | 9 |
| STACK1 | 81 | 6100 | 5.5199995 | 5.6377 | 6 |
| Total | 663 | 50182 | | | 34 |

All trial checks passed; maximum pine support error 2.29 µm, YEO
above-water max radius 3.7672m below existing 4.6m blocked-cast radius.
Minimum signed closed-shell volume 0.00172m³. Triangle count is source
geometry only, not raster/P95/VRAM; six mesh submissions, about 100,364
triangles for main+mirror before culling. Shadows and actual RTX must be
measured separately. No change to foam, Basalt.gdshader, WaterReal.gdshader
or shared Columns. Actual play camera and full-map integration tests remain
the independent release gate.
