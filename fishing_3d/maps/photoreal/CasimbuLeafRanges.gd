extends RefCounted
## Static Casimbu leaf submission bounds. The shared shader uses the root's
## distance to each viewport camera; Godot HLOD uses the mesh AABB center.
## Triangle inequality gives a conservative sphere radius connecting the two.
## No process callback, per-frame uploads, pose changes, texture/leaf edits.
const SUBTILE := 12.0
const GUARD := .25

static func partition(poses: Array) -> Dictionary:
	# Only split dense expensive batches, preserving each complete transform.
	# Small batches are cheaper as one draw than four separate draws.
	var groups := {}
	for pose: Transform3D in poses:
		var k := Vector2i(floori((pose.origin.x+12.0)/SUBTILE),floori((pose.origin.z+12.0)/SUBTILE))
		if not groups.has(k): groups[k]=[]
		groups[k].append(pose)
	return groups

static func bounds_for(mesh: Mesh, poses: Array) -> AABB:
	var result := AABB()
	var box := mesh.get_aabb()
	for i in poses.size():
		var b: AABB = (poses[i] as Transform3D)*box
		result = b if i==0 else result.merge(b)
	return result

static func limits(bounds: AABB, poses: Array, reach: Vector4) -> Vector2:
	var center := bounds.get_center()
	var radius := 0.0
	for pose: Transform3D in poses:
		radius = maxf(radius, pose.origin.distance_to(center))
	# If any root is shader-visible, d(center,camera) is necessarily within
	# this range. The additional .25 m covers floating-point boundaries.
	return Vector2(maxf(0.0,reach.x-reach.y-radius-GUARD) if reach.x>=0.0 else 0.0,
		reach.z+reach.w+radius+GUARD if reach.z>=0.0 else 0.0)

static func configure(node: MultiMeshInstance3D, poses: Array, reach: Vector4) -> void:
	if poses.is_empty(): return
	var box := bounds_for(node.multimesh.mesh,poses)
	# Keep full exact geometry bound; the camera and mirror use their own
	# HLOD range around this same center, with no runtime uploads.
	node.multimesh.custom_aabb = box
	var range_m := limits(box,poses,reach)
	node.visibility_range_begin = range_m.x
	node.visibility_range_end = range_m.y
