extends SceneTree
## Supplies the original exact source via user argument:
## godot --headless --audio-driver Dummy --script res://tools/scenery/casimbu/TurtleProfileTrial.gd -- /path/original.gd
const Turtle=preload("res://maps/photoreal/CasimbuTurtleBody.gd")
const Finish=preload("res://maps/photoreal/CasimbuTurtleFinish.gdshader")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("TURTLE_PROFILE_FAIL ",msg)
func _initialize()->void:
	run.call_deferred()
func digest(value:Variant)->String:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()
func mesh_digest(node:MeshInstance3D)->String:
	var data:=[]
	for surface in node.mesh.get_surface_count():
		data.append(node.mesh.surface_get_arrays(surface))
		data.append(node.mesh.surface_get_primitive_type(surface))
	return digest(data)
func state(tt:Dictionary)->Dictionary:
	var n:Node3D=tt.node
	return {"root":n.transform,"home":tt.home,"next":tt.next,"away":tt.away,"slide":tt.slide,"visible":n.visible}
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Exact baseline GDScript path required")
		quit(2);return
	var original:=GDScript.new()
	original.source_code=FileAccess.get_file_as_string(args[0])
	if original.reload()!=OK:
		printerr("Exact baseline GDScript failed to load")
		quit(2);return
	var w=load("res://maps/CasimbuRiffle.gd").new()
	w.place_id="casimbu_riffle";w.scanned=true;w.enable_private_construction_rng();w.make()
	var all:Array=w.get("_turtles")
	var support:PackedVector3Array=w.get("_turtle_support")
	ck(all.size()==3,"original all three turtles")
	ck(support.size()>0,"actual scanned basking rock triangles")
	var before_rng:int=w.motion_rng.state
	var before_construction:int=w.get("_construction_rng").state
	var originals:Array=[]
	var reports:Array=[]
	for tt:Dictionary in all:
		var n:Node3D=tt.node
		var old:=Node3D.new()
		old.transform=n.transform
		original.call("build",w,old,tt.home,n.rotation.y,support)
		var a:Node3D=old.get_node("CasimbuTracajaBody")
		var b:Node3D=n.get_node("CasimbuTracajaBody")
		ck(a.transform==b.transform,"visual seating basis/y identical")
		var old_fit:Dictionary=a.get_meta("rock_fit")
		var new_fit:Dictionary=b.get_meta("rock_fit")
		for key in ["pitch","roll","median_gap","max_gap"]:ck(old_fit[key]==new_fit[key],"belly support fit identical "+key)
		for leg in new_fit.legs:ck(float(new_fit.legs[leg].max_penetration)<=.003,"leg support remains within old tolerance "+leg)
		ck(a.get_meta("support_height")==b.get_meta("support_height"),"exact original contact height")
		ck(a.get_child_count()==b.get_child_count() and b.get_child_count()==10,"all components retained")
		var nodes:={}
		for child:MeshInstance3D in b.get_children():
			var prior:MeshInstance3D=a.get_node(NodePath(str(child.name)))
			var old_hash:=mesh_digest(prior)
			var new_hash:=mesh_digest(child)
			var unchanged:bool=child.name in ["carapace","plastron"]
			ck((old_hash==new_hash)==unchanged,"fixed shell/belly, revised limbs and head "+str(child.name))
			ck(prior.transform==child.transform,"same component transform "+str(child.name))
			ck(prior.cast_shadow==child.cast_shadow,"same shadow submission "+str(child.name))
			var role:int=0 if child.name=="carapace" else (1 if child.name=="plastron" else (3 if str(child.name).begins_with("head_mark_") else 2))
			var mat:=child.material_override as ShaderMaterial
			ck(mat!=null and mat.shader==Finish and mat.get_shader_parameter("surface_role")==role,"single correct finish role "+str(child.name))
			nodes[str(child.name)]={"sha_before":old_hash,"sha_after":new_hash,"role":role,"tris":child.mesh.surface_get_array_index_len(0)/3}
		var original_tt:=tt.duplicate()
		original_tt.node=old
		originals.append(original_tt)
		reports.append({"home":str(tt.home),"yaw":n.rotation.y,"seating":str(b.transform),"rock_fit":b.get_meta("rock_fit"),"components":nodes})
	ck(w.motion_rng.state==before_rng and w.get("_construction_rng").state==before_construction,"baseline build didn't consume either RNG")
	# Compare original and changed nodes under the same actual unmodified
	# map animation function and reset exact motion RNG state for each A/B.
	var state0:Array=[]
	var trace:Array=[]
	for tt:Dictionary in all:state0.append(state(tt))
	for i in all.size():
		ck(state(all[i])==state(originals[i]),"initial transform and behavior state identical")
	w.set("_turtles",originals)
	for tt:Dictionary in originals:tt.slide=0.
	for dt in [.15,.30,.45]:
		w._turtle(dt)
		var sample:Array=[]
		for tt:Dictionary in originals:sample.append(state(tt))
		trace.append(sample)
	var old_rng:int=w.motion_rng.state
	w.motion_rng.state=before_rng
	w.set("_turtles",all)
	for tt:Dictionary in all:tt.slide=0.
	for j in 3:
		w._turtle([.15,.30,.45][j])
		for i in all.size():ck(state(all[i])==trace[j][i],"same slide animation pose/timing %d/%d"%[j,i])
	ck(w.motion_rng.state==old_rng,"same final motion RNG state")
	ck(w.get("_construction_rng").state==before_construction,"construction RNG unchanged")
	var shader_source:=Finish.code
	ck(not shader_source.contains("ALPHA=") and not shader_source.contains("ALPHA =") and not shader_source.contains("hint_screen_texture") and not shader_source.contains("hint_depth_texture"),"opaque shader no transparency or screen/depth sampling")
	print("TURTLE_PROFILE_TRIAL checks=",checks," failures=",failures," renderer=",RenderingServer.get_current_rendering_method())
	print("TURTLE_PROFILE_JSON ",JSON.stringify({"checks":checks,"failures":failures,"renderer":RenderingServer.get_current_rendering_method(),"baseline_file_sha":FileAccess.get_sha256(args[0]),"support_triangles":support.size()/3,"turtles":reports,"same_motion_rng":w.motion_rng.state==old_rng,"same_construction_rng":w.get("_construction_rng").state==before_construction,"compile_note":"Headless dummy: shader resource load/material assignment, not GPU compile."}))
	for tt:Dictionary in originals:
		tt.node.free()
	w.free()
	quit(1 if failures else 0)
