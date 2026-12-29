extends RefCounted
## Optional stage for THREE ordinary quay shops only. Actual lot placement and
## opening hook are supplied by Harbour.house; no camera-dependent generation.
const Memo:=preload("res://maps/photoreal/harbour/HarbourImportMemo.gd")
const Bake:=preload("res://maps/photoreal/harbour/HarbourBake.gd")
const Baked:=preload("res://maps/Baked.gd")
const ROOT:="res://assets/photoreal/harbour_shop_facade_887/"
const TIERS:=["near","mid","far"]
const FAMILIES:=["wall","joinery","equipment"]
const MODELS:={
	201:[8.70351886749268,6.81027364730835,1,true,2.85161924362183,"b9cdc2"],
	202:[8.99481964111328,7.33747053146362,2,false,2.88055515289307,"d9b98a"],
	203:[7.11934089660645,6.2309422492981,1,true,2.95011806488037,"a9bccb"]
}
const TAGS:=["wall","metal887","paint887","canvas887","tank_glass887","tank_water887"]
var ready:=false
var assets:Dictionary={}
var positions:Dictionary={}
var entries:Dictionary={}
var materials:Dictionary={}
var shell:Shader
var _preflight_key:=PackedByteArray()
var _preflight_world:Node
# Opt-in diagnostics, not retained in production worlds.
var _source_reads:=0
var _mesh_reads:=0
var _plan_hit:=false

func _uniform(s:Shader,name_:StringName)->bool:
	if s==null:return false
	for u:Dictionary in s.get_shader_uniform_list():
		if StringName(u.get("name",""))==name_:return true
	return false

func _collect(node:Node,pose:Transform3D,allowed:Array,parts:Array)->bool:
	if node is Node3D:pose=pose*(node as Node3D).transform
	if not pose.is_finite() or pose.basis.determinant()<.000001:return false
	if node is MeshInstance3D:
		var m:Mesh=(node as MeshInstance3D).mesh
		if m==null:return false
		for k:int in m.get_surface_count():
			if m.surface_get_primitive_type(k)!=Mesh.PRIMITIVE_TRIANGLES:return false
			var mat:=m.surface_get_material(k)
			var tag:String=mat.resource_name.to_lower() if mat!=null else ""
			if tag not in allowed:return false
			_mesh_reads+=1
			var a:=m.surface_get_arrays(k)
			var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			if vs.is_empty() or ix.is_empty() or ix.size()%3!=0:return false
			for k2:int in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
				if a[k2]==null or a[k2].size()!=vs.size():return false
			for i:int in ix:
				if i<0 or i>=vs.size():return false
			for v:Vector3 in vs:
				if not v.is_finite():return false
			parts.append({"mesh":m,"surface":k,"tag":tag,"pose":pose,"tri":int(ix.size()/3)})
	for ch:Node in node.get_children():
		if not _collect(ch,pose,allowed,parts):return false
	return true

func _read(id:int,family:String,lod:String)->Dictionary:
	_source_reads+=1
	var path:=ROOT+"%s_%d_%s.glb"%[family,id,lod]
	if not ResourceLoader.exists(path):return {}
	var ps:=load(path) as PackedScene
	if ps==null:return {}
	var scene:=ps.instantiate()
	if scene==null:return {}
	var allowed:Array=["wall"] if family=="wall" else (["metal887","paint887","canvas887"] if family=="joinery" else ["metal887","paint887","tank_glass887","tank_water887"])
	var parts:Array=[]
	var ok:=_collect(scene,Transform3D.IDENTITY,allowed,parts)
	scene.free()
	if not ok or parts.is_empty():return {}
	var found:Dictionary={};var n:=0
	for s:Dictionary in parts:
		n+=int(s.tri);found[s.tag]=true
	if n<=0 or n>20000:return {}
	if family!="wall" and (not found.has("metal887") or not found.has("paint887")):return {}
	if family=="joinery" and id in [201,203] and not found.has("canvas887"):return {}
	if family=="equipment" and id==203 and (not found.has("tank_glass887") or not found.has("tank_water887")):return {}
	return {"parts":parts,"tri":n}

func _paths()->Array[String]:
	var paths:Array[String]=[]
	for id:int in MODELS:
		for family:String in FAMILIES:
			for lod:String in TIERS:paths.append(ROOT+"%s_%d_%s.glb"%[family,id,lod])
	return paths

func _stage_assets()->bool:
	var staged:Dictionary={}
	for id:int in MODELS:
		for family:String in FAMILIES:
			var last:=99999
			for lod:String in TIERS:
				var a:=_read(id,family,lod)
				if a.is_empty() or int(a.tri)>=last:return false
				last=int(a.tri)
				staged["%s_%d_%s"%[family,id,lod]]=a.parts
	assets=staged
	return true

func _proofs(world:Node, paths:Array[String])->Dictionary:
	var proofs:Dictionary={}
	for path:String in paths:
		var proof:=Memo._proof(world,path)
		if proof.is_empty():return {}
		proofs[path]=proof
	return proofs

func _preflight_valid(world:Node,part:Variant,paths:Array[String])->bool:
	if not part is Dictionary or not part.get("proofs") is Dictionary or part.proofs.size()!=paths.size():return false
	if part.get("digest")!=Memo.fingerprint(part.proofs):return false
	for path:String in paths:
		if not Memo._matches(world,path,part.proofs.get(path)):return false
	return true

## All three shops are validated together. On an immutable packed release the
## proof has already passed strict source checks; a stale/missing proof loads
## the entire original kit before any house omits its old wall.
func prepare(world:Node=null)->bool:
	if ready:return true
	for n:String in ["FrontShopWall887.gdshader","ShopMetal887.gdshader","ShopTank887.gdshader"]:
		if not ResourceLoader.exists(ROOT+n):return false
	var ws:=load(ROOT+"FrontShopWall887.gdshader") as Shader
	var ms:=load(ROOT+"ShopMetal887.gdshader") as Shader
	var ts:=load(ROOT+"ShopTank887.gdshader") as Shader
	if not _uniform(ws,&"use_semantics") or not _uniform(ws,&"paint") or not _uniform(ms,&"finish_kind") or not _uniform(ts,&"water_surface"):return false
	_preflight_world=world
	var paths:=_paths()
	if Bake.available(world):
		var made:=[false,false] # [entered, success]
		var part:Variant=world.keep("harbour_shop_preflight",func()->Dictionary:
			made[0]=true
			made[1]=_stage_assets()
			if not made[1] or not Baked.recording:return {}
			var proofs:=_proofs(world,paths)
			return {"proofs":proofs,"digest":Memo.fingerprint(proofs)} if proofs.size()==paths.size() else {})
		if _preflight_valid(world,part,paths):
			_preflight_key=part.digest
		elif made[0]:
			if not made[1]:return false
		elif not _stage_assets():return false
	elif not _stage_assets():return false
	shell=ws
	for i:int in 3:
		var m:=ShaderMaterial.new();m.shader=ms;m.set_shader_parameter("finish_kind",i)
		materials[["metal887","paint887","canvas887"][i]]=m
	for i:int in 2:
		var m:=ShaderMaterial.new();m.shader=ts;m.set_shader_parameter("water_surface",i==1)
		# Water behind the aquarium glass, explicitly ordered within the transparent pass.
		m.render_priority=-1 if i==1 else 0
		materials[["tank_glass887","tank_water887"][i]]=m
	ready=true;return true

func matches_lot(id:int,size:Vector2,floors:int,gable:bool)->bool:
	if not ready or not MODELS.has(id):return false
	var v:Array=MODELS[id]
	if absf(v[0]-size.x)>.0008 or absf(v[1]-size.y)>.0008 or v[2]!=floors or v[3]!=gable:return false
	var r:=RandomNumberGenerator.new();r.seed=id
	return absf(r.randf_range(2.75,3.05)-float(v[4]))<.0004

func fits(id:int,size:Vector2,floors:int,gable:bool,storey:float)->bool:
	return matches_lot(id,size,floors,gable) and absf(float(MODELS[id][4])-storey)<.0004

func record(id:int,pose:Transform3D)->void:positions[id]=pose
func entry(id:int,pose:Transform3D)->void:entries[id]=pose

func _wall(paint:Color,semantic:bool)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=shell
	m.set_shader_parameter("paint",paint)
	m.set_shader_parameter("use_semantics",semantic)
	return m

func plain_wall(id:int)->Material:return _wall(Color(MODELS[id][5]).darkened(.20),false)
func plain_band()->Material:return _wall(Color("9d998e"),false)

func _build_plan()->Dictionary:
	if assets.is_empty() and not _stage_assets():return {}
	var result:Dictionary={}
	for id:int in positions:
		if not entries.has(id):continue
		var root_pose:Transform3D=positions[id]
		var entry_local:=root_pose.affine_inverse()*(entries[id] as Transform3D)
		var rows:Dictionary={}
		var bounds:=AABB();var first:=true
		for lod:String in TIERS:
			var st:Dictionary={}
			for family:String in FAMILIES:
				var local:=entry_local if family=="joinery" else Transform3D.IDENTITY
				for s:Dictionary in assets["%s_%d_%s"%[family,id,lod]]:
					var tag:String=s.tag
					if not st.has(tag):
						var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES);st[tag]=t
					var mesh_source:Mesh=s.mesh;var tf:Transform3D=local*(s.pose as Transform3D)
					_mesh_reads+=2 # array getter plus append_from
					var a:=mesh_source.surface_get_arrays(int(s.surface))
					var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
					for q:Vector3 in v:
						var x:=tf*q
						if first:bounds=AABB(x,Vector3.ZERO);first=false
						else:bounds=bounds.expand(x)
					(st[tag] as SurfaceTool).append_from(mesh_source,int(s.surface),tf)
			var tier:Dictionary={}
			for tag:String in TAGS:
				if st.has(tag):tier[tag]=(st[tag] as SurfaceTool).commit_to_arrays()
			rows[lod]=tier
		result[id]={"bounds":bounds,"rows":rows}
	return result

func _plan_valid(plan:Variant)->bool:
	if not plan is Dictionary:return false
	var expected:=0
	for id:int in positions:
		if not entries.has(id):continue
		expected+=1
		var row:Variant=plan.get(id)
		if not row is Dictionary or not row.get("bounds") is AABB or not row.bounds.is_finite() or not row.get("rows") is Dictionary or row.rows.size()!=3:return false
		for lod:String in TIERS:
			var tier:Variant=row.rows.get(lod)
			if not tier is Dictionary or tier.is_empty():return false
			for tag:String in tier:
				if tag not in TAGS:return false
				var ar:Variant=tier[tag]
				if not ar is Array or ar.size()!=Mesh.ARRAY_MAX:return false
				var vs:Variant=ar[Mesh.ARRAY_VERTEX]
				if not vs is PackedVector3Array or vs.is_empty():return false
				for pair:Array in [[Mesh.ARRAY_NORMAL,TYPE_PACKED_VECTOR3_ARRAY],[Mesh.ARRAY_COLOR,TYPE_PACKED_COLOR_ARRAY],[Mesh.ARRAY_TEX_UV,TYPE_PACKED_VECTOR2_ARRAY]]:
					if typeof(ar[pair[0]])!=pair[1] or ar[pair[0]].size()!=vs.size():return false
				var tan:Variant=ar[Mesh.ARRAY_TANGENT]
				if tan!=null and (not tan is PackedFloat32Array or tan.size()!=vs.size()*4):return false
				var ix:Variant=ar[Mesh.ARRAY_INDEX]
				if ix==null:
					if vs.size()%3!=0:return false
					continue
				if not ix is PackedInt32Array or ix.is_empty() or ix.size()%3!=0:return false
				for index:int in ix:
					if index<0 or index>=vs.size():return false
	return plan.size()==expected

func _plan_part(world:Node)->Dictionary:
	if world!=_preflight_world or _preflight_key.is_empty():return _build_plan()
	var input:=[positions,entries,_preflight_key]
	var live:=[null]
	var part:Variant=world.keep("harbour_shop_plan",func()->Dictionary:
		live[0]=_build_plan()
		if not Baked.recording or live[0].is_empty():return {}
		var plain:=var_to_bytes(live[0])
		var blob:=plain.compress(FileAccess.COMPRESSION_ZSTD)
		var record:={"input":input,"size":plain.size(),"blob":blob}
		record.digest=Memo.fingerprint(record)
		return record)
	if live[0]!=null:return live[0]
	if part is Dictionary and part.get("input")==input and part.get("size") is int and part["size"]>0 and part["size"]<=32*1024*1024 and part.get("blob") is PackedByteArray:
		if part.get("digest")==Memo.fingerprint({"input":part.input,"size":part["size"],"blob":part.blob}):
			var plain:PackedByteArray=part.blob.decompress(part["size"],FileAccess.COMPRESSION_ZSTD)
			if plain.size()==part["size"]:
				var plan:Variant=bytes_to_var(plain)
				if _plan_valid(plan):_plan_hit=true;return plan
	return _build_plan()

func finish(world:Node3D)->Dictionary:
	var stats:Dictionary={"active":false,"shops":0,"range_nodes":0,"triangles":{"near":0,"mid":0,"far":0},"submit_bound":0}
	if not ready or positions.is_empty():
		world.set_meta("shop887_stats",stats);return stats
	var plan:=_plan_part(world)
	var group:=Node3D.new();group.name="FrontShop887"
	# Node/material ownership stays live. Only immutable local surface arrays
	# and their shared bounds are reconstructed from the checked plan.
	for id:int in positions:
		if not plan.has(id):continue
		var root_pose:Transform3D=positions[id]
		var meshes:Dictionary={}
		var bounds:AABB=plan[id].bounds
		var wall:=_wall(Color(MODELS[id][5]).darkened(.20),true)
		wall.set_shader_parameter("tile_paint",Color("c4cabc" if id==201 else "c2c5c4"))
		for lod:String in TIERS:
			var m:=ArrayMesh.new();var n:=0
			for tag:String in TAGS:
				if not plan[id].rows[lod].has(tag):continue
				var ar:Array=plan[id].rows[lod][tag]
				var j:=m.get_surface_count()
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
				m.surface_set_name(j,tag);m.surface_set_material(j,wall if tag=="wall" else materials[tag])
				n+=int(m.surface_get_array_index_len(j)/3)
			meshes[lod]=m;stats.triangles[lod]+=n
		var c:=bounds.get_center();var r:=bounds.size.length()*.5
		# Custom AABB makes Godot's LOD distance centre the same on all 3 tiers.
		var near_end:=ceilf(r+10.25);var mid_end:=near_end+21.
		var max_surfaces:=0
		for lod:String in TIERS:
			var mi:=MeshInstance3D.new();mi.mesh=meshes[lod];mi.name="Shop_%d_%s"%[id,lod]
			mi.transform=root_pose;mi.custom_aabb=bounds
			mi.visibility_range_begin=0. if lod=="near" else (near_end if lod=="mid" else mid_end)
			mi.visibility_range_end=near_end if lod=="near" else (mid_end if lod=="mid" else 260.)
			mi.visibility_range_begin_margin=0.;mi.visibility_range_end_margin=0.
			mi.gi_mode=GeometryInstance3D.GI_MODE_STATIC
			mi.set_meta("shop887_id",id);mi.set_meta("shop887_lod",lod);mi.set_meta("shop887_local_center",c)
			group.add_child(mi);stats.range_nodes+=1
			max_surfaces=maxi(max_surfaces,mi.mesh.get_surface_count())
		stats.submit_bound+=max_surfaces;stats.shops+=1
	stats.active=stats.shops>0
	world.add_child(group);world.set_meta("shop887_stats",stats);assets.clear()
	return stats
