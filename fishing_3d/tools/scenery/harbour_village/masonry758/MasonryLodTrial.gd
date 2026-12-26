extends SceneTree
## Distance-LOD audit for the replayed hillside masonry.
## Rebuilds the same lots/terraces as Masonry758Trial, reads the real
## MultiMesh chunk nodes and checks at all 30 walk capture spots that every
## module within 10 m is drawn by a near-range chunk (no row/lot staging).
const VILLAGE := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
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

var errors:Array[String]=[]
var checks:=0
func ck(ok:bool,what:String) -> void:
	checks+=1
	if not ok:
		errors.append(what)
		push_error(what)
func _initialize() -> void:
	call_deferred("run_trial")
func run_trial() -> void:
	var w:=Hill.new()
	root.add_child(w)
	var kit:=VILLAGE.new()
	ck(kit.prepare(),"Preflight failed")
	if not errors.is_empty():
		quit(1)
		return
	var rng:=RandomNumberGenerator.new()
	rng.seed=9014
	var n:=0
	var spots:Array=WALK_SPOTS.duplicate()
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
			var gable:=rng.randf()<.42
			var storeys:=1 if gable else rng.randi_range(2,3)
			if row>1:storeys=mini(storeys,2 if row==2 else 1+n%2)
			var turn:=PI+rng.randfn(0.0,.03)
			if row>0:
				var ha:=kit.pad_position(w,at,wide,d)
				ck(kit.add_yard(w,ha,wide,d,row,n),"yard")
				# Walkable ground spots right in front of each retaining wall.
				for off:float in [-wide*.42, 0.0, wide*.42]:
					var sx:float=ha.x+off
					var sz:float=ha.z-d*.5-1.9-1.0
					spots.append(Vector3(sx,w.height(sx,sz)+1.62,sz))
				if at.x-wide*.5-last_end>1.0 and at.x-wide*.5-last_end<9.0:
					kit.add_steps(w,(at.x-wide*.5+last_end)*.5,at.z-d*.5-2.4,minf(at.x-wide*.5-last_end-.35,1.7),row,n)
			last_end=at.x+wide*.5
			x+=wide+rng.randf_range(1.2,3.4)
			n+=1
	var st:=kit.finish(w)
	var near_end:=float(st.get("masonry_near_end",0.0))
	var mid_end:=float(st.get("masonry_mid_end",0.0))
	var radius:=float(st.get("masonry_max_radius",99.0))
	ck(near_end>=14.0 and near_end>=10.0+radius+0.25,"near range must cover 10 m plus the chunk radius")
	ck(mid_end>near_end and mid_end-near_end>=12.0,"mid range")
	ck(float(st.get("masonry_width_min",0.0))>=0.75 and float(st.get("masonry_width_max",0.0))<=1.3,"retaining width ratio outside 0.75..1.3")
	var groups:Dictionary={}
	var near_roof:Array=[]
	var nodes:=0
	for child:Node in w.get_children():
		if not (child is MultiMeshInstance3D):
			continue
		var node:=child as MultiMeshInstance3D
		nodes+=1
		var mm:=node.multimesh
		ck(mm!=null and mm.instance_count>0 and mm.mesh!=null,"chunk multimesh")
		if mm==null or mm.mesh==null:continue
		ck(node.material_override!=null,"chunk material")
		ck(mm.mesh.get_surface_count()==1,"chunk one surface")
		var lod:=String(node.get_meta("masonry_lod",""))
		var typ:=String(node.get_meta("masonry_type",""))
		var tag:=String(node.get_meta("masonry_tag",""))
		var cell:Vector2i=node.get_meta("masonry_cell",Vector2i.ZERO)
		var center:Vector3=node.get_meta("masonry_center",Vector3.ZERO)
		ck(lod in ["near","mid","far"],"chunk lod meta")
		ck(typ in VILLAGE.MASONRY_IDS,"chunk type meta")
		ck((node.position-center).length()<1e-4 and node.transform.basis.is_equal_approx(Basis.IDENTITY),"chunk node at cell center")
		ck(node.custom_aabb.get_center().length()<1e-4,"chunk custom AABB centred on visibility origin")
		var near_fade_end:=near_end+VILLAGE.LOD_CLEAR
		var mid_fade_end:=mid_end+VILLAGE.LOD_CLEAR
		if lod=="near":
			ck(is_equal_approx(node.visibility_range_begin,0.0) and absf(node.visibility_range_end-near_fade_end)<1e-3,"near range")
			ck(node.visibility_range_begin_margin==0.0 and node.visibility_range_end_margin==VILLAGE.LOD_FADE and node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,"near overlap fade")
		elif lod=="mid":
			ck(is_equal_approx(node.visibility_range_begin,near_fade_end) and absf(node.visibility_range_end-mid_fade_end)<1e-3,"mid range")
			ck(node.visibility_range_begin_margin==VILLAGE.LOD_FADE and node.visibility_range_end_margin==VILLAGE.LOD_FADE and node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,"mid overlap fade")
		else:
			ck(is_equal_approx(node.visibility_range_begin,mid_fade_end) and is_equal_approx(node.visibility_range_end,VILLAGE.MASONRY_FAR_END),"far range")
			ck(node.visibility_range_begin_margin==VILLAGE.LOD_FADE and node.visibility_range_end_margin==VILLAGE.LOD_FADE and node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,"far overlap fade")
		ck(node.visibility_range_begin-node.visibility_range_begin_margin>=19.0 or lod=="near","fade stipple inside 19 m")
		var key:="%d_%d_%s_%s" % [cell.x,cell.y,typ,tag]
		if not groups.has(key):groups[key]={}
		groups[key][lod]=node
		if lod=="near" and tag=="roof":
			near_roof.append(node)
		for i in mm.instance_count:
			var tf:=mm.get_instance_transform(i)
			ck(tf.origin.is_finite() and tf.basis.determinant()!=0.0,"finite instance transform")
	ck(nodes==int(st.get("masonry_nodes",-1)) and nodes>0,"node count matches stats")
	var module_count:=0
	for key:String in groups:
		var g:Dictionary=groups[key]
		ck(g.has("near") and g.has("mid") and g.has("far"),"every cell/type/tag has three LOD chunks")
		if g.has("near") and g.has("mid") and g.has("far"):
			var c:Vector3=(g["near"] as MultiMeshInstance3D).position
			ck((c-(g["mid"] as MultiMeshInstance3D).position).length()<1e-4 and (c-(g["far"] as MultiMeshInstance3D).position).length()<1e-4,"LOD chunks share a centre")
	for node:MultiMeshInstance3D in near_roof:
		module_count+=node.multimesh.instance_count
	ck(module_count==int(st.get("modules",-1)),"every module has a near instance")
	# For each walk spot, every module origin within 10 m must belong to a near
	# chunk whose centre is inside the near visibility range at that spot.
	var hits:=0
	var module_checks:=0
	for spot:Vector3 in spots:
		var had:=false
		for node:MultiMeshInstance3D in near_roof:
			var mm:=node.multimesh
			var npos:=node.position
			for i in mm.instance_count:
				var p:=npos+mm.get_instance_transform(i).origin
				if spot.distance_to(p)<=10.0:
					had=true
					module_checks+=1
					var cell:Vector2i=node.get_meta("masonry_cell")
					var typ:=String(node.get_meta("masonry_type"))
					var key:="%d_%d_%s_roof" % [cell.x,cell.y,typ]
					var g:Dictionary=groups[key]
					var dcenter:=spot.distance_to(npos)
					ck(dcenter<node.visibility_range_end-0.2,"10 m module not covered by near range")
					ck(dcenter<(g["mid"] as MultiMeshInstance3D).visibility_range_begin,"10 m module already switched to mid")
					ck(dcenter<(g["far"] as MultiMeshInstance3D).visibility_range_begin,"10 m module already switched to far")
		if had:hits+=1
	ck(hits>=24,"too few walkable spots near masonry: %d" % hits)
	ck(module_checks>=200,"too few module/spot pairs checked: %d" % module_checks)
	print("MASONRY_LOD_TRIAL checks=%d errors=%d cells=%d nodes=%d modules=%d near_end=%.2f mid_end=%.2f radius=%.2f spots_hit=%d pairs=%d width=(%.3f..%.3f) step_width=(%.3f..%.3f)" % [checks,errors.size(),int(st.get("masonry_cells",0)),nodes,module_count,near_end,mid_end,radius,hits,module_checks,float(st.get("masonry_width_min",0.0)),float(st.get("masonry_width_max",0.0)),float(st.get("masonry_step_width_min",0.0)),float(st.get("masonry_step_width_max",0.0))])
	w.free()
	quit(0 if errors.is_empty() else 1)
