# Casimbu pedral: continuous low rock lip

Base: `01f8aa934876e3903cfd8ac603be17871130a5d0`.
Scope: scanned Casimbu waterfall only. Existing map/reference and fixed views
remain unchanged (docs/references/casimbu_riffle.md: natural Volta Grande
dry season pedral, not the post-dam Altamira impoundment). No imported image,
scan, audio, common shader, collider or gameplay change.

Old four equally sized curtain pairs/churn rectangles revealed sand gaps;
the new mesh is one continuous closed rock ledge, across the full original
bank-to-bank span (including the 3m banks). It uses the original
`dark_rock` CC0 Poly Haven scan via the existing WetStone shader: original
albedo/normal/ARM resource references retained, local duplicate of material
only (wet line raised to the spray zone, no shared mutation). A varying
scalloped 18-section cross-profile and 18cm XZ columns make real worn
edges and fractured rock slopes rather than a single plane or clay material.

Existing four chute center coordinates and upper water remain: distinct
0.7/2.3–2.6/1.2–1.5/1.7–2.3m actual widths, asymmetric curved courses,
triangulated draping sampled against the actual rock top, 22mm overlap
with the upper water (upstream sheet y=.78m); below its crest the film
descends to y=.027m just over the pool. Narrow advected filaments and
bubbles/froth move downstream in the dedicated lit material. Lower spray
volumes are at the old chute XZ anchors; no new sounds. Four flow strips
are render layer 2 (not solid mirror-camera occluders).

All pre-existing construction RNG calls are still evaluated in their exact
original order; boulders/Stream/Mist meshes consumed no RNG, no collider
creation in original or replacement. The plain branch retains original
upper water, all boulders, all 8 waterfall and 4 churn rectangles, and 4
spray cards. Map height/cast/shore/shelf/rapids/physics untouched.

## Godot 4.6.1 checks

`godot --headless --audio-driver Dummy --path fishing_3d --script tools/scenery/casimbu/FallsTrial.gd`
isolated exact-height-formula geometry test; option `-- --material`
binds actual three scan maps/material, and `-- --actual` invokes the real
plain/scanned `CasimbuRiffle.pedral` entrypoint and compares RNG state,
height/cast samples and collider count. No claim of actual GPU rendering
from the dummy renderer.

- 58,394/58,394 geometry checks passed. 12,524 rock and 3,256 flow
  triangles; total 15,780 source triangles. No degenerate faces, every
  rock edge has two opposite incidences, positive enclosed volume 89.6089m³.
- 816 crest/face/toe samples, rock over existing ground minimum 69.9993mm;
  drop .38643–.76551m in visible water channel. Full sideways rock continuity.
- Actual ribbon width ranges: .7055–.8678, 2.2918–2.6061,
  1.1960–1.4867, 1.7371–2.3179m. Downstream path monotonic Z.
- Seven samples/flow triangle, minimum clearance 9.9226mm above actual
  triangulated rock. Max .62194m upstream is water above submerged rock,
  not a floating waterfall; the film overlaps existing y=.78m upper water
  at z=-39.35m before its z=-38.5m downstream edge.
- Source geometry main+mirror upper bound 28,304 triangles (rock double,
  flow single), before culling/shadows. Actual GPU timing/VRAM unknown.

Real Forward+ ShaderCheck/render and identical RTX 1080p waterfall views
(including standing near the shelf, upstream look and lower face)
must still pass. Look specifically for sand gaps, fence-like silhouette,
film overlap, stream direction, transparency order and mirror artifacts.
No visual signoff before independent review. Refresh normal bake keys
when integrating.
