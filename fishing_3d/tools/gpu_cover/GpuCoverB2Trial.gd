extends SceneTree
## B2 test-only. Actual MapCatalog scenes; no gameplay, bake, or settings edits.
## --cpu-only : isolated pure math/contract tests; no GPU or LFS needed.
## --bench=stock|b1|packed|b2 --place=... : no readbacks, 120 warm / 300 measured.
## --diag=b1|packed|b2 : diagnostic only with actual map and explicit readback.
## --candidate=res://tools/gpu_cover/GpuCoverB2.gd : candidate script.
const DEFAULT_CANDIDATE := "res://tools/gpu_cover/GpuCoverB2.gd"
const NEAR := 27.0
const MIDDLE := 92.0
const WARM := 120
const SAMPLES := 300
const MAX_GUST := 1.0
const PROFILE_PREFIX := "B2QA-"
const MODES := ["stock", "b1", "b1_fast", "packed", "tree_lod"]
const PLANE_PAD := .15
var checks := 0
var failures := 0
var cfg: Dictionary
var candidate: Object
var sources := {}
var reference_mirrors := []
var diag_target: Dictionary = {}
var physics_before: Dictionary = {}
var play_world: Node3D
var play_eye: Camera3D
var play_mode := "stock"
var play_pending := ""
var stable_frames := 0
var key8 := false
var key9 := false
var key10 := false
var key11 := false

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GPU_COVER_B2_FAIL ", label)

func finish() -> void:
	print("GPU_COVER_B2_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

static func _tier(d: float, a: float = NEAR, b: float = MIDDLE) -> int:
	# Half-open exclusive intervals; no overlap, no hole.
	return 0 if d < a else (1 if d < b else 2)

static func _row(raw: PackedByteArray, at: int, stride: int) -> PackedFloat32Array:
	return raw.slice(at * stride * 4, (at + 1) * stride * 4).to_float32_array()

static func _root(row: PackedFloat32Array) -> Vector3:
	return Vector3(row[3], row[7], row[11])

static func _record(x: float, y: float = 0.0, z: float = 0.0, xscale: float = 1.0) -> PackedFloat32Array:
	return PackedFloat32Array([xscale,0.,0.,x,0.,1.,0.,y,0.,0.,1.,z])

# Same conservative geometric contract as B1, independent CPU implementation.
static func _inside(row: PackedFloat32Array, p: PackedFloat32Array, mask: int) -> bool:
	if mask == 0: return true
	var c := Vector3(p[48],p[49],p[50])
	var radius: float = p[51]
	var a := Vector3(row[0],row[1],row[2])
	var b := Vector3(row[4],row[5],row[6])
	var d := Vector3(row[8],row[9],row[10])
	var at := Vector3(a.dot(c), b.dot(c), d.dot(c)) + _root(row)
	for view in 2:
		if (mask & (1 << view)) == 0: continue
		var inside := true
		for i in 6:
			var k := (view*6+i)*4
			var n := Vector3(p[k],p[k+1],p[k+2])
			var support: float = radius * (n.x*a+n.y*b+n.z*d).length()
			var roundoff: float = maxf(.0001,.00001*(absf(p[k+3])+n.abs().dot(at.abs())+support))
			if n.dot(at)-p[k+3] > support+roundoff:
				inside = false
				break
		if inside: return true
	return false

static func _row_key(bytes: PackedByteArray, at: int, stride: int) -> String:
	return bytes.slice(at*stride*4,(at+1)*stride*4).hex_encode()

static func _hist(raw: PackedByteArray, n: int, stride: int) -> Dictionary:
	var result := {}
	for i in n:
		var key := _row_key(raw,i,stride)
		result[key] = int(result.get(key,0))+1
	return result

func _fixtures() -> void:
	for d in [26.8,26.999,27.0,27.001,27.2,91.8,91.999,92.0,92.001,92.2]:
		var votes := [d<NEAR, d>=NEAR and d<MIDDLE, d>=MIDDLE]
		check(votes.count(true)==1 and votes[_tier(d)], "exclusive half-open %.3f"%d)
	check(_tier(0.)==0 and _tier(500.)==2,"endpoint tiers")
	# Distances use actual instance root in world coordinates, not tile center.
	var r := _record(20.,0.,0.)
	var cell := Transform3D(Basis.IDENTITY,Vector3(10.,0.,0.))
	check(_tier((cell*_root(r)).length())==1 and _tier(cell.origin.length())==0,"root differs from cell")
	# Two view volumes x≈0 and x≈8, and union conservatism.
	var p := PackedFloat32Array()
	for x in [0.,8.]:
		p.append_array(PackedFloat32Array([1.,0.,0.,x+2.,-1.,0.,0.,2.-x,
			0.,1.,0.,2.,0.,-1.,0.,2.,0.,0.,1.,2.,0.,0.,-1.,2.]))
	p.append_array(PackedFloat32Array([0.,0.,0.,.5]))
	check(_inside(_record(0.),p,1),"eye interior")
	check(not _inside(_record(8.),p,1),"eye rejects reflection-only")
	check(_inside(_record(8.),p,3),"union keeps reflection-only")
	check(not _inside(_record(4.),p,3),"union gap rejects")
	check(_inside(_record(4.),p,0),"invalid view fails open")
	check(_inside(_record(2.5),p,1),"boundary retained")
	check(_inside(_record(3.,0.,0.,2.),p,1),"nonuniform support")
	var one := _record(0.).to_byte_array()
	var two := _record(8.).to_byte_array()
	var src := one + two + one
	check(_hist(src,3,12)==_hist(two+one+one,3,12),"multiset order independent")
	check(_hist(src,3,12)!=_hist(two+two+one,3,12),"duplicate cannot hide missing row")
	var family := [_hist(one+one,2,12),_hist(two,1,12),{}]
	check(_family_counts(family)==_hist(src,3,12),"exclusive total across levels")

static func _family_counts(rows: Array) -> Dictionary:
	var all := {}
	for row in rows:
		for key in row:
			all[key] = int(all.get(key,0))+int(row[key])
	return all

func _args() -> Dictionary:
	var result := {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"): continue
		var s := a.substr(2)
		if s.find("=")<0: result[s]=true
		else: result[s.get_slice("=",0)] = s.substr(s.find("=")+1)
	return result

func _run() -> void:
	_fixtures()
	cfg = _args()
	if cfg.has("cpu-only"):
		finish()
		return
	if cfg.has("guard-only"):
		var script:Script=load(String(cfg.get("candidate",DEFAULT_CANDIDATE)))
		check(script!=null and script.can_instantiate(),"B2 candidate headless parse")
		if script!=null and script.can_instantiate():
			candidate=script.new()
			var world:=Node3D.new()
			root.add_child(world)
			var eye:=Camera3D.new()
			root.add_child(eye)
			var mirror:=Camera3D.new()
			root.add_child(mirror)
			for mode in MODES.slice(1):
				var state:Dictionary=candidate.attach(world,eye,mirror,{"mode":mode})
				check(not state.get("active",false) and state.get("reason","")=="not_forward_plus","headless fallback "+mode)
				candidate.detach()
				check(not candidate.status().get("active",false),"headless restore "+mode)
			world.queue_free()
			eye.queue_free()
			mirror.queue_free()
			await process_frame
		finish()
		return
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_rendering_device()==null:
		check(false,"live needs real Forward+ RD; not a GPU pass")
		finish()
		return
	var mode := String(cfg.get("bench",cfg.get("diag","stock" if cfg.has("play") else "")))
	var diag := cfg.has("diag")
	var place := String(cfg.get("place","sanbit_reservoir" if mode=="tree_lod" else "mist_valley"))
	var valid := mode in MODES and place in ["mist_valley","sanbit_reservoir"]
	valid = valid and (mode!="tree_lod" or place=="sanbit_reservoir") and (not diag or mode!="stock")
	var motion:=String(cfg.get("motion","static"))
	valid=valid and motion in ["static","turn","boundary"] and (motion!="boundary" or place=="sanbit_reservoir")
	check(valid,"mode/place: compare B1 modes on same Mist; tree_lod on Sanbit")
	var profile := String(cfg.get("profile-tag",""))
	var actual := ProjectSettings.globalize_path("user://").replace("\\","/").trim_suffix("/")
	print("GPU_COVER_B2_PROFILE ",actual)
	check(profile.begins_with(PROFILE_PREFIX) and actual.get_file()==profile,"isolated user:// exact tag")
	if failures>0:
		finish()
		return
	if mode!="stock" or cfg.has("play"):
		var path := String(cfg.get("candidate",DEFAULT_CANDIDATE))
		var script: Script = load(path)
		check(script!=null and script.can_instantiate(),"candidate loads")
		if failures>0:
			finish()
			return
		candidate=script.new()
	if cfg.has("play"):
		check(change_scene_to_file("res://Boot.tscn")==OK,"actual Boot scene")
		print("GPU_COVER_B2_PLAY F8 cycle structures; F11 packed↔tree_lod (Sanbit only); F9 restore; F10 status; default stock.")
		return
	await _map_run(mode,place,diag)
	finish()

func _set_eye(world,eye: Camera3D,v:Array) -> void:
	eye.position=Vector3(v[0][0],v[0][1],v[0][2])
	eye.rotation_degrees=Vector3(v[1][0],v[1][1],v[1][2])
	if v.size()>2:
		eye.position.y=float(world.drawn_height(eye.position.x,eye.position.z))+1.62
	world.reflect_lake(eye)

func _frames(world,eye: Camera3D,n:int) -> void:
	for i in n:
		world.reflect_lake(eye)
		await process_frame

func _wait_active(world, eye: Camera3D) -> bool:
	for i in 180:
		world.reflect_lake(eye)
		await process_frame
		var st:Dictionary=candidate.status()
		if st.get("active",false):
			print("GPU_COVER_B2_STATUS ",st)
			return true
		if st.get("reason","")!="not_ready": break
	print("GPU_COVER_B2_INACTIVE ",candidate.status())
	return false

func _state_ok(st: Dictionary, mode: String) -> bool:
	# Refuse silent fallback, wrong path or no work.
	return bool(st.get("active",false)) and String(st.get("reason",""))=="active" and int(st.get("source_instances",0))>0 and str(st.get("mode",""))==mode

# Cumulative monotonic instrumentation counters. No render data reads in
# measurement. The integration may use a perf_snapshot() or status().timings.
func _instrument() -> Dictionary:
	if candidate==null: return {}
	var v:Variant=candidate.call("perf_snapshot") if candidate.has_method("perf_snapshot") else candidate.status().get("timings",{})
	return v.duplicate(true) if v is Dictionary else {}

func _instrument_update(before: Dictionary, after: Dictionary, label: String, mode:String, batches:int) -> void:
	var required := ["packet_us","enqueue_us","queue_wait_us","render_cpu_us","packet_bytes","dispatches","copies","copy_bytes","draw_commands"]
	var delta := {}
	for key in required:
		check(before.has(key) and after.has(key),label+" counter "+key)
		if before.has(key) and after.has(key):
			var d: float = float(after[key])-float(before[key])
			check(d>=0.,label+" monotonic "+key)
			delta[key]=d
	# GPU times may be asynchronous or unsupported. Preserve that explicitly;
	# never pretend a CPU queue timer is a GPU duration.
	for key in ["gpu_us","gpu_samples","gpu_reset_us","gpu_cull_us","gpu_finalize_us","gpu_copy_us","gpu_compute_ns","gpu_copy_ns","gpu_total_ns","timing_frames","render_frames","inline_enqueues"]:
		if before.has(key) and after.has(key):
			delta[key]=float(after[key])-float(before[key])
	if delta.has("dispatches"): check(delta.dispatches>0,label+" actual compute dispatch")
	if delta.has("render_frames"):
		var rendered:int=int(delta.render_frames)
		check(rendered>=SAMPLES-1,label+" render thread completed frame counters")
		var packed:=mode in ["packed","tree_lod"]
		check(int(delta.get("dispatches",-1))==3*rendered*(1 if packed else batches),label+" exact dispatch count")
		check(int(delta.get("copies",-1))==(2*rendered*batches if packed else 0),label+" exact GPU copy count")
	if delta.has("timing_frames"):
		check(int(delta.get("packet_bytes",-1))==208*int(delta.timing_frames)*(batches if mode=="b1" else 1),label+" exact dynamic packet upload bytes")
	print("GPU_COVER_B2_INSTRUMENT "+label+" "+JSON.stringify(delta))

func _bench_view(world,eye:Camera3D,mode:String,id:String,view:Array,out:String) -> void:
	_set_eye(world,eye,view)
	await _frames(world,eye,WARM)
	var n:=0
	var c0:Dictionary=candidate.status() if candidate!=null else {}
	var t0:=_instrument()
	var start_ok:=candidate==null or _state_ok(c0,mode)
	if candidate!=null:
		check(start_ok,id+" active before timed run")
	var state_failures:=0
	var cheap_state:=candidate!=null and candidate.has_method("frame_active")
	var motion:=String(cfg.get("motion","static"))
	var yaw:=eye.rotation_degrees.y
	var pivot:=Vector3.ZERO
	var flat:=Vector3.RIGHT
	if motion=="boundary":
		pivot=_boundary_target(world,eye)
		check(pivot.is_finite(),"real tree root for moving performance sweep")
		if not pivot.is_finite():return
		flat=eye.global_position-pivot
		flat.y=0.
		flat=flat.normalized() if flat.length()>.1 else Vector3.RIGHT
	var times:Array[float]=[]
	var last:=Time.get_ticks_usec()
	for i in SAMPLES:
		if motion=="turn":eye.rotation_degrees.y=yaw+180.*(i%2)
		elif motion=="boundary":
			var d0:float=27.0 if i<SAMPLES/2 else 92.0
			var d:float=d0+sin(TAU*float(i%75)/75.)*1.3
			eye.global_position=pivot+flat*sqrt(d*d-1.62*1.62)+Vector3.UP*1.62
			eye.look_at(pivot+Vector3.UP*3.,Vector3.UP)
		world.reflect_lake(eye)
		await process_frame
		var now:=Time.get_ticks_usec()
		times.append(float(now-last)/1000.0)
		last=now
		# Lightweight CPU counters only; no buffer_get_data, screenshot,
		# timestamp sync or node/mesh getters in the measured loop.
		if candidate!=null:
			# The public status() copies cumulative perf under a mutex. Avoid
			# that lock/contention inside the timing loop.
			var active:bool=candidate.call("frame_active",mode) if cheap_state else (candidate.get("_active")==true and candidate.get("_mode")==mode and candidate.get("_reason")=="active")
			if not active:state_failures+=1
	var t1:=_instrument()
	if candidate!=null:
		var end:Dictionary=candidate.status()
		n=int(end.get("frames",0))
		check(state_failures==0 and _state_ok(end,mode),id+" no intermediate fallback/mode switch")
		check(n-int(c0.get("frames",0))>=SAMPLES-1,id+" render callback observed nearly every frame")
		_instrument_update(t0,t1,mode+" "+id,mode,int(c0.get("replaced_nodes",0)))
		if cfg.has("gpu-capture"):
			# Permit delayed read-only GPU timing availability. Do NOT mix
			# post-window CPU counters into the timed deltas above.
			await _frames(world,eye,8)
			var resolved:=_instrument()
			var delayed:Dictionary={}
			for key in ["gpu_samples","gpu_us","gpu_reset_us","gpu_cull_us","gpu_finalize_us","gpu_copy_us","gpu_compute_ns","gpu_copy_ns","gpu_total_ns"]:
				if resolved.has(key) and t0.has(key):delayed[key]=float(resolved[key])-float(t0[key])
			var ids: Array=resolved.get("gpu_frame_ids", [])
			var prior_ids: Array=t0.get("gpu_frame_ids", [])
			delayed["sample_frame_ids"] = ids.slice(prior_ids.size())
			check(delayed.get("gpu_samples",0)>0,id+" requested asynchronous GPU timestamps available")
			print("GPU_COVER_B2_GPU_DELAYED ",JSON.stringify({"mode":mode,"view":id,"extra_render_frames":8,"delta":delayed,"note":"GPU sample interval may include trailing/warm frames; use frame IDs for exact attribution"}))
	times.sort()
	var validity := start_ok and state_failures==0 and (candidate==null or n-int(c0.get("frames",0))>=SAMPLES-1)
	print("GPU_COVER_B2_BENCH mode=%s motion=%s view=%s valid=%s internal_p50=%.3f internal_p95=%.3f internal_p99=%.3f"%( [mode,motion,id,str(validity),times[150],times[284],times[296]]))
	if out!="":
		DirAccess.make_dir_recursive_absolute(out)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png"%[mode,id]))

func _capture_originals(world:Node3D) -> void:
	var rng:Variant=world.get("_construction_rng")
	physics_before={"rng":rng.state if rng!=null else null,"solids":[]}
	for item in world.find_children("*","StaticBody3D",true,false):
		var b:=item as StaticBody3D
		var shapes:Array=[]
		for c in b.get_children():
			if c is CollisionShape3D:shapes.append([c,c.shape,c.transform,c.disabled])
		physics_before.solids.append([b,b.collision_layer,b.collision_mask,shapes])
	sources.clear()
	reference_mirrors.clear()
	for item in world.find_children("*","MultiMeshInstance3D",true,false):
		var node:=item as MultiMeshInstance3D
		if node.multimesh==null or node.multimesh.mesh==null: continue
		var name:=String(node.name)
		if name.begins_with("ScanTreeMirror_") or name.begins_with("ScanTreeShade_") or name.begins_with("ScanTreeFar_"):
			reference_mirrors.append({"node":node,"mm":node.multimesh,"mesh":node.multimesh.mesh,"material":node.material_override,
				"layers":node.layers,"cast":node.cast_shadow,"visible":node.visible,"begin":node.visibility_range_begin,"end":node.visibility_range_end,
				"count":node.multimesh.instance_count,"transform":node.global_transform,"buffer":node.multimesh.buffer})
		elif name.begins_with("ScanTree_") or name.begins_with("ScanCover_"):
			# Diagnostic only, never the benchmark.
			var laid:Variant=node.get_meta("laid") if node.has_meta("laid") else null
			sources[name]={"buffer":node.multimesh.buffer.to_byte_array(),"transform":node.global_transform,"node":node,"mm":node.multimesh,"mesh":node.multimesh.mesh,
				"material":node.material_override,"layers":node.layers,"cast":node.cast_shadow,"visible":node.visible,"begin":node.visibility_range_begin,"end":node.visibility_range_end,
				"count":node.multimesh.instance_count,"laid":laid.duplicate(true) if laid is Array or laid is Dictionary else laid}

func _reference_intact() -> void:
	for item in reference_mirrors:
		var n:MultiMeshInstance3D=item.node
		var ok:bool=is_instance_valid(n) and n.multimesh==item.mm and n.multimesh.mesh==item.mesh and n.material_override==item.material and n.layers==item.layers and n.cast_shadow==item.cast and n.visible==item.visible and n.visibility_range_begin==item.begin and n.visibility_range_end==item.end and n.multimesh.instance_count==item.count and n.global_transform==item.transform and n.multimesh.buffer==item.buffer
		check(ok,"untouched dedicated reflection/shadow/far node "+str(n.name) if is_instance_valid(n) else "dedicated source still exists")

func _physics_intact(world:Node3D) -> void:
	var rng:Variant=world.get("_construction_rng")
	check(physics_before.get("rng")== (rng.state if rng!=null else null),"construction RNG unchanged")
	var now:=world.find_children("*","StaticBody3D",true,false)
	var solids:Array=physics_before.get("solids",[])
	check(now.size()==solids.size(),"static collision total")
	for r in solids:
		var body:StaticBody3D=r[0]
		var valid:bool=is_instance_valid(body) and body in now and body.collision_layer==r[1] and body.collision_mask==r[2]
		if valid:
			for q in r[3]:
				var c:CollisionShape3D=q[0]
				valid=valid and is_instance_valid(c) and c.shape==q[1] and c.transform==q[2] and c.disabled==q[3]
		check(valid,"static shape/layers unchanged")

func _originals_intact(restored:bool) -> void:
	for name in sources:
		var o:Dictionary=sources[name]
		var n:MultiMeshInstance3D=o.node
		var valid:=is_instance_valid(n)
		check(valid,name+" original source object still present")
		if not valid:continue
		var same:bool=n.multimesh==o.mm and n.multimesh.mesh==o.mesh and n.material_override==o.material and n.layers==o.layers and n.cast_shadow==o.cast and n.visibility_range_begin==o.begin and n.visibility_range_end==o.end and n.multimesh.instance_count==o.count and n.global_transform==o.transform and (n.get_meta("laid") if n.has_meta("laid") else null)==o.laid
		check(same,name+" mesh/material/LOD/layer/pose metadata unchanged")
		if restored:check(n.visible==o.visible and n.multimesh.buffer.to_byte_array()==o.buffer,name+" original source restored and raw rows equal")

func _actual_planes(batch:Dictionary,cam: Camera3D,index:int) -> void:
	if cam==null or not (int(batch.get("view_mask",0)) & (1<<index)):return
	var raw:PackedByteArray=batch.get("params",PackedByteArray())
	var p:=raw.to_float32_array()
	if p.size()<48:return
	var tf:Transform3D=batch.get("transform",Transform3D.IDENTITY)
	var planes:=cam.get_frustum()
	var ok:=true
	for i in 6:
		var k: int=(index*6+i)*4
		var n:=Vector3(p[k],p[k+1],p[k+2])
		var d:float=p[k+3]
		var found:=false
		for actual in planes:
			var local_n:Vector3=tf.basis.transposed()*actual.normal
			var local_d:float=actual.d-actual.normal.dot(tf.origin)+PLANE_PAD
			var length:=local_n.length()
			var l:=n.length()
			if length>0.0 and l>0.0 and (local_n/length).distance_to(n/l)<.0004 and absf(local_d/length-d/l)<.02:
				found=true
				break
		ok=ok and found
	check(ok,str(batch.get("name","?"))+" actual current camera planes view "+str(index))

func _diag_batch(b:Dictionary,mode:String,eye:Camera3D) -> Dictionary:
	var src:PackedByteArray=b.get("source",PackedByteArray())
	var dst:PackedByteArray=b.get("compact",PackedByteArray())
	var stride:int=b.get("stride_floats",0)
	var cap:int=b.get("capacity",-1)
	var count:int=b.get("visible_count",-1)
	var raw:PackedByteArray=b.get("params",PackedByteArray())
	var params:=raw.to_float32_array()
	var name:=String(b.get("name","?"))
	var mask:int=b.get("view_mask",-1)
	var valid:=stride>=12 and cap>=0 and count>=0 and count<=cap and src.size()>=cap*stride*4 and dst.size()>=count*stride*4 and params.size()>=52 and mask>=0 and mask<=3
	check(valid,name+" debug buffers valid")
	if not valid: return {}
	var tf:Transform3D=b.get("transform",Transform3D.IDENTITY)
	var tier:int=b.get("lod",-1)
	var family:=String(b.get("family",""))
	var is_tree := mode=="tree_lod" and str(b.get("routing",""))=="tree_lod"
	if mode=="tree_lod" and name.begins_with("ScanTree_"):
		check(is_tree,name+" selected main tree has explicit tree_lod routing")
	var packet_eye:Vector3=eye.global_position
	if is_tree:
		check(tier>=0 and tier<=2 and b.has("family"),name+" B2 tier/family contract")
		var threshold:Variant=b.get("lod_thresholds")
		check(threshold is Vector2 and threshold==Vector2(NEAR,MIDDLE),name+" exact 27/92")
		var e:Variant=b.get("eye_pos")
		check(e is Vector3 and e.distance_to(eye.global_position)<.005,name+" current eye, no stale LOD")
		if e is Vector3: packet_eye=e
		check(mask==1,name+" B2 main-view only")
	check(bool(b.get("original_match",false)),name+" debug original GPU raw buffer matches")
	var expected:Dictionary={}
	var n:=0
	for i in cap:
		var row:=_row(src,i,stride)
		if is_tree and _tier(packet_eye.distance_to(tf*_root(row)))!=tier:
			continue
		if _inside(row,params,mask):
			var key:=_row_key(src,i,stride)
			expected[key]=int(expected.get(key,0))+1
			n+=1
	var actual:=_hist(dst,count,stride)
	check(n==count and expected==actual,name+" exact independent retained multiset")
	var surface_counts:Array=b.get("surface_counts",[])
	check(not surface_counts.is_empty(),name+" per-surface commands")
	for command in surface_counts: check(int(command)==count,name+" command count")
	check(sources.has(name),name+" explicit original source provenance")
	if sources.has(name):
		check(src.slice(0,cap*stride*4)==sources[name].buffer,name+" raw original rows")
	var sorted:=actual.keys()
	sorted.sort()
	var receipt:=""
	for key in sorted:receipt+=key+":"+str(actual[key])+";"
	return {"family":family,"tier":tier,"rows":actual,"source":_hist(src,cap,stride),"tree":is_tree,"fingerprint":name+":"+receipt.sha256_text()}

func _read_diag(world,eye:Camera3D,mode:String,label:String) -> void:
	candidate.request_debug_readback()
	var data:Dictionary={}
	for i in 90:
		world.reflect_lake(eye)
		await process_frame
		data=candidate.debug_readback()
		if data.get("ready",false): break
	check(data.get("ready",false) and data.get("errors",[]).is_empty(),label+" readback")
	var batches:Array=data.get("batches",[])
	check(not batches.is_empty(),label+" nonempty debug batches")
	var families:Dictionary={}
	var fingerprints:Array[String]=[]
	for b in batches:
		var result:=_diag_batch(b,mode,eye)
		_actual_planes(b,eye,0)
		_actual_planes(b,world.get("mirror"),1)
		if result.has("fingerprint"):fingerprints.append(result.fingerprint)
		if result.get("tree",false):
			var id:String=result.family
			if not families.has(id): families[id]=[]
			families[id].append(result)
	if mode=="tree_lod":
		check(not families.is_empty(),label+" at least one paired tree family")
		for id in families:
			var levels:Array=families[id]
			var tiers:Dictionary={}
			var rows:Array=[]
			for item in levels:
				check(not tiers.has(item.tier),id+" one destination per tier")
				tiers[item.tier]=true
				rows.append(item.rows)
				check(item.source==levels[0].source,id+" same family source per tier")
			check(tiers.size()==3,id+" all three real LOD destinations")
			var total:=_family_counts(rows)
			for key in total:
				check(int(total[key])<=int(levels[0].source.get(key,0)),id+" no duplicate or invented instance across LOD")
		if label.begins_with("root_boundary") and not diag_target.is_empty():
			var targets:Array=families.get(diag_target.family,[])
			var expected_tier:=_tier(eye.global_position.distance_to(diag_target.world))
			var target_found:=false
			for q in targets:
				if q.tier==expected_tier and q.rows.has(diag_target.row_key):target_found=true
			check(target_found,label+" explicitly targeted eligible root present in correct tier")
	_reference_intact()
	fingerprints.sort()
	print("GPU_COVER_B2_DIAG_FINGERPRINT %s mode=%s SHA256=%s batches=%d"%[label,mode,"|".join(fingerprints).sha256_text(),fingerprints.size()])
	print("GPU_COVER_B2_DIAG %s retained=%d batches=%d families=%d"%[label,int(data.get("count",0)),batches.size(),families.size()])

func _boundary_target(world:Node3D,eye:Camera3D) -> Vector3:
	var closest:=Vector3.INF
	var d:=INF
	for item in world.find_children("ScanTree_*","MultiMeshInstance3D",true,false):
		var n:=item as MultiMeshInstance3D
		if n.visibility_range_begin!=0.0 or not n.has_meta("laid"): continue
		for pose in n.get_meta("laid"):
			var p:Vector3=n.global_transform*pose.origin
			var q:=p.distance_to(eye.global_position)
			if q<d:
				d=q
				closest=p
	return closest

func _map_run(mode:String,place:String,diag:bool) -> void:
	root.size=Vector2i(1920,1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var catalog:Script=load("res://maps/MapCatalog.gd")
	var world:Node3D=catalog.create(place)
	root.add_child(world)
	var eye:=Camera3D.new()
	eye.fov=70.
	eye.far=maxf(420.,float(world.get("view_far")) if world.get("view_far")!=null else 0.)
	root.add_child(eye)
	eye.current=true
	world.hear("day","clear")
	var mirror:Camera3D=world.get("mirror")
	check(mirror!=null,"actual mirror camera")
	if mirror==null:return
	var route:Script=load("res://maps/MirrorOnly.gd")
	route.part(world,mirror,eye)
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenery/look/views/%s.json"%place))
	check(not views.is_empty(),"canonical map views")
	if views.is_empty():return
	_set_eye(world,eye,views.values()[0])
	await _frames(world,eye,30)
	if diag:_capture_originals(world)
	if candidate!=null:
		candidate.attach(world,eye,mirror,{"max_gust":MAX_GUST,"mode":mode,"gpu_capture":cfg.has("gpu-capture")})
		check(await _wait_active(world,eye),"requested mode activates")
		if failures>0:
			candidate.detach()
			return
	if diag:
		_originals_intact(false)
		_physics_intact(world)
	var out:=String(cfg.get("out",""))
	for id in views:
		if diag:
			_set_eye(world,eye,views[id])
			await _frames(world,eye,3)
			await _read_diag(world,eye,mode,id)
		else:
			await _bench_view(world,eye,mode,id,views[id],out)
			if String(cfg.get("motion","static"))!="static":break
	if diag and mode=="tree_lod":
		_set_eye(world,eye,views.values()[0])
		var p:Vector3=diag_target.get("world",Vector3.INF)
		check(p.is_finite(),"actual eligible tree root for threshold sweeps")
		if p.is_finite():
			# Diagnostic camera only; no walking/collision claim. Same root,
			# fixed eye 1.62m above root, exact 3D distance (not cell distance).
			var flat:=eye.global_position-p
			flat.y=0.
			flat=flat.normalized() if flat.length()>.1 else Vector3.RIGHT
			for dist in [26.8,26.99,27.01,27.2,27.01,26.99,26.8,91.8,91.99,92.01,92.2,92.01,91.99,91.8]:
				eye.global_position=p+flat*sqrt(dist*dist-1.62*1.62)+Vector3.UP*1.62
				eye.look_at(p+Vector3.UP*3.,Vector3.UP)
				await _frames(world,eye,1)
				await _read_diag(world,eye,mode,"root_boundary_%.3f"%dist)
		# Real consecutive snaps; readback after final pose, not within timing.
		var start:int=candidate.status().get("frames",0)
		for i in 12:
			eye.rotation_degrees.y+=180.
			world.reflect_lake(eye)
			await process_frame
		check(int(candidate.status().get("frames",0))-start>=11,"consecutive snap turns dispatch every frame")
		await _read_diag(world,eye,mode,"after_snap")
	if candidate!=null and diag:
		# Test active-mode safety, not merely attach refusal.
		var old_taa:=root.use_taa
		root.use_taa=true
		await _frames(world,eye,4)
		check(not candidate.status().get("active",false) and candidate.status().get("reason","")=="motion_vectors","active TAA fallback")
		_originals_intact(true)
		root.use_taa=old_taa
		check(await _wait_active(world,eye),"TAA reset reactivates")
		var old_scale:=root.scaling_3d_scale
		var old_mode:=root.scaling_3d_mode
		root.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2
		root.scaling_3d_scale=.8
		await _frames(world,eye,4)
		check(not candidate.status().get("active",false) and candidate.status().get("reason","")=="motion_vectors","active FSR2 fallback")
		_originals_intact(true)
		root.scaling_3d_mode=old_mode
		root.scaling_3d_scale=old_scale
		check(await _wait_active(world,eye),"FSR2 reset reactivates")
		var old_mask:=mirror.cull_mask
		mirror.cull_mask=old_mask^2
		await _frames(world,eye,4)
		check(not candidate.status().get("active",false) and candidate.status().get("reason","")=="view_mask_changed","live mirror mask change fallback")
		_originals_intact(true)
		mirror.cull_mask=old_mask
		check(await _wait_active(world,eye),"mirror mask restore reactivates")
		_physics_intact(world)
	if candidate!=null:
		candidate.detach()
		await _frames(world,eye,4)
		check(not candidate.status().get("active",false),"candidate restored")
		if diag:
			_reference_intact()
			_originals_intact(true)
			_physics_intact(world)


func _process(_delta:float) -> bool:
	if not cfg.get("play",false) or candidate==null:return false
	var found:=root.find_child("Place_mist_valley",true,false) as Node3D
	if found==null:found=root.find_child("Place_sanbit_reservoir",true,false) as Node3D
	var eye:=root.get_camera_3d()
	if not is_instance_valid(play_world) or found!=play_world or eye!=play_eye:
		if play_mode!="stock" or play_pending!="":candidate.detach()
		play_world=found
		play_eye=eye
		play_mode="stock"
		play_pending=""
		stable_frames=0
	else:stable_frames+=1
	var f8:=Input.is_physical_key_pressed(KEY_F8)
	var f9:=Input.is_physical_key_pressed(KEY_F9)
	var f10:=Input.is_physical_key_pressed(KEY_F10)
	var f11:=Input.is_physical_key_pressed(KEY_F11)
	if f9 and not key9:
		candidate.detach()
		play_pending=""
		play_mode="stock"
		print("GPU_COVER_B2_PLAY restore")
	if f8 and not key8:
		if is_instance_valid(play_world) and is_instance_valid(play_eye) and play_world.is_node_ready() and stable_frames>60:
			var available:=["stock","b1","b1_fast","packed"]
			var old:=play_pending if play_pending!="" else play_mode
			play_pending=available[(available.find(old)+1)%available.size()]
			candidate.detach()
			play_mode="stock"
			print("GPU_COVER_B2_PLAY pending ",play_pending)
		else:print("GPU_COVER_B2_PLAY select Mist or Sanbit, wait until playable")
	if f11 and not key11:
		if is_instance_valid(play_world) and String(play_world.get("place_id"))=="sanbit_reservoir" and play_pending=="" and play_mode in ["packed","tree_lod"]:
			play_pending="tree_lod" if play_mode=="packed" else "packed"
			candidate.detach()
			play_mode="stock"
			print("GPU_COVER_B2_PLAY pending LOD-only comparison ",play_pending)
		else:print("GPU_COVER_B2_PLAY F11 requires active packed/tree_lod at Sanbit")
	if play_pending!="" and not f8 and not f11:
		# Detach queued disposal before attaching a second mode; no scene rebuild.
		var target:=play_pending
		play_pending=""
		if target!="stock" and is_instance_valid(play_world) and is_instance_valid(play_eye):
			var mirror:Camera3D=play_world.get("mirror")
			if mirror!=null:
				print("GPU_COVER_B2_PLAY requested ",candidate.attach(play_world,play_eye,mirror,{"mode":target,"max_gust":MAX_GUST,"gpu_capture":cfg.has("gpu-capture")}))
				play_mode=target
	if f10 and not key10:
		print("GPU_COVER_B2_PLAY_STATUS ",candidate.status())
		print("GPU_COVER_B2_PLAY_PERF ",_instrument())
	key8=f8
	key9=f9
	key10=f10
	key11=f11
	return false
