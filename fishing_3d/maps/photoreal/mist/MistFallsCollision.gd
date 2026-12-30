extends RefCounted
## One closed sampled shell at walking scale, separate convex foot stones.
## Keeps 3–12 cm fracture grooves/other visual micro-detail out of physics.
## All vertices use map-local metres; the renderer's face and talus transforms
## MUST be identity relative to the map. Physics layers 1 and 512 expressly serve Walker and WaterBlocks.
const SHELL_NAME:=&"MistFallsSolid"
const WALK_SCALE := .44
static func _samples(last:int,stride:int,extra:PackedInt32Array=PackedInt32Array())->PackedInt32Array:
	var a:=PackedInt32Array(range(0,last,stride))
	if not a.has(last):a.append(last)
	for v:int in extra:
		if v>0 and v<last and not a.has(v):a.append(v)
	a.sort()
	return a

static func _smooth(v:PackedVector3Array,w:int,rows:int,i:int,j:int,front:int)->Vector3:
	var at:=v[j*w+i]
	if i==0 or i==w-1 or j==0 or j>=rows-2:return at
	# Only smooth walking-scale displacement of the long frontal surface.
	# Rim, cap, fall head and bank-contact geometry stay at sampled positions.
	if j>=front-1 or at.y<=1.65:return at
	var zs:=0.0
	var total:=0.0
	for di in range(-1,2):
		for dj in range(-2,3):
			if i+di<0 or i+di>=w or j+dj<0 or j+dj>=front:continue
			var weight:=float(2-absi(di))*float(3-absi(dj))
			zs+=v[(j+dj)*w+i+di].z*weight
			total+=weight
	at.z = zs / total
	return at

static func _quad_triangles(ix:PackedInt32Array,a:int,b:int,c:int,d:int)->void:
	ix.append_array(PackedInt32Array([a,d,b,a,c,d]))

## Regular row addressing matches MistFallsMassif, whose final row after rows
## is the buried underside. Surface inputs are deliberately tested, not guessed.
static func shell(mesh:ArrayMesh,width:int,rows:int,front:int,rim:int)->Dictionary:
	if mesh==null or mesh.get_surface_count()!=1 or width<4 or rows<4:
		return {}
	var arr:=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	if p.size()!=width*(rows+1):return {}
	var xs:=PackedInt32Array([0])
	for i in range(1,width-1):
		if p[i].x-p[xs[-1]].x>=WALK_SCALE-.5*maxf(p[i+1].x-p[i].x,0.):xs.append(i)
	if xs[-1]!=width-1:xs.append(width-1)
	var jstep:=maxi(1,roundi(.38*float(front)/10.0))
	var rows_needed:=PackedInt32Array([front,front+rim])
	for j in range(1,front):
		if p[j*width+width/2].y<=1.8:rows_needed.append(j)
	var ys:=_samples(rows-1,jstep,rows_needed)
	var w:=xs.size()
	var r:=ys.size()
	var verts:=PackedVector3Array()
	var ix:=PackedInt32Array()
	for jr in r:
		var j:=ys[jr]
		for ir in w:
			var i:=xs[ir]
			verts.append(_smooth(p,width,rows,i,j,front))
			if ir>0 and jr>0:
				var q:=jr*w+ir
				_quad_triangles(ix,q-w-1,q-w,q-1,q)
	var back:=verts.size()
	for ir in w:
		var i:=xs[ir]
		verts.append(p[rows*width+i])
		if ir>0:
			var a:=(r-1)*w+ir-1
			_quad_triangles(ix,a,a+1,back+ir-1,back+ir)
			_quad_triangles(ix,back+ir-1,back+ir,ir-1,ir)
	for side in 2:
		var poly:=PackedVector2Array()
		var ids:=PackedInt32Array()
		var offset:=0 if side==0 else w-1
		for j in r+1:
			var a:=j*w+offset
			ids.append(a)
			poly.append(Vector2(verts[a].z,verts[a].y))
		var tr:=Geometry2D.triangulate_polygon(poly)
		if tr.size()!=(ids.size()-2)*3:return {}
		for j in range(0,tr.size(),3):
			var a:=ids[tr[j]]
			var b:=ids[tr[j+1]]
			var c:=ids[tr[j+2]]
			var nx:float=(verts[c]-verts[a]).cross(verts[b]-verts[a]).x
			if (nx>0.)==(side==1):ix.append_array([a,b,c])
			else:ix.append_array([a,c,b])
	var faces:=PackedVector3Array()
	faces.resize(ix.size())
	for i in faces.size():faces[i]=verts[ix[i]]
	return {"faces":faces,"vertices":verts,"indices":ix,"sample_cols":xs,"sample_rows":ys}

static func _root(par:PackedInt32Array,i:int)->int:
	while par[i]!=i:i=par[i]
	return i
static func _pieces(m:ArrayMesh)->Array:
	# Never hull all seven foot rocks together; that creates invisible "dam".
	var a:=m.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var par:=PackedInt32Array(range(v.size()))
	for i in range(0,ix.size(),3):
		var r:=_root(par,ix[i])
		par[_root(par,ix[i+1])]=r
		par[_root(par,ix[i+2])]=r
	var groups:Dictionary={}
	for i in v.size():
		var root:=_root(par,i)
		if not groups.has(root):groups[root]=PackedVector3Array()
		groups[root].append(v[i])
	return groups.values()

static func attach(world:Node3D,face:ArrayMesh,talus:ArrayMesh,width:int,rows:int,front:int,rim:int)->Dictionary:
	var description:=shell(face,width,rows,front,rim)
	if description.is_empty():push_error("Mist collision: invalid shell topology");return {}
	var groups:=_pieces(talus)
	if groups.size()!=7:push_error("Mist collision: need seven separate talus solids");return {}
	var body:=StaticBody3D.new()
	body.name=SHELL_NAME
	body.collision_layer=1 | (1 << 9)
	body.collision_mask=0
	body.set_meta(&"footstep_surface",&"gravel")
	var boundary:=ConcavePolygonShape3D.new()
	# Correct clockwise exterior winding, with no opposing coincident triangles.
	var support:=CollisionShape3D.new()
	support.name=&"ClosedMassif"
	support.shape=boundary
	body.add_child(support)
	boundary.set_faces(description.faces)

	var sites:Array[Vector3]=[]
	for points:PackedVector3Array in groups:
		if points.size()<4:body.free();return {}
		var center:=AABB(points[0],Vector3.ZERO)
		for pt:Vector3 in points:center=center.expand(pt)
		var convex:=ConvexPolygonShape3D.new()
		# At most 26 supporting points, with actual render vertices (no bounding
		# box corners). Hull is closed and has no tiny inaccessible crevices.
		var hull:=PackedVector3Array()
		for x in range(-1,2):
			for y in range(-1,2):
				for z in range(-1,2):
					if x==0 and y==0 and z==0:continue
					var d:=Vector3(x,y,z).normalized()
					var best:Vector3=points[0]
					for pt:Vector3 in points:
						if d.dot(pt)>d.dot(best):best=pt
					if not hull.has(best):hull.append(best)
		if hull.size()<4:body.free();return {}
		convex.points=hull
		var s:=CollisionShape3D.new()
		s.name="Talus%02d"%sites.size()
		s.shape=convex
		body.add_child(s)
		var mid:=center.get_center()
		sites.append(Vector3(mid.x,mid.z,maxf(center.size.x,center.size.z)*.5+.30))
	body.set_meta(&"sites",sites)
	world.add_child(body)
	return description

## Add the seven new talus footprints to existing Gyeonji site-blocking rows.
## In MistValley._collect_site_blocks() call this AFTER the original boxes scan.
static func append_sites(world:Node3D,sites:Array)->void:
	var body:=world.get_node_or_null(NodePath(SHELL_NAME))
	if body!=null:sites.append_array(body.get_meta(&"sites",[]))
