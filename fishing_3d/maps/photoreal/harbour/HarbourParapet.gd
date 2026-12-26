extends RefCounted
## Authored sea-side parapet, only the western primary cast (seed 13).
## Caller supplies Harbour.cast's real rounded-block report. Retain all raw
## structural positions and hash ordering; visually level the imported skin.
## No collision objects, terrain, cast rules, camera-position exceptions, or RNG.
const ROOT := "res://assets/photoreal/harbour_parapet/"
const DETAIL_SHADER := "res://maps/photoreal/harbour/HarbourParapetDetail.gdshader"
const IDS := ["cast_joint", "spall_rebar", "drain_stain", "mortar_patch", "marine_band", "mixed_weather"]
const TAGS := ["concrete", "oxide", "bio"]
const WIDTH := .92
const HEIGHT := 1.52
const LENGTH := 7.5
## Existing structural datum of the western seed-13 cast; only its visible
## imported skin is levelled. The original pose/report still drives the hash.
const AXIS_X := -2.25
const CENTRE_Y := 2.46
const VISIBLE_GAP := .018
## Pinned Wear.joint_fill subtracts 12mm per side, then _fill_box insets 10mm.
## Reducing the input by 56mm gives a true 50mm recessed backing surface.
const BACKER_WIDTH := WIDTH - .056
const BACKER_HEIGHT := HEIGHT - .056
## Generic real-viewer LOD distance, not a review camera location or a spot id.
## Both envelopes are identical and transitions use the 2 m dithered LOD_FADE below.
const NEAR_DISTANCE := 34.0
## Dithered LOD overlap: 2 m fade with the boundary shifted outward, so no
## stipple ever appears inside the walkable 19 m band.
const LOD_FADE := 2.0
const LOD_CLEAR := 2.5


class Part:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func append(arrays:Array,pose:Transform3D)->bool:
		if pose.basis.determinant()<=.000001:
			return false
		if arrays[Mesh.ARRAY_VERTEX]==null or arrays[Mesh.ARRAY_NORMAL]==null or arrays[Mesh.ARRAY_COLOR]==null:
			return false
		var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var cs:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		var ts:=PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV]!=null:ts=arrays[Mesh.ARRAY_TEX_UV]
		if vs.is_empty() or ns.size()!=vs.size() or cs.size()!=vs.size() or (not ts.is_empty() and ts.size()!=vs.size()):
			return false
		var ix:=PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX]!=null:ix=arrays[Mesh.ARRAY_INDEX]
		if ix.is_empty():
			if vs.size()%3!=0:return false
			ix.resize(vs.size())
			for i in ix.size():ix[i]=i
		if ix.size()%3!=0:return false
		for j in ix:
			if j<0 or j>=vs.size():return false
		var first:=vertices.size()
		var inverse_transpose:=pose.basis.inverse().transposed()
		for i in vs.size():
			var v:=pose*vs[i]
			var n:=(inverse_transpose*ns[i]).normalized()
			var c:=cs[i]
			if not v.is_finite() or not n.is_finite() or n.length_squared()<.98:return false
			if not is_finite(c.r) or not is_finite(c.g) or not is_finite(c.b) or not is_finite(c.a):return false
			vertices.append(v)
			normals.append(n)
			uvs.append(ts[i] if ts.size()==vs.size() else Vector2.ZERO)
			colors.append(c)
		for i in range(0,ix.size(),3):
			var a:=vertices[first+ix[i]]
			var b:=vertices[first+ix[i+1]]
			var c:=vertices[first+ix[i+2]]
			if (b-a).cross(c-a).length_squared()<=1e-15:return false
		for j in ix:indices.append(first+j)
		return true

	## Fit the longitudinal coordinate to the real cast block (including the
	## original gap). Scale vertices and inverse-transpose normals here; the
	## draw node keeps a rotation-only basis, even for a shortened end block.
	func arrays_for_length(length:float)->Array:
		var scale_z:=length/LENGTH
		var vv:=vertices.duplicate()
		var nn:=normals.duplicate()
		for i in vv.size():
			vv[i].z*=scale_z
			nn[i]=Vector3(nn[i].x,nn[i].y,nn[i].z/scale_z).normalized()
		var arrays:Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vv
		arrays[Mesh.ARRAY_NORMAL]=nn
		arrays[Mesh.ARRAY_TEX_UV]=uvs
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=indices
		return arrays


static func _collect(node:Node,parent_pose:Transform3D,parts:Dictionary)->bool:
	var pose:=parent_pose
	if node is Node3D:pose=parent_pose*(node as Node3D).transform
	if node is MeshInstance3D:
		var mesh: ArrayMesh=(node as MeshInstance3D).mesh as ArrayMesh
		if mesh==null:return false
		for surface in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:return false
			var material:=mesh.surface_get_material(surface)
			var tag:=material.resource_name.to_lower() if material!=null else ""
			if not tag in TAGS:tag=mesh.surface_get_name(surface).to_lower()
			if not tag in TAGS:
				push_warning("HarbourParapet: invalid finish tag "+tag)
				return false
			if not parts.has(tag):parts[tag]=Part.new()
			var part:Part=parts[tag]
			if not part.append(mesh.surface_get_arrays(surface),pose):
				push_warning("HarbourParapet: invalid mesh data in "+tag)
				return false
	for child in node.get_children():
		if not _collect(child,pose,parts):return false
	return true


## Read actual GLB geometry and verify the exact nominal local envelope. This is
## a closed-section replacement, not a thicker applique over the existing wall.
static func geometry(id:String,lod:String)->Dictionary:
	if not id in IDS or not lod in ["near","far"]:return {}
	var path:=ROOT+id+"_"+lod+".glb"
	if not ResourceLoader.exists(path):
		push_warning("HarbourParapet: missing "+path)
		return {}
	var scene:=load(path) as PackedScene
	if scene==null:return {}
	var root:=scene.instantiate()
	var parts:Dictionary={}
	var ok:=_collect(root,Transform3D.IDENTITY,parts)
	root.free()
	if not ok or parts.is_empty() or parts.size()>3 or not parts.has("concrete"):return {}
	var bounds:=AABB()
	var first:=true
	var tris:=0
	for tag:String in parts:
		var part:Part=parts[tag]
		for v in part.vertices:
			if first:
				bounds=AABB(v,Vector3.ZERO)
				first=false
			else:bounds=bounds.expand(v)
		tris+=floori(float(part.indices.size())/3.)
	var low:=Vector3(-WIDTH*.5,0.,-LENGTH*.5)
	var high:=Vector3(WIDTH*.5,HEIGHT,LENGTH*.5)
	for axis in 3:
		if absf(bounds.position[axis]-low[axis])>.002 or absf(bounds.end[axis]-high[axis])>.002:
			push_warning("HarbourParapet: invalid envelope %s_%s %s"%[id,lod,bounds])
			return {}
	if tris<=0 or tris>6000:return {}
	return {"parts":parts,"bounds":bounds,"triangles":tris}


## Hash each structural world-coordinate, not camera coordinates or a viewer.
## Cover all six variants once before returning to the full candidate pool,
## excluding the immediately preceding choice on every block.
static func variants(blocks:Array)->Array[int]:
	var result:Array[int]=[]
	var unused:Array[int]=[]
	for i in IDS.size():unused.append(i)
	var previous:=-1
	for block:Dictionary in blocks:
		var pose:Transform3D=block.pose
		var candidates:Array[int]=[]
		for i in IDS.size():
			if i!=previous and (unused.is_empty() or unused.has(i)):candidates.append(i)
		if candidates.is_empty():
			for i in IDS.size():
				if i!=previous:candidates.append(i)
		var key:="parapet|%d|%d|%d|%d"%[roundi(pose.origin.x*1000.),roundi(pose.origin.y*1000.),roundi(pose.origin.z*1000.),roundi(float(block.start)*1000.)]
		var digest:=key.sha256_text()
		var pick:=int(digest.substr(0,8).hex_to_int())%candidates.size()
		var chosen:=candidates[pick]
		result.append(chosen)
		unused.erase(chosen)
		previous=chosen
	return result


## Keep original structural z centres and lot order exactly: only the visible
## parapet profile aligns to the common cast datum. No colliders/fixtures move.
static func render_pose(block:Dictionary)->Transform3D:
	var raw:Transform3D=block.pose
	return Transform3D(Basis.IDENTITY,Vector3(AXIS_X,CENTRE_Y,raw.origin.z))

static func render_size(block:Dictionary)->Vector3:
	return Vector3(WIDTH,HEIGHT,float(block.nominal)-VISIBLE_GAP)


static func _mesh(asset:Dictionary,length:float,materials:Dictionary)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	var parts:Dictionary=asset.parts
	for tag:String in TAGS:
		if not parts.has(tag):continue
		var part:Part=parts[tag]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.arrays_for_length(length))
		mesh.surface_set_name(mesh.get_surface_count()-1,tag)
		mesh.surface_set_material(mesh.get_surface_count()-1,materials[tag])
	return mesh


## Atomic preflight: return false before adding any visible node on a missing
## or incompatible GLB. Caller then uses the old rounded cast mesh unchanged.
## The original joint fillers and landward step are drawn by the caller.
static func place(world:Node3D,blocks:Array,cap_material:ShaderMaterial)->bool:
	if blocks.is_empty() or cap_material==null or not ResourceLoader.exists(DETAIL_SHADER):return false
	var detail:=load(DETAIL_SHADER) as Shader
	if detail==null:return false
	var assets:Dictionary={}
	for id:String in IDS:
		var near:=geometry(id,"near")
		var far:=geometry(id,"far")
		if near.is_empty() or far.is_empty() or int(far.triangles)>=int(near.triangles):return false
		assets[id]={"near":near,"far":far}
	var prior_start:=-INF
	for block:Dictionary in blocks:
		var size:Vector3=block.size
		var pose:Transform3D=block.pose
		var start:=float(block.start)
		if absf(size.x-WIDTH)>.001 or absf(size.y-HEIGHT)>.001 or size.z<=0. or float(block.nominal)<=VISIBLE_GAP or start<=prior_start or not pose.origin.is_finite():return false
		prior_start=start
	var concrete:=cap_material.duplicate() as ShaderMaterial
	# Real profile and tie-hole geometry replaces the old painted form seams.
	# The adjacent original step and fillers keep their original cap material.
	concrete.set_shader_parameter("forms",0.)
	var oxide:=ShaderMaterial.new()
	oxide.shader=detail
	oxide.set_shader_parameter("material_role",1)
	var bio:=ShaderMaterial.new()
	bio.shader=detail
	bio.set_shader_parameter("material_role",2)
	var materials:Dictionary={"concrete":concrete,"oxide":oxide,"bio":bio}
	var ids:=variants(blocks)
	var prepared:Array[Dictionary]=[]
	var near_total:=0
	var far_total:=0
	var placement_report:Array[Dictionary]=[]
	for i in blocks.size():
		var b:Dictionary=blocks[i]
		var pose:=render_pose(b)
		var section:=render_size(b)
		var id:String=IDS[ids[i]]
		# The mortar_patch sculpt is a shallow recess in the same concrete finish:
		# up close only its rim reads, an outline with no patch inside. Use the
		# plain cast face for that variant so the wall shows weather, not a rim.
		var by:Dictionary=assets["cast_joint" if id=="mortar_patch" else id]
		var at:=pose*Transform3D(Basis.IDENTITY,Vector3(0.,-section.y*.5,0.))
		var near_mesh:=_mesh(by.near,section.z,materials)
		var far_mesh:=_mesh(by.far,section.z,materials)
		if near_mesh.get_surface_count()==0 or far_mesh.get_surface_count()==0:return false
		prepared.append({"name":"HarbourParapet_%02d_%s"%[i,id],"at":at,"near":near_mesh,"far":far_mesh})
		near_total+=int(by.near.triangles)
		far_total+=int(by.far.triangles)
		placement_report.append({"start":b.start,"nominal":b.nominal,"gap":b.gap,"size":b.size,"pose":b.pose,"render_gap":VISIBLE_GAP,"render_size":section,"render_pose":pose,"variant":id,"near_triangles":by.near.triangles,"far_triangles":by.far.triangles})
	# Assign near+far pair with identical origin/envelope. The runtime visibility
	# range is distance-based for every block; no duplicate pass/fade overlap.
	for item:Dictionary in prepared:
		for lod:String in ["near","far"]:
			var node:=MeshInstance3D.new()
			node.name=str(item.name)+"_"+lod
			node.mesh=item[lod]
			node.transform=item.at
			node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
			# Dithered near/far overlap, starting past the 34 m logical boundary;
			# no fade stipple appears inside 19 m.
			var fade_boundary:=NEAR_DISTANCE+LOD_CLEAR
			node.visibility_range_begin=0. if lod=="near" else fade_boundary
			node.visibility_range_end=fade_boundary if lod=="near" else 0.
			node.visibility_range_begin_margin=LOD_FADE if lod=="far" else 0.
			node.visibility_range_end_margin=LOD_FADE if lod=="near" else 0.
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			# Breakwater parapet belongs to the wall-lamp layer, as the old cap did.
			node.layers|=8
			world.add_child(node)
	world.set_meta("solbaram_parapet_models",{"blocks":placement_report,"all_near_triangles":near_total,"all_far_triangles":far_total,"lod_distance":NEAR_DISTANCE})
	return true
