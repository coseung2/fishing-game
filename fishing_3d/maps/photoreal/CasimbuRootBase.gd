extends RefCounted
## Casimbu-only actual tropical basal wood, normalized to each existing
## gallery transform. Keep original trunk centres, shaft and leaf sockets.
## Each buttress is a rounded, closed swept root, not a triangular card.
## Root tips descend beneath the buried -0.40m trunk seat; no collision/RNG.
static func radii(tall: bool) -> Array:
	# Surface is 0.40m up the existing buried root, not y=0.
	# Preserve the original four ring centres; widen only lower ring radii.
	return [.026,.0198,.0186,.0130] if tall else [.023,.0180,.0156,.0124]

static func count(variant: int,tall: bool) -> int:
	# Stable partial population: a tropical stand is not a repeated root kit.
	if tall:return 3 if variant!=3 else 2
	return 3 if variant==0 else 2 if variant==2 else 0

static func _vertex(st: SurfaceTool,p:Vector3,n:Vector3,uv:Vector2,color:Color) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_color(color)
	st.add_vertex(p)

static func _profile(variant:int,tall:bool,index:int,total:int)->Dictionary:
	var spin := float(variant)*1.73+float(index)*TAU/float(total)+.22*sin(float(variant*11+index*7))
	var forward := Vector3(cos(spin),0,sin(spin))
	var side := Vector3.UP.cross(forward)
	var spread := (.088 if tall else .070)*(1.0+.13*sin(float(variant*7+index*13)))
	var rise := (.076 if tall else .066)*(1.0+.10*cos(float(variant*7+index*5)))
	return {"spin":spin,"forward":forward,"side":side,"spread":spread,
		"along":[.004,spread*.24,spread*.53,spread*.79,spread],
		"yy":[rise*.47,rise*.31,.005,-.019,-.046],
		"widths":[.0085,.012,.0105,.0062,.0028],
		"heights":[rise*.51,rise*.42,.024,.012,.003]}

static func _center(profile:Dictionary,r:int)->Vector3:
	var bend:Vector3=profile.side*float(profile.spread)*.10*sin(float(r)*.64+float(profile.spin))*float(r)/4.0
	return Vector3(profile.forward)*float(profile.along[r])+Vector3.UP*float(profile.yy[r])+bend

static func support_samples(variant:int,tall:bool)->PackedVector3Array:
	# Use the actual same ring centers/radii as the generated wood: lower
	# root contacts across the footprint, and all outer cap corners buried.
	var result:=PackedVector3Array()
	var total:=count(variant,tall)
	for i in total:
		var p:=_profile(variant,tall,i,total)
		for r in [1,2,3,4]:
			var c:=_center(p,r)
			for k in [-1.,0.,1.]:
				result.append(c+Vector3(p.side)*float(p.widths[r])*.85*k-Vector3.UP*float(p.heights[r])*.80)
		var c:=_center(p,4)
		for k in 10:
			var a:=TAU*k/10
			var ridge:=1.+.045*sin(a*3.+float(p.spin)+4.*.3)
			result.append(c+Vector3(p.side)*cos(a)*float(p.widths[4])*ridge+Vector3.UP*sin(a)*float(p.heights[4])*ridge)
	return result

static func support_height(world,x:float,z:float)->float:
	var terrain=world.get("_outer_ridges")
	return float(terrain.support_y(world,x,z)) if terrain!=null else float(world.height(x,z))

static func eligible(world,pose:Transform3D,samples:PackedVector3Array)->bool:
	if samples.is_empty():return false
	for local in samples:
		var p:=pose*local
		if p.y>support_height(world,p.x,p.z)-.015:return false
	return true

static func _root(st:SurfaceTool,variant:int,tall:bool,lod:int,index:int,total:int) -> void:
	var p:=_profile(variant,tall,index,total)
	var spin:float=p.spin
	var forward:Vector3=p.forward
	var side:Vector3=p.side
	var along:Array=p.along
	var widths:Array=p.widths
	var heights:Array=p.heights
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var sides: int = [10,8,6,6][lod]
	var keep: Array = [0,1,2,3,4] if lod<2 else [0,2,4]
	for r: int in keep:
		var row := PackedVector3Array()
		var ns := PackedVector3Array()
		var center := _center(p,r)
		for k in sides:
			var a := TAU*float(k)/float(sides)
			var ridge := 1.0+.045*sin(a*3.0+spin+float(r)*.3)
			row.append(center+side*cos(a)*widths[r]*ridge+Vector3.UP*sin(a)*heights[r]*ridge)
			ns.append((side*cos(a)/widths[r]+Vector3.UP*sin(a)/heights[r]).normalized())
		rings.append(row)
		normals.append(ns)
	for i in range(rings.size()-1):
		for k in sides:
			var color := Color('736653').lerp(Color('c3b39a'),float(i)/maxf(1.,float(rings.size()-1)))
			for tri: int in [0,2,1,1,2,3]:
				var rr := i+(tri>>1)
				var kk := k+(tri&1)
				_vertex(st,rings[rr][kk%sides],normals[rr][kk%sides],Vector2(float(kk)/float(sides),along[keep[rr]]*4.0),color)
	# Side × up = forward, matching existing clockwise Godot bark convention.
	for i in [0,rings.size()-1]:
		var center := Vector3.ZERO
		for point in rings[i]:center+=point
		center/=float(sides)
		var n := -forward if i==0 else forward
		for k in sides:
			_vertex(st,center,n,Vector2(.5,.5),Color('766b56'))
			for kk in ([k,(k+1)%sides] if i==0 else [(k+1)%sides,k]):
				_vertex(st,rings[i][kk],n,Vector2(.5+.5*cos(TAU*kk/sides),.5+.5*sin(TAU*kk/sides)),Color('766b56'))

static func append(st:SurfaceTool,variant:int,tall:bool,lod:int) -> void:
	var total := count(variant,tall)
	for i in total:_root(st,variant,tall,lod,i,total)

static var _cache:Dictionary={}
## With a `world`, the arrays come from its baked file.
static func mesh(variant:int,tall:bool,lod:int,world=null)->ArrayMesh:
	var key:=Vector3i(variant,int(tall),lod)
	if _cache.has(key):return _cache[key]
	if count(variant,tall)==0:return null
	var arrays:Array=_arrays(variant,tall,lod) if world==null else world.keep('root_%d_%d_%d'%[variant,int(tall),lod],func()->Array: return _arrays(variant,tall,lod))
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_cache[key]=m
	return m

static func _arrays(variant:int,tall:bool,lod:int)->Array:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append(st,variant,tall,lod)
	st.index()
	st.generate_tangents()
	return st.commit_to_arrays()
