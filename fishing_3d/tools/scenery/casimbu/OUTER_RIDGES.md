# Casimbu — shield hills, outer visual field

The authored ground ends at X/Z ±110m, but the original gallery forest extends to ±120m and original terrain elevation is capped at 26m (26.9m upstream). Therefore some distant trees had no rendered soil under them, and the skyline was cut into flat straight surfaces. First old ridge begins around radius 200m, so it cannot solve that gap. This module connects the playable terrain to the existing mountains without modifying the original logical heightfield.

- Visual-only 2m Cartesian grid, 221² points; retain complete cells strictly beyond radius 86m (player walk radius 78m), to ~216m. 10×10 spatial tiles with actual triangles, consistent normals and clockwise front faces. The new land starts under original land, lifts organically above the capped plane, and descends below the first original mountain before the outer edge. The original river's drainage is closed gradually beyond its authored water plane, not left as an unrendered channel. No added physics body. Original ridge calls are unchanged.
- PBR reuses existing attributed Poly Haven CC0 forest_leaves_03 and dark_rock albedo/normal/ARM scans. Dedicated shader only; low dielectric specular, multi-scale terrain shading and triplanar world bump, slope-dependent substrate, existing rain and physical fog. Underwater fragments clipped only in the reflected camera. No foliage texture cards or new binary assets. The visual field is artistic, not surveyed terrain.
- Same two real diagonal triangles are used by support_y, with original drawn terrain chosen wherever it remains higher inside ±110m. Original gallery X/Z, scale, yaw, construction RNG, collisions, and cast/height methods remain unchanged. Root base is buried 0.40m, and the unchanged CasimbuTrees interface supplies Local with exact per-instance transforms and leaf sockets. Optional extra far anchors use private seed 52817901 and lie outside original tree domain ±120m. Include them only with Local's species foliage assembly. No leaves authored here.

## Hook in CasimbuRiffle.gd

After terrain and weather (before forest()):
```gdscript
if scanned: _outer_ridges=CasimbuOuterRidges.add(self)
```
Store _outer_ridges on the map (untyped or RefCounted). In scanned forest branch, preserve old RNG and original solid() calls:
```gdscript
if _outer_ridges!=null:
    var rooted:Array=_outer_ridges.seat(self,crowns_at)
    rooted.append_array(_outer_ridges.outer_forest(self)) # only if approved; Local attaches leaves
    CasimbuTrees.gallery(self,rooted,_outer_ridges.seat(self,tall))
else:
    CasimbuTrees.gallery(self,crowns_at,tall)
```
No collision/shore/height modifications.

Godot 4.6.1 structural trial:
```
godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/casimbu/OuterRidgeTrial.gd
```
Geometry, root position/coverage, camera projection and conservative full wood triangle estimates are independent of actual RGB and GPU timing. Repeat exact RTX fixed 11 views, especially spawn/left/pedral/upstream upper-right. Local must attach foliage before aesthetic judgment.
