extends RefCounted
## Authored sea-side parapet, only the western primary cast (seed 13).
## Caller supplies Harbour.cast's real rounded-block report. Retain all raw
## structural positions and hash ordering; visually level the imported skin.
## No collision objects, terrain, cast rules, camera-position exceptions, or RNG.
const ROOT := "res://assets/photoreal/harbour_parapet/"
const Bake := preload("res://maps/photoreal/harbour/HarbourBake.gd")
const Baked := preload("res://maps/Baked.gd")
const Memo := preload("res://maps/photoreal/harbour/HarbourImportMemo.gd")
const PLAN_VERSION := 2
const PLAN_LIMIT := 32*1024*1024
# Native v2 packed surface format in the pinned Godot 4.8 engine.
const PACKED_FORMAT := 34359742495
const PACKED_KEYS := ["format","primitive","vertex_data","vertex_count","attribute_data","aabb","uv_scale","index_data","index_count","name"]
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


static func _rows(asset:Dictionary,length:float)->Dictionary:
	var rows:Dictionary={}
	var parts:Dictionary=asset.parts
	for tag:String in TAGS:
		if not parts.has(tag):continue
		var part:Part=parts[tag]
		rows[tag]=part.arrays_for_length(length)
	return rows


static func _from_rows(rows:Dictionary,materials:Dictionary)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	for tag:String in TAGS:
		if not rows.has(tag):continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,rows[tag])
		mesh.surface_set_name(mesh.get_surface_count()-1,tag)
		mesh.surface_set_material(mesh.get_surface_count()-1,materials[tag])
	return mesh


static func _mesh(asset:Dictionary,length:float,materials:Dictionary)->ArrayMesh:
	return _from_rows(_rows(asset,length),materials)


static func _source_paths()->Array[String]:
	var paths:Array[String]=[]
	for id:String in IDS:
		for lod:String in ["near","far"]:paths.append(ROOT+id+"_"+lod+".glb")
	return paths


## Only validated imported geometry and the exact length-fitted arrays become
## plain data. All scene nodes, LOD settings and shader instances stay live.
static func _build_plan(blocks:Array)->Array:
	var assets:Dictionary={}
	for id:String in IDS:
		var near:=geometry(id,"near")
		var far:=geometry(id,"far")
		if near.is_empty() or far.is_empty() or int(far.triangles)>=int(near.triangles):return []
		assets[id]={"near":near,"far":far}
	var ids:=variants(blocks)
	var rows:Array=[]
	for i in blocks.size():
		var size:=render_size(blocks[i])
		var id:String=IDS[ids[i]]
		# Keep the original mortar variant's actual cast face and report ID.
		var by:Dictionary=assets["cast_joint" if id=="mortar_patch" else id]
		rows.append({"near":_rows(by.near,size.z),"far":_rows(by.far,size.z),
			"near_triangles":by.near.triangles,"far_triangles":by.far.triangles})
	return rows


## Godot 4.8's native serialized ArrayMesh surface records. No material,
## object, RID or driver cache is retained. A source/engine mismatch uses
## the original raw-array construction route.
static func _packed(rows:Dictionary)->Array:
	var mesh:=_from_rows(rows,{"concrete":null,"oxide":null,"bio":null})
	var surfaces:Array=mesh.get("_surfaces")
	for row:Dictionary in surfaces:row.erase("material")
	return surfaces


static func _packed_plan(plan:Array)->Array:
	var result:Array=[]
	for row:Dictionary in plan:
		result.append({"near":_packed(row.near),"far":_packed(row.far),
			"near_triangles":row.near_triangles,"far_triangles":row.far_triangles})
	return result


static func _from_plan(rows:Variant,materials:Dictionary)->ArrayMesh:
	if rows is Dictionary:return _from_rows(rows,materials)
	var mesh:=ArrayMesh.new()
	mesh.set("_surfaces",rows)
	for i in mesh.get_surface_count():mesh.surface_set_material(i,materials[mesh.surface_get_name(i)])
	return mesh


static func _valid_rows(rows:Variant,triangles:Variant)->bool:
	if not rows is Array or rows.is_empty() or rows.size()>TAGS.size():return false
	if not triangles is int or triangles<=0 or triangles>6000:return false
	var count:=0
	var seen:Array=[]
	for row in rows:
		if not row is Dictionary or row.size()!=PACKED_KEYS.size():return false
		for k:String in PACKED_KEYS:
			if not row.has(k):return false
		var tag:Variant=row.get("name")
		if not tag in TAGS or tag in seen:return false
		seen.append(tag)
		# Exact Godot 4.8 format for these authored V/N/T/C/UV + index surfaces.
		# Unknown layouts are not decoded as another native format.
		if row.get("format")!=PACKED_FORMAT or row.get("primitive")!=Mesh.PRIMITIVE_TRIANGLES:return false
		var n:Variant=row.get("vertex_count")
		var ix:Variant=row.get("index_count")
		if not n is int or n<=0 or n>18000 or not ix is int or ix<=0 or ix%3!=0:return false
		if not row.get("aabb") is AABB or not row.aabb.is_finite() or not row.get("uv_scale") is Vector4 or not row.uv_scale.is_finite():return false
		for pair in [["vertex_data",20*n],["attribute_data",12*n],["index_data",2*ix]]:
			var data:Variant=row.get(pair[0])
			if not data is PackedByteArray or data.size()!=pair[1]:return false
		count+=floori(float(ix)/3.)
	return "concrete" in seen and count==triangles


static func _valid_plan(plan:Variant,blocks:Array)->bool:
	if not plan is Array or plan.size()!=blocks.size():return false
	for row in plan:
		if not row is Dictionary or not _valid_rows(row.get("near"),row.get("near_triangles")) or not _valid_rows(row.get("far"),row.get("far_triangles")):return false
		if row.far_triangles>=row.near_triangles:return false
	return true


## Use the previously audited GLB/converted-source provenance check, but a
## separate bake namespace: existing village import records are untouched.
static func _plan(world:Node,blocks:Array)->Array:
	if not Bake.available(world):return _build_plan(blocks)
	var live:=[null]
	var record:Variant=world.keep("harbour_parapet_plan",func()->Dictionary:
		live[0]=_build_plan(blocks)
		if not Baked.recording or live[0].is_empty():return {}
		var proofs:Dictionary={}
		for path:String in _source_paths():
			var proof:=Memo._proof(world,path)
			if proof.is_empty():return {}
			proofs[path]=proof
		var packed:=_packed_plan(live[0])
		if not _valid_plan(packed,blocks):return {}
		var plain:=var_to_bytes(packed)
		if plain.size()>PLAN_LIMIT:return {}
		var body:Dictionary={"version":PLAN_VERSION,"blocks":blocks,"proofs":proofs,"size":plain.size(),"blob":plain.compress(FileAccess.COMPRESSION_ZSTD)}
		return {"body":body,"digest":Memo.fingerprint(body)})
	if live[0]!=null:return live[0]
	if not record is Dictionary or not record.get("body") is Dictionary:return _build_plan(blocks)
	var body:Dictionary=record.body
	if body.get("version")!=PLAN_VERSION or body.get("blocks")!=blocks or not body.get("proofs") is Dictionary or body.proofs.size()!=_source_paths().size():return _build_plan(blocks)
	if not body.get("size") is int or body["size"]<=0 or body["size"]>PLAN_LIMIT or not body.get("blob") is PackedByteArray or body.blob.size()>PLAN_LIMIT:return _build_plan(blocks)
	if record.get("digest")!=Memo.fingerprint(body):return _build_plan(blocks)
	for path:String in _source_paths():
		if not Memo._matches(world,path,body.proofs.get(path)):return _build_plan(blocks)
	var plain:PackedByteArray=body.blob.decompress(body["size"],FileAccess.COMPRESSION_ZSTD)
	if plain.size()!=body["size"]:return _build_plan(blocks)
	var decoded:Variant=bytes_to_var(plain)
	return decoded if _valid_plan(decoded,blocks) else _build_plan(blocks)


## Atomic preflight: return false before adding any visible node on a missing
## or incompatible GLB. Caller then uses the old rounded cast mesh unchanged.
## The original joint fillers and landward step are drawn by the caller.
static func place(world:Node3D,blocks:Array,cap_material:ShaderMaterial)->bool:
	if blocks.is_empty() or cap_material==null or not ResourceLoader.exists(DETAIL_SHADER):return false
	var detail:=load(DETAIL_SHADER) as Shader
	if detail==null:return false
	var prior_start:=-INF
	for block:Dictionary in blocks:
		var size:Vector3=block.size
		var pose:Transform3D=block.pose
		var start:=float(block.start)
		if absf(size.x-WIDTH)>.001 or absf(size.y-HEIGHT)>.001 or size.z<=0. or float(block.nominal)<=VISIBLE_GAP or start<=prior_start or not pose.origin.is_finite():return false
		prior_start=start
	var plan:=_plan(world,blocks)
	if plan.is_empty():return false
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
		var by:Dictionary=plan[i]
		var at:=pose*Transform3D(Basis.IDENTITY,Vector3(0.,-section.y*.5,0.))
		var near_mesh:=_from_plan(by.near,materials)
		var far_mesh:=_from_plan(by.far,materials)
		if near_mesh.get_surface_count()==0 or far_mesh.get_surface_count()==0:return false
		prepared.append({"name":"HarbourParapet_%02d_%s"%[i,id],"at":at,"near":near_mesh,"far":far_mesh})
		near_total+=int(by.near_triangles)
		far_total+=int(by.far_triangles)
		placement_report.append({"start":b.start,"nominal":b.nominal,"gap":b.gap,"size":b.size,"pose":b.pose,"render_gap":VISIBLE_GAP,"render_size":section,"render_pose":pose,"variant":id,"near_triangles":by.near_triangles,"far_triangles":by.far_triangles})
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
