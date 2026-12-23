# Rio Negro: rooted wet forest, upland trees, açaí and sumaúma

**Target:** the 10–11월 low-water window near Anavilhanas; clear 14:30–15:00. These are new, deterministic, species-informed 3D models, not a photogrammetric reconstruction of individual trees. The 5 reference photos in [the venue review](../../../../../docs/references/amazon_blackwater.md) are for comparison only; no pixels from them appear in the asset set. All assets here are for the single Forward+ venue. No change to shared geometry, lighting, rendering or gameplay code. No alpha cards, crossboards, alpha-cutout leaves, inverted face culling, two-sided fake leaves or runtime generation of forest GLBs.

## Botanical reference and materials

- Emergent **sumaúma / kapok, Ceiba pentandra**: [ESALQ/USP photographs](https://www.esalq.usp.br/trilhas/uteis/ut12.php), [Kew](https://powo.science.kew.org/taxon/urn:lsid:ipni.org:names:1166232-2/general-information), [Brazilian Forest Service](https://lpf.florestal.gov.br/pt-br/?especieestudadaid=62&option=com_madeirasbrasileiras&view=especieestudada). One tall grey shaft, seven thick, curved individually terrain-fitted plank roots and eight supported scaffold crowns. Real petioles carry radiating narrow leaflets, never enlarged replacement polygons. Giant roots apply to this specimen, not every inundated tree.
- Lower irregular flooded canopy: [Rio Negro Eschweilera tenuifolia field context](https://www.mdpi.com/1999-4907/11/12/1251#fig1); alternates of **Macrolobium acaciifolium**, documented [in situ at Anavilhanas](https://www.scielo.br/j/aa/a/CYNNnLYKBjS9vybVdmhqYgk/?lang=en). Solid water-scarred trunks support two distinct genuine branches. Macrolobium gets paired, small, individual leaflets along a curved real rachis, not the single-blade Eschweilera architecture. Upland crowns are the taller broadleaf **morphotype**, not a claim to identify this tree on any photo. Bole and first scaffold remain connected.
- Solitary **Euterpe precatoria** açaí from the [New York Botanical Garden monograph](https://sweetgum.nybg.org/science/world-flora/monographs-details/?irn=14584). A slender tilted trunk ends in its existing crown; olives/greens of the upper sheath contrast with the lower ringed stem. Pinnae are anatomically attached to a real arching stalk. The hero model has 61 pairs; distal LODs retain individual pinnules and their original anchor instead of flattening an entire frond.
- **CC0 textures:** Charlotte Baglioni, [Poly Haven Palm Bark](https://polyhaven.com/a/palm_bark) ([CC0](https://polyhaven.com/license)), actual 1024² colour/GL normals/ARM. Lennart Demes, [ambientCG Bark005](https://ambientcg.com/view?id=Bark005) ([CC0](https://docs.ambientcg.com/license/)), 1024×512 colour/GL normals/roughness/AO real maps. These are *material analogues*, not scans of the named taxa. Ground-level wetness, irregular older inundation stain and sheath colour are local shading changes; neither new scan is used on every tree. Upland/flooded broadleaf trunks also reuse the already credited [Jolcham Oak Bark 01](https://polyhaven.com/a/jolcham_oak_bark_01), under the existing [shared source record](../../../../assets/photoreal/SOURCES.md). New mesh topology and leaf cuticle/vein textures are authored procedural work for this project (not externally scraped meshes). See [source URLs and exact input checksums](scan_manifest.json), [final output digests](frozen_sha256.json), and [per-model bake](../../../../assets/photoreal/amazon_blackwater/trees/bake.json).

## Geometry, scale and load

|Part|L0/L1/L2/L3 total triangles per **one instance**|
|---|---|
|mata_crown|48870 / 28218 / 3996 / 1164|
|igapo_single|42362 / 24462 / 3996 / 1164|
|igapo_compound|116404 / 59808 / 15516 / 768|
|kapok_crown|60094 / 34602 / 7452 / 768|
|acai_frond|4212 / 2098 / 400 / 118|
|mata_stem|360 / 240 / 112 / 72|
|igapo_stem|324 / 216 / 96 / 60|
|kapok_stem|768 / 528 / 224 / 108|
|acai_stem|432 / 288 / 128 / 72|
|support|80 / 56 / 40 / 32|

**Six hero specimens:** 1 upland broadleaf, 2 wet stems, 2 palms and the kapok, using all four LODs (14/29/58 m, complementary screen-space dither). The remainder use compact real 3D L2/L3. Individual IDs form nested subsets; not a new random outline at each distance. Blade expansion is corrected around **its own anatomical petiole** in the shader using true unquantized UV2 XY and 16-bit Z, independent of the tree transform. Separate optical normals for leaflets whose bases share the same attachment. A 0.34m extra bound includes the largest physical correcting displacement with wind on palm fronds. Grove 8m/13m bins keep transition overdraw local. The main and reflection cameras see one shared mesh stream (not a second full forest inside the main pass); shadows use only small L3s, separate 72m eligibility.

**Source/placement contract:** no extra RNG draw. Forest input 2,939 normal, 161 taller crowns on existing roots, so only 2,939 primary stems. Inundated layer: 70 bottoms and 140 crowns; no detached crown bodies or 140 duplicate stems. Açaí: 382 feet and 3,654 original frond attachments. The original truncated scaled-cylinder tip could miss its crown by up to 0.941177 m. Exact foot = 2 × original stem centre − crown. Each new stem ends at its corresponding original fronds with maximum error 0.000000954 m measured at the actual Godot MultiMesh submission call. Planted origin, blocker list, size/scales, interspersed random calls and casting were not moved by this module. Eight original kapok crowns now have eight load-bearing scaffolds; one original collision stays with the map. Seven roots × 4 distances conform to the actual local ground; their contacts in source order are available as `amazon_kapok_root_tips` (`PackedVector3Array`).

**Audited:** ten GLBs, four LODs each. 15,506 true physical blade instances across the libraries and levels; 3,764 closed wood shells. Welded edge-incidence errors 0, reversed shared edges 0, degenerate faces 0, nonpositive shell volumes 0, opposing smoothed faces 0. Per individual leaf no interior triangle intersection at any tested real-world scale extrema; maximum length ratio 1.000817× and width 1.024871× against the *same L0 leaflet* (limit 1.5×). This is not a claim that separately grown organs never touch in nature. Godot 4.6.1 TreeTrial 494/494, including 382 distinct palm foot/crown attachments plus 28 dynamic kapok fin components. Double bake of 10 GLBs + 8 WebPs + bake manifest bit-identical (21,134,885 bytes). Group GLB signature: `5a7cdbadb47506d9e7decdf0e347eee8dcc3ad83de09618cfd9068a202526ffd` (= SHA256 of sorted records `modelname SPACE sha256 LF`).

|11 original fixed views (1080p, vertical FOV 70°)|Main tree triangles|Mirror tree triangles|One 72m shadow upper bound|
|---|---:|---:|---:|
|canoe_edge|1,623,694|2,387,648|1,250,168|
|east_igapo|2,138,720|1,746,814|1,533,726|
|kapok_roots|2,734,054|1,209,686|1,674,030|
|left|1,705,788|1,642,644|1,258,424|
|palafita_front|2,618,018|2,232,244|1,511,304|
|palm_understory|2,706,636|2,017,708|1,579,266|
|right|1,649,218|1,615,720|1,258,424|
|sand_margin|1,340,670|1,879,632|1,420,930|
|spawn|1,473,864|1,494,118|1,258,424|
|veranda|2,008,582|2,043,466|1,676,726|
|west_recreio|1,341,330|1,207,974|1,420,012|

Current source-pose budget: 3,593 total stand batches, 348–602 potential material draw submissions in the main frustum by view; all 11 main view tree candidates are below the 3M tree limit. Some views still have heavy reflected crowns and many materials, so **GPU and CPU frame performance and art approval remain HOLD pending local RTX 4070**. Table counts whole eligible transformed MultiMeshes including overlap, before individual shader rejection; trees only, not screenshots, not measured GPU draws, not cascades and not frame timing. [Geometry report](geometry_checks.json) and [full budget](stand_budget.json). Runtime placement at this quantity also needs observation on actual scene boot.

## Reproduce and review

From the repository root. Use Python 3 with NumPy/Pillow and Godot **4.6.1-stable**. GDScript tests use imported, not separately handcrafted, meshes.

```sh
S=fishing_3d/tools/scenery/amazon_blackwater/trees
OUT=fishing_3d/assets/photoreal/amazon_blackwater/trees
python3 "$S/grow.py" --out "$OUT"
python3 "$S/bark_scan.py" --out "$OUT" --originals "$HOME/Sanbit-originals/amazon_blackwater/trees"
# First run downloads CC0 providers into a content-addressed cache; later offline.
godot --headless --editor --path fishing_3d --import
# Integrated map, real make(), all eleven views (no probe fixture needed):
godot --headless --path fishing_3d -s res://tools/scenery/amazon_blackwater/trees/StandBudget.gd -- --json=/tmp/amazon-stand.json
```

For independent root positions/shape extremes, place `capture_pristine.gd.txt` as e.g. `/tmp/capture_pristine.gd` and run it **against an untouched separate checkout at `8417d71b9700e7118fba417e4c8d9a53323111e6`**, imported first. Do not run the probe on newer versions that no longer have the old callbacks.

```sh
mkdir -p /tmp/amazon-original
cp "$S/capture_pristine.gd.txt" /tmp/capture_pristine.gd
godot --headless --path "$PRISTINE/fishing_3d" --script /tmp/capture_pristine.gd -- /tmp/amazon-original
F=/tmp/amazon-original/complete-poses.json
python3 "$S/check.py" --assets "$OUT" --poses "$F" --json /tmp/amazon-geometry.json
godot --headless --path fishing_3d -s res://tools/scenery/amazon_blackwater/trees/TreeTrial.gd -- --poses="$F"
godot --headless --path fishing_3d -s res://tools/scenery/amazon_blackwater/trees/StandBudget.gd -- --poses="$F"
```

Without a GPU, TreeTrial observes precisely the local matrices passed to Godot, **not** a claimed GPU readback. The optional `TreeTrial.gd -- --poses=… --render=/absolute/out.png` records a separate close-range smoke view only when called with an actual Vulkan display (not `--headless`). This workspace's private Linux X display failed before rendering; **no software image, RTX capture, FPS, p95 or VRAM claim is made.** Compare the integrated map in the existing fixed 11 views; add matched walks through east igapó and the palm understory, lowering then raising the camera at the kapok roots. Compare wind coherence, actual frond joins, foliage coverage/light, distance pops, realistic root contact, flood staining and reflection against the pinned photographs before visual approval.
