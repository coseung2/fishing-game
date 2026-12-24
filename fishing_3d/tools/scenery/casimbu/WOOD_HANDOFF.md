# Casimbu — gallery wood / leaf sockets

No new external assets. Existing attributed Poly Haven `jolcham_oak_bark_01` CC0 albedo, normal and AO/roughness-packed textures are reused via Fidelity.scan_material; a visual bark proxy, not a claim that the Brazilian gallery trees are oak. Geometry is original deterministic native Godot modeling. Field inspiration: exposed forked riparian boles above low-water pedral, emergent castanheira, leaning babaçu stems; the approved map reference set and the actual 1080p inspection remain separate.

Integration inside CasimbuRiffle.gd, scanned only:

* In `forest()`, replace both crown batches with `CasimbuTrees.gallery(self,crowns_at,tall)`. Preserve all original placement, construction RNG and existing `solid()` calls.
* In `palms()`, after the old random draws and exact transforms are generated, use `CasimbuTrees.palms(self,trunks,fronds)` in the scanned case **instead of** both previous trunk and frond meshes; plain fallback remains unchanged.
* In `castanheira()`, skip the old lathe draw in scanned mode, preserve the existing collision and old limb transform RNG, then call `CasimbuTrees.castanheira(self,at+Vector3(0,y,0),limbs)` instead of crowns. Original collision remains.

No leaves are created; this is deliberately incomplete visual work until Local supplies species-specific leaf meshes. No changes to water, cast, movement, map RNG, shared materials or shared code.

## Sockets and runtime LOD

`CasimbuGallery_{gallery|emergent}_v{variant}_{tilex}_{tilez}_l{0..3}`: MultiMeshInstance3D. Each LOD uses exact same local transforms, pivot in tile center, and deterministic four variants. L0 stores metadata `leaf_sockets`, each dictionary with `id` (stable branch/twig), `position` (normalized height units), `direction` (unit vector in local mesh), and `detail` (0 trunk/main branch, 1 twig). L0 identity remains accessible when culled. L0 also stores `tree_poses` (exact per-instance local transforms, useful in headless where RenderingServer Dummy reads return identity). Convert point by node.global_transform * tree_poses[i] * socket.position; convert direction by composed basis then normalize. Leaf density must use the same geometry contract, not globally shrink leaves without compensating cluster coverage. 27/55/92m bands; L2/3 omit fine woody twigs, but all primary limbs and normalized sockets not changed. Tile-distance granularity 24m; leaf LOD should join to the same tile and visibility ranges. No dither claim (real local visual transition unverified).

`CasimbuBabacuWood`: original trunk instance transforms and absolute map-local `frond_sockets` preserving exact frond orientation. No frond geometry.

`CasimbuCastanheiraWood`: `leaf_sockets` are in mesh-local metre coordinates, alongside original crown pose metadata in map-local coordinates.

Geometry is closed sweeps with parallel-transport frame and clockwise faces, not billboard or polygon foliage. Bark real scan with normal/AO/roughness and low dielectric reflectivity; foliage excluded. Tests exercise all 32 variant/size/LOD combinations with Godot 4.6.1 engine; no RTX visual acceptance. Runtime mesh / texture import and original map collision and cast regression should be verified in integration, then actual 11-view before/after plus performance with leaves.
