extends RefCounted
## Partition the original #2970 surface; never resample a seam, recompute a
## normal, paint a tile independently or change triangle diagonals.
const Index := preload("res://maps/dala_sunset/GeoTileIndex.gd")

static func index_for(meta: Dictionary) -> Index:
	var radius := (int(meta["size"]) - 1) >> 1
	return Index.new({"map_id": meta.id, "geo_version": 1, "origin_easting_m": meta.e0,
		"origin_northing_m": meta.n0, "source_step_m": meta.cell, "cells_per_tile": 12,
		"vertex_min_e": -radius, "vertex_max_e": radius, "vertex_min_n": -radius, "vertex_max_n": radius})

static func partition(land: MeshInstance3D, index: Index) -> void:
	var src: Array = land.mesh.surface_get_arrays(0)
	var whole := ArrayMesh.new()
	var old_body := land.get_child(0) as StaticBody3D
	# Bodies are parented only after the full partition is ready.
	var bodies: Array[StaticBody3D] = []
	var lo := index.tile_of(index.from_local(Vector3(index.source_min_e * index.source_step_m, 0, -index.source_min_n * index.source_step_m), ""))
	var hi := index.tile_of(index.from_local(Vector3(index.source_max_e * index.source_step_m, 0, -index.source_max_n * index.source_step_m), ""))
	for tn in range(lo.y, hi.y + 1):
		for te in range(lo.x, hi.x + 1):
			var tile := Vector2i(te, tn)
			var bounds := index.vertex_bounds(tile)
			var width := int(bounds.max_e) - int(bounds.min_e) + 1
			var rows := int(bounds.max_n) - int(bounds.min_n) + 1
			var positions := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			var tris := PackedInt32Array()
			var faces := PackedVector3Array()
			for row in rows:
				for col in width:
					var i: int = index.sample_ref(tile, col, row).source_index
					positions.append(src[Mesh.ARRAY_VERTEX][i])
					normals.append(src[Mesh.ARRAY_NORMAL][i])
					colors.append(src[Mesh.ARRAY_COLOR][i])
					if row > 0 and col > 0:
						# Remap the six original indices, preserving their winding.
						var stride := index.source_max_e - index.source_min_e + 1
						var nw := i - stride - 1
						@warning_ignore("integer_division")
						var first := ((nw / stride) * (stride - 1) + (nw % stride)) * 6
						for k in 6:
							var delta: int = src[Mesh.ARRAY_INDEX][first + k] - nw
							@warning_ignore("integer_division")
							var local_i := (row - 1 + delta / stride) * width + col - 1 + delta % stride
							tris.append(local_i)
							faces.append(positions[local_i])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = positions
			arr[Mesh.ARRAY_NORMAL] = normals
			arr[Mesh.ARRAY_COLOR] = colors
			arr[Mesh.ARRAY_INDEX] = tris
			whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var body := StaticBody3D.new()
			body.name = "Tile_%d_%d" % [te, tn]
			body.set_meta("tile", tile)
			body.collision_layer = old_body.collision_layer
			body.collision_mask = old_body.collision_mask
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			body.add_child(collider)
			bodies.append(body)
	land.mesh = whole
	land.remove_child(old_body)
	old_body.free()
	for body in bodies:
		land.add_child(body)
