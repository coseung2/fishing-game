# Casimbu r18 afloat hull water contact — RTX HOLD
Exact parent 2639c65a1668be523aa444bf47d000682fd5d3f7. Only local
CanoeWood.gdshader overlay and tests/documentation. Original map, mesh,
float amount .5, root (13.2,0,9), yaw .4, visual height −.07m, bank,
cast/collision, rope, RNG and material inputs unchanged. Actual river
swell=0, water plane y=0. World-space local hull uses 3–6cm damp film
above datum, restrained meniscus contrast below actual intersection,
faint algae below −.005m, never alters beached or other part kinds.
Original mirror discard preserved. No geometry lowering or added
refraction, no shared shader or new LFS.
Godot4.6.1 actual imported mesh: 27 independent published float
envelope extreme transforms. Keel −.249…−.170m, 220–229 crossing
triangles and total intersection length10.49849–10.58680m. Nominal
−.205m/+ .332m, length10.560676m. Actual imported outer hull 1,325
unique vertices, 2,496 triangles. Numerical material response and
mesh/resource tests 280,512/280,512; old CanoeTrial 62/62 passing.
This is headless math/geometry + resource loading, not real GPU
shader compile or rendered verification. Local RTX same canoe_edge
ROI710–1230,505–580, waterline follows visible hull movement,
no glowing stripe, no missing mirror, no apparent hovering, no
p95 regression. Test both calm and movement. Do not lower boat.
Replay: Godot --headless --path fishing_3d --script
res://tools/scenery/casimbu/CanoeContactTrial.gd and original CanoeTrial.gd.
