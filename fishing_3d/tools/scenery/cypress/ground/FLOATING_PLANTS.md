# Caddo floating plants — Local priority 10 (shape-only)

Base: `bf52364759e1a34283a68ef3351e36d9baa179bf`. No source photograph or new external asset was copied. Existing CC0/procedural frond atlas reused byte-for-byte; the patch itself left `CypressGround.plan()` seed, transforms, counts, exclusions, original lily mirror/duckweed water-only layers, LOD ranges, and common materials unchanged. A later review pass raised the placed plan to 368 lily and 600 small scattered duckweed/salvinia clumps (dense margin, embayment focus and tree rings, cast lane/boat/pier still clear), swapped the duckweed material to the local `CypressFloatingScatter.gdshader` (granular cm leaves, no lattice) and tightened LOD ranges to 4.5/10/50 m and 2.6/5.2/42 m; the census table below is the patch's original 155/150 plan, while `GroundTrial`/`FloatingPlantsBudgetTrial` output records the current plan. Existing atlas registry and GLB remain in use by the other aquatic and shoreline species. The candidate adds code-native indexed, tangent-bearing closed ArrayMesh forms; no new binary/LFS.

Botanical sources consulted (morphology only):
- Texas Parks & Wildlife, [Caddo Lake 2010 fisheries survey report](https://tpwd.texas.gov/publications/pwdpubs/pwd_rp_t3200_1056/index.phtml): local occurrence of spatterdock and duckweed. No claim of current field density.
- Texas A&M AquaPlant, [small duckweed](https://aquaplant.tamu.edu/plant-identification/alphabetical-index/duckweed/small-duckweed/): individual elliptic Lemna fronds approximately 2–5 mm. Yellow flowers here are NOT duckweed flowers.
- Texas A&M AquaPlant, [spatterdock](https://aquaplant.tamu.edu/plant-identification/alphabetical-index/spatterdock/): heart/oval shaped long floating leaves, broad basal lobes and small rounded yellow cupped flowers, six outer sepals. Local direction requests 30–50 cm leaf major axis; no giant lotus-like radiating flower. Stalks, cupped sepals, smaller inner petals/stamens and underside of each pad modeled separately.

Duckweed: same lobed carrier outline and three natural open-water gaps; no random 10–40 cm shader islands. Thin water-contact shell, .075 m micro-frond scale, 156/38 mother/daughter groups at near/mid edges (364/89 individual closed leaf shells per patch), no extra far fronds. The fine atlas mask replaces the prior broad mask. Source CPU sample of old macro retention .60856 × atlas alpha occupancy .30917 = .18815 near carrier effective occupancy; new near atlas mask .18790, selected mean B .56753 vs .57061 old. These are source analytical fractions, NOT an actual observed-pixel/RTX measurement; distant filtered/alpha-dither stability remains visual gate. No palette retint or shared shader modifications; only the small yellow flower organ is a requested change.

Run Godot 4.6.1: `godot --headless --path fishing_3d --script res://tools/scenery/cypress/ground/FloatingPlantsTrial.gd`. Test closed/watertight position-welded edges, positive signed component volume, finite indexed positions/UV/normals/tangents, actual frond/pad extent at existing scale endpoints, water contact, original exclusion envelope, monotonic LOD triangle counts and measured 5 mm grid projected union area vs previous generator. Play-camera Forward+ RTX and FPS/p95/VRAM explicitly unmeasured; Local must inspect same lily_margin and near water views for individual frond silhouettes, mat holes, aliasing and flower scale.

## Source / runtime evidence

Godot 4.6.1 isolated `FloatingPlantsTrial`: 122/122 checks, 18 mesh variants; measured duck fronds 2.0405–4.9835 mm, lily longest axis 29.97–46.92 cm (rounds to 30–47 cm). All 18 projected macro area deviations <4% vs source bake. Near duck 12,984–13,032 tris, mid 2,844–2,880, far 336–348; lily near 2,320–3,912, mid 680–1,668, far 176–796. Cold forms generation 5.394 s in shared Linux software environment, not GPU frame timing (measure load on desktop; the shape meshes are shared per variant and batched, not one mesh per plant).

Original `GroundTrial.gd`: 1,413/1,413 assertions on original map plan, logical height/cast/construction RNG, unchanged collision/terrain arrays, LOD groups, and geometry limit. 155 lily beds, 150 duck beds, 654 LOD nodes; spawn 107 distance-only batches, 250,424 total tris (limit 310,000). Standard exact Cypress aquatic/height/frond asset imports hydrated in isolated 4.6.1 editor; missing older tree texture cache entries were unrelated to the geometry checks. Original tracked import remaps restored unchanged.

`FloatingPlantsBudgetTrial.gd`: uses original GroundTrial terrain initialization (important: no-ground fixture yields different plan), exact old baked GLB and new arrays, same cells/LOD ranges. Includes ±0.65 m fades; ignores camera frustum/occlusion, therefore distance-only potential submissions, **not observed GPU rendering**, and mirrored lily estimate simply counts the potential mirrored lily again (duckweed remains water-only layer 4). `gust`, `wind_dir`, `fronds` shader bindings checked. Absolute upper bounds main <300k, main+mirror <500k. 11 fixed views:

| View | old main | new main | old mirror lily extra | new mirror lily extra |
|---|---:|---:|---:|---:|
| spawn/left/back/right (same position) |153100|159820|122872|85292|
| jon_edge |150208|162512|117872|81312|
| pier_boards |227256|245664|190408|124296|
| bait_stilts |94076|93424|78880|54948|
| west_waterline |89880|88480|73448|50928|
| east_curtain |80548|84792|59692|42832|
| lily_margin |210480|252692|169772|110128|
| forest_depth |81260|84804|66004|46108|

Worst view lily_margin has 17/32/46 lily and 5/23/35 duck instances at near/mid/far incl overlap; +42,212 main tris, but potential main+mirrored-lily total 362,820 vs 380,252 old. Maximum 5 visible near-distance duck colonies among the fixed views; not 150 simultaneous near-tier patches. Actual gameplay camera distances outside these 11 samples and RTX visibility/p95 remain open. No GPU submission claim from this source census.
