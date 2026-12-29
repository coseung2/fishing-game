extends RefCounted
## Private Solbaram breakwater rail weld beads, on exact pre-existing pipe
## and baseplate intersections. No collision/pose/RNG changes.
const Timber:=preload("res://maps/photoreal/Timber.gd")
const Mesher:=preload("res://assets/AquariumMeshes.gd")
const EPS:=.000045
const BEAD_RADIUS:=.0025

static func _tri(tool:SurfaceTool)->PackedVector3Array:
	var a:=tool.commit_to_arrays()
	var all:=PackedVector3Array()
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ix.is_empty():return p
	for i in ix:all.append(p[i])
	return all

static func _crop(tri:PackedVector3Array,z:float,y:float,dz:float,dy:float)->PackedVector3Array:
	var out:=PackedVector3Array()
	for i in range(0,tri.size(),3):
		var a:=tri[i];var b:=tri[i+1];var c:=tri[i+2]
		if minf(a.z,minf(b.z,c.z))>z+dz or maxf(a.z,maxf(b.z,c.z))<z-dz:continue
		if minf(a.y,minf(b.y,c.y))>y+dy or maxf(a.y,maxf(b.y,c.y))<y-dy:continue
		out.append(a);out.append(b);out.append(c)
	return out

# Real pipe triangles can span only centimetres here. Index only
# those within a junction window once; no whole-rail scan per post.
static func _rail_bins(tri:PackedVector3Array,first_z:float)->Dictionary:
	var bins:={}
	for i in range(0,tri.size(),3):
		var a:=tri[i];var b:=tri[i+1];var c:=tri[i+2]
		var lo:=minf(a.z,minf(b.z,c.z));var hi:=maxf(a.z,maxf(b.z,c.z))
		var first:=ceili((first_z-hi-.075)/2.5)
		var last:=floori((first_z-lo+.075)/2.5)
		for k in range(first,last+1):
			var row:PackedVector3Array=bins.get(k,PackedVector3Array())
			row.append(a);row.append(b);row.append(c);bins[k]=row
	return bins

static func _bounds(a:Vector3,b:Vector3,c:Vector3)->AABB:
	var bb:=AABB(a,Vector3.ZERO)
	return bb.expand(b).expand(c).grow(EPS)

static func _hit_unique(hits:Array[Vector3],v:Variant)->void:
	if v==null:return
	var p:Vector3=v
	for x:Vector3 in hits:
		if x.distance_squared_to(p)<EPS*EPS:return
	hits.append(p)

static func intersections(a:PackedVector3Array,b:PackedVector3Array)->Array:
	var segments:=[]
	var bboxes:Array[AABB]=[]
	for j in range(0,b.size(),3):bboxes.append(_bounds(b[j],b[j+1],b[j+2]))
	for i in range(0,a.size(),3):
		var a0:=a[i];var a1:=a[i+1];var a2:=a[i+2];var ab:=_bounds(a0,a1,a2)
		for j in range(0,b.size(),3):
			if not ab.intersects(bboxes[j/3]):continue
			var b0:=b[j];var b1:=b[j+1];var b2:=b[j+2]
			var hits:Array[Vector3]=[]
			for edge in [[a0,a1],[a1,a2],[a2,a0]]:
				_hit_unique(hits,Geometry3D.segment_intersects_triangle(edge[0],edge[1],b0,b1,b2))
			for edge in [[b0,b1],[b1,b2],[b2,b0]]:
				_hit_unique(hits,Geometry3D.segment_intersects_triangle(edge[0],edge[1],a0,a1,a2))
			if hits.size()<2:continue
			var max_d:=0.;var segment:=[]
			for u in hits.size():
				for v in range(u+1,hits.size()):
					var d:=hits[u].distance_squared_to(hits[v])
					if d>max_d:max_d=d;segment=[hits[u],hits[v]]
			if max_d>EPS*EPS:segments.append(segment)
	return segments

static func _point_index(points:Array[Vector3],p:Vector3)->int:
	for i in points.size():
		if points[i].distance_squared_to(p)<EPS*EPS:return i
	points.append(p)
	return points.size()-1

static func _paths(segments:Array)->Array:
	var points:Array[Vector3]=[]
	var edges:=[]
	var used_keys:={}
	var adjacency:={}
	for s in segments:
		var a:=_point_index(points,s[0]);var b:=_point_index(points,s[1])
		if a==b:continue
		var key:=Vector2i(mini(a,b),maxi(a,b))
		if used_keys.has(key):continue
		used_keys[key]=true
		var idx:=edges.size();edges.append(Vector2i(a,b))
		if not adjacency.has(a):adjacency[a]=[]
		if not adjacency.has(b):adjacency[b]=[]
		adjacency[a].append(idx);adjacency[b].append(idx)
	var used:={}
	var paths:=[]
	# Open paths first, then remaining closed curves.
	for stage in 2:
		for e in edges.size():
			if used.has(e):continue
			var edge:Vector2i=edges[e]
			var start:=edge.x
			if stage==0:
				if adjacency[edge.x].size()!=2:start=edge.x
				elif adjacency[edge.y].size()!=2:start=edge.y
				else:continue
			var cur:=start;var path:=PackedVector3Array([points[cur]])
			var prev_dir:=Vector3.ZERO
			var closed:=false
			for _step in edges.size()+1:
				var choose:=-1;var score:=-INF
				for i:int in adjacency[cur]:
					if used.has(i):continue
					var q:Vector2i=edges[i]
					var other:=q.y if q.x==cur else q.x
					var dir:=(points[other]-points[cur]).normalized()
					var value:=dir.dot(prev_dir) if prev_dir.length_squared()>.5 else 0.
					if value>score:choose=i;score=value
				if choose<0:break
				used[choose]=true
				var q:Vector2i=edges[choose]
				var other:=q.y if q.x==cur else q.x
				prev_dir=(points[other]-points[cur]).normalized()
				cur=other
				if cur==start:closed=true;break
				path.append(points[cur])
			if path.size()>=2:paths.append({"path":path,"closed":closed})
	return paths

static func _v(st:SurfaceTool,p:Vector3,n:Vector3,uv:Vector2)->void:
	st.set_normal(n);st.set_uv(uv);st.add_vertex(p)

static func _resample(path:PackedVector3Array,closed:bool)->PackedVector3Array:
	var cumulative:=PackedFloat32Array([0.])
	var end:=path.size() if closed else path.size()-1
	for i in end:
		cumulative.append(cumulative[i]+path[i].distance_to(path[(i+1)%path.size()]))
	var length:float=cumulative[cumulative.size()-1]
	var count:=maxi(4 if closed else 1,int(ceil(length/.0075)))
	var out:=PackedVector3Array()
	var seg:=0
	for j in count+(0 if closed else 1):
		var target:=length*float(j)/count
		while seg<end-1 and cumulative[seg+1]<target:seg+=1
		var f:=clampf((target-cumulative[seg])/maxf(cumulative[seg+1]-cumulative[seg],1.e-7),0.,1.)
		out.append(path[seg].lerp(path[(seg+1)%path.size()],f))
	return out

static func _bead(st:SurfaceTool,source:PackedVector3Array,closed:bool)->int:
	if source.size()<2:return 0
	var path:=_resample(source,closed)
	var sides:=8
	var rings:Array[PackedVector3Array]=[]
	var normals:Array[PackedVector3Array]=[]
	var old:=Vector3.UP
	var distance:=0.
	for i in path.size():
		if i>0:distance+=path[i].distance_to(path[i-1])
		var prev:=posmod(i-1,path.size()) if closed else maxi(i-1,0)
		var next:=posmod(i+1,path.size()) if closed else mini(i+1,path.size()-1)
		var axis:=(path[next]-path[prev]).normalized()
		if axis.length_squared()<.5:axis=(path[next]-path[i]).normalized()
		if axis.length_squared()<.5:axis=(path[i]-path[prev]).normalized()
		var u:=old-axis*old.dot(axis)
		if u.length_squared()<1.e-8:u=axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.UP)
		u=u.normalized();old=u
		var v:=axis.cross(u)
		var row:=PackedVector3Array();var ns:=PackedVector3Array()
		var r:=BEAD_RADIUS*(1.+.085*sin(distance*TAU/.0055)+.055*sin(float(i)*1.73))
		for j in sides:
			var a:=TAU*float(j)/sides
			var normal:=u*cos(a)+v*sin(a)
			row.append(path[i]+normal*r);ns.append(normal)
		rings.append(row);normals.append(ns)
	# Surface-derived actual normals on the resampled bend, preventing
	# ideal-cylinder normals from flipping at a triangulated saddle.
	for i in rings.size():
		var prev:=posmod(i-1,rings.size()) if closed else maxi(i-1,0)
		var next:=posmod(i+1,rings.size()) if closed else mini(i+1,rings.size()-1)
		for j in sides:
			var around:=rings[i][(j+1)%sides]-rings[i][posmod(j-1,sides)]
			var along:=rings[next][j]-rings[prev][j]
			var n:=around.cross(along).normalized()
			if n.length_squared()>.5:normals[i][j]=n
	var tris:=0
	var count:=path.size() if closed else path.size()-1
	for i in count:
		var next:=(i+1)%path.size()
		for j in sides:
			for q:int in [0,2,1,1,2,3]:
				var row:=next if (q>>1)>0 else i;var col:=(j+(q&1))%sides
				_v(st,rings[row][col],normals[row][col],Vector2(float(col)/sides,float(row)/path.size()))
			tris+=2
	if not closed:
		for end in [0,path.size()-1]:
			var axis:=(path[1]-path[0]).normalized() if end==0 else (path[end]-path[end-1]).normalized()
			var n:=-axis if end==0 else axis
			for j in sides:
				_v(st,path[end],n,Vector2(.5,.5))
				for col in ([j,(j+1)%sides] if end==0 else [(j+1)%sides,j]):
					_v(st,rings[end][col],n,Vector2(.5+.5*cos(col*TAU/sides),.5+.5*sin(col*TAU/sides)))
				tris+=1
	return tris

## Recreate exact original visual pipe/plate geometry solely as a measurement
## fixture, using identical Timber inputs; the original mesh is never touched.
static func geometry(deck:float,first_z:float,min_z:float,debug_sources:=false)->Dictionary:
	var data:=_staging(deck,first_z,min_z,debug_sources)
	data['mesh']=Mesher.finish(data.tool)
	data.erase('tool')
	return data

static func _staging(deck:float,first_z:float,min_z:float,debug_sources:bool)->Dictionary:
	var rails:=[]
	for h:float in [.55,1.02]:
		var path:=PackedVector3Array()
		var at:=first_z
		while at>min_z:
			path.append(Vector3(2.55+.02*sin(at*3.1)*(h/1.02),deck+h,at))
			at-=1.25
		var tool:=Mesher.surface()
		Timber.pole(tool,path,.024,.024,3,10,.0)
		rails.append(_rail_bins(_tri(tool),first_z))
	var out:=Mesher.surface()
	var z:=first_z;var seed:=0
	var joins:=[];var all_paths:=[];var tris:=0
	while z>min_z:
		var lean:=.02*sin(z*3.1)
		var post_tool:=Mesher.surface()
		Timber.pole(post_tool,PackedVector3Array([Vector3(2.55,deck,z),Vector3(2.55+lean,deck+1.02,z)]),.030,.030,seed,10,.0)
		var post:=_tri(post_tool)
		var plate_tool:=Mesher.surface()
		Timber.piece(plate_tool,Transform3D(Basis(),Vector3(2.55,deck+.022,z)),Vector3(.16,.018,.16),.004)
		var plate:=_tri(plate_tool)
		for station in 3:
			var h:float=[.031,.55,1.02][station]
			var a:=_crop(post,z,deck+h,.055,.065)
			var b:=_crop(plate,z,deck+h,.07,.0025) if station==0 else _crop(rails[station-1].get(seed,PackedVector3Array()),z,deck+h,.075,.065)
			var segments:=intersections(a,b)
			if station==0:
				segments=segments.filter(func(s):return (s[0].y+s[1].y)*.5>=deck+.028)
			var paths:=_paths(segments)
			var length:=0.;var count:=0;var closed:=0
			for item in paths:
				var line:PackedVector3Array=item.path
				for j in range(1,line.size()):length+=line[j].distance_to(line[j-1])
				if item.closed:length+=line[0].distance_to(line[line.size()-1]);closed+=1
				if line.size()<2:continue
				tris+=_bead(out,line,item.closed);count+=1
				if debug_sources:
					item["source_a"]=a;item["source_b"]=b;item["station"]=station;item["z"]=z
					all_paths.append(item)
			joins.append({"z":z,"height":h,"segments":segments.size(),"paths":count,"closed":closed,"length":length})
		z-=2.5;seed+=1
	return {"tool":out,"joins":joins,"paths":all_paths,"triangles":tris,"posts":seed}

static func add(world:Node3D,material:Material,deck:float,first_z:float,min_z:float)->MeshInstance3D:
	var make:=func()->SurfaceTool:return _staging(deck,first_z,min_z,false).tool
	var mesh:=preload('res://maps/photoreal/harbour/HarbourBake.gd').surface(world,'harbour_rail_weld',[deck,first_z,min_z],make)
	var node:=MeshInstance3D.new()
	node.name="HarbourMainRailWeldBeads"
	node.mesh=mesh;node.material_override=material
	node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	world.add_child(node)
	return node
