extends SceneTree
## Exact-source standalone microbench only. No Boot, gameplay, saves or visual claim.
const Ops := preload("ProbeOps.gd")
const SOURCE := "1f1afd6443ab514485da5c084632d19e0b1b0723"
const PLACE := "cypress_bayou"
const WORLD := "res://maps/CypressBayou.gd"
var repeats:=2
var bulk:=false
var profile_root:=""
var worker_result:={}

func _initialize() -> void:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with("--probe-profile-root="): profile_root=a.trim_prefix("--probe-profile-root=")
		elif a.begins_with("--probe-repeats="): repeats=int(a.trim_prefix("--probe-repeats="))
		elif a=="--probe-bulk": bulk=true
	call_deferred("_run")

func _fail(why:String) -> void:
	printerr("CYPRESS_BAKE_PROBE_FAIL ",why)
	quit(2)

func _run() -> void:
	var base:=profile_root.replace("\\","/").simplify_path().trim_suffix("/")
	var actual:=ProjectSettings.globalize_path("user://").replace("\\","/").simplify_path().trim_suffix("/")
	if OS.get_name()=="Windows":
		base=base.to_lower()
		actual=actual.to_lower()
	if not profile_root.is_absolute_path() or not base.get_file().begins_with("forest-trace-profile-") or not actual.begins_with(base+"/"):
		_fail("profile_not_isolated");return
	var fidelity=load("res://maps/Fidelity.gd")
	if fidelity==null or not fidelity.photoreal() or repeats<1 or repeats>3:
		_fail("Forward+ and repeats 1..3 required");return
	var baked=load("res://maps/Baked.gd")
	var base_script=load("res://maps/MapBase.gd")
	var cypress=load("res://maps/photoreal/CypressGround.gd")
	if baked==null or base_script==null or cypress==null:
		_fail("missing_source");return
	# Ordinary fingerprint computed and compared before any materialization.
	var key:String=baked.stored_key(PLACE)
	if key.is_empty() or key != baked.key_of(PLACE,WORLD):
		_fail("bake_key_mismatch");return
	var path:String=baked.path_of(PLACE)
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()<8:
		_fail("bake_unavailable");return
	var compressed_bytes:=f.get_length()
	var uncompressed_bytes:=f.get_64()
	f.close()
	if uncompressed_bytes<=0 or uncompressed_bytes>2147483647:
		_fail("unexpected_bake_prefix_or_LFS_pointer");return
	# This checksum read happens OUTSIDE timing; disk/file cache is not cold.
	var payload_sha:=FileAccess.get_sha256(path)
	if payload_sha.is_empty():
		_fail("bake_hash_failed");return
	var cap:=Engine.max_fps
	var pace:=DisplayServer.window_get_vsync_mode()
	var was_disabled:=root.disable_3d
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.disable_3d=true
	var thread:=Thread.new()
	if thread.start(_worker.bind(baked,base_script,cypress))!=OK:
		_fail("worker_start_failed");return
	while thread.is_alive(): await process_frame
	worker_result=thread.wait_to_finish()
	Engine.max_fps=cap
	DisplayServer.window_set_vsync_mode(pace)
	root.disable_3d=was_disabled
	worker_result.merge({"source":SOURCE,"place":PLACE,"bake_key":key,"bake_sha256":payload_sha,"compressed_bytes":compressed_bytes,"uncompressed_bytes":uncompressed_bytes,"measurement":"standalone_worker_cpu_api_wall_only"})
	print("CYPRESS_BAKE_PROBE "+JSON.stringify(worker_result))
	quit(0 if worker_result.get("ok",false) else 2)

func _worker(baked,base_script,cypress)->Dictionary:
	var samples:=[]
	for iteration in repeats:
		var t:=Time.get_ticks_usec()
		var bake:RefCounted=baked.for_place(PLACE,WORLD)
		var bake_us:=Time.get_ticks_usec()-t
		var parts:Dictionary=bake.parts
		if not parts.has("ground_0") or not parts.has("cypress_shore_plan_0"):
			return {"ok":false,"reason":"valid_ground_and_shore_bakes_required","samples":samples}
		var ground:Variant=parts["ground_0"]
		var plan:Variant=parts["cypress_shore_plan_0"]
		if not ground is Array or ground.size()!=Mesh.ARRAY_MAX or not ground[Mesh.ARRAY_VERTEX] is PackedVector3Array or ground[Mesh.ARRAY_VERTEX].is_empty() or not plan is Dictionary:
			return {"ok":false,"reason":"payload_schema","samples":samples}
		t=Time.get_ticks_usec()
		var forms:Dictionary=cypress.forms()
		var forms_us:=Time.get_ticks_usec()-t
		for kind:String in ["grass","sedge"]:
			if not plan.get(kind) is Array or plan[kind].is_empty() or not forms.get(kind) is Array or forms[kind].is_empty():
				return {"ok":false,"reason":"missing_real_poses_or_meshes_"+kind,"samples":samples}
			for lods:Array in forms[kind]:
				if lods.size()!=3 or lods.any(func(m): return not m is Mesh):
					return {"ok":false,"reason":"bad_mesh_tiers_"+kind,"samples":samples}
			if plan[kind].any(func(x):return not x is Transform3D or not x.is_finite()):
				return {"ok":false,"reason":"bad_pose_"+kind,"samples":samples}
		# Same MapBase._ground_body routine, untouched source. No surrogate geometry.
		var mesh_collision:=Ops.measure_mesh_collision(ground,func(land,arrays):base_script._ground_body(land,arrays))
		if mesh_collision.collision_children != 1:
			return {"ok":false,"reason":"ground_collision_not_created","samples":samples}
		var groups:=[]
		for kind:String in ["grass","sedge"]:
			var modes:=[false,true] if bulk and iteration%2==0 else ([true,false] if bulk else [false])
			for mode:bool in modes:
				var row:=Ops.measure_mm(plan[kind],forms[kind],mode)
				row["kind"]=kind
				groups.append(row)
		samples.append({"iteration":iteration+1,"bake_validate_read_decode_us":bake_us,"parts":parts.size(),"forms_load_us":forms_us,"ground":mesh_collision,"shore_base_groups":groups})
	return {"ok":true,"samples":samples,"note":"actual ground_0; base shore grass/sedge only; no outer fringe/foliage trees/materials/render/present"}
