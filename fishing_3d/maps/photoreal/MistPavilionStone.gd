extends RefCounted
# Mist Valley alone: irregular dressed stones for the original plinth and stairs.
static func _runs(length:float,nominal:float,rng:RandomNumberGenerator)->Array[Vector2]:
	var count:=maxi(1,roundi(length/nominal))
	var weights:=[]
	var sum:=0.0
	for i in count:
		var w:=rng.randf_range(.7,1.4)
		weights.append(w)
		sum+=w
	var avg:=sum/count
	var squeeze:=1.0
	for w in weights:
		var f:float=w/avg
		if f<1.0:squeeze=minf(squeeze,.3/maxf(1.0-f,.0001))
		elif f>1.0:squeeze=minf(squeeze,.4/maxf(f-1.0,.0001))
	var start:=-length*.5
	var out:Array[Vector2]=[]
	for i in count:
		var end:float=start+length/count*(1.0+squeeze*(weights[i]/avg-1.0))
		if i==count-1:end=length*.5
		out.append(Vector2(start,end));start=end
	return out

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	st.add_vertex(a);st.add_vertex(b);st.add_vertex(c)

static func _block(st:SurfaceTool,at:Vector3,size:Vector3,yaw:float,rng:RandomNumberGenerator,group:int)->void:
	var half:=size*.5
	var cut:=[]
	for i in 4:cut.append(minf(minf(half.x,half.z)*.28,rng.randf_range(.018,.064)))
	var p:Array[Vector2]=[Vector2(-half.x+cut[0],-half.z),Vector2(half.x-cut[1],-half.z),Vector2(half.x,-half.z+cut[1]),Vector2(half.x,half.z-cut[2]),Vector2(half.x-cut[2],half.z),Vector2(-half.x+cut[3],half.z),Vector2(-half.x,half.z-cut[3]),Vector2(-half.x,-half.z+cut[0])]
	var bevel:=minf(minf(half.x,minf(half.y,half.z))*.32,rng.randf_range(.013,.046))
	var rings:=[]
	var heights:=[-half.y,-half.y+bevel,half.y-bevel,half.y]
	var b:=Basis(Vector3.UP,yaw)
	for k in 4:
		var ring:Array[Vector3]=[]
		for j in p.size():
			var v:=p[j]
			var edge:float=bevel*lerpf(.65,1.0,rng.randf()) if k==0 or k==3 else 0.0
			var q:=v-v.normalized()*edge
			var y:float=heights[k]-(rng.randf_range(0.0,.003) if k==3 else 0.0)
			ring.append(at+b*Vector3(q.x,y,q.y))
		rings.append(ring)
	st.set_smooth_group(group)
	for k in 3:
		for j in 8:
			var next:=(j+1)%8
			_tri(st,rings[k+1][j],rings[k][j],rings[k][next])
			_tri(st,rings[k+1][j],rings[k][next],rings[k+1][next])
	for j in 8:
		var next:=(j+1)%8
		_tri(st,at+Vector3.DOWN*half.y,rings[0][next],rings[0][j])
		_tri(st,at+Vector3.UP*(half.y-.001),rings[3][j],rings[3][next])

static func _masonry(st:SurfaceTool,base:Vector3,size:Vector3,course:float,seed_value:int,group:int)->int:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var cap:=minf(.13,size.y*.24)
	var body_y:=size.y-cap
	var rows:=_runs(body_y,course,rng)
	var depth:=minf(.32,minf(size.x,size.z)*.42)
	for row in rows:
		var hy:=(row.x+row.y)*.5+body_y*.5
		var tall:=row.y-row.x-rng.randf_range(.008,.018)
		if size.x<1.0:
			for run in _runs(size.z,.62,rng):
				var wide:=run.y-run.x-rng.randf_range(.010,.024)
				_block(st,base+Vector3(0,hy,(run.x+run.y)*.5),Vector3(size.x-.012,tall,wide),0.0,rng,group);group+=1
		else:
			for turn in 2:
				var orientation:=Basis(Vector3.UP,turn*PI*.5)
				var long:float=size.x if turn==0 else size.z-depth*2.0
				var off:float=(size.z if turn==0 else size.x)*.5-depth*.5
				for side:float in [-1.0,1.0]:
					for run in _runs(long,.64,rng):
						var wide:=run.y-run.x-rng.randf_range(.010,.024)
						_block(st,base+orientation*Vector3((run.x+run.y)*.5,hy,side*off),Vector3(wide,tall,depth-.008),turn*PI*.5,rng,group);group+=1
	for row in _runs(size.x,.70,rng):
		for run in _runs(size.z,.81,rng):
			var sx:=row.y-row.x-rng.randf_range(.008,.018)
			var sz:=run.y-run.x-rng.randf_range(.008,.018)
			_block(st,base+Vector3((row.x+row.y)*.5,size.y-cap*.5,(run.x+run.y)*.5),Vector3(sx,cap,sz),0.0,rng,group);group+=1
	return group

static func mesh_for(c:Vector3)->ArrayMesh:
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays_for(c))
	return m

static func arrays_for(c:Vector3)->Array:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var group:=_masonry(st,c+Vector3(0,-.25,0),Vector3(5,.95,5),.32,91,1)
	for i in 3:group=_masonry(st,Vector3(c.x-2.66-i*.34,c.y-.30,c.z),Vector3(.60,1.0-i*.23,1.8),.5,95+i,group)
	st.generate_normals()
	return st.commit_to_arrays()

static func build(world:Node3D,c:Vector3,material:Material)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name='MistPavilionStone'
	var made:=ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,world.keep('pavilion_stone',func()->Array: return arrays_for(c)))
	node.mesh=made
	node.material_override=material
	node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	world.add_child(node)
	return node
