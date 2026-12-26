extends SceneTree
## Isolated deterministic village audit (or run inside the original project).
## Compare exact r54 source and patched, fully installed or incomplete kit.
const V := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
const WALK_SPOTS := [
	Vector3(-44.2,8.97,63.4), Vector3(-4.2,2.82,37.8), Vector3(38.0,3.62,-14.8),
	Vector3(41.0,2.82,44.9), Vector3(-17.6,11.18,68.0), Vector3(-21.3,2.26,39.0),
	Vector3(-15.3,2.21,37.7), Vector3(-25.6,3.55,45.6), Vector3(2.3,3.62,-53.3),
	Vector3(-11.4,7.00,62.0), Vector3(0.4,3.62,-32.5), Vector3(32.8,5.74,60.8),
	Vector3(40.7,3.62,24.7), Vector3(-25.1,15.70,76.4), Vector3(-36.8,1.95,38.0),
	Vector3(-32.4,2.50,41.5), Vector3(-15.3,2.94,43.5), Vector3(-9.0,3.07,49.7),
	Vector3(-39.7,7.80,60.1), Vector3(32.5,2.82,39.2), Vector3(0.2,3.62,-9.6),
	Vector3(-13.6,4.62,55.5), Vector3(5.3,2.82,37.9), Vector3(25.8,2.82,52.2),
	Vector3(-8.6,2.86,44.3), Vector3(-23.0,5.62,53.8), Vector3(35.5,2.82,47.8),
	Vector3(-45.9,5.27,53.7), Vector3(37.9,3.62,-8.3), Vector3(12.3,12.17,75.8),
]

class Hill:
	extends Node3D
	const ROOT_Z := 34.0
	const EAST_X := 40.0
	var noise = FastNoiseLite.new()
	var scanned := true
	var solids:Array = []
	var ramps:Array = []
	func solid_at(t:Transform3D,s:Vector3)->void:
		ramps.append([t,s])
	func _init() -> void:
		noise.seed = 9003
		noise.frequency = .05
	func solid(p:Vector3,s:Vector3) -> void:
		solids.append([p,s])
	func zs(x:float) -> float:
		var beach:float=37.0+2.4*sin(x*.06)
		return lerpf(beach,float(ROOT_Z),smoothstep(-10.0,-2.0,x))
	func _east_natural(x:float) -> float:
		return smoothstep(EAST_X+1.0,EAST_X+7.0,x)
	func height(x:float,z:float) -> float:
		var d:float = z-zs(x)
		var river:float = absf(x-54.0)-5.5-1.5*sin(z*.05)
		if d<0:
			var depth:float = .35+minf(-d,40)*.16+noise.get_noise_2d(x*.3,z*.3)*.3
			if x>3 and x<EAST_X-2: depth=lerpf(depth,minf(depth,3.4),smoothstep(-52.0,-24.0,z))
			var nat:float = maxf(_east_natural(x),1.0-smoothstep(-4.0,-1.0,x))
			if nat>.0:
				var off:float=-float(d)
				var shelf:float=.02+.12*off+.20*float(smoothstep(1.5,7.0,off))
				depth=lerpf(depth,minf(depth,shelf),nat)
			return -depth
		if river<0:
			return -(.25+minf(-river,4)*.3)
		var bank:float = minf(d,river)
		var east:float
		if x<EAST_X+6:
			east=1.2+maxf(0,z-54)*.43
		else:
			east=1.2+maxf(0,bank-3)*.18+maxf(0,z-72)*.24*smoothstep(2.0,34.0,river)
		var west:float=minf(bank,6)*.11+maxf(0,bank-6)*.25+maxf(0,bank-22)*.22
		west+=smoothstep(4,14,bank)*noise.get_noise_2d(x*.9,z*.9)*.7
		if scanned and x<-8.0:
			var crest:float=4.3+.75*sin(x*.33)
			var side:float=bank-crest
			west+=smoothstep(-8.0,-14.0,x)*(.17*exp(-side*side*(1.4 if side<0.0 else .35))+.09*smoothstep(1.0,4.0,bank)*noise.get_noise_2d(x*5.0,z*5.0))
		var h:float=lerpf(west,east,smoothstep(-22.0,-4.0,x))
		var nat2:float=_east_natural(x)
		if nat2>.0:
			h=lerpf(h,east*smoothstep(0.0,6.5,bank),nat2)
		h+=maxf(0,z-84)*(.17+.42*noise.get_noise_2d(x*.35,z*.35))*smoothstep(2.0,40.0,river)
		return minf(h,55)


class AuditKit:
	extends V
	var placements:Array=[]
	func _append(id:String, lod:String, pose:Transform3D, serial:int, wi:int=-1, roof:String="", windows:Array=[]) -> void:
		placements.append([id,lod,pose,serial,wi,roof,windows.duplicate()])
		super(id,lod,pose,serial,wi,roof,windows)
var failures:Array[String]=[]
var checks:=0
func ck(v:bool, msg:String)->void:
	checks+=1
	if not v:
		failures.append(msg)
		if failures.size()<10:push_error(msg)
func digest(value)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(value));return h.finish().hex_encode()
func _initialize()->void:call_deferred("run")

func run()->void:
	var opts:=OS.get_cmdline_user_args()
	var require_fallback:=opts.has("--require-fallback")
	var w:=Hill.new();root.add_child(w)
	var kit:=AuditKit.new();ck(kit.prepare(),"stock kit preflight")
	if not kit._ready:quit(1);return
	var rng:=RandomNumberGenerator.new();rng.seed=9014
	var n:=0;var lots:Array=[];var all_houses:Array=[];var warm:=0;var cool:=0;var dark:=0
	for row in 5:
		var x:=-7.0+row*3.0
		var last_end:=INF
		while x<Hill.EAST_X+4.0:
			var wide:=rng.randf_range(6.0,10.5);var d:=rng.randf_range(6.0,7.6)
			var at:=Vector3(x+wide*.5,0,49.0+row*9.4+rng.randf_range(-.8,.8))
			if at.x+wide*.5>Hill.EAST_X+6.0:break
			at.y=w.height(at.x,at.z-d*.5)
			if row>2 and rng.randf()<.34+.14*(row-3):
				x+=wide*.8;continue
			lots.append(Rect2(at.x-wide*.5-1.4,at.z-d*.5-2.2,wide+2.8,d+3.4))
			var gable:=rng.randf()<.42;var storeys:=1 if gable else rng.randi_range(2,3)
			if row>1:storeys=mini(storeys,2 if row==2 else 1+n%2)
			var turn:=PI+rng.randfn(0.0,.03)
			if row>0:
				var ha:=kit.pad_position(w,at,wide,d)
				ck(kit.add_yard(w,ha,wide,d,row,n),"yard")
				if at.x-wide*.5-last_end>1.0 and at.x-wide*.5-last_end<9.0:
					kit.add_steps(w,(at.x-wide*.5+last_end)*.5,at.z-d*.5-2.4,minf(at.x-wide*.5-last_end-.35,1.7),row,n)
				ck(kit.add_house(Transform3D(Basis(Vector3.UP,turn),ha),Vector2(wide,d),row,n,gable,storeys),"house")
				var rec:Array=kit.placements.back();all_houses.append(rec)
				for v:int in rec[6]:
					if v==1:warm+=1
					elif v==2:cool+=1
					else:dark+=1
				var roof_y:=ha.y+kit.house_height(row,n,gable,storeys)
				var body_h:=maxf(.5,roof_y-at.y)
				w.solid(Vector3(at.x,at.y+body_h*.5,at.z),Vector3(wide,body_h,d))
			else:w.solid(at+Vector3(0,storeys*1.5,0),Vector3(wide,storeys*3.0+1.0,d))
			last_end=at.x+wide*.5;x+=wide+rng.randf_range(1.2,3.4);n+=1
	var st:=kit.finish(w)
	var active:bool=st.get("facade_kit_active",false)
	ck(active!=require_fallback,"full/partial gate mismatch")
	ck(lots.size()==20 and all_houses.size()==16 and kit.placements.size()==275 and st.modules==259,"terrain layout")
	ck(w.solids.size()==36 and w.ramps.size()==66,"baseline solid/ramp count")
	ck(warm==18 and cool==13 and dark==70,"window light identity/count")
	ck(st.get("surfaces")==4 and st.masonry_cells==32 and st.masonry_nodes==438,"r54 static/masonry collection")
	var wings:Array=[];var masonry:Array=[];var batches:Dictionary={}
	for ch:Node in w.get_children():
		if ch is StaticBody3D:
			var cs:=ch.get_child(0) as CollisionShape3D
			wings.append((cs.shape as ConcavePolygonShape3D).get_faces())
		elif ch is MultiMeshInstance3D:
			var mm:MultiMesh=ch.multimesh
			var poses:Array=[]
			for j in mm.instance_count:poses.append(mm.get_instance_transform(j))
			masonry.append([ch.name,ch.transform,mm.custom_aabb,poses,ch.visibility_range_begin,ch.visibility_range_end])
		elif ch is MeshInstance3D:
			batches[ch.name]=digest(ch.mesh.surface_get_arrays(0))
	ck(wings.size()==66,"existing stair side wings")
	var hashes={"poses":digest(kit.placements),"lots":digest(lots),"solids":digest(w.solids),"ramps":digest(w.ramps),"wings":digest(wings),"masonry":digest(masonry),"houses":digest(all_houses),"rng":str(rng.state),"roof":batches.get("HarbourVillageBatch_roof",""),"joinery":batches.get("HarbourVillageBatch_joinery",""),"glass":batches.get("HarbourVillageBatch_glass","")}
	print("FACADE_STATIC_WALL_HASH "+str(batches.get("HarbourVillageBatch_wall","")))
	var poses:Array=[];var solids:Array=[]
	for h:Array in all_houses:
		var xf:Transform3D=h[2];var src:AABB=kit._assets[h[0]+"_"+h[1]].bounds
		var eq:=true
		if active:
			for mount:Dictionary in kit._facade862.mounts:
				if mount.pose==xf:eq=mount.service_fit;break
		poses.append({"id":h[0],"body":h[1],"serial":h[3],"origin":vec_json(xf.origin),"basis_xyz":[vec_json(xf.basis.x),vec_json(xf.basis.y),vec_json(xf.basis.z)],"bounds":[vec_json((xf*src).position),vec_json((xf*src).end)],"wall":h[4],"roof":h[5],"windows":h[6],"equipment":eq})
	for solid:Array in w.solids:solids.append([vec_json(solid[0]),vec_json(solid[1])])
	print("FACADE_FIXTURE "+JSON.stringify({"houses":poses,"solids":solids}))
	var results:Dictionary={}
	if active:
		ck(int(st.facade_details.houses)==16 and int(st.facade_details.service_fits)==12,"authorised hill facades, structural ownership mix")
		ck(int(st.facade_details.static_wall_triangles)>0,"no dummy static replacement")
		ck(int(st.facade_details.all_cells_active_draw_upper)<=21,"bounded accessory draws")
		var holder:=w.get_node_or_null("HarbourVillageBatch_wall/Facade862")
		ck(holder!=null,"visible static shell requires its actual LOD group")
		var groups:Dictionary={}
		for ch:MeshInstance3D in holder.get_children():
			var key:Vector2i=ch.get_meta("facade_cell");var tier:String=ch.get_meta("facade_tier")
			if not groups.has(key):groups[key]={}
			(groups[key] as Dictionary)[tier]=ch
			var mesh:=ch.mesh as ArrayMesh;ck(mesh.get_surface_count() in [2,3],"merged PBR surface limit")
			for j in mesh.get_surface_count():
				var arr:=mesh.surface_get_arrays(j);var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
				var ok:bool=arr[Mesh.ARRAY_TEX_UV].size()==vs.size() and arr[Mesh.ARRAY_NORMAL].size()==vs.size() and arr[Mesh.ARRAY_COLOR].size()==vs.size()
				var b:=ch.custom_aabb.grow(.001)
				for vi in vs.size():
					if not b.has_point(vs[vi]) or not (arr[Mesh.ARRAY_NORMAL][vi] as Vector3).is_finite() or absf((arr[Mesh.ARRAY_NORMAL][vi] as Vector3).length()-1.)>.007:ok=false;break
				for i:int in ix:
					if i<0 or i>=vs.size():ok=false;break
				ck(ok and ix.size()%3==0 and mesh.surface_get_material(j)!=null,"LOD indices, normals, shared cull bounds, material")
		var walked:Dictionary={};var near_pairs:=0;var distances:Dictionary={}
		for key:Vector2i in groups:
			var g:Dictionary=groups[key];ck(g.size()==3,"complete 3 range group")
			var a:MeshInstance3D=g.near;var b:MeshInstance3D=g.mid;var c:MeshInstance3D=g.far
			ck(a.position==b.position and b.position==c.position and a.custom_aabb==b.custom_aabb and b.custom_aabb==c.custom_aabb,"identical LOD range centres")
			ck(a.visibility_range_end==b.visibility_range_begin and b.visibility_range_end==c.visibility_range_begin and c.visibility_range_end==260.0,"gap-free exclusive intervals")
			ck(a.visibility_range_end>=a.custom_aabb.size.length()*.5+10.0,"near coverage bound")
			ck(int(a.get_meta("facade_triangles"))>int(b.get_meta("facade_triangles")) and int(b.get_meta("facade_triangles"))>int(c.get_meta("facade_triangles")),"strict progressive LOD")
			# Sweep a centre-to-300m path at 0.125 m spacing, then both exact edges.
			for j in range(2401):
				var z:=j*.125
				var v:=0
				for node:MeshInstance3D in g.values():
					if z>=node.visibility_range_begin and z<node.visibility_range_end:v+=1
				ck(v==int(z<260.),"overlap/gap")
			for z:float in [float(a.visibility_range_end)-.0001,float(a.visibility_range_end),float(a.visibility_range_end)+.0001,float(b.visibility_range_end)-.0001,float(b.visibility_range_end),float(b.visibility_range_end)+.0001]:
				var hits:=0
				for node:MeshInstance3D in g.values():
					if z>=node.visibility_range_begin and z<node.visibility_range_end:hits+=1
				ck(hits==1,"exact LOD boundary")
			for j in WALK_SPOTS.size():
				var eye:Vector3=WALK_SPOTS[j]
				var dist:=a.position.distance_to(eye)
				var dist_box:float=eye.distance_to(eye.clamp(a.position+a.custom_aabb.position,a.position+a.custom_aabb.end))
				if dist_box<=10.:
					near_pairs+=1;ck(dist<a.visibility_range_end,"a walk camera near the cell selected non-near")
				var sel:=a if dist<a.visibility_range_end else (b if dist<b.visibility_range_end else c)
				if dist<c.visibility_range_end:
					walked[j]=int(walked.get(j,0))+int(sel.get_meta("facade_triangles"))
					var tier:String=sel.get_meta("facade_tier");distances[tier]=int(distances.get(tier,0))+1
		results={"cells":groups.size(),"walk_cameras":WALK_SPOTS.size(),"walk_visible_detail_tri_min":walked.values().min(),"walk_visible_detail_tri_max":walked.values().max(),"walk_cell_tier_counts":distances,"walk_near_pairs":near_pairs}
		ck(distances.size()==3 and near_pairs>0,"actual walk cameras exercise the three authored levels")
	print("FACADE_CONTRACT "+JSON.stringify(hashes))
	print("FACADE_LOD "+JSON.stringify(results))
	print("FACADE_STATS "+JSON.stringify(st))
	print("FACADE862_TRIAL checks=",checks," failures=",failures.size())
	w.free()
	quit(0 if failures.is_empty() else 1)

func vec_json(v:Vector3)->Array:return [v.x,v.y,v.z]

func _export(_world:Node3D,_new:bool)->void:pass
