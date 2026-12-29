# Card texture hints (Windows Forward+)

`fishing_3d/maps/card_textures.json` is an ordered, **partial** set of safe ordinary-load texture hints, not a dependency graph of an entire map. `maps[place_id]` is an array of `{path,gpu_bytes}`; `assets` records exact source SHA-256, source bytes, actual decoded header width/height, import recipe digest, mipmap policy and allocation estimate. Consumers pick the first uncached eligible paths within their existing combined request/count/byte limits; do not load the full list. A hint never changes the existing map material path or authorizes a texture mutation.

Generate/check from repository root:

```
python ci/card_textures.py list  # hydrate just these textures via Git LFS
python ci/card_textures.py write
python ci/card_textures.py check
```

The CPU contracts gate checks this generator with pointer-only checkout: each unchanged LFS OID+size binds the recorded header witness. New/changed LFS objects must be hydrated to update the receipt. The hydrated Godot trial additionally verifies actual `CompressedTexture2D` type and dimensions one at a time. It does not measure VRAM. The shipping export uses `all_resources`, includes JSON, and S3TC/BPTC enabled / ETC2 disabled. Original WebP/PNG may not be present in the PCK; the same `res://` source path is resolved by Godot to the imported remap. Never use `FileAccess` or direct image decoding for the runtime request. No `.glb`, `.tscn`, `.tres`, custom shaders, HDR, DEM, generated ImageTexture/noise/gradient/curve or private geometry cache requested.

## Audited source route and priority

1. `MapCatalog.PLACES` gives map ID and script. `MapBase.ground` loads `look.ground.main/alt` scans; `scan_ground` and inherited `ScanDress.lay` first load explicit literal arguments, even when subsequently overridden. Map config and source calls determine the first distinct triplets in actual order. OpenSea's alt defaults to main. Mist explicit fallback `forest_leaves_02`, Jeju explicit `dark_rock`; map JSON then overrides as applicable. `GroundPatch._setup` reads static shader-sampled height textures for Dress route only, distinct from generated ImageTexture feet and DEM. `Fidelity.scan` normally loads `_diff`, `_nor`, `_arm` together (even when caller uses one).
2. Literal `Fidelity.scan/scan_material/wet_scan_material`, exact literal map-local `surface` and `paint` keys resolved by look spec; conditionally reached props may be bypassed. No speculative directory scan or group preloads.
3. `ScanTrees.meshes/_bark`: actual map-local tree route or `dress.wood` route with declared KINDS, bark tables, L0–3 and broad l1s leaves, knotted pine plate pair, all readonly direct texture loads; private imported GLB is NOT requested. Tree placement may be empty; a known candidate can thus remain unused and must be treated as optional. The `ScanTrees` memo retains meshes/material uniforms, not mutations to textures.
4. `ScanCover._material/_texture`: only exact literal `skin/spread/forms` aliases or guaranteed common `ScanDress._green` plus soil litter; stone arms only. CypressGround helper and TidalWorks helper are reached by confirmed builder calls. Weed procedural materials have no direct textures. `ScanHills.build` loads a known scan when configured DEM pair is present; the DEM is not requested.

For any unfamiliar dynamic path or new loader recipe, audit ownership and actual route before extending the generator. This generator intentionally does not enumerate all conditional JSON paint, kit, Igapo/Casimbu tree/sprays, imported GLB dependencies, UI/sky, model/fish or unrelated prop paths. Neither source closure nor available textures prove actual scene use, and the list is a hint; real first-visit Forward+ instrumentation may identify additional candidates for a later explicit audit. The source recipe checks fail if the known load shape changes; a new unrecognized dynamic route is excluded, not silently guessed.

Budget estimate: exact source width/height, no import downscale. For explicit mode=2, VRAM texture, S3TC remap on the Windows S3TC/BPTC export, conservatively use 16B per 4×4 block at every mip (BC1 actually smaller). Other supported LDR import modes use at least RGBA8 plus block-rounding tail. This estimates texture payload only, not driver allocator/padding, GPU residency, auxiliary views or renderer upload latency. Separate same-setting first/cold/revisit RTX tests measure load p95, total time and VRAM; asynchronous ResourceLoader requests may still queue GPU work.
