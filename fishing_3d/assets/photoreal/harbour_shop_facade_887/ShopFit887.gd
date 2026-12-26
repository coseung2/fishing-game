extends RefCounted
## Optional stage for THREE ordinary quay shops only. Actual lot placement and
## opening hook are supplied by Harbour.house; no camera-dependent generation.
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

func prepare()->bool:
	if ready:return true
	for n:String in ["FrontShopWall887.gdshader","ShopMetal887.gdshader","ShopTank887.gdshader"]:
		if not ResourceLoader.exists(ROOT+n):return false
	var ws:=load(ROOT+"FrontShopWall887.gdshader") as Shader
	var ms:=load(ROOT+"ShopMetal887.gdshader") as Shader
	var ts:=load(ROOT+"ShopTank887.gdshader") as Shader
	if not _uniform(ws,&"use_semantics") or not _uniform(ws,&"paint") or not _uniform(ms,&"finish_kind") or not _uniform(ts,&"water_surface"):return false
	var staged:Dictionary={}
	for id:int in MODELS:
		for family:String in FAMILIES:
			var last:=99999
			for lod:String in TIERS:
				var a:=_read(id,family,lod)
				if a.is_empty() or int(a.tri)>=last:return false
				last=int(a.tri)
				staged["%s_%d_%s"%[family,id,lod]]=a.parts
	assets=staged;shell=ws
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

func finish(world:Node3D)->Dictionary:
	var stats:Dictionary={"active":false,"shops":0,"range_nodes":0,"triangles":{"near":0,"mid":0,"far":0},"submit_bound":0}
	if not ready or positions.is_empty():
		world.set_meta("shop887_stats",stats);return stats
	var group:=Node3D.new();group.name="FrontShop887"
	# Local shop coordinates; all tiers have exactly equal visibility origin and
	# custom bounds from the union of wall/entry/fitting meshes.
	for id:int in positions:
		if not entries.has(id):continue
		var root_pose:Transform3D=positions[id]
		var entry_local:=root_pose.affine_inverse()*(entries[id] as Transform3D)
		var meshes:Dictionary={}
		var bounds:=AABB();var first:=true
		var wall:=_wall(Color(MODELS[id][5]).darkened(.20),true)
		wall.set_shader_parameter("tile_paint",Color("c4cabc" if id==201 else "c2c5c4"))
		for lod:String in TIERS:
			var st:Dictionary={}
			for family:String in FAMILIES:
				var local:=entry_local if family=="joinery" else Transform3D.IDENTITY
				for s:Dictionary in assets["%s_%d_%s"%[family,id,lod]]:
					var tag:String=s.tag
					if not st.has(tag):
						var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES);st[tag]=t
					var mesh_source:Mesh=s.mesh;var tf:Transform3D=local*(s.pose as Transform3D)
					var a:=mesh_source.surface_get_arrays(int(s.surface))
					var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
					for q:Vector3 in v:
						var x:=tf*q
						if first:bounds=AABB(x,Vector3.ZERO);first=false
						else:bounds=bounds.expand(x)
					(st[tag] as SurfaceTool).append_from(mesh_source,int(s.surface),tf)
			var m:=ArrayMesh.new();var n:=0
			for tag:String in TAGS:
				if not st.has(tag):continue
				var t:SurfaceTool=st[tag];var j:=m.get_surface_count()
				t.commit(m);m.surface_set_name(j,tag);m.surface_set_material(j,wall if tag=="wall" else materials[tag])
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
