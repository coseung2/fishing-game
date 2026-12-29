extends "res://tools/CheckedTree.gd"
## CI: (?m)^CYPRESS_OAK_PACKETS [1-9]\d* checks, 0 failures$
## CYPRESS_OAK_PACKETS <checks> checks, 0 failures
const OAK=preload("res://maps/photoreal/CypressTrees.gd")
var checks:=0
var failures:=0
var original_reads:=0
var packed_reads:=0
var original_bytes:=0
var packed_bytes:=0

func payload(data:Dictionary)->Vector2i:
	var out:=Vector2i.ZERO
	for k in ["vertex_data","attribute_data","skin_data","index_data","blend_shape_data"]:
		if data.has(k):
			out.x+=1
			out.y+=data[k].size()
	for row:Dictionary in data.get("lods",[]):
		out.x+=1
		out.y+=row.index_data.size()
	return out

class World extends Node3D:
	func windy(mat:ShaderMaterial)->ShaderMaterial:
		mat.set_shader_parameter("gust",0.28)
		mat.set_shader_parameter("wind_dir",Vector2(.9,-.3).normalized())
		return mat

func _initialize()->void: _run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label)

func mat_values(mat:ShaderMaterial)->Array:
	var out:Array=[mat.shader.resource_path]
	for key in ["tissue","base_map","relief_map","keep","model_height","mirror_only","ranges","share","tint_a","tint_b","gain","through","waxy","water_stem","modeled_bole","foot_wrap","tone","orm_map","gust","wind_dir"]:
		var v:Variant=mat.get_shader_parameter(key)
		out.append(v.resource_path if v is Resource else v)
	return out

func packet(mesh:ArrayMesh,i:int)->Dictionary:
	var data:Dictionary=RenderingServer.mesh_get_surface(mesh.get_rid(),i)
	data.erase("material")
	return data

func compare(old:ArrayMesh,new:ArrayMesh,key:String)->void:
	check(old.get_surface_count()==new.get_surface_count() and old.get_surface_count()==3,key+" surface count")
	check(old.get_aabb()==new.get_aabb() and old.custom_aabb==new.custom_aabb,key+" AABB")
	check(old.shadow_mesh==new.shadow_mesh and old.lightmap_size_hint==new.lightmap_size_hint,key+" mesh settings")
	check(old.resource_name==new.resource_name and old.resource_local_to_scene==new.resource_local_to_scene and old.blend_shape_mode==new.blend_shape_mode,key+" resource settings")
	for i in mini(old.get_surface_count(),new.get_surface_count()):
		check(packet(old,i)==packet(new,i),key+" exact packed renderer data incl LOD "+str(i))
		check(old.surface_get_name(i)==new.surface_get_name(i) and old.surface_get_format(i)==new.surface_get_format(i),key+" surface name/format "+str(i))
		check(var_to_bytes(mat_values(old.surface_get_material(i)))==var_to_bytes(mat_values(new.surface_get_material(i))),key+" shader params "+str(i))

func _run()->void:
	var a:=World.new();var b:=World.new()
	OAK._leaf(a,"water_oak",false,0,15.,OAK.LEVELS[0],false)
	for f in OAK.BASAL_FORMS:
		var scene:Node=load(OAK._modeled("water_oak",f)).instantiate()
		var high:float=(scene.find_child("l0",true,false) as MeshInstance3D).mesh.get_aabb().end.y
		var palette_a:Dictionary={};var palette_b:Dictionary={}
		for lv in 4:
			var src:ArrayMesh=(scene.find_child("l%d"%lv,true,false) as MeshInstance3D).mesh
			var before:=[packet(src,0),packet(src,1),packet(src,2)]
			var mats:=[src.surface_get_material(0),src.surface_get_material(1),src.surface_get_material(2)]
			for i in 3:
				var amount:=payload(before[i])
				original_reads+=amount.x*(2 if lv==2 else 1)
				original_bytes+=amount.y*(2 if lv==2 else 1)
				if i<2:
					packed_reads+=amount.x
					packed_bytes+=amount.y
			var data:=OAK._oak_packets(src)
			check(data.size()==2,"valid two retained packets "+str([f,lv]))
			for mirror in ([false,true] if lv==2 else [false]):
				var r:Vector4=Vector4(-1,1,OAK.LEVELS[2].x,OAK.LEVELS[2].y) if mirror else OAK.LEVELS[lv]
				var old:=OAK._finish(a,src,"water_oak",lv,high,r,mirror,.58,true,palette_a)
				var new:=OAK._finish(b,src,"water_oak",lv,high,r,mirror,.58,true,palette_b,data)
				compare(old,new,str([f,lv,mirror]))
			check(before==[packet(src,0),packet(src,1),packet(src,2)] and mats==[src.surface_get_material(0),src.surface_get_material(1),src.surface_get_material(2)],"unchanged cached imported mesh "+str([f,lv]))
		scene.free()
	a.free();b.free()
	print("OAK_PACKET_BUFFERS ",original_reads," -> ",packed_reads," bytes ",original_bytes," -> ",packed_bytes)
	print("CYPRESS_OAK_PACKETS ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
