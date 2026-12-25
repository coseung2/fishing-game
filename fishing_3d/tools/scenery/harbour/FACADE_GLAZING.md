# Solbaram r16 building/boat joinery
Exact candidate base 65e0de73eee9fdad71adaed70f04b46e111d36f4.
Only map-specific facade tools, Harbour building and boat joinery, and
EstuaryBreakwater material/batch dispatch. No RNG, building/boat pose,
hull, collision, cast/walk, shared Props/WaterReal/Basalt or LFS changes.
Individual 12mm pane closed solids with varied linear tints, face frames
and narrow seals, opaque dark backing, actual recess. Glass is opaque
reflective material, not transmissive interior/refraction. Facade wall
3.50m local plane, glass 3.299–3.311m (about 19.5cm recess); two panes per
window, separate jamb/drip sill. AC bracket and selected rain-pipe
clamps have localized rusty metal scan; rest equipment remains.
Wheelhouse has ten independently closed panes in four side groups,
white frame, dark matte gasket, and two windscreen wiper assemblies.
Existing boat shell/deck/machinery remains as-is.
Actual Godot 4.6.1 headless fixture: 1,348 checks, zero errors, each pane
positive signed closed volume and opposed edges; 2x house and 10x boat.
Map parser check-only exit0. Source comparison original Harbour RNG
calls identical in order, 59/59. No actual RTX/refraction/frame-time
claim. Local review same fixed berth/camera as prior r16. Check panes,
frame contact, boat cabin roof/belt, sill, lighting, actual PBR exterior.
Replay: godot --headless --path fishing_3d --script
res://tools/scenery/harbour/FacadeGlazingTrial.gd
