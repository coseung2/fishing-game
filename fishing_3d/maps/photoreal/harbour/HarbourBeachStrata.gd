extends RefCounted
const Mesher:=preload('res://assets/AquariumMeshes.gd')
## The original shelf is divided into actual fractured, closed masses. No
## extra collision shape or change to the map's shore/placement random stream.
static func _clip(poly:Array[Vector2],mid:Vector2,n:Vector2)->Array[Vector2]:
	var out:Array[Vector2]=[]
	if poly.is_empty():return out
	var a:=poly[-1]
	var da:float=(a-mid).dot(n)
	for b:Vector2 in poly:
		var db:float=(b-mid).dot(n)
		if (da<0.)!=(db<0.):out.append(a.lerp(b,clampf(da/(da-db),0.,1.)))
		if db<=0.:out.append(b)
		a=b;da=db
	var clean:Array[Vector2]=[]
	for q in out:
		if clean.is_empty() or q.distance_squared_to(clean[-1])>1.e-10:clean.append(q)
	if clean.size()>1 and clean[0].distance_squared_to(clean[-1])<1.e-10:clean.pop_back()
	return clean

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	var n:Vector3=(c-a).cross(b-a)
	if n.length_squared()<1.e-14:return
	n=n.normalized()
	var axis:=n.abs().max_axis_index()
	for p:Vector3 in [a,b,c]:
		var uv:=Vector2(p.z,p.y) if axis==0 else (Vector2(p.x,p.z) if axis==1 else Vector2(p.x,p.y))
		Mesher._vert(st,p,n,uv)

static func mesh(world,pose:Transform3D,size:Vector3,seed_value:int)->ArrayMesh:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value*919+77
	var outline:Array[Vector2]=[]
	for i in 24:
		var a:=TAU*float(i)/24.
		outline.append(Vector2(cos(a),sin(a))*.90)
	# The original seven joint normals and offsets, inside their silhouette.
	for k in 7:
		var a:=TAU*(k+.4*sin(k*5.3+seed_value))/7.
		var n:=Vector2(cos(a),sin(a))
		outline=_clip(outline,n*(.90*(.86+.12*sin(k*9.1+seed_value))),n)
	var sites:Array[Vector2]=[]
	var angle:=rng.randf()*TAU
	for i in 3:
		var a:=angle+i*TAU/3.+rng.randf_range(-.16,.16)
		sites.append(Vector2(cos(a),sin(a))*rng.randf_range(.21,.37))
	var noise:=FastNoiseLite.new();noise.seed=seed_value;noise.frequency=.72;noise.fractal_octaves=3
	var tool:=Mesher.surface()
	for cell in sites.size():
		var poly:Array[Vector2]=outline.duplicate()
		for other in sites.size():
			if other==cell:continue
			var n:=sites[other]-sites[cell]
			poly=_clip(poly,(sites[cell]+sites[other])*.5,n)
		if poly.size()<3:continue
		var c:=Vector2.ZERO
		for p:Vector2 in poly:c+=p
		c/=float(poly.size())
		var mid:=Vector2(c.x*size.x*.5,c.y*size.z*.5)
		var plan:Array[Vector2]=[]
		for p:Vector2 in poly:plan.append(Vector2(p.x*size.x*.5,p.y*size.z*.5))
		var inset:=rng.randf_range(.036,.074)
		var slope:=Vector2(rng.randf_range(-.065,.065),rng.randf_range(-.055,.055))
		var cap:=maxf(.14,size.y-rng.randf_range(.025,.10)-cell*.035)
		var rings:Array=[]
		var scales:Array[float]=[.99,.99,.94,.88,.83,.76,.45]
		var elevations:Array[float]=[0.,.19,.43,.48,.83,.96,1.]
		for j in scales.size():
			var row:Array[Vector3]=[]
			for i in plan.size():
				var edge:Vector2=plan[i]-mid
				var shrunk:=edge.normalized()*minf(inset,edge.length()*.2)
				var q:=mid+(edge-shrunk)*scales[j]
				var wp:=pose*Vector3(q.x,0.,q.y)
				var bed:float=float(world.drawn_height(wp.x,wp.z))-pose.origin.y-.10
				var uneven:=noise.get_noise_2d(q.x*1.7,q.y*1.7)*.09+slope.dot(q-mid)
				var top:=clampf(cap+uneven,.12,size.y)
				var foot:=minf(minf(bed,-.04),top-.20)
				row.append(Vector3(q.x,lerpf(foot,top,elevations[j]),q.y))
			rings.append(row)
		for j in rings.size()-1:
			for i in plan.size():
				var k:=(i+1)%plan.size()
				var a:Vector3=rings[j][i];var b:Vector3=rings[j][k];var d:Vector3=rings[j+1][i];var e:Vector3=rings[j+1][k]
				_tri(tool,a,b,e);_tri(tool,a,e,d)
		var bottom:=Vector3(mid.x,0.,mid.y);var top:=bottom
		for p:Vector3 in rings[0]:bottom.y+=p.y/float(plan.size())
		for p:Vector3 in rings[-1]:top.y+=p.y/float(plan.size())
		var center_world:=pose*bottom
		bottom.y=minf(bottom.y,float(world.drawn_height(center_world.x,center_world.z))-pose.origin.y-.10)
		top.y=clampf(top.y+noise.get_noise_2d(mid.x*2.1,mid.y*2.1)*.045,.12,size.y)
		for i in plan.size():
			var k:=(i+1)%plan.size()
			_tri(tool,bottom,rings[0][k],rings[0][i]);_tri(tool,top,rings[-1][i],rings[-1][k])
	return Mesher.finish(tool)
