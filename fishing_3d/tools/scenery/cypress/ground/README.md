# Caddo summer bank and backwater | Cypress only

**Review intent:** At a grazing angle the shore should break into muddy hollows, stones resting *in* silt, and rooted clumps. In the water, the wider notched lily pads, pale folded flowers and the much finer duckweed must read as three different things. The dark open casting channel is intentional. Clear dusk, June–July, same cameras as `tools/scenery/look/views/cypress_bayou.json`. The reference photographs named in `docs/references/cypress_bayou.md` are visual references; no pixels are redistributed or sampled from them.

### Reused, measured surfaces

| Existing colour/normal/ARM set (not duplicated) | Official displacement input | Original SHA-256 | Source author |
|---|---|---|---|
| [Mud Forest](https://polyhaven.com/a/mud_forest) | [1K 16-bit RGB, grey](https://dl.polyhaven.org/file/ph-assets/Textures/png/1k/mud_forest/mud_forest_disp_1k.png) | `844d465f5d7a51b3139410e28a7614aaa2469738144caf9e14774ca4cfb189a0` | eye-candy.xyz |
| [Brown Mud 02](https://polyhaven.com/a/brown_mud_02) | [1K 8-bit scalar](https://dl.polyhaven.org/file/ph-assets/Textures/png/1k/brown_mud_02/brown_mud_02_disp_1k.png) | `01e010e2d230f93ab4686b52d588bb74837f4e97d5dfae49f910225bfe57d7bb` | Rob Tuytel |

Both scans: [Poly Haven CC0](https://polyhaven.com/license). No albedo-to-height approximation. The shared GroundPatch's 10 m / 480-cell eye mesh has **20.83 mm grid spacing**, not 2 cm displacement. The 42 m / 336-cell outer layer covers the transition. The 0.5th–99.5th measured sample percentiles are remapped losslessly into scalar WebPs (22442–50756 in the original 16-bit forest scan; 61–225 in the mud). Authored full relief ranges are **52 / 38 mm**, at precisely the current map's 0.2 / 0.16 colour-texture repetitions per metre. They are not a claim to have surveyed Caddo Lake. A 128 m contact atlas heaps and shades silt around real, eligible trunk and post positions. Many flooded trunks are deliberately too deep to warrant a contact stamp. S3TC and ETC2 mipmapped texture imports are supplied. The original 1 m surface, collider and `_soil`/walk queries stay untouched. Individual pebbles reuse the existing scan mesh `understory/cobbles.glb`; no binary duplication.

### Authored geometry

Original Python/NumPy geometry, 3 variations × 3 authored LODs for each of **five** types. No tree/leaf billboard, autumn litter, plain transparent square or painted stone.

* **Water lily:** seven irregular, cleft, backed and cupped pads to a bed, younger pads with curled rims. Two variations open flowers with three overlapping rings of curved petals and a group of stamens. At the coarsest LOD six pads remain; the flower and notch survive.
* **Duckweed:** a succession of perforated, ragged rafts. The closest model also has 36 small, closed mother–daughter frond pairs around its perimeter; all levels retain the major holes and a rim. One 128 mm periodic micro-field contains 715 subordinate fronds, ~31% covered. This part is a shading approximation, not hundreds of thousands of individual polygons. Its normal/green-value/coverage texture is linear data and has complete mipmaps; gaps progressively aggregate beyond pixel resolution. It neither replaces nor modifies the water material.
* **Emergents:** cattail fans have folded, closed-section blades, attached cigar-shaped female spikes and a thinner spike above; sedge and shorter summer graminoids form their own clumps. Each area gets a mixture of grounded live leaves, worn tips and a few old blades. Unlike crosses or stuck-on brown cylinders, the plant profiles, ridges and undersides survive a side view. The locally bound material follows the map wind.
* **Placement:** seed `18490703`; form seeds `184912, 184953, 184974`; micro-frond seed `184908`. Private RNG, including `GroundPatch.bed_stones`. Plants follow measured ground height, water depth, changing shelf width, roots and sheltered coves. The pier, boathouse, boat, shop, walk and cast corridors exclude the **whole plant footprint**. Each local 6 m cell shares one variation of each participating type, with per-instance rotation and size. The mesh set is imported once per apply; draw distance and shadow participation depend on feature size.

### Reproduce

From `fishing_3d/`, with Python 3, Pillow, NumPy, and FFmpeg:

```sh
python tools/scenery/cypress/ground/bake_relief.py ORIGINAL_DISPLACEMENT_PNGS assets/photoreal/cypress/ground
python tools/scenery/cypress/ground/bake_waterplants.py assets/photoreal/cypress/ground
godot --headless --editor --import
godot --headless --audio-driver Dummy --script res://tools/scenery/cypress/ground/GroundTrial.gd
```

| Reproducible output | SHA-256 |
|---|---|
| `mud_forest_height.webp` | `1f1f2d033d8d5d4cf911583835d712ed31c7ca2f351c4798f4e507855854af4e` |
| `brown_mud_02_height.webp` | `2c3a8cdd5fb95455780543bdc0bf9cab5a58494df63909c8db5d3e20b7c7fd4b` |
| `summer_aquatics.glb` | `881e8caece5ab374d0b4ef56aee7e131d16733efd10cc4e910abdf6c88e113b7` |
| `duckweed_detail.webp` | `77d1a889cc05832e9171594c0a0d55af57b9788488ba0ccbb2d644a05d4eea47` |

All four files re-baked byte-for-byte. Total binary source 3,083,008 bytes (Git LFS); no new large scan colour/normal/ARM sets. Baker rejects open/nondirectional shell edges, degenerate triangles, NaN normals and invalid source checksums. Authored LODs are imported directly rather than auto-simplified again. Art work is map-private; no change to core game, common renderers, physical map data, or game RNG.

**Gate evidence (current dense-margin plan):** Godot 4.6.2 imports all 45 meshes; 2,752/2,752 headless assertions, including shader uniform reflection (not rendering). Isolated terrain+trunk test checked deterministic scatter, preservation of the original collision mesh, cast/spawn/height/construction RNG equality, mask radii, dimensional/LOD bounds and default-eye budget. 289 loose pebbles, 37 trunk/post contact stamps, 368 lily beds, 600 small scattered duckweed/salvinia clumps, 156 cattail clumps, 148 sedges and 150 low grass clumps. Within the defined 13 m forward sector at the fixed `lily_margin` eye: 51 lily and 84 duckweed clumps. These numbers describe this harness; full-map props/trees can change which seeds pass spacing tests. The fine grid is culled at the end of the pier, not on land. For the placed plants, default-eye **360° distance-only estimate** 104 batches and 304,436 triangles (excludes frustum/occlusion, shadows, transition margins, rocks, scan grids and other scene contents). No hardware frame time, VRAM or RTX visual approval is inferred. The later bank/bait-yard understory and yard caps are in `CypressGround.gd`; `FloatingPlantsBudgetTrial.gd` keeps the distance-only potential submission under 300k main and 500k main+mirrored-lily by tightening the lily/duckweed LOD distances; duckweed is drawn with the local granular `CypressFloatingScatter` shader (the patch shader stays for its own test).

**Integration:** Once, at the end of original shoreline construction, with all cypress footprints available, use `if scanned and ResourceLoader.exists("res://maps/photoreal/CypressGround.gd"):` → `load("res://maps/photoreal/CypressGround.gd").apply(self, _land)`. Suppress previously drawn primitive reed, cattail head, lily and extra `_bayou_plants()` visuals **only in this tier**; keep the existing procedural random draws (even if the old lily prop is not constructed). Do not set `MapBase._soil`. For RTX review: compare the fixed pier, bait stilts, west waterline and lily margin **at the same weather and time**; walk from the shop to the pier and verify the lane, not just a beauty still.
