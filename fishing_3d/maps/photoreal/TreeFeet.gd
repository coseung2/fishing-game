extends RefCounted
## Seats scanned trees (ScanTrees) in ground that slopes: a trunk stands by the
## lowest soil its spread roots reach, so no cut edge of them shows downhill.

const Trees := preload("res://maps/photoreal/ScanTrees.gd")
## How wide each butt is in its mesh, and how far out the bark shader swells it
## into roots (TreeBark's flare, about where the soil meets it).
const BUTT := {"pine_a": .157, "pine_b": .184, "broad_a": .10, "broad_b": .56, "fir_a": .16, "fir_b": .16}
const SWELL := 2.6
## The swell is widest over the lowest .3 m of a trunk: all that goes under.
const ROOTED := .36
## On a steep bank a trunk goes no deeper than this at its middle.
const DEEPEST := 1.4


## Lets the poses of one kind down. They are as ScanTrees.plant() takes them.
static func seat(world, id: String, poses: Array, turning := 0.0) -> void:
	if poses.is_empty() or not BUTT.has(id): return
	Trees.meshes(world, id, turning)
	for i in poses.size():
		var t: Transform3D = poses[i]
		var wide := float(BUTT[id]) / Trees.height(id) * t.basis.x.length() * SWELL
		var low := INF
		for k in 8:
			var way := Vector2.from_angle(k * TAU / 8.0) * wide
			low = minf(low, world.drawn_height(t.origin.x + way.x, t.origin.z + way.y))
		t.origin.y = maxf(low, world.drawn_height(t.origin.x, t.origin.z) - DEEPEST) - ROOTED
		poses[i] = t
