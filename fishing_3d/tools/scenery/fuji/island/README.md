# Fuji shrine island — visual-only finish

The original 7.5 m mound is clipped to a level 1.2 m plateau. Its coarse 1.1 m rendered triangles differ from analytic height by as much as 2.87 m at the submerged edge; do not use the analytic height for rock placement. The original color function classifies the island as lakebed before checking island membership (all 1,101 inspected 0.4 m samples). These defects are fixed visually, without editing the game height, shore, collisions, cast rules or shared ground functions.

- Call after the original 26 construction RNG rolls in shrine_island(): scanned branch calls FujiIsland.add(self, rocks), fallback retains boulders. Original logical shrine/bridge/torii and walk surface remain intact.
- Original rendered triangles and normals form a separate patch offset by just 3 mm; the occupied ground, bridge landing and shrine foundation do not get a new collision surface. Island-only GroundPatch tint field matches the forest soil and intentional gravel approach (not underwater bed); other texels unmodified.
- Dedicated PBR shader samples the existing CC0 Poly Haven forest_leaves_02, dark_rock and sandy_gravel albedo/normal/ARM scans at metre scale. World triplanar bump detail; damp dark rock around the irregular shore, dry soil with gravel lane, low dielectric specular. Below-water fragments clipped only in reflected-camera pass.
- Closed RockKit geometry (seven deterministic variant seeds) follows the *actual* rendered triangle support. Preserve original angular/size rolls as candidate inputs then use private seed 37762931 for spatial clusters. No cast radius increases: every stone stays within original island cast exclusion 9m, avoids bridge/shrine/torii and path; no new collider. Selected visual stones need RTX contact and silhouette inspection.
- No new binary assets; existing source and hashes already recorded in assets/photoreal/SOURCES.md.

Run Godot 4.6.1:
```
godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/fuji/island/IslandTrial.gd
```
Check same spawn_right and bridge 1080p views, close shoreline traversal and reflection in Windows Forward+. Structural tests do not constitute visual approval.
