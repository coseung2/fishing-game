extends SceneTree
## Independent merged-ScanTree experiment verification. No game/map/bake changes.
## --cpu-only | --guard-only | --diag=merged_no_cull|merged_gpu
## --bench=stock|merged_no_cull|merged_gpu [--motion=static|turn|boundary]
## --play: actual Boot (F8 modes, F9 restore, F10 state), test profile only.
const CANDIDATE := "res://tools/gpu_cover/GpuCoverB3.gd"
const NEAR := 27.0
const MID := 60.0
const WARM := 120
const FRAMES := 300
const MODES := ["stock","merged_no_cull","merged_gpu","merged_packed"]
const PLANE_PAD := .15
var cfg:Dictionary={}
var checks:=0
var failures:=0
var candidate:Object
var sources:Dictionary={}
var guards:Array=[]
var physics_before:Dictionary={}
var selected:Dictionary={}
var target:Dictionary={}
var play_world:Node3D
var play_eye:Camera3D
var play_state:="stock"
var pending:=""
var stable:=0
var k8:=false
var k9:=false
var k10:=false
var active_api:=false

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("GPU_COVER_B3_FAIL ",label)

func finish()->void:
	print("GPU_COVER_B3_TRIAL: %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)

static func _tier(distance:float)->int:
	return 0 if distance<NEAR else (1 if distance<MID else 2)

static func _row(raw:PackedByteArray,i:int,stride:int)->PackedFloat32Array:
	return raw.slice(i*stride*4,(i+1)*stride*4).to_float32_array()

static func _tf(row:PackedFloat32Array)->Transform3D:
	return Transform3D(Basis(Vector3(row[0],row[4],row[8]),Vector3(row[1],row[5],row[9]),Vector3(row[2],row[6],row[10])),Vector3(row[3],row[7],row[11]))

static func _packed(tf:Transform3D)->PackedFloat32Array:
	var b:=tf.basis
	var p:=tf.origin
	return PackedFloat32Array([b.x.x,b.y.x,b.z.x,p.x,b.x.y,b.y.y,b.z.y,p.y,b.x.z,b.y.z,b.z.z,p.z])

static func _world_key(t:Transform3D)->String:
	# Exact float32 world transforms. Normalize signed zero only; no lossy
	# millimetre quantization (TreeScan's root hash can change at tiny bounds).
	var row:=_packed(t)
	for i in row.size():
		if row[i]==0.0:row[i]=0.0
	return row.to_byte_array().hex_encode()

static func _append_hist(out:Dictionary,raw:PackedByteArray,count:int,stride:int,xf:Transform3D)->void:
	for i in count:
		var key:=_world_key(xf*_tf(_row(raw,i,stride)))
		out[key]=int(out.get(key,0))+1

static func _add_hist(dst:Dictionary,src:Dictionary)->void:
	for key in src:
		dst[key]=int(dst.get(key,0))+int(src[key])

static func _inside(row:PackedFloat32Array,p:PackedFloat32Array,mask:int)->bool:
	if mask==0:return true
	var c:=Vector3(p[48],p[49],p[50])
	var radius:float=p[51]
	var a:=Vector3(row[0],row[1],row[2])
	var b:=Vector3(row[4],row[5],row[6])
	var d:=Vector3(row[8],row[9],row[10])
	var center:=Vector3(a.dot(c)+row[3],b.dot(c)+row[7],d.dot(c)+row[11])
	for view in 2:
		if (mask&(1<<view))==0:continue
		var yes:=true
		for i in 6:
			var k:=(view*6+i)*4
			var n:=Vector3(p[k],p[k+1],p[k+2])
			var support:=radius*(n.x*a+n.y*b+n.z*d).length()
			var eps:=maxf(.0001,.00001*(absf(p[k+3])+n.abs().dot(center.abs())+support))
			if n.dot(center)-p[k+3]>support+eps:
				yes=false
				break
		if yes:return true
	return false

func _fixtures()->void:
	for d in [26.8,26.999,27.0,27.001,27.2,59.8,59.999,60.0,60.001,60.2]:
		var slots:=[d<NEAR,d>=NEAR and d<MID,d>=MID]
		check(slots.count(true)==1 and slots[_tier(d)],"one tier %.3f"%d)
	check(_tier(92.)==2 and _tier(0.)==0,"27/60 not old 27/92")
	var a:=Transform3D(Basis.IDENTITY,Vector3(8.,0.,-8.))
	var b:=Transform3D(Basis.IDENTITY,Vector3(28.,-1.,8.))
	var t1:=Transform3D(Basis.IDENTITY,Vector3(-.25,.5,.75))
	var t2:=Transform3D(Basis(Vector3.UP,.3),Vector3(.25,.25,-.75))
	var raw1:=_packed(t1).to_byte_array()+_packed(t2).to_byte_array()
	var raw2:=_packed(t1).to_byte_array()
	var original:Dictionary={}
	_append_hist(original,raw1,2,12,a)
	_append_hist(original,raw2,1,12,b)
	var merged:=_packed(b*t1).to_byte_array()+_packed(a*t2).to_byte_array()+_packed(a*t1).to_byte_array()
	var h:Dictionary={}
	_append_hist(h,merged,3,12,Transform3D.IDENTITY)
	check(h==original,"merged world exact multiset across different cell origins")
	var lost:Dictionary={}
	_append_hist(lost,_packed(b*t1).to_byte_array()+_packed(a*t2).to_byte_array()+_packed(a*t2).to_byte_array(),3,12,Transform3D.IDENTITY)
	check(lost!=original,"duplicate cannot hide missing world transform")
	check(_tier((b*t1).origin.length())!=_tier(t1.origin.length()),"world root not local")
	var p:=PackedFloat32Array()
	for x in [0.,8.]:
		p.append_array(PackedFloat32Array([1.,0.,0.,x+2.,-1.,0.,0.,2.-x,0.,1.,0.,2.,0.,-1.,0.,2.,0.,0.,1.,2.,0.,0.,-1.,2.]))
	p.append_array(PackedFloat32Array([0.,0.,0.,.5]))
	check(_inside(_packed(t1),p,1),"main visible")
	check(not _inside(_packed(Transform3D(Basis.IDENTITY,Vector3(8.,0.,0.))),p,1),"no mirror-only main")
	check(_inside(_packed(Transform3D(Basis.IDENTITY,Vector3(2.5,0.,0.))),p,1),"sphere tangent retained")
	check(_inside(_packed(Transform3D(Basis.from_scale(Vector3(2.,1.,1.)),Vector3(3.,0.,0.))),p,1),"nonuniform radius support")
	check(_inside(_packed(Transform3D(Basis.IDENTITY,Vector3(8.,0.,0.))),p,0),"invalid mask fail open")
	var marker:=_world_key(Transform3D(Basis.IDENTITY,Vector3(-0.0,0.,0.)))
	check(marker==_world_key(Transform3D.IDENTITY),"signed zero normalized only")

func _args()->Dictionary:
	var out:Dictionary={}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):continue
		var z:=a.substr(2)
		if z.find("=")<0:out[z]=true
		else:out[z.get_slice("=",0)]=z.substr(z.find("=")+1)
	return out

func _mode()->String:
	return String(cfg.get("bench",cfg.get("diag","stock")))

func _load()->bool:
	var path:=String(cfg.get("candidate",CANDIDATE))
	var sc:Script=load(path)
	if sc==null or not sc.can_instantiate():
		check(false,"candidate script load")
		return false
	candidate=sc.new()
	active_api=candidate.has_method("frame_active")
	return true

func _guard()->void:
	var w:=Node3D.new()
	w.name="Place_sanbit_reservoir"
	root.add_child(w)
	var e:=Camera3D.new()
	root.add_child(e)
	var m:=Camera3D.new()
	root.add_child(m)
	for mode in MODES.slice(1):
		var state:Dictionary=candidate.attach(w,e,m,{"mode":mode})
		check(not state.get("active",false),"headless inactive "+mode)
		check(state.get("reason","") in ["not_forward_plus","no_rendering_device","headless"],"explicit headless reason "+mode)
		candidate.detach()
		check(not candidate.status().get("active",false),"headless restore "+mode)
	w.queue_free()
	e.queue_free()
	m.queue_free()
	await process_frame

func _run()->void:
	_fixtures()
	cfg=_args()
	if cfg.has("cpu-only"):
		finish()
		return
	if cfg.has("guard-only"):
		if _load():await _guard()
		finish()
		return
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_rendering_device()==null:
		check(false,"actual Forward+ RD required")
		finish()
		return
	var profile:=String(cfg.get("profile-tag",""))
	var actual:=ProjectSettings.globalize_path("user://").replace("\\","/").trim_suffix("/")
	print("GPU_COVER_B3_PROFILE ",actual)
	check(profile.begins_with("B3QA-") and actual.get_file()==profile,"isolated profile exact tag")
	var mode:=_mode()
	check(mode in MODES,"known mode")
	check(String(cfg.get("motion","static")) in ["static","turn","boundary"],"known path")
	if failures>0:
		finish()
		return
	if mode!="stock" or cfg.has("play"):
		if not _load():
			finish()
			return
	if cfg.has("play"):
		check(change_scene_to_file("res://Boot.tscn")==OK,"actual normal title")
		print("GPU_COVER_B3_PLAY F8 stock / merged_no_cull / merged_gpu / merged_packed; F9 restore; F10 status")
		return
	await _map(mode,cfg.has("diag"))
	finish()

func _set_eye(w,e:Camera3D,v:Array)->void:
	e.position=Vector3(v[0][0],v[0][1],v[0][2])
	e.rotation_degrees=Vector3(v[1][0],v[1][1],v[1][2])
	if v.size()>2:e.position.y=float(w.drawn_height(e.position.x,e.position.z))+1.62
	w.reflect_lake(e)

func _frames(w,e:Camera3D,n:int)->void:
	for i in n:
		w.reflect_lake(e)
		await process_frame

func _wait_active(w,e:Camera3D,mode:String)->bool:
	for i in 180:
		w.reflect_lake(e)
		await process_frame
		var state:Dictionary=candidate.status()
		if bool(state.get("active",false)):
			print("GPU_COVER_B3_STATUS ",state)
			return String(state.get("mode",mode))==mode
		if state.get("reason","") not in ["not_ready","starting","pending"]:break
	print("GPU_COVER_B3_INACTIVE ",candidate.status())
	return false

func _node_lod(n:MultiMeshInstance3D)->int:
	if n.visibility_range_begin==0.0 and n.visibility_range_end==NEAR:return 0
	if n.visibility_range_begin==NEAR and n.visibility_range_end==MID:return 1
	if n.visibility_range_begin==MID and n.visibility_range_end==0.0:return 2
	return -1 # #415 older missing finer assets retain 92m; do not test as 60.

# Independently resolve the actual species from the mesh's leaf material.
# Duplicate ScanCover/ScanTree names in Godot may become @MultiMeshInstance3D@N;
# do NOT omit those from verification or trust the input node name alone.
static func _species(n:MultiMeshInstance3D)->String:
	if n.multimesh==null or n.multimesh.mesh==null:return ""
	var id:=""
	for i in n.multimesh.mesh.get_surface_count():
		var m:Material=n.material_override if n.material_override!=null else n.multimesh.mesh.surface_get_material(i)
		if not m is ShaderMaterial or m.shader==null or m.shader.resource_path!="res://maps/photoreal/TreeScan.gdshader":continue
		var colour:Variant=m.get_shader_parameter("colour")
		if not colour is Texture2D:continue
		var path:String=colour.resource_path
		for one in ["pine_a","pine_b","fir_a","fir_b","broad_a","broad_b"]:
			if path.begins_with("res://assets/photoreal/trees/"+one+"_"):
				if id!="" and id!=one:return ""
				id=one
	return id

static func _plant_material(n:MultiMeshInstance3D)->bool:
	if n.multimesh==null or n.multimesh.mesh==null:return false
	for i in n.multimesh.mesh.get_surface_count():
		var m:Material=n.material_override if n.material_override!=null else n.multimesh.mesh.surface_get_material(i)
		if not m is ShaderMaterial or m.shader==null:continue
		if m.shader.resource_path.get_file() in ["TreeScan.gdshader","TreeBark.gdshader","Weed.gdshader","GroundLeaf.gdshader","LeafShade.gdshader"]:
			return true
	return false

func _snapshot(w:Node3D)->void:
	var rng:Variant=w.get("_construction_rng")
	physics_before={"rng":rng.state if rng!=null else null,"solids":[]}
	for item in w.find_children("*","StaticBody3D",true,false):
		var b:=item as StaticBody3D
		var shapes:Array=[]
		for c in b.get_children():
			if c is CollisionShape3D:shapes.append([c,c.shape,c.transform,c.disabled])
		physics_before.solids.append([b,b.collision_layer,b.collision_mask,shapes])
	for item in w.find_children("*","MultiMeshInstance3D",true,false):
		var n:=item as MultiMeshInstance3D
		var mm:=n.multimesh
		if mm==null or mm.mesh==null:continue
		var name:=String(n.name)
		# Inspect all vegetation groups, including every rejected old 92m family.
		var vegetation:=name.begins_with("ScanTree") or name.begins_with("ScanCover_") or _plant_material(n)
		if not vegetation:continue
		var row:Dictionary={"node":n,"name":name,"mesh":mm.mesh,"mm":mm,"layers":n.layers,"cast":n.cast_shadow,
			"visible":n.visible,"begin":n.visibility_range_begin,"end":n.visibility_range_end,"material":n.material_override,
			"count":mm.instance_count,"transform":n.global_transform,"pose_buffer":mm.buffer,"lod":_node_lod(n),"species":_species(n)}
		var mats:Array=[]
		for j in mm.mesh.get_surface_count():mats.append(mm.mesh.surface_get_material(j))
		row.mats=mats
		var laid:Variant=n.get_meta("laid") if n.has_meta("laid") else null
		row.laid=laid.duplicate(true) if laid is Array or laid is Dictionary else laid
		if row.species!="" and row.lod>=0 and n.layers==4 and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and n.material_override==null and n.has_meta("laid"):
			sources[name]=row
		else:guards.append(row)

func _same_node(row:Dictionary,expected_visibility:bool,raw:bool)->bool:
	var n:MultiMeshInstance3D=row.node
	if not is_instance_valid(n):return false
	var same:bool=n.multimesh==row.mm and n.multimesh.mesh==row.mesh and n.layers==row.layers and n.cast_shadow==row.cast and n.visible==expected_visibility and n.visibility_range_begin==row.begin and n.visibility_range_end==row.end and n.material_override==row.material and n.multimesh.instance_count==row.count and n.global_transform==row.transform
	same=same and (n.get_meta("laid") if n.has_meta("laid") else null)==row.laid
	if same:
		for i in n.multimesh.mesh.get_surface_count():
			same=same and n.multimesh.mesh.surface_get_material(i)==row.mats[i]
	if raw and same:same=n.multimesh.buffer==row.pose_buffer
	return same

func _physics(w:Node3D)->void:
	var rng:Variant=w.get("_construction_rng")
	check(physics_before.get("rng")== (rng.state if rng!=null else null),"construction RNG unchanged")
	var now:=w.find_children("*","StaticBody3D",true,false)
	check(now.size()==physics_before.solids.size(),"collision node count")
	for r in physics_before.solids:
		var b:StaticBody3D=r[0]
		var ok:bool=is_instance_valid(b) and b in now and b.collision_layer==r[1] and b.collision_mask==r[2]
		if ok:
			for q in r[3]:
				var c:CollisionShape3D=q[0]
				ok=ok and is_instance_valid(c) and c.shape==q[1] and c.transform==q[2] and c.disabled==q[3]
		check(ok,"unchanged static collision")

func _check_nodes(w:Node3D,active:bool,raw:=false)->void:
	for name in sources:
		var row:Dictionary=sources[name]
		check(_same_node(row,false if active and selected.has(name) else row.visible,raw),name+" retained source metadata, mesh, pose and expected visibility")
	for row in guards:
		check(_same_node(row,row.visible,raw),str(row.name)+" untargeted cover/mirror/shade/far/92m source unchanged")
	_physics(w)

func _group_members(b:Dictionary)->Array:
	# Integration diagnostic must explicitly enumerate original nodes.
	var x:Variant=b.get("members",b.get("source_nodes",[]))
	if x is PackedStringArray:return Array(x)
	if x is Array:return x
	return []

func _group_receipt(b:Dictionary,mode:String,e:Camera3D,seen:Dictionary)->Dictionary:
	var label:=String(b.get("name",b.get("species","?")))
	var raw:PackedByteArray=b.get("source",PackedByteArray())
	var compact:PackedByteArray=b.get("compact",PackedByteArray())
	var stride:int=b.get("stride_floats",12)
	var count:int=b.get("capacity",b.get("source_count",-1))
	var kept:int=b.get("visible_count",-1)
	var lod:int=b.get("lod",b.get("level",-1))
	var tf:Transform3D=b.get("transform",Transform3D.IDENTITY)
	var members:=_group_members(b)
	var valid:=count>=0 and kept>=0 and kept<=count and stride>=12 and raw.size()>=count*stride*4 and compact.size()>=kept*stride*4 and lod in [0,1,2] and not members.is_empty()
	check(valid,label+" grouped diagnostic schema")
	if not valid:return {}
	var expected:Dictionary={}
	var mesh:Mesh
	var expected_count:=0
	for member in members:
		var name:=String(member).get_file()
		check(sources.has(name) and not seen.has(name),label+" unique valid original member "+name)
		if not sources.has(name) or seen.has(name):continue
		var row:Dictionary=sources[name]
		seen[name]=true
		check(row.lod==lod,label+" same actual source tier")
		var species:=String(b.get("species",""))
		check(not species.is_empty() and row.species==species,label+" actual material species "+species)
		if mesh==null:mesh=row.mesh
		check(mesh==row.mesh,label+" group shares actual mesh identity")
		var buf:PackedFloat32Array=row.pose_buffer
		var sz:int=row.count
		var x:Transform3D=row.transform
		check(buf.size()==sz*12,label+" stock input transform stride")
		if buf.size()==sz*12:_append_hist(expected,buf.to_byte_array(),sz,12,x)
		expected_count+=sz
	var got:Dictionary={}
	_append_hist(got,raw,count,stride,tf)
	check(expected_count==count and got==expected,label+" exact grouped WORLD transform multiset of originals")
	check(bool(b.get("original_match",false)),label+" exact GPU original-buffer receipt")
	check(b.get("lod_thresholds",Vector2.ZERO)==Vector2(NEAR,MID),label+" actual #415 27/60 policy")
	var eye:Vector3=b.get("eye_pos",e.global_position)
	check(eye.distance_to(e.global_position)<.01,label+" current eye")
	var mask:int=b.get("view_mask",1)
	check(mask==(0 if mode=="merged_no_cull" else 1),label+" main-only / no-cull reference")
	var p_raw:PackedByteArray=b.get("params",PackedByteArray())
	var params:=p_raw.to_float32_array()
	var need_frustum:=mode!="merged_no_cull"
	check(not need_frustum or params.size()>=52,label+" GPU culling oracle params")
	if need_frustum and params.size()>=52:
		var actual_planes:=e.get_frustum()
		var planes_match:=true
		for i in 6:
			var n:=Vector3(params[i*4],params[i*4+1],params[i*4+2])
			var d:float=params[i*4+3]
			var found:=false
			for plane in actual_planes:
				var q:Vector3=tf.basis.transposed()*plane.normal
				var qd:float=plane.d-plane.normal.dot(tf.origin)+PLANE_PAD
				if q.length()>0.0 and n.length()>0.0 and (q.normalized()).distance_to(n.normalized())<.0004 and absf(qd/q.length()-d/n.length())<.02:
					found=true
					break
			planes_match=planes_match and found
		check(planes_match,label+" actual current eye camera planes (local)")
	var ideal:Dictionary={}
	var family:=String(b.get("family",b.get("species",label)))
	for i in count:
		var pose:=_row(raw,i,stride)
		var wp:=tf*_tf(pose)
		if _tier(eye.distance_to(wp.origin))!=lod:continue
		if need_frustum and params.size()>=52 and not _inside(pose,params,mask):continue
		var key:=_world_key(wp)
		ideal[key]=int(ideal.get(key,0))+1
		if target.is_empty():target={"family":family,"key":key,"world":wp.origin}
	var actual:Dictionary={}
	_append_hist(actual,compact,kept,stride,tf)
	check(actual==ideal,label+" exact exclusive routed/cull multiset")
	var counts:Array=b.get("surface_counts",[])
	check(not counts.is_empty(),label+" per-surface command counts")
	for value in counts:check(int(value)==kept,label+" indirect count")
	var keys:=actual.keys()
	keys.sort()
	var receipt:=""
	for key in keys:receipt+=key+":"+str(actual[key])+";"
	return {"lod":lod,"family":family,"source":got,"kept":actual,"fingerprint":family+":"+str(lod)+":"+receipt.sha256_text()}

func _read(w,e:Camera3D,mode:String,label:String)->void:
	candidate.request_debug_readback()
	var data:Dictionary={}
	for i in 120:
		w.reflect_lake(e)
		await process_frame
		data=candidate.debug_readback()
		if data.get("ready",false):break
	check(data.get("ready",false) and data.get("errors",[]).is_empty(),label+" explicit GPU diagnostics")
	var batches:Array=data.get("batches",data.get("groups",[]))
	check(not batches.is_empty(),label+" merged groups present")
	var seen:Dictionary={}
	var families:Dictionary={}
	var fingerprints:Array[String]=[]
	for b in batches:
		var r:=_group_receipt(b,mode,e,seen)
		if r.is_empty():continue
		fingerprints.append(r.fingerprint)
		var family:String=r.family
		if not families.has(family):families[family]=[]
		families[family].append(r)
	check(not seen.is_empty(),label+" original provenance present")
	var state:Dictionary=candidate.status()
	check(seen.size()==int(state.get("replaced_nodes",-1)),label+" all replaced original nodes accounted for")
	check(batches.size()==int(state.get("groups",-1)) and batches.size()<100,label+" tens of merged compact groups")
	var coverage:Dictionary=state.get("coverage",{})
	var unnamed:=0
	for name in seen:
		if not String(name).begins_with("ScanTree_"):unnamed+=1
	check(int(coverage.get("selected_auto_named",-1))==unnamed,label+" auto-named source nodes accounted")
	check(int(coverage.get("selected_tree_nodes",-1))==seen.size(),label+" coverage selected nodes")
	check(int(coverage.get("selected_lod_slots",-1))==int(state.get("source_instances",-2)),label+" coverage source slots")
	check(int(coverage.get("selected_physical_trees",-1))*3==int(coverage.get("selected_lod_slots",-2)),label+" exactly three source tiers per real tree")
	if selected.is_empty():selected=seen.duplicate()
	else:check(selected==seen,label+" stable selected source membership across all poses")
	# Group sources can only be compared across tiers when grouped family has
	# complete compatible source sets; never silently accept an incomplete family.
	for family in families:
		var rows:Array=families[family]
		var lc:Dictionary={}
		var all:Dictionary={}
		for row in rows:
			check(not lc.has(row.lod),family+" exactly one group at tier")
			lc[row.lod]=true
			check(row.source==rows[0].source,family+" same original world sources each tier")
			_add_hist(all,row.kept)
		check(lc.size()==3,family+" all 3 existing real meshes")
		for key in all:check(int(all[key])<=int(rows[0].source.get(key,0)),family+" no cross-tier duplicate")
		if label.begins_with("boundary") and target.get("family","")==family:
			var want:=_tier(e.global_position.distance_to(target.world))
			var present:=false
			for row in rows:
				if row.lod==want and row.kept.has(target.key):present=true
			check(present,label+" selected true original root present at correct tier")
	fingerprints.sort()
	print("GPU_COVER_B3_DIAG_FINGERPRINT ",mode," ",label," ", "|".join(fingerprints).sha256_text())
	print("GPU_COVER_B3_DIAG ",label," groups=",batches.size()," original_nodes=",seen.size()," source=",data.get("source_instances",-1)," selected=",data.get("count",-1))
	_check_nodes(w,true)

func _instrument()->Dictionary:
	if candidate==null:return {}
	var v:Variant=candidate.call("perf_snapshot") if candidate.has_method("perf_snapshot") else candidate.status().get("timings",{})
	return v.duplicate(true) if v is Dictionary else {}

func _cheap_active(mode:String)->bool:
	return candidate.frame_active(mode) if active_api else (candidate.get("_active")==true and candidate.get("_mode")==mode and candidate.get("_reason")=="active")

func _bench(w,e:Camera3D,mode:String,id:String,view:Array,out:String)->void:
	_set_eye(w,e,view)
	await _frames(w,e,WARM)
	var initial:Dictionary=candidate.status() if candidate!=null else {}
	var p0:=_instrument()
	var start_ok:=candidate==null or _cheap_active(mode)
	check(candidate==null or active_api,id+" lightweight frame_active API no mutex polling")
	check(start_ok,id+" actual intended mode active")
	var motion:=String(cfg.get("motion","static"))
	var yaw:=e.rotation_degrees.y
	var pivot:=_nearest_root(w,e) if motion=="boundary" else Vector3.ZERO
	var flat:=e.position-pivot
	flat.y=0.
	flat=flat.normalized() if flat.length()>.1 else Vector3.RIGHT
	if motion=="boundary" and not pivot.is_finite():
		check(false,"actual tree root boundary camera")
		return
	var times:Array[float]=[]
	var fallback:=0
	var last:=Time.get_ticks_usec()
	for i in FRAMES:
		if motion=="turn":e.rotation_degrees.y=yaw+(180. if i%2 else 0.)
		elif motion=="boundary":
			var d0:float=NEAR if i<FRAMES/2 else MID
			var d:float=d0+sin(TAU*float(i%75)/75.)*1.3
			e.global_position=pivot+flat*sqrt(d*d-1.62*1.62)+Vector3.UP*1.62
			e.look_at(pivot+Vector3.UP*3.,Vector3.UP)
		w.reflect_lake(e)
		await process_frame
		var now:=Time.get_ticks_usec()
		times.append((now-last)/1000.)
		last=now
		if candidate!=null and not _cheap_active(mode):fallback+=1
	var p1:=_instrument()
	var final:Dictionary=candidate.status() if candidate!=null else {}
	var valid:=start_ok and fallback==0
	if candidate!=null:
		var advanced:int=int(final.get("frames",0))-int(initial.get("frames",0))
		valid=valid and advanced>=FRAMES-1 and _cheap_active(mode)
		check(valid,id+" candidate no fallback, frame dispatches active")
		var diff:Dictionary={}
		for key in p1:
			if p0.has(key) and (p1[key] is int or p1[key] is float) and (p0[key] is int or p0[key] is float):
				diff[key]=p1[key]-p0[key]
		var groups:int=int(final.get("groups",-1))
		var completed:int=int(diff.get("render_frames",0))
		check(groups>0 and groups<100,id+" merged tens of groups")
		check(completed>=FRAMES-1,id+" render thread completed frames")
		check(int(diff.get("dispatches",-1))==3*completed*(1 if mode=="merged_packed" else groups),id+" exact dispatch budget")
		check(int(diff.get("copies",-1))==(2*completed*groups if mode=="merged_packed" else 0),id+" exact copy budget")
		for key in ["packet_us","source_guard_us","enqueue_us","queue_wait_us","render_cpu_us","packet_bytes","copy_bytes","draw_commands"]:
			check(diff.has(key) and diff.get(key,-1)>=0,id+" monotonic instrumentation "+key)
		print("GPU_COVER_B3_PERF ",JSON.stringify({"mode":mode,"view":id,"initial":initial,"final":final,"counter_delta":diff,"fallback_frames":fallback}))
		if cfg.has("gpu-capture"):
			await _frames(w,e,8)
			var late:=_instrument()
			var delayed:Dictionary={}
			for k in late:
				if String(k).begins_with("gpu_") and p0.has(k) and late[k] is int:delayed[k]=late[k]-p0[k]
			check(int(delayed.get("gpu_samples",0))>0,id+" requested GPU async timestamp samples")
			print("GPU_COVER_B3_GPU_DELAYED ",JSON.stringify({"mode":mode,"view":id,"delta":delayed,"extra_frames":8,"note":"uncorrelated trailing GPU receipts; use frame IDs"}))
	times.sort()
	print("GPU_COVER_B3_BENCH mode=%s view=%s motion=%s valid=%s internal_p50=%.3f internal_p95=%.3f internal_p99=%.3f"%[mode,id,motion,str(valid),times[150],times[284],times[296]])
	if out!="":
		DirAccess.make_dir_recursive_absolute(out)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png"%[mode,id]))

func _nearest_root(w:Node3D,e:Camera3D)->Vector3:
	var p:=Vector3.INF
	var d:=INF
	for node in w.find_children("*","MultiMeshInstance3D",true,false):
		var n:=node as MultiMeshInstance3D
		if _species(n)=="" or _node_lod(n)!=0 or not n.has_meta("laid"):continue
		for t in n.get_meta("laid"):
			var at:Vector3=n.global_transform*t.origin
			var distance:=at.distance_to(e.global_position)
			if distance<d:d=distance;p=at
	return p

func _fallback(w,e:Camera3D,mirror:Camera3D,mode:String)->void:
	# Active-mode tests. Temporary harness scene mutation only, restored.
	var old_taa:=root.use_taa
	root.use_taa=true
	await _frames(w,e,4)
	check(not candidate.status().get("active",false),"active TAA fallback")
	_check_nodes(w,false,true)
	root.use_taa=old_taa
	candidate.detach()
	candidate.attach(w,e,mirror,{"mode":mode})
	check(await _wait_active(w,e,mode),"reattach after TAA")
	var old_scale:=root.scaling_3d_scale
	var old_mode:=root.scaling_3d_mode
	root.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR
	root.scaling_3d_scale=.8
	await _frames(w,e,4)
	check(not candidate.status().get("active",false),"active FSR spatial fallback")
	_check_nodes(w,false,true)
	root.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2
	await _frames(w,e,4)
	check(not candidate.status().get("active",false),"active FSR2 fallback")
	root.scaling_3d_mode=old_mode
	root.scaling_3d_scale=old_scale
	candidate.detach()
	candidate.attach(w,e,mirror,{"mode":mode})
	check(await _wait_active(w,e,mode),"reattach after FSR")
	var other:=Camera3D.new()
	root.add_child(other)
	other.current=true
	await _frames(w,e,4)
	check(not candidate.status().get("active",false),"wrong active camera fallback")
	_check_nodes(w,false,true)
	e.current=true
	other.queue_free()
	candidate.detach()
	candidate.attach(w,e,mirror,{"mode":mode})
	check(await _wait_active(w,e,mode),"reattach correct camera")
	if not selected.is_empty():
		var member:String=selected.keys()[0]
		var node:MultiMeshInstance3D=sources[member].node
		var before:=node.transform
		node.position.x+=.03
		await _frames(w,e,4)
		check(not candidate.status().get("active",false),"source transform mutation fallback")
		node.transform=before
		_check_nodes(w,false,true)
	candidate.detach()

func _map(mode:String,diag:bool)->void:
	root.size=Vector2i(1920,1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var cat:Script=load("res://maps/MapCatalog.gd")
	var w:Node3D=cat.create("sanbit_reservoir")
	root.add_child(w)
	var e:=Camera3D.new()
	e.fov=70.
	e.far=maxf(420.,float(w.get("view_far")) if w.get("view_far")!=null else 0.)
	root.add_child(e)
	e.current=true
	w.hear("day","clear")
	var mirror:Camera3D=w.get("mirror")
	check(mirror!=null,"actual mirror")
	if mirror==null:return
	var route:Script=load("res://maps/MirrorOnly.gd")
	route.part(w,mirror,e)
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenery/look/views/sanbit_reservoir.json"))
	check(not views.is_empty(),"canonical Sanbit views")
	if views.is_empty():return
	_set_eye(w,e,views.values()[0])
	await _frames(w,e,30)
	if diag:
		check(mode!="stock","diagnostic requires candidate mode")
		if mode=="stock":return
		_snapshot(w)
		check(not sources.is_empty(),"actual eligible 27/60 cell tier nodes")
	if candidate!=null:
		candidate.attach(w,e,mirror,{"mode":mode,"gpu_capture":cfg.has("gpu-capture")})
		check(await _wait_active(w,e,mode),"candidate mode activates")
		if failures>0:
			candidate.detach()
			return
	var out:=String(cfg.get("out",""))
	for id in views:
		if diag:
			_set_eye(w,e,views[id])
			await _frames(w,e,3)
			await _read(w,e,mode,id)
		else:
			await _bench(w,e,mode,id,views[id],out)
			if String(cfg.get("motion","static"))!="static":break
	if diag:
		check(not target.is_empty(),"actual routed merged root boundary fixture")
		if not target.is_empty():
			var pivot:Vector3=target.world
			var flat:=e.global_position-pivot
			flat.y=0.
			flat=flat.normalized() if flat.length()>.1 else Vector3.RIGHT
			for d in [26.8,26.99,27.01,27.2,27.01,26.99,26.8,59.8,59.99,60.01,60.2,60.01,59.99,59.8]:
				e.global_position=pivot+flat*sqrt(d*d-1.62*1.62)+Vector3.UP*1.62
				e.look_at(pivot+Vector3.UP*3.,Vector3.UP)
				await _frames(w,e,1)
				await _read(w,e,mode,"boundary_%.3f"%d)
		var first:int=candidate.status().get("frames",0)
		for i in 12:
			e.rotation_degrees.y+=180.
			w.reflect_lake(e)
			await process_frame
		check(int(candidate.status().get("frames",0))-first>=11,"rapid turns frame dispatch")
		await _read(w,e,mode,"after_snap")
		await _fallback(w,e,mirror,mode)
	if candidate!=null:
		candidate.detach()
		await _frames(w,e,4)
		check(not candidate.status().get("active",false),"detached")
		if diag:_check_nodes(w,false,true)

func _process(_delta:float)->bool:
	if not cfg.get("play",false) or candidate==null:return false
	var w:=root.find_child("Place_sanbit_reservoir",true,false) as Node3D
	var e:=root.get_camera_3d()
	if not is_instance_valid(play_world) or w!=play_world or e!=play_eye:
		if play_state!="stock" or pending!="":candidate.detach()
		play_world=w;play_eye=e;play_state="stock";pending="";stable=0
	else:stable+=1
	var f8:=Input.is_physical_key_pressed(KEY_F8)
	var f9:=Input.is_physical_key_pressed(KEY_F9)
	var f10:=Input.is_physical_key_pressed(KEY_F10)
	if f9 and not k9:
		candidate.detach();pending="";play_state="stock"
		print("GPU_COVER_B3_PLAY restored")
	if f8 and not k8:
		if is_instance_valid(play_world) and is_instance_valid(play_eye) and play_world.is_node_ready() and stable>60:
			var old:=pending if pending!="" else play_state
			pending=MODES[(MODES.find(old)+1)%MODES.size()]
			candidate.detach();play_state="stock"
		else:print("GPU_COVER_B3_PLAY select Sanbit and wait playable")
	if pending!="" and not f8:
		var mode:=pending;pending=""
		if mode!="stock" and is_instance_valid(play_world) and is_instance_valid(play_eye):
			var mirror:Camera3D=play_world.get("mirror")
			if mirror!=null:
				print("GPU_COVER_B3_PLAY requested ",candidate.attach(play_world,play_eye,mirror,{"mode":mode,"gpu_capture":cfg.has("gpu-capture")}))
				play_state=mode
	if f10 and not k10:print("GPU_COVER_B3_PLAY_STATUS ",candidate.status()," PERF ",_instrument())
	k8=f8;k9=f9;k10=f10
	return false
