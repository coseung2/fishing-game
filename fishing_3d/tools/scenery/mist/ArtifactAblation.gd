extends SceneTree
## RTX-only reproducible diagnostics for the four r14 flagged crops.
## Run: Godot --path fishing_3d --script res://tools/scenery/mist/ArtifactAblation.gd -- OUT [period:weather]
## Same camera/scene and frozen motion for A/A and each A/B. This changes
## no product material resources or source data, restores all visibility.
const VIEWS="res://tools/scenery/look/views/mist_valley.json"
const ROI={"riffle":[Rect2i(1295,552,155,63),Rect2i(722,444,90,18)],"falls_near":[Rect2i(400,492,175,18),Rect2i(1340,0,580,920)]}
var results:={}
func _initialize()->void:run.call_deferred()
func _shader_paths(n:Node)->Array:
	var out:Array=[]
	if not n is GeometryInstance3D:return out
	var mesh:Mesh=null
	if n is MeshInstance3D:mesh=n.mesh
	elif n is MultiMeshInstance3D and n.multimesh!=null:mesh=n.multimesh.mesh
	if n.material_override is ShaderMaterial:out.append(n.material_override.shader.resource_path)
	if n is MeshInstance3D and mesh!=null:
		for s in mesh.get_surface_count():
			var m=n.get_active_material(s)
			if m is ShaderMaterial:out.append(m.shader.resource_path)
	elif mesh!=null:
		for s in mesh.get_surface_count():
			var m=mesh.surface_get_material(s)
			if m is ShaderMaterial:out.append(m.shader.resource_path)
	return out
func _matches(n:Node,group:String)->bool:
	var name_:String=String(n.name)
	var paths:=_shader_paths(n)
	if group=="upper_stream":
		return n is MeshInstance3D and n.mesh is PlaneMesh and n.position.y>4. and "res://maps/Stream.gdshader" in paths
	if group=="cascade":
		return name_.begins_with("MistCascade_") or paths.any(func(p):return String(p).ends_with("/Cascade.gdshader"))
	if group=="foam":
		return paths.any(func(p):return String(p).ends_with("/RiffleFoam.gdshader"))
	if group=="rings":
		return paths.any(func(p):return String(p).ends_with("/WaterRings.gdshader") or String(p).ends_with("/Ripple.gdshader"))
	if group=="silt":
		return paths.any(func(p):return String(p).ends_with("/Silt.gdshader"))
	if group=="life":return n is GeometryInstance3D and String(n.get_parent().name)=="LakeLife"
	if group=="fog":return n is FogVolume
	if group=="plates":return name_.begins_with("MistWaterPlate_")
	if group in ["green_plate","disk_plate"]:
		if not name_.begins_with("MistWaterPlate_"):return false
		var at:=Vector2(n.position.x,n.position.z)
		var target:=Vector2(2.860645,36.530201) if group=="green_plate" else Vector2(6.413284,49.993134)
		return at.distance_to(target)<.12
	if group=="stance_broad":
		return name_.begins_with("ScanTree_broad_a_") and "_0_-2" in name_
	if group=="rock_cover":return name_.begins_with("ScanCover_moss_") or name_.begins_with("ScanCover_grey_")
	if group=="tree":return name_.begins_with("ScanTree")
	if group=="cover":return name_.begins_with("ScanCover") and not _matches(n,"rock_cover")
	if group=="wetland":return paths.any(func(p):return String(p).ends_with("/NatureFoliage.gdshader")) and not name_.begins_with("Scan")
	return false
func _capture(map,eye:Camera3D,folder:String,name_:String,rects:Array)->Image:
	# Wait a few frames for mirror/fog; A/A provides baseline difference.
	for i in 10:
		map.reflect_lake(eye)
		await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(name_+".png"))
	for i in rects.size():img.get_region(rects[i]).save_png(folder.path_join(name_+"_roi"+str(i)+".png"))
	return img
func _difference(a:Image,b:Image,rect:Rect2i)->Dictionary:
	var n:=0;var changed:=0;var max_delta:=0.;var sum:=0.
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var c:Color=a.get_pixel(x,y);var d:Color=b.get_pixel(x,y)
			var e:=maxf(absf(c.r-d.r),maxf(absf(c.g-d.g),absf(c.b-d.b)))
			n+=1;sum+=e;max_delta=maxf(max_delta,e)
			if e>3./255.:changed+=1
	return {"pixels":n,"changed_gt3":changed,"mean_abs":sum/maxi(n,1),"max":max_delta}
func _stats(a:Image,b:Image,rects:Array)->Array:
	var rows:=[]
	for rect:Rect2i in rects:rows.append(_difference(a,b,rect))
	return rows
func run()->void:
	if DisplayServer.get_name()=="headless":
		print("Requires actual Forward+ display; no headless capture claim.")
		quit(2);return
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(2);return
	var folder:String=args[0];DirAccess.make_dir_recursive_absolute(folder)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size=Vector2i(1920,1080)
	var map=load("res://maps/MapCatalog.gd").create("mist_valley")
	root.add_child(map)
	var eye:=Camera3D.new();eye.fov=70.;eye.far=maxf(420.,float(map.view_far));root.add_child(eye);eye.current=true
	if args.size()>1:map.hear(args[1].get_slice(":",0),args[1].get_slice(":",1))
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	for id:String in views:
		var row:Array=views[id];eye.position=Vector3(row[0][0],row[0][1],row[0][2])
		eye.rotation_degrees=Vector3(row[1][0],row[1][1],row[1][2])
		if row.size()>2:eye.position.y=map.drawn_height(eye.position.x,eye.position.z)+1.62
		for i in 84:
			map.reflect_lake(eye)
			await process_frame
		if not ROI.has(id):continue
		var old_time:=Engine.time_scale;var old_process:int=map.process_mode
		Engine.time_scale=.000001;map.process_mode=Node.PROCESS_MODE_DISABLED
		var rects:Array=ROI[id]
		var first:=await _capture(map,eye,folder,id+"_A0",rects)
		var baseline:=await _capture(map,eye,folder,id+"_A1",rects)
		var data:={"aa":_stats(first,baseline,rects),"groups":{}}
		var groups:Array=["green_plate","disk_plate","rings","silt","life","fog","plates","rock_cover","refraction_zero","risen_zero","water_hidden"] if id=="riffle" else ["upper_stream","cascade","foam","fog","stance_broad","tree","cover","wetland"]
		var nodes:Array=map.find_children("*","Node3D",true,false)
		for g:String in groups:
			var changed:Array=[]
			var uniform:=""
			var saved:Variant=null
			var mat:ShaderMaterial=map.water.material_override as ShaderMaterial
			if g=="refraction_zero":uniform="refraction"
			elif g=="risen_zero":uniform="risen"
			if not uniform.is_empty() and mat!=null:
				saved=mat.get_shader_parameter(uniform)
				if uniform=="risen" and saved is Vector4:
					var r:Vector4=saved;r.w=0.;mat.set_shader_parameter(uniform,r)
				elif uniform=="refraction" and saved!=null:mat.set_shader_parameter(uniform,0.)
			elif g=="water_hidden":
				if map.water.visible:changed.append(map.water);map.water.visible=false
			else:
				for n in nodes:
					if n.visible and _matches(n,g):changed.append(n);n.visible=false
			var b:=await _capture(map,eye,folder,id+"_B_"+g,rects)
			data.groups[g]={"nodes":changed.map(func(n):return String(map.get_path_to(n))),"uniform":uniform,"diff":_stats(baseline,b,rects)}
			for n in changed:n.visible=true
			if not uniform.is_empty() and saved!=null:mat.set_shader_parameter(uniform,saved)
			print("ROI_AB ",id," ",g," ",data.groups[g].diff)
		var restored:=await _capture(map,eye,folder,id+"_RESTORE",rects)
		data.restored=_stats(baseline,restored,rects)
		results[id]=data
		map.process_mode=old_process;Engine.time_scale=old_time
	var file:=FileAccess.open(folder.path_join("RESULT.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"\t"))
	quit(0)
