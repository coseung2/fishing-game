# Caddo Lake: a low flooded woodland, not a mountain ring

Forward+ only. This is the distant setting of `cypress_bayou`. It changes neither the playable lake, water elevation nor the 110 original tree obstacles. Its three inputs total 4,617,674 bytes before import. There is no network fetch in the game.

## What the photographs changed

The summer photographs **B/C/D/E/H** in [the map reference](../../../../../docs/references/cypress_bayou.md) are visual references, not distributable game textures. They show flooded trees with open water between their trunks, flattened or uneven cypress crowns, emergent individuals and a greener, sometimes almost blue reflection in open water. The uniformly warm brown sky multiplier and a continuous distant hill did not convey this. The new skyline has real gaps between trunks and branches, a more distant stand behind the openings and no mountain cones. At E's cast-channel centreline, the nearest band's **closest tree centre is 24.38 m sideways**; branches can reach inward. We did not cut a new channel through the playable map.

## Terrain and species sources

- USGS [3DEP Elevation ImageServer](https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer), [source/use terms](https://www.usgs.gov/3d-elevation-program/about-3dep-products-services): 257×257 Float32, 3DEP bare-earth elevations, unrestricted USGS data. EPSG:3857 crop `(-10477900,3856469,-10476222,3858147)` around photo E's geotag, approximately 1.41 km on site. The service may change its TIFF metadata; pin the decoded little-endian elevation values, SHA256 `dd2baac428a580eb88fa19f83d707c7eece934ab98b7b89afe0c09cdcb57f48e`. The initially acquired TIFF was 591,042 bytes, SHA256 `49ab41f03fea3ae687f8edc6e3934d1977368c748202579b95f86a798d5c7418`. Relative datum **51.638 m** is an artistic local reference, not a lake-level or bathymetry measurement.
- The 8-bit height encoding gives 3.125 cm intervals, with no sRGB conversion (`Image` importer). The game's photographic crop is **704 m wide**, approximately **½ horizontal scale**, with the original relative elevation in metres. Nothing inside the existing ±100 m square changes. Each of its four edges is joined at every integer metre. Between 100 and 149 m the existing game's high margins (including southern corners) fade into the survey. The surveyed area beyond has about 0.19–6.9 m of relief above the game water; the combined border can reach 26.1 m where the unmodified existing map is already high.
- [Texas Parks and Wildlife: Caddo Lake Nature](https://tpwd.texas.gov/state-parks/caddo-lake/nature/). Swamp shelves preferentially have bald cypress and water tupelo; natural levees have water oak; higher ground has oak/loblolly pine. Locations and branch shapes are deterministic art direction, not a field census. Existing licensed wood/leaf atlas textures (`nature/cedar_*`, `oak_*`, `pine_*`) colour the closed meshes; they are tonal relatives, not scans of these exact Caddo individuals. Sill uses existing `mud_forest` colour, normal and ARM.
- The branch/crown mesh topologies were made for this map; no outside tree mesh. Trunks have basal flares with asymmetric leaders; interleaved sprays have length, width, depth and pointed/lobed ends. The material never cuts out leaf cards. Far detail prints the split crowns instead of hidden billboards. Individual tree forms use seed `184922 + 379 × kind`; grove placement uses private seed **184924** with no effect on gameplay RNG. Details are fixed per stand, so the reflected trees cannot pop when the player moves.

| Species | instances | triangles in grove/far mesh |
|---|---:|---:|
| Bald cypress | 279 | 1514 / 538 |
| Water tupelo | 117 | 1370 / 478 |
| Water oak | 91 | 1658 / 538 |
| Loblolly pine | 51 | 1370 / 478 |

538 tree instances: 127 / 173 / 238 in the three depth bands, 121 grove and 417 far. **395,936 tree triangles across the entire 360° landscape**; 16,000 in the four investigated terrain quadrants. Eight azimuth sectors × species × detail become **52 nonempty MultiMeshes**. All far shapes contribute to the real mirror on layer 1. They do not participate in the local shadow map or physics. Draw submissions depend on player frustum and reflection visibility; these totals are not frame timings.

## Light and water

- Photographic sky: [Autumn Field (Pure Sky)](https://polyhaven.com/a/autumn_field_puresky), Sergej Majboroda (original), Jarod Guest (sky edits), [Poly Haven CC0](https://polyhaven.com/license). Reuse only the cleaned sky: no field, baked tree or other-site shoreline. It has a blue/hazy horizon with fair-weather cloud, **not** photo E's towering feature cloud or documentation of summer weather in Texas. It was selected over a flatter, diffused panorama and a higher sun that disagreed with the evening reference. HDR RGBE maximum in the upper hemisphere: pixel centre **(1230.5,346.5)** / 2048×1024; elevation **29.0918°**, texture angle **216.2988°**.
- [Godot 4.6.1 sky projection](https://github.com/godotengine/godot/blob/4.6.1-stable/servers/rendering/renderer_rd/shaders/environment/sky.glsl#L204-L213) projects `atan2(direction.x, -direction.z)` after [inverse sky orientation](https://github.com/godotengine/godot/blob/4.6.1-stable/servers/rendering/renderer_rd/environment/sky.cpp#L1408-L1414); [PanoramaSkyMaterial](https://github.com/godotengine/godot/blob/4.6.1-stable/scene/resources/3d/sky_material.cpp#L446-L451) samples it directly. At native dusk `(pitch=-29.0918°, yaw=-96°)` the sun-facing vector points to 276° from north; the HDR rotates **−59.70117°**. A map-local compass follows the existing clock's actual light rotation and adjusts the local weather-sky glow direction. The distant and near woods pick up the same neutral-warm sun; blue skylight and muted green reflected ambient preserve separation. No global weather settings, night multiplier, shared materials or shared shaders are changed.
- Water itself absorbs blue more strongly than red/green; in the shade the water is tea/olive, while the reflection of open sky is not forced brown. The local instance of `WaterReal` uses `lake=1.85`, `absorb=(.36,.41,.80)`, `silt=.54`, `refraction=.075`, `mirror_wobble=.022`, `roughness=.072`. No measured water chemistry is implied. Shoreline limits, weather-driven rain, casting and swim/walk criteria are unchanged.

## Integration

1. In the map's `_photoreal_air(env, o)`, call `super._photoreal_air(env, o)`, **then** `CypressRidges.sky(self, env, o)`. This has to precede `WeatherLook.setup` so it captures the real HDR instead of the old painted sky.
2. After `weather(air)`, call `CypressRidges.water_finish(water)` and `CypressRidges.build(self)` if scanned, **instead of** the abstract ridge call. Leave the original fallback untouched when not scanned.
3. Map-only JSON recommendations: `mirror_clip=true` at top level; in `air`, retain `base_period=dusk`, use `agx=true, sun_energy=1.68, sky_energy=1.00, bayou_bounce=1.48, exposure=1.35, contrast=1.04, saturation=.97, vfog=.00018, fog=.0023, haze=.35, fill=.83, bloom=.10`. Water `clarity=.27, murk=.73, shore_fade=1.35, shore_foam=.06, wave_strength=.58`, `deep=[.102,.117,.075], shallow=[.205,.221,.142], reflect_far=[.84,.87,.89], reflect_near=[.58,.61,.55]`. Grade from the actual player-camera frames rather than treating these as a visual certification.

## Reproduce and test

From `fishing_3d`, with Python 3.10+, Pillow, NumPy and Godot 4.6.1:
```bash
python3 tools/scenery/cypress/ridges/bake.py --cache /path/to/caddo-source
python3 tools/scenery/cypress/ridges/bake.py --cache /path/to/caddo-source --offline --check --audit
godot --headless --path . --import
godot --headless --audio-driver Dummy --path . --script res://tools/scenery/cypress/ridges/validate.gd
# This second command requires real integration in CypressBayou.gd, not just copied assets.
godot --headless --audio-driver Dummy --path . --script res://tools/scenery/cypress/ridges/map_smoke.gd
```

| Output | bytes | SHA-256 |
|---|---:|---|
| `caddo_bare_earth.png` | 25,454 | `44042225452a55512e3249dcbdbb37705e58add57d7dd917e6b2c51153b04319` |
| `bottomland_forms.glb` | 217,484 | `e916b5594641e03f90165a6a20b1f46d1dd77a7c57c4b97cef4c3ebe41feb4aa` |
| `autumn_field_puresky_2k.hdr` | 4,374,736 | `c54d0b38c90417419f83ed695c56f47675565536b0d3aa9a023a7472a70ed844` |

The audit checks orientation, nondegenerate area, closed edges and positive signed volume of each one of **246** separate trunk/branch/foliage solids across eight meshes. Godot structural test: distance of nearest centre from origin 106.72 m; minimum anchor Y +0.120 m; zero seam error at 804 shared samples; deterministic transform digest `dd4bdff84385f0ef3b6ad7333d39afc92ca0946e3cfebed9be5ea478dc07ef68`. The two-map headless integration compares **1,849 cast positions and corresponding terrain/shore samples**, all 110 inherited tree obstacles, spawn/reset and walk radius against pinned `24d748d6`; checks native dusk and dawn/rain, ground mirror clip, and the actual HDR and water material. This validates data and logic, not pixels or frame time.

**RTX gate remains open.** Capture the fixed (i) pier down-channel, (ii) opposite shaded bank and board-house view, (iii) west/east shoreline at a grazing angle and (iv) same framing in rain. Check that the reflected treeline follows the real crowns when sidestepping, that open water reflects blue sky against tea-green shade, and that the irregular low wooded horizon never looks like a mountain, repetitive cone row or dark featureless strip. Use the fixed 11-view walk set and real RTX 1080p p95/VRAM before visual or performance approval.
