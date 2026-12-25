# Caddo water oak: placed-soil roots (private candidate)
**Pin:** `coseung2/fishing-game`, `scenery/cypress-2@e661477d86af2d7b22bcf16be06f7681623d0136`. Source `fishing_3d/assets/photoreal/cypress/trees/water_oak.glb`, LFS SHA-256 `85e2995c8d840b6813a6b9a527751953bb3424126ef4dff3a3c4b7a7f6115dce` (4,491,556 bytes). No public push. The original asset, height field, poses, collision, lights, material/leaf/Spanish-moss scripts, casts and game RNG are not changed by this asset package.

### Geometry
Shared parent topology is cut on an existing lower edge loop. Carve individual 3D sockets, loft elliptical ribs with an asymmetric horizontal turn into tapered, buried toes, then close and weld the surface. No extra decal, billboard, planar buttress, rigid disk, stump, loose tubes or overlapping collar. L0/L1's detailed contour, upper untouched parent and its smooth normals are preserved; root bark wraps the tube perimeter on U, tiles over 1.9 m on V, with the UV seam underneath and angle-weighted shared normals. The buried L3 end is hard-shaded across its last sharp bend. Angle, width, curl, toe length, shoulder and crest change by seed, not just by rotating the same mesh. New vertices are within [-.20,+1.467] m; shells weld to source loops at/below +1.53 m. Every already-authored wood face reaching +2m and all original boughs, canopy and moss remain, with the exact original node transforms, extents, materials and upper-normal arrays. Existing oak scan textures are used; no new textures.

| sibling | lateral count | L0/L1 sides | local toe radii, m | valid uniform horizontal placement scale (conservative) | L2/L3 tris | shade tris |
|---|---:|---:|---|---|---|---:|
| water_oak_root0 | 5 | 80/50 | 1.065262345–1.088086094 | .93875–1.47046 | 8,438 / 2,398 | 2,504 |
| water_oak_root1 | 6 | 95/59 | .978696326–.995934975 | 1.02178–1.60652 | 8,516 / 2,420 | 2,594 |
| water_oak_root2 | 7 | 114/71 | .874576628–.895669219 | 1.14343–1.78636 | 8,602 / 2,446 | 2,692 |

Pinned untouched L2/L3 = 8,146 / 2,328 (max candidate changes +5.60% / +5.07%). Matched shade proxies preserve original canopy, same buried toes and same 5/6/7 basal projections; 2,086 → 2,504–2,692 triangles, a **20.04–29.05% shadow-mesh increase**, not included in L2/L3 totals. This fact is visible for performance review; no measured RTX result. GPU mesh loads, draw counts and shadows must still be checked with the combined deliverable.

### Real grade, not model origin
The original placement sinks oaks; the actual soil at their centers is local +.514 to +1.128 m, median +.774 m. Flat studio origin y=0 is **not** a valid sole acceptance test. For each of 254 actual placed transforms, replayed the pinned terrain corner heights, checked against the loaded map's `drawn_height` at 36,830 independent ring points (max residual <1e-12 m); intersected authored lower-mesh vertices with the same 1 m terrain triangles.

For the packaged fixture assignment, variants 48/84/122 across 254 trees. All 1,598 toes are 1.002–1.59993 m horizontally from center and penetrate actual ground by .477–1.953 m. True visual exposure is different from full anatomical reach: 1,245/1,598 (77.91%) lateral roots had bark ≥3 cm above real grade beyond local .66 m. 2–7 visible laterals per tree, median 5, none wholly buried. Median outermost visible sample radius 1.172 m, not 1.60 m promised above ground. Uphill laterals deliberately go under sooner. These are the **inland** oaks (sampled ground at least +.3067 m world); none of these visible roots was below the y=0 water surface. Not evidence for wet Taxodium. Counts can change if integration changes the stable form distribution; regenerate the seat fixture and rerun.

### Integration and reproduction
1. Overlay the three `.glb` and matching `.glb.import` into the documented directory next to the original, plus the scoped authoring tools and unique .gd UIDs. All variants expose `l0,l1,l2,l3,shade` and keep original surface names. Do not apply `CypressRootShapes.tree` to these already-modeled assets. Do not repoint category/material lookups to a new species. Preserve the unmodified original GLB as a fallback.
2. Runtime delivery belongs to the integration worker. For actual oak poses, index a stable eligible variant with horizontal basis scale times **every** local toe radius inside [1.0,1.6] m. This does not require changing any pose or RNG. LOD, mirror and shade of that pose must use the *same* selected variant for all distances. Do not use another random draw or select again mid-transition.
3. From repository root with exact LFS downloaded for original:

```sh
P=fishing_3d/tools/scenery/cypress/trees/water_oak_roots
ASSET=fishing_3d/assets/photoreal/cypress/trees
mkdir -p /tmp/oak-check
python3 "$P/bake.py" --metrics /tmp/oak-check/bake.json
python3 "$P/verify_oak.py" --out /tmp/oak-check/verified.json
godot --headless --editor --path fishing_3d --import
godot --headless --path fishing_3d -s res://tools/scenery/cypress/trees/water_oak_roots/WaterOakRootImportTrial.gd
# seats from combined ModeledStandTrial.gd, or private archived fixture evidence/oak-seats.json:
godot --headless --path fishing_3d -s res://tools/scenery/cypress/trees/water_oak_roots/OakGroundSampler.gd -- "$PWD/evidence/oak-seats.json" /tmp/oak-check/heightgrid.json
python3 "$P/real_soil.py" "$ASSET" /tmp/oak-check/bake.json /tmp/oak-check/heightgrid.json /tmp/oak-check/exposure.json
```

Python 3/NumPy; Godot **4.6.1.stable.official.14d19694e**. Byte-for-byte rebake repeated on three variants. Isolated Godot import trial 331/0; independent GLB + topology/UV/material/bounds/LOD checks 412/0. Studio stills are the same camera with original PBR, at true *median* horizontal datum; not a gameplay camera, photo proof or RTX measurement. Global style, performance (FPS, p95, VRAM), map bake and RTX blind acceptance are deferred to the integration/Local path. No gameplay approval asserted from a geometry test.
