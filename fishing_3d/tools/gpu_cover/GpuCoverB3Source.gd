extends "res://tools/gpu_cover/GpuCoverB2Source.gd"
## B3 only accepts complete #415 finer tree families. No cover, far, proxy
## or legacy (92m) families. B2's WPO capture produces each cell envelope.
## A group is keyed by the COMPLETE three-tier mesh/material/render contract.
## All sources are retained and all three merged tiers have identical poses.
static func _fine_id(n: MultiMeshInstance3D, level: int) -> String:
	if n.material_override != null: return ""
	var chosen := ""
	for s in n.multimesh.mesh.get_surface_count():
		var m := _mat(n,s) as ShaderMaterial
		if m == null or m.shader == null or m.next_pass != null: return ""
		if m.shader.resource_path == BARK: continue
		if m.shader.resource_path != LEAF: return ""
		var tex := m.get_shader_parameter("colour") as Texture2D
		if tex == null: return ""
		var path := tex.resource_path
		var matched := ""
		for id: String in TREES:
			var paint := "l0" if level == 0 else ("l1s" if id.begins_with("broad") else "l0") if level == 1 else "l1"
			if path == "res://assets/photoreal/trees/%s_%s_color.webp" % [id,paint]: matched = id
		if matched.is_empty() or (not chosen.is_empty() and chosen != matched): return ""
		chosen = matched
	return chosen if not chosen.is_empty() and _fixed("res://assets/photoreal/trees/"+chosen) else ""

static func _render_key(row: Dictionary) -> Array:
	var n: MultiMeshInstance3D = row.node
	var materials := []
	for s in row.surfaces:
		materials.append(_mat(n,s).get_rid().get_id())
	# Actual RID identities, not names or species alone. The original
	# instance parameters are unsupported and excluded below.
	return [row.mesh_rid.get_id(), materials, row.scenario.get_id(), row.layers, row.begin,
		row.end, row.begin_margin, row.end_margin, row.fade, row.lod_bias,
		row.extra_margin, row.gi_mode, row.ignore_occlusion, row.sorting_offset,
		row.sorting_use_aabb_center]

static func _static_shape(n: MultiMeshInstance3D) -> bool:
	if not _shape(n) or n.global_basis != Basis.IDENTITY or n.basis != Basis.IDENTITY: return false
	# Any per-instance shader uniform, material override/overlay, custom
	# visibility/fade or nonstandard render path invalidates exact grouping.
	for prop in n.get_property_list():
		if str(prop.name).begins_with("instance_shader_parameters/") and n.get(prop.name) != null:
			return false
	return true

static func world_bytes(local_bytes: PackedByteArray, origin: Vector3) -> PackedByteArray:
	# Same single float32 translation sum as original GPU MODEL_MATRIX.
	# Nine basis words are copied raw, including signed zero. No dedupe.
	var result := local_bytes.duplicate()
	for i in range(0,result.size(),48):
		result.encode_float(i+12,result.decode_float(i+12)+origin.x)
		result.encode_float(i+28,result.decode_float(i+28)+origin.y)
		result.encode_float(i+44,result.decode_float(i+44)+origin.z)
	return result

static func _merge_rows(rows: Array[Dictionary], id: String, family: String, lod: int) -> Dictionary:
	var group := rows[0].duplicate()
	var records := PackedByteArray()
	var bound := AABB()
	var names: Array[String] = []
	var members: Array[Dictionary] = []
	var radius := 0.0
	var count := 0
	for row in rows:
		var xf: Transform3D = row.transform
		records.append_array(world_bytes(row.source_bytes,xf.origin))
		var box: AABB = row.bound
		box.position += xf.origin
		bound = box if count == 0 else bound.merge(box)
		radius = maxf(radius,row.radius)
		count += int(row.count)
		names.append(str(row.node.name))
		members.append(row)
	group.source_bytes=records
	group.count=count
	group.bound=bound.grow(maxf(.001,2e-6*maxf(bound.position.abs().length(),bound.end.abs().length())))
	group.radius=radius
	group.transform=Transform3D.IDENTITY
	group.members=members
	group.member_names=names
	group.name="B3_"+family+"_"+str(lod)
	group.family=family
	group.species=id
	group.lod=lod
	group.route_lod=true
	group.draw_begin=0.0
	group.draw_end=0.0
	group.lod_limits=Vector2(0,27) if lod==0 else Vector2(27,60) if lod==1 else Vector2(60,0)
	group.routing="tree"
	return group

static func collect_b3(world: Node3D, max_families: int = 2147483647) -> Dictionary:
	_fixed_cache.clear()
	var coverage := {"selected_tree_nodes":0,"selected_physical_trees":0,
		"selected_lod_slots":0,"selected_families":0,"merged_families":0,
		"groups":0,"legacy_families":0,"unproved_families":0,
		"selected_auto_named":0,"original_shadow":0,"named_tree_nodes":0}
	var result: Array[Dictionary] = []
	if world.global_transform != Transform3D.IDENTITY:
		return {"rows":result,"coverage":coverage}
	var kids := world.get_children()
	var families := {}
	for child in kids:
		if child is MultiMeshInstance3D:
			if str(child.name).begins_with("ScanTree_"): coverage.named_tree_nodes += 1
			if child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: coverage.original_shadow += 1
	var i := 0
	while i+4 < kids.size():
		var first := kids[i] as MultiMeshInstance3D
		if not _static_shape(first) or not _window(first,0,27,4) or not first.has_meta("laid") or not first.get_meta("laid") is Array:
			i+=1
			continue
		var second := kids[i+1] as MultiMeshInstance3D
		if second != null and _window(second,27,92,4):
			coverage.legacy_families+=1
			i+=1
			continue
		var poses: Array=first.get_meta("laid")
		var triple: Array[Dictionary]=[]
		var species := ""
		var good := true
		var windows := [Vector2(0,27),Vector2(27,60),Vector2(60,0)]
		for level in 3:
			var n := kids[i+level] as MultiMeshInstance3D
			if not _static_shape(n) or not _window(n,windows[level].x,windows[level].y,4) or n.global_transform != first.global_transform or not n.has_meta("laid") or n.get_meta("laid")!=poses:
				good=false
				break
			var id := _fine_id(n,level)
			if id.is_empty() or (level>0 and species!=id):
				good=false
				break
			species=id
			var row := _capture(n,poses,str(i),level,"tree")
			if row.is_empty():
				good=false
				break
			triple.append(row)
		if good:
			var shade:=kids[i+3] as MultiMeshInstance3D
			var mirror:=kids[i+4] as MultiMeshInstance3D
			for proxy in [shade,mirror]:
				if not _shape(proxy) or proxy.global_transform!=first.global_transform or not proxy.has_meta("laid") or proxy.get_meta("laid")!=poses or proxy.multimesh.instance_count!=poses.size():
					good=false
					break
			if good:
				var sm:=shade.material_override as ShaderMaterial
				var mr:=mirror.material_override as ShaderMaterial
				# #415 shade & mirror use OLD L2, not finer main L2!
				good=shade.multimesh.mesh==mirror.multimesh.mesh and shade.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and shade.layers==4 and shade.visibility_range_end==86.0 and sm!=null and is_equal_approx(_number(sm,"gaps",0.0),.47) and mirror.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and mirror.layers in [1,16384] and mr!=null and mr.get_shader_parameter("mirror_only")==true
		if not good or coverage.selected_families>=max_families:
			coverage.unproved_families+=1
			i+=1
			continue
		var key: Array=[species]
		for row in triple: key.append(_render_key(row))
		var encoded := var_to_str(key)
		if not families.has(encoded): families[encoded]={"species":species,"tiers":[[],[],[]]}
		for level in 3:
			var row: Dictionary=triple[level]
			families[encoded].tiers[level].append(row)
			coverage.selected_tree_nodes+=1
			coverage.selected_lod_slots+=int(row.count)
			if not str(row.node.name).begins_with("ScanTree_"): coverage.selected_auto_named+=1
		coverage.selected_physical_trees+=poses.size()
		coverage.selected_families+=1
		i+=5
	var family_index:=0
	for key in families:
		var f: Dictionary=families[key]
		var family := str(f.species)+"_"+str(family_index)
		for level in 3:
			var cells: Array[Dictionary]=[]
			cells.assign(f.tiers[level])
			result.append(_merge_rows(cells,f.species,family,level))
		family_index+=1
	coverage.merged_families=family_index
	coverage.groups=result.size()
	return {"rows":result,"coverage":coverage}
