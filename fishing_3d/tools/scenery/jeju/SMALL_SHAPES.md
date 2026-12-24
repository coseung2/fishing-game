# Jeju small coastal geometry
This local Forward+ shape correction replaces the faceted high-density
shingle and missing/back-facing bucket geometry. Existing position/seed
64197, grit assignment i%3, .12*s centre offset, 45m cutoff, material,
colliders, cast tests, weather and water are unchanged. Only the scanned
branch uses JejuSmallShapes; the original lightweight gear and grit
remain on the fallback tier.

* Three independent weather-rounded basalt meshes: 12 sides, 5 internal
  rings, capped ends, 120 triangles each. Distinct low-frequency
  asymmetry and continuous authored normals, no chaotic high-frequency
  face displacement. Unit bounds roughly .79–1.08m before the exact old
  scale .05–.25m. This is a geometry-only replacement; existing scanned
  Basalt material and the original contact transform remain.
* Bucket: 16 individual closed tapered 10mm thick wood staves, bottom
  disk and two closed steel rings. The curved capped tubular handle
  has both ends embedded in the upper band and wall; no floating ends.
  Original translated centre, yaw .4, nominal 0.36m span, scanned
  lowest-ground settle sample radius and 95m visibility remain.
  Measured new AABB 0.238x0.3595x0.238m vs original longest .36m and
  width .2403m. Wood and iron use the existing scan assets rough_wood
  and rusty_metal_02 with local physical UV; no new LFS.
* Geometry headless test on Godot 4.6.1: `--headless --path fishing_3d
  -s tools/scenery/jeju/SmallShapesTrial.gd`. 7,159 checks,
  zero failures, including every quantized undirected shell edge
  exactly twice in opposite directions, clockwise front-face convention,
  positive outward signed volume, triangle limits, original bucket
  dimensions and both endpoints within wood/band.
* Triangles: three grit templates 120 each (versus preexisting
  detail2 sphere, actual count depends on the engine mesh), 384 wood and 1,296 iron for one bucket.

No inference from this test about RTX image quality, real walking,
frame times/p95 or VRAM. Local must inspect the fixed rear bucket crop,
near grit crop and original contact in the RTX image.
