extends RefCounted
## Waterfall only. Exact survey transforms were baked against the real near,
## middle and far cliff meshes and both scan LODs. Runtime validates the local
## support witness and water clearance without sampling/sorting the entire cliff.
const Cover:=preload("res://maps/photoreal/ScanCover.gd")
const Data:=preload("res://maps/photoreal/mist/MistFallsCoverData.gd")
const KEEP:=2.0
const MAX_PLANTS:=26

static func water_bounds(wet:Dictionary,xc:float)->Vector2:
	# Union over all water heights, plus upper reach and the required dry
	# two metres each side; stricter than testing a single height.
	var bounds:=Vector2(xc-2.7,xc+2.7)
	var group:Node3D=wet.nodes
	for n in group.get_children():
		if not n is MeshInstance3D or n.name=="MistCascade_Plunge":continue
		if not str(n.name).begins_with("MistCascade_"):continue
		var box:AABB=n.mesh.get_aabb()
		for i in 8:
			var q:Vector3=n.transform*box.get_endpoint(i)
			bounds.x=minf(bounds.x,q.x)
			bounds.y=maxf(bounds.y,q.x)
	return bounds+Vector2(-KEEP,KEEP)

static func _guard(world,wall:TriangleMesh,p:Vector3,row:Array,water:Vector2,xc:float)->bool:
	# Complete near+middle scan bounds, not just the stem or box corners.
	if xc+float(row[13])>water.x and xc+float(row[12])<water.y:return false
	var witness:=float(row[14])
	var hit:=wall.intersect_segment(Vector3(p.x,witness+.15,p.z),Vector3(p.x,witness-.15,p.z))
	if hit.is_empty() or hit.normal.y<.58 or absf(hit.position.y-witness)>.025:return false
	return world.drawn_height(p.x,p.z)<=float(hit.position.y)+.025

static func add(world,xc:float,fz:float,face:MeshInstance3D,wet:Dictionary)->Dictionary:
	var beds:={"fern":[],"grass":[],"shrub":[]}
	if not Cover.ready():return beds
	var water:=water_bounds(wet,xc)
	var wall:=face.mesh.generate_triangle_mesh()
	var pockets:=0
	var crest:=0
	var rejected:=0
	for kind:String in Data.POSES:
		var made:=[]
		var np:=0;var nc:=0
		var rows:Array=Data.POSES[kind]
		for row:Array in rows:
			var p:=Vector3(xc+float(row[0]),float(row[1]),fz+float(row[2]))
			if not _guard(world,wall,p,row,water,xc):break
			var b:=Basis(Vector3(row[3],row[4],row[5]),Vector3(row[6],row[7],row[8]),Vector3(row[9],row[10],row[11]))
			made.append(Transform3D(b,p))
			if int(row[15])==0:np+=1
			else:nc+=1
		# ScanCover cycles its actual forms by pose index. A stale witness
		# must not shift all later forms to unverified roots: suppress just
		# this species until the changed geometry is surveyed again.
		if made.size()!=rows.size():
			rejected+=rows.size()
			continue
		beds[kind]=made
		pockets+=np;crest+=nc
		Cover.spread(world,kind,made,24.,85.,kind=="fern" or kind=="shrub")
	world.set_meta("mist_falls_cover_report",{"pockets":pockets,"crest":crest,"water_bounds":water,"rock_lods":3,"rejected":rejected,"counts":{"fern":beds.fern.size(),"grass":beds.grass.size(),"shrub":beds.shrub.size()}})
	return beds
