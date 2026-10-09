# Terrain atlas mismatch

- Date: 2026-10-03, Asia/Seoul (KST).
- Symptoms: large water and land areas rendered as repeating road stripes/checkerboards; shoreline accents rendered unrelated terrain.
- Impact: the playable starting map was visually unreadable despite successful file-load/snapshot smoke markers.
- Evidence: `fishery_overworld_tilemap_v29.json` declares `water_a=7`, `deep_water_a=9`, and the legacy 32-slot semantic table. It assigned every layer to v08, whose slots 7 and 9 are road tiles. The renderer returns IDs 0–31 unchanged, so it does not convert the incompatible schema. `shore_transition_tiles` also retained four-column shoreline indices while selecting the eight-column terrain texture.
- Response: rebound the base/ground/transition/detail layers to the matching v07 raster atlas, and the shoreline layer to `map_shore_transition_tiles_v02.png`. Geometry, collision, props, spawn, and the 256×144 map were preserved.
- Verification: `reports/repaired_map_20261003/02_map.png` shows water and pier tiles back in their correct semantic regions. A separate unresolved issue remains: nearest-neighbor map enlargement repeats edge tiles across wide strips. Full visual acceptance is still open.
- Prevention: atlas selection must match the semantic table and layer-specific indices; a successful snapshot save is not visual acceptance.
