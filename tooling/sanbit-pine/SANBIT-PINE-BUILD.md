# Sanbit desktop pine pilot: source, build, and limits

Scope: eight existing Scots pine placements selected by the same Sanbit
Reservoir footprint. No Web trees, other map trees, collision, cast handling,
water rendering, reeds, props, or global lighting are changed.

## Exact source

- Game #190 uses `bakeVegetation({ preset: "scotspine", seed: 1, lods: [0] })`
  in `tools/scenery/nature/bake.mjs`. Original pine GLB SHA-256:
  `4abeaa2472159a97765d49f94663ce43998bd5ca5b64644e6d36fd1b4bb320f8`.
- Read and run the official `@threenative/procedural-environment` **0.1.28**
  bundle from fishing_3d/tools/scenery/nature/package-lock.json (do not upgrade to 0.1.29).
  Its `dist/index.js` SHA-256 is
  `3ca652f2c3753d5a531a759a95b7988a50c84ddc909a9a55067c289aa25c3fab`.
  Upstream Arbor v1.0.0 is by João Paulo Furtado, MIT; its full notice is in
  the package's `LICENSES/Arbor-MIT.txt`. No vendor JavaScript is copied into
  Godot or this offline recipe. The checked-in original trunk and procedural
  pine bark color/relief are reused; separate CC0 vegetation scans are not
  sources for the new solid needles.
- The standalone extractor executes just Arbor's original 3D grow/mesh from
  the verified bundle, not any exporter network, canvas or project code:
  366 branches, 3,639 original stem-tip/lateral spray guides. The original
  GLB's bark/old-card POSITION and indexed topology independently match
  the exact original lod0 streams. Maximum original root agreement is
  0.000000681 m before placement.
- Original technical design here: replace the upstream painted twig-and-
  three-fan pattern with spatial closed stem continuations and radial narrow
  triangular-section needles. Each sampled root keeps its original stream
  position, tangent and cross direction. Near and mid use no leaf cards,
  leaf UV maps or alpha; a vertex channel marks woody vs needle material,
  never transparency. Near adds distinct exterior needles; mid consolidates the
  closest overlapping interior needles in three or four tapered, closed
  directions. They share the selected outer support rays and original
  upper branch rhythm. Existing
  bark roughness .92 and relief are retained. Needle roughness .85 and low
  specular .05 keep the b290-style dark olive rather than a scene-wide tint.
- Original visual treatment: one local, wind-open upper shoulder, not a
  hard cut or an added horizon wall. Only secondary tufts in an exposed band
  are nudged and shortened by at most 14%; 170 selected source guides qualify.
  Root, fit, woody trunk, color palette, placements and the other shoulder
  are unchanged. The same model treatment is baked into the far representation.

## Offline build

Run from the `fishing_3d` project folder. Obtain the original 0.1.28 bundle
from the verified npm lockfile; no website sessions, external images, or
installed Three.js runtime are needed for generation. In a shell (use your
own absolute scratch directory):

```sh
src=../tooling/sanbit-pine
out=assets/photoreal/nature
node "$src/extract_sanbit_arbor_guides.mjs" /path/to/exact/0.1.28/dist/index.js /tmp/sanbit-arbor.json
python "$src/model_sanbit_solid_pine.py" "$out/pine.glb" "$out/sanbit_solid_pine.sbpine" \
    --guides /tmp/sanbit-arbor.json --density 0.9 --report /tmp/sanbit-closed-geometry.json
mkdir -p /tmp/sanbit-bake
godot --path . --rendering-method forward_plus --rendering-driver vulkan \
    --script "$src/bake_solid_pine_far.gd" -- /tmp/sanbit-bake
python "$src/pack_sanbit_far.py" /tmp/sanbit-bake "$out/sanbit_solid_far.sbpine" /tmp/sanbit-atlas.json
```

Use Godot 4.6.1 with an actual drawing surface (e.g. Xvfb+lavapipe); do not
substitute no-draw headless for the bake. Python needs NumPy and, for atlas
packing, Pillow/SciPy. The renderer saves transparent unlit albedo, encoded
object-space normals and same-ray leaf/wood ID separately. The mapped normal
is combined once with runtime lighting. RGB expands at transparent edges,
not transparency itself; mip bias has bounded alpha coverage correction.
The bundle includes pose/bin/wood source hashes, checked at runtime. Missing
or incompatible local assets leave the original tree batch intact.

Far is the only directional impostor: two triangles, 12 azimuths by four
elevations -18°, -5°, 12°, 52°, from the exact same fitted mid geometry.
Alpha coverage blends the source views once, with an angle-independent
ordered mask. It avoids drawing two opaque image outlines; compare visually.
Material sampling is two fetches per nonzero direction, up to eight fetches.
The active viewport's main camera drives all coverage weights; per-pass
current viewing direction selects the atlas views (light direction in its
orthographic shadow pass). Perspective-reflection math is exercised on a
low virtual camera, not a claim about the actual lake SSR result. Native far
range currently enters mid at 46 m and leaves at 54 m; near hysteresis 17/22 m
is unchanged. Both crossfades use complementary ordered dither and persist
continuously if the movement reverses midway.

## Release gate

Before replacing the current Draft, review match at a grounded Sanbit shore
route: stationary forced near/mid and mid/far A/B at the same camera, then
real 6–8 s walks in each direction with horizon and water in frame. Check
natural sky pockets, branch/tooth form at player distance, unchanged root,
once-lit needle/bark material, no noticeable patterned pop during both
fades, no detached/doubled shadow or water reflection. Include old/pilot
exact SHA, position/yaw/pitch, hour/weather, tier and transition weights.
Near 56,500 and mid 31,696 source triangles each including original bark,
far two; transition can submit both tiers. The isolated Vulkan renders and
exact Web pack comparisons are not RTX or
frame claims. Use equivalent PresentMon capture on local RTX, including
first-entry stutter and steady-state p95 before calling cost acceptable.
