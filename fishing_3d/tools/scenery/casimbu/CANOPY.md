# Casimbu r18 gallery canopy (candidate; RTX HOLD)
Parent: 2639c65a1668be523aa444bf47d000682fd5d3f7.
Map-only, no LFS. Existing terrain, trees, branch sockets, tree poses,
height, collision, cast rules, RNG, and tiers 1–6 unchanged. Close eye
tier: actual leaf geometry (two or four faces per blade), tetrahedral
closed twigs, attached to original gallery sockets. Generic tropical
broad, pinnate and palmate morphotypes; not exact species specimens.
Pinnate span .10–.16m, palmate .17–.26m. Existing curved alpha-cutout
sprays only for transition/mid/far, not whole-tree crossed boards.
12m visual handoff ±1.5m, 6m static tiles; exact complementary per-socket
bucket ownership. Original mid/shared shader and weather retained; only
the close shader adds opaque leaves, venation, backlight, rainy surface
response and wind. Static AABB pad 1m exceeds absolute gust (.63 maximum
from Casimbu weather) shader movement bound. No dynamic upload/culling.
Close visual is not an approval. CPU topology/attachment test: Godot
4.6.1, 1,152,531 checks, zero errors (including optional exact parent
legacy-source comparison). Original leaf tiers 0–3 arrays byte identical
when invoked unsculpted. Actual per-socket near tris broad448, pinnate656,
palmate512 vs prior64. Nominal area (not opacity of rendered scene)
89.6–90.3%, 74.8–75.6%, 74.9–76.7% of original weighted spray areas.
CPU projection (no occlusion, wind, GPU mip selection) pedral ROI:
43,866→41,812px, 95.3%, IoU .512, projected physical leaf width
p50 4.53/p95 7.42/max12.77px. Left 8,934→6,226px (69.7%), risk.
10m alternate loses actual near physical leaf visibility in pedral;
only use if RTX p95 requires. To test, change REAL_NEAR to
Vector4(-1,1,10,1.25) and CURVED_MID to Vector4(10,1.25,26,2) together.
Do not change default without RTX. 11-view actual-source CPU estimate
uses gallery L0 submissions only, not full GPU/scene. 6m 3,516 near batches,
4m 4,268, vertical3 band 12,804. 6m/12m east near2,012,160/41 draws,
pedral1,313,280/25 draws. Extra ~2.0M tris on east, actual p95/VRAM unknown.
Gate: local 1080p Forward+ same-camera pedral/left/east Gallery,
video on approach/retreat, clear and rain, total triangles/p95/VRAM plus
look. Reject if bare canopy/oversized leaf/card look, visual transition,
or frame regression. No visual approval implied by this candidate.
Replay: Godot --headless --path fishing_3d --script
res://tools/scenery/casimbu/CanopyTrial.gd. Parent arrays optionally
compared after copying exact parent CasimbuLeaves.gd into isolated project
as maps/photoreal/CasimbuLeavesOriginal.gd (never commit that copy).
