extends SceneTree
## Actual imported-kit audit. Only the scanned village build loop is replayed.
## Height/seed/EAST_X are copied verbatim from af2d0042; no full-map/Windows claim.
const VILLAGE := preload("res://maps/photoreal/harbour/HarbourVillage.gd")

class Hill:
	extends Node3D
	const ROOT_Z:=34.0
	const EAST_X:=40.0
	var noise=FastNoiseLite.new()
	var scanned:=true
	var solids:Array=[]
	func _init()->void:
		noise.seed=9003
		noise.frequency=.05
	func solid(p:Vector3,s:Vector3)->void:
		solids.append([p,s])
	func zs(x:float)->float:
		# Ease the curving west beach into the straight quay wall without a step
		# in the shoreline; a hard switch left a steep ground wedge by the wall.
		var beach:=37.0+2.4*sin(x*.06)
		return lerpf(beach,float(ROOT_Z),smoothstep(-10.0,-2.0,x))
	func _east_natural(x:float)->float:
		# East of the quay the shore is natural sand; the quay front behind the
		# concrete wall stays a vertical terrace.
		return smoothstep(EAST_X+1.0,EAST_X+7.0,x)
	func height(x,z):
		var d=z-zs(x)
		var river=absf(x-54.0)-5.5-1.5*sin(z*.05)
		if d<0:
			var depth=.35+minf(-d,40)*.16+noise.get_noise_2d(x*.3,z*.3)*.3
			# Dredged to 3.4 m in the basin, falling away over the bar outside it.
			if x>3 and x<EAST_X-2: depth=lerpf(depth,minf(depth,3.4),smoothstep(-52.0,-24.0,z))
			# West of the quay the natural beach also keeps its shallow shelf.
			var nat:=maxf(_east_natural(x),1.0-smoothstep(-4.0,-1.0,x))
			if nat>.0:
				var off:float=-float(d)
				var shelf:float=.02+.12*off+.20*float(smoothstep(1.5,7.0,off))
				depth=lerpf(depth,minf(depth,shelf),nat)
			return -depth
		if river<0:
			return -(.25+minf(-river,4)*.3)
		var bank=minf(d,river)
		# The village terrace behind the quay, rising at its back into the hill.
		var east:float
		if x<EAST_X+6:
			# Behind the quay street the lanes climb, so each row looks over the last.
			east=1.2+maxf(0,z-54)*.43
		else:
			east=1.2+maxf(0,bank-3)*.18+maxf(0,z-72)*.24*smoothstep(2.0,34.0,river)
		# Beach, dunes, then the pine-covered hillside, eased into the terrace.
		var west=minf(bank,6)*.11+maxf(0,bank-6)*.25+maxf(0,bank-22)*.22
		west+=smoothstep(4,14,bank)*noise.get_noise_2d(x*.9,z*.9)*.7
		if scanned and x<-8.0:
			# The swash has thrown up a berm with cusps along it; above it the dry
			# sand lies trodden and blown.
			var crest:float=4.3+.75*sin(x*.33)
			var side:float=bank-crest
			west+=smoothstep(-8.0,-14.0,x)*(.17*exp(-side*side*(1.4 if side<0.0 else .35))+.09*smoothstep(1.0,4.0,bank)*noise.get_noise_2d(x*5.0,z*5.0))
		var h=lerpf(west,east,smoothstep(-22.0,-4.0,x))
		var nat:=_east_natural(x)
		if nat>.0:
			h=lerpf(h,east*smoothstep(0.0,6.5,bank),nat)
		# The stream comes down a valley that opens toward the harbour.
		h+=maxf(0,z-84)*(.17+.42*noise.get_noise_2d(x*.35,z*.35))*smoothstep(2.0,40.0,river)
		return minf(h,55)

class AuditKit:
	extends VILLAGE
	var placements:Array=[]
	var counts:Dictionary={}
	func _append(id: String, lod: String, pose: Transform3D, serial: int, wall_idx: int = -1, roof_style: String = "", window_states: Array = []) -> void:
		var family: String = id if id in HOUSE_IDS else ("stair" if id in ["alley_steps","worn_flight"] else "retaining")
		placements.append([family,pose,serial,wall_idx,roof_style,window_states])
		var key:=id+"_"+lod
		counts[key]=1+int(counts.get(key,0))
		super(id,lod,pose,serial,wall_idx,roof_style,window_states)
var errors:Array[String]=[]
var checks:=0
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:errors.append(what);push_error(what)
func digest(v:Variant)->String:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(v))
	return ctx.finish().hex_encode()
func _initialize()->void:call_deferred("run_trial")
func run_trial()->void:
	var w:=Hill.new()
	root.add_child(w)
	var kit:=AuditKit.new()
	ck(kit.prepare(),"Preflight failed")
	if not errors.is_empty():quit(1);return
	var rng:=RandomNumberGenerator.new()
	rng.seed=9014
	var n:=0
	var lots:Array=[]
	for row in 5:
		var x:=-7.0+row*3.0
		var last_end:=INF
		while x<Hill.EAST_X+4.0:
			var wide:=rng.randf_range(6.0,10.5)
			var d:=rng.randf_range(6.0,7.6)
			var at:=Vector3(x+wide*.5,0,49.0+row*9.4+rng.randf_range(-.8,.8))
			if at.x+wide*.5>Hill.EAST_X+6.0:break
			at.y=w.height(at.x,at.z-d*.5)
			if row>2 and rng.randf()<.34+.14*(row-3):
				x+=wide*.8
				continue
			lots.append(Rect2(at.x-wide*.5-1.4,at.z-d*.5-2.2,wide+2.8,d+3.4))
			var gable:=rng.randf()<.42
			var storeys:=1 if gable else rng.randi_range(2,3)
			if row>1:storeys=mini(storeys,2 if row==2 else 1+n%2)
			var turn:=PI+rng.randfn(0.0,.03)
			if row>0:
				var ha:=kit.pad_position(w,at,wide,d)
				ck(kit.add_yard(w,ha,wide,d,row,n),"yard")
				if at.x-wide*.5-last_end>1.0 and at.x-wide*.5-last_end<9.0:
					kit.add_steps(w,(at.x-wide*.5+last_end)*.5,at.z-d*.5-2.4,minf(at.x-wide*.5-last_end-.35,1.7),row,n)
				ck(kit.add_house(Transform3D(Basis(Vector3.UP,turn),ha),Vector2(wide,d),row,n,gable,storeys),"house")
				var roof_y:=ha.y+kit.house_height(row,n,gable,storeys)
				var body_h:=maxf(.5,roof_y-at.y)
				w.solid(Vector3(at.x,at.y+body_h*.5,at.z),Vector3(wide,body_h,d))
			else:w.solid(at+Vector3(0,storeys*1.5,0),Vector3(wide,storeys*3.0+1.0,d))
			last_end=at.x+wide*.5
			x+=wide+rng.randf_range(1.2,3.4)
			n+=1
	var st:=kit.finish(w)
	ck(int(st["surfaces"])==4,"4 original batch submits")
	var ts:=0
	var families:Dictionary={}
	for it:Array in kit.placements:
		families[it[0]]=int(families.get(it[0],0))+1
		ck((it[1] as Transform3D).is_finite(),"nonfinite pose")
	for child:Node in w.get_children():
		var mesh:Mesh=null
		var copies:=1
		var mi:=child as MeshInstance3D
		var mmi:=child as MultiMeshInstance3D
		if mi!=null:
			mesh=mi.mesh
		elif mmi!=null and mmi.multimesh!=null and mmi.multimesh.mesh!=null:
			mesh=mmi.multimesh.mesh
			copies=mmi.multimesh.instance_count
		ck(mesh!=null and copies>0,"draw only")
		if mesh==null:continue
		ck(mesh.get_surface_count()==1,"one surface per material")
		var a:=mesh.surface_get_arrays(0);var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		ck(vs.size()==(a[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() and vs.size()==(a[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() and vs.size()==(a[Mesh.ARRAY_COLOR] as PackedColorArray).size(),"lost attributes")
		var valid:=true
		for v:Vector3 in vs:
			if not v.is_finite():valid=false;break
		for nn:Vector3 in a[Mesh.ARRAY_NORMAL]:
			if not nn.is_finite() or absf(nn.length()-1.)>.025:valid=false;break
		for ti:int in ix:
			if ti<0 or ti>=vs.size():valid=false;break
		ck(valid,"invalid mesh")
		ts+=(ix.size()/3)*copies
	ck(ts==int(st["triangles"]),"tri count")
	var ids:Dictionary={}
	var active:bool=st.get("masonry_kit_active",false)
	if active:
		for id:String in ["shore_rubble","split_ledges","mended_course","bonded_corner","stacked_bond","worn_flight"]:
			var prev:=999999
			for lod:String in ["near","mid","far"]:
				var key:=id+"_"+lod;var a:Dictionary=kit._assets[key]
				var b:AABB=a["bounds"]
				var tallest:=2.6684 if lod=="near" else 2.6692
				var expectsize:=Vector3(1.4,tallest,4.08) if id=="worn_flight" else Vector3(4,1.35,.7)
				var bottom:=Vector3(-.70,0,-2.04) if id=="worn_flight" else Vector3(-2,0,-.35)
				var footprint_ok:bool=(b.position-bottom).length()<.0015 and (b.size-expectsize).length()<.0015
				if id=="stacked_bond":
					# r60 shallow filled joints pull the face back (stacked lifts have no coping cap).
					footprint_ok=(b.position-bottom).length()<.0015 and absf(b.size.x-4.0)<.0015 and absf(b.size.y-1.35)<.0015 and b.size.z>.60 and b.size.z<=.70
				ck(footprint_ok,"imported nominal footprint "+key)
				ck(int(a["triangles"])>0 and int(a["triangles"])<prev,"LOD order "+key)
				prev=int(a["triangles"])
				ck(a["slices"].size()==(2 if id=="worn_flight" else 1),"surface tag budget "+key)
				for slice:Dictionary in a["slices"]:
					ck(slice["tag"]=="roof" or slice["tag"]=="joinery","wrong material "+key)
				ids[key]=int(kit.counts.get(key,0))
			ck(ids[id+"_near"]+ids[id+"_mid"]+ids[id+"_far"]>0,"unused variant "+id)
	# The reference is recorded from the original (unmodified) kit with this exact terrain,
	# RNG and Godot 4.8 serialization. On other engine versions replay the baseline too.
	# r54 advances only the stair flight origins (measured lift so treads/risers clear
	# the terrain); houses, lots, retaining walls and colliders keep their hashes.
	ck(digest(kit.placements)=="1f57aeb0ef57c48250a076ba64c5722d677a7b64cf30e4e72b356d6fb8982567","placement hash")
	ck(digest(lots)=="3eb0e2ec7841b6b07741235e5b9716f0ae14822046acf3f4530d15dfd915fd0f","lot hash")
	ck(digest(w.solids)=="db01eebb05d8b39277d509c8eb850df0939b1ebbbb3649945fd2f8df3fd1c196","collision hash")
	ck(str(rng.state)=="3860700930905367262","RNG state")
	ck(kit.placements.size()==275 and lots.size()==20 and w.solids.size()==36,"layout counts")
	ck(st["lights_warm"]==18 and st["lights_cool"]==13,"old lighting")
	var out={"checks":checks,"errors":errors,"placements":kit.placements.size(),"families":families,"placements_sha256":digest(kit.placements),"lots":lots.size(),"lots_sha256":digest(lots),"solids":w.solids.size(),"solids_sha256":digest(w.solids),"rng_final":str(rng.state),"new_instance_counts":ids,"stats":st}
	print("MASONRY_AUDIT "+JSON.stringify(out))
	w.free()
	quit(0 if errors.is_empty() else 1)
