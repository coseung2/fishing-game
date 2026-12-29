extends RefCounted
## Sanbit source-role adapter for B2. Never edits original nodes. Role and
## creation-order proof avoids collisions of Godot auto-renamed sibling names.
const LEAF := "res://maps/photoreal/TreeScan.gdshader"
const BARK := "res://maps/photoreal/TreeBark.gdshader"
const TREES := ["pine_a", "pine_b", "fir_a", "fir_b", "broad_a", "broad_b"]
const COVER := {"grass_medium_02": ["grass", "meadow"], "fern_02": ["fern"], "shrub_02": ["shrub"], "shrub_03": ["herb"], "weed_plant_02": ["dock"]}
static var _fixed_cache := {}

static func _fixed(path: String) -> bool:
	if not _fixed_cache.has(path):
		var cfg := ConfigFile.new()
		_fixed_cache[path] = cfg.load(path + ".glb.import") == OK and not bool(cfg.get_value("params", "meshes/generate_lods", true))
	return bool(_fixed_cache[path])

static func _shape(n: MultiMeshInstance3D) -> bool:
	if n == null or n.multimesh == null or not n.multimesh.mesh is ArrayMesh: return false
	var mm := n.multimesh
	return n.is_visible_in_tree() and not n.has_meta("trunk") and n.global_basis.is_equal_approx(Basis.IDENTITY) and n.visibility_parent == NodePath("") and n.material_overlay == null and n.transparency == 0.0 and mm.transform_format == MultiMesh.TRANSFORM_3D and mm.instance_count > 0 and mm.visible_instance_count in [-1,mm.instance_count] and not mm.use_colors and not mm.use_custom_data

static func _mat(n: MultiMeshInstance3D, index: int) -> Material:
	return n.material_override if n.material_override != null else n.multimesh.mesh.surface_get_material(index)

static func _number(mat: ShaderMaterial, key: String, fallback: float) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return fallback if v == null else float(v)

static func _tree_id(n: MultiMeshInstance3D, level: int) -> String:
	var chosen := ""
	if n.material_override != null: return ""
	for s in n.multimesh.mesh.get_surface_count():
		var m := _mat(n,s) as ShaderMaterial
		if m == null or m.shader == null or m.next_pass != null: return ""
		if m.shader.resource_path == BARK: continue
		if m.shader.resource_path != LEAF: return ""
		var tex := m.get_shader_parameter("colour") as Texture2D
		if tex == null: return ""
		var ending := "_l%d_color.webp" % level
		var path := tex.resource_path
		if not path.begins_with("res://assets/photoreal/trees/") or not path.ends_with(ending): return ""
		var id := path.get_file().trim_suffix(ending)
		if id not in TREES or (chosen != "" and id != chosen): return ""
		chosen = id
	return chosen if chosen != "" and _fixed("res://assets/photoreal/trees/"+chosen) else ""

static func _cover_mat(n: MultiMeshInstance3D) -> ShaderMaterial:
	if n.material_override != null or n.multimesh.mesh.get_surface_count() <= 0: return null
	var mat := _mat(n,0) as ShaderMaterial
	if mat == null or mat.shader == null or mat.shader.resource_path != LEAF or mat.next_pass != null: return null
	for s in n.multimesh.mesh.get_surface_count():
		if _mat(n,s) != mat: return null
	var tex := mat.get_shader_parameter("colour") as Texture2D
	if tex == null or not tex.resource_path.begins_with("res://assets/photoreal/understory/") or not tex.resource_path.ends_with("_color.webp"): return null
	var scan := tex.resource_path.get_file().trim_suffix("_color.webp")
	if not COVER.has(scan): return null
	for id: String in COVER[scan]:
		if not _fixed("res://assets/photoreal/understory/"+id): return null
	return mat

static func _window(n: MultiMeshInstance3D,b: float,e: float,layer: int) -> bool:
	return n.layers == layer and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and n.visibility_range_begin == b and n.visibility_range_end == e and n.visibility_range_begin_margin == 0.0 and n.visibility_range_end_margin == 0.0 and n.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

static func _ortho(b: Basis) -> bool:
	if minf(b.x.length(),minf(b.y.length(),b.z.length())) < 0.00001: return false
	return absf(b.x.normalized().dot(b.y.normalized())) <= .0001 and absf(b.x.normalized().dot(b.z.normalized())) <= .0001 and absf(b.y.normalized().dot(b.z.normalized())) <= .0001

static func _capture(n: MultiMeshInstance3D, poses: Array, family: String, lod: int, route: String) -> Dictionary:
	if not _shape(n) or poses.size() != n.multimesh.instance_count: return {}
	var mm := n.multimesh
	var mesh := mm.mesh
	var aabb := mesh.get_aabb()
	var packed := PackedFloat32Array()
	packed.resize(poses.size()*12)
	var bound := AABB()
	var ratio1 := 0.0
	var ratio2 := 0.0
	var invmin := 0.0
	var maxscale := 0.0
	for i in poses.size():
		if not poses[i] is Transform3D: return {}
		var t: Transform3D = poses[i]
		if not t.is_finite(): return {}
		var tr := t.basis.transposed()
		var basis := t.basis
		if not _ortho(basis):
			basis = tr
			if not _ortho(basis): return {}
		var scales := Vector3(basis.x.length(),basis.y.length(),basis.z.length())
		# Round outward to cover the accepted orthogonality tolerance.
		var lo := minf(scales.x,minf(scales.y,scales.z))*.9998
		var hi := maxf(scales.x,maxf(scales.y,scales.z))*1.0002
		var sy := t.basis.y.length()
		if lo < .00001 or not is_finite(hi): return {}
		ratio1=maxf(ratio1,sy/lo)
		ratio2=maxf(ratio2,sy*sy/lo)
		invmin=maxf(invmin,1.0/lo)
		maxscale=maxf(maxscale,hi)
		var v := [tr.x.x,tr.x.y,tr.x.z,t.origin.x,tr.y.x,tr.y.y,tr.y.z,t.origin.y,tr.z.x,tr.z.y,tr.z.z,t.origin.z]
		for j in 12: packed[i*12+j]=v[j]
		var box: AABB = t*aabb
		bound = box if i == 0 else bound.merge(box)
	var margin := 0.0
	var xz := Vector2(maxf(absf(aabb.position.x),absf(aabb.end.x)),maxf(absf(aabb.position.z),absf(aabb.end.z))).length()
	for s in mesh.get_surface_count():
		var mat := _mat(n,s) as ShaderMaterial
		if mat == null or mat.shader == null or mat.next_pass != null: return {}
		var h := _number(mat,"piece_height",10.0)
		if not is_finite(h) or h <= 0.0: return {}
		var b := .10
		var stiff := 5.0
		var flare := 0.0
		var shiver := 0.0
		if mat.shader.resource_path == LEAF:
			b=absf(_number(mat,"bend",.10))
			stiff=_number(mat,"stiffness",5.0)
			if _number(mat,"parting",0.0) != 0.0 or mat.get_shader_parameter("mirror_only") == true or _number(mat,"gaps",0.0) != 0.0: return {}
			shiver=.038
		elif route=="tree" and mat.shader.resource_path == BARK:
			flare=maxf(_number(mat,"flare",0.0),0.0)
		else: return {}
		if not is_finite(b) or not is_finite(stiff) or not is_finite(flare) or stiff <= 0.0: return {}
		var k := Vector2(3.265,1.061).length()*1.45*h*b/stiff # abs(gust)<=1
		var w := k*ratio1 + .4*k*k*ratio2 + (.077+shiver)*invmin + 2.1*flare*xz + .02
		margin=maxf(margin,w)
	if not is_finite(margin) or bound == AABB(): return {}
	var original_bound := n.custom_aabb if n.custom_aabb != AABB() else mm.custom_aabb
	if original_bound != AABB():
		if not original_bound.encloses(bound): return {}
		bound=original_bound
	return {"node":n,"name":str(n.name),"visible":n.visible,"source_mm":mm,"original_instance":n.get_instance(),"source_rid":mm.get_rid(),"source_bytes":packed.to_byte_array(),"mesh_rid":mesh.get_rid(),"mesh":mesh,"count":poses.size(),"stride":12,"colors":false,"custom":false,"surfaces":mesh.get_surface_count(),"center":aabb.get_center(),"radius":aabb.size.length()*.5+margin,"bound":bound.grow(margin*maxscale),"transform":n.global_transform,"scenario":n.get_world_3d().scenario,"layers":n.layers,"begin":n.visibility_range_begin,"end":n.visibility_range_end,"begin_margin":n.visibility_range_begin_margin,"end_margin":n.visibility_range_end_margin,"fade":n.visibility_range_fade_mode,"lod_bias":n.lod_bias,"extra_margin":n.extra_cull_margin,"gi_mode":n.gi_mode,"ignore_occlusion":n.ignore_occlusion_culling,"sorting_offset":n.sorting_offset,"sorting_use_aabb_center":n.sorting_use_aabb_center,"material":RID(),"family":family,"lod":lod,"routing":route}

static func collect(world: Node3D,max_batches: int=2147483647) -> Dictionary:
	_fixed_cache.clear()
	var rows: Array[Dictionary]=[]
	var skipped_shadow:=0
	var skipped_other:=0
	var instances:=0
	var kids:=world.get_children()
	for child in kids:
		if child is MultiMeshInstance3D and child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: skipped_shadow+=1
	var i:=0
	while i<kids.size():
		var first:=kids[i] as MultiMeshInstance3D
		if not _shape(first) or not first.has_meta("laid") or not first.get_meta("laid") is Array:
			i+=1
			continue
		var poses: Array=first.get_meta("laid")
		var family:=str(i)
		var group: Array[Dictionary]=[]
		if _window(first,0.0,27.0,4) and i+4<kids.size():
			var ids:Array[String]=[]
			var good:=true
			for j in 3:
				var node:=kids[i+j] as MultiMeshInstance3D
				var winds: Array[Vector2]=[Vector2(0,27),Vector2(27,92),Vector2(92,0)]
				if not _shape(node) or not _window(node,winds[j].x,winds[j].y,4) or node.global_transform!=first.global_transform or not node.has_meta("laid") or node.get_meta("laid")!=poses:
					good=false
					break
				var id:=_tree_id(node,j)
				if id=="" or (j>0 and id!=ids[0]):
					good=false
					break
				ids.append(id)
				var row:=_capture(node,poses,family,j,"tree")
				if row.is_empty():
					good=false
					break
				group.append(row)
			if good:
				var shade:=kids[i+3] as MultiMeshInstance3D
				var mirror:=kids[i+4] as MultiMeshInstance3D
				for proxy in [shade,mirror]:
					if not _shape(proxy) or proxy.global_transform!=first.global_transform or not proxy.has_meta("laid") or proxy.get_meta("laid")!=poses or proxy.multimesh.mesh!=group[2].mesh or proxy.multimesh.instance_count!=poses.size():
						good=false
						break
				if good:
					var sm:=shade.material_override as ShaderMaterial
					var mr:=mirror.material_override as ShaderMaterial
					good=shade.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and shade.layers==4 and shade.visibility_range_end==86.0 and sm!=null and is_equal_approx(_number(sm,"gaps",0.0),.47) and mirror.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and mirror.layers in [1,16384] and mr!=null and mr.get_shader_parameter("mirror_only") == true
			if not good: group.clear()
			if not group.is_empty():
				if rows.size()+group.size() <= max_batches:
					for row in group:
						rows.append(row)
						instances+=int(row.count)
				else: skipped_other+=group.size()
				i+=5
				continue
		elif first.layers==1 and first.visibility_range_begin==0.0 and first.visibility_range_end>0.0 and i+1<kids.size():
			var second:=kids[i+1] as MultiMeshInstance3D
			var near:=first.visibility_range_end
			var mat:=_cover_mat(first)
			if mat!=null and _shape(second) and not second.has_meta("laid") and _window(first,0.0,near,1) and second.visibility_range_end>near and _window(second,near,second.visibility_range_end,1) and _cover_mat(second)==mat and second.global_transform==first.global_transform and second.multimesh.instance_count==poses.size():
				var r0:=_capture(first,poses,family,0,"cover")
				var r1:=_capture(second,poses,family,1,"cover")
				if not r0.is_empty() and not r1.is_empty():
					if rows.size()+2<=max_batches:
						rows.append(r0)
						rows.append(r1)
						instances+=int(r0.count)+int(r1.count)
					else: skipped_other+=2
					i+=2
					continue
		skipped_other+=1
		i+=1
	# Runtime coverage: explicit names are only a lower bound after Godot
	# auto-renames colliding sibling names. Accepted roles include those
	# duplicates, and unverified laid objects are reported separately.
	var included := {}
	var coverage := {"selected_tree_nodes":0,"selected_cover_nodes":0,"selected_tree_instances":0,
		"selected_cover_instances":0,"selected_auto_named":0,"named_tree_nodes":0,
		"named_cover_nodes":0,"named_shadow_or_mirror":0,"unverified_laid_nodes":0,
		"named_unselected_by_reason":{}}
	for row in rows:
		var node: MultiMeshInstance3D = row.node
		included[node.get_instance_id()] = true
		var kind: String = str(row.routing)
		coverage["selected_"+kind+"_nodes"] += 1
		coverage["selected_"+kind+"_instances"] += int(row.count)
		if not str(node.name).begins_with("ScanTree_") and not str(node.name).begins_with("ScanCover_"):
			coverage.selected_auto_named += 1
	for child in kids:
		var node := child as MultiMeshInstance3D
		if node == null: continue
		var label := str(node.name)
		var named_tree := label.begins_with("ScanTree_")
		var named_cover := label.begins_with("ScanCover_")
		if named_tree: coverage.named_tree_nodes += 1
		if named_cover: coverage.named_cover_nodes += 1
		if label.begins_with("ScanTreeShade_") or label.begins_with("ScanTreeMirror_") or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and named_cover:
			coverage.named_shadow_or_mirror += 1
		if included.has(node.get_instance_id()): continue
		if not named_tree and not named_cover:
			if node.has_meta("laid"): coverage.unverified_laid_nodes += 1
			continue
		var reason := "role_unverified_or_limit"
		if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: reason = "original_shadow"
		elif node.multimesh != null and node.multimesh.mesh != null:
			var mat := _mat(node,0) if node.multimesh.mesh.get_surface_count()>0 else null
			if mat is ShaderMaterial and mat.shader != null:
				var shader_name: String=mat.shader.resource_path
				if shader_name != LEAF and shader_name != BARK: reason = "unsupported_material:"+shader_name.get_file()
			elif mat != null: reason = "hard_or_other_static_material"
		coverage.named_unselected_by_reason[reason] = int(coverage.named_unselected_by_reason.get(reason,0))+1
	return {"rows":rows,"skipped_shadow":skipped_shadow,"skipped_other":skipped_other,"source_instances":instances,"coverage":coverage}
