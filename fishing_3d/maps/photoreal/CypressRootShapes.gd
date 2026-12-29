extends RefCounted
## Caddo wet Taxodium root geometry only. Lower bole deformation keeps the
## original imported sealed wood, topology, all upper limb vertices, materials,
## UVs, instance transforms and far-crown attachments. No game RNG.

const BOUND := 4.95
const VARIANTS := 6
const KNEE_HEIGHTS := [.60,.67,.76,.64,.78,.72]

static func _root_point(p:Vector3,kind:int)->Vector3:
	if p.y>=BOUND:return p
	var r:=Vector2(p.x,p.z).length()
	if r<.000001:return p # cap centre, not a wood surface
	var a:=atan2(p.z,p.x)
	var h:=maxf(p.y,0.0)
	# Trees are anchored on the lake bed, often 2.5m below the visible
	# waterline. Retain a slowly narrowing bell/vertical flutes into the
	# exposed zone instead of hiding the whole basal flare underwater.
	var fade:=1.0-smoothstep(3.4,BOUND,h)
	var bell:=lerpf(.75,1.17,smoothstep(.05,1.25,h))
	bell=lerpf(bell,1.30,smoothstep(1.4,2.2,h))
	bell=lerpf(bell,1.18,smoothstep(2.3,3.55,h))
	var drift:=float(kind)*1.7
	var drifted:=a+.09*sin(h*.94+drift)+.045*h
	var irregular:=1.0+.085*sin(3.0*drifted+drift)+.045*sin(5.0*drifted+.4)
	var valley:=.94+.06*cos(7.0*drifted+.4*sin(3.0*drifted+drift))
	var scale:=lerpf(1.0,bell*irregular*valley,fade)
	# Whole root footprint stays within the original largest base; cap the
	# new exposed flutes to <= 2.97m across at the original max placement.
	var target:=r*scale
	if target>.98:target=.98+.12*(1.0-exp(-(target-.98)/.12))
	# Only the bole is reshaped. A low bough's far end drawn in to it as well
	# left the bough stretched between the two like a leaning pole.
	# The roots' own tips, lower down, do stay drawn in: loose they are flat fins.
	target=lerpf(target,r,smoothstep(1.02,1.35,r)*smoothstep(1.5,2.3,p.y))
	var result:=p
	result.x*=target/r
	result.z*=target/r
	return result

static func _basis_normal(p:Vector3,n:Vector3,t:Vector3,hand:float,kind:int)->Array:
	const EPS:=.001
	var b:=n.cross(t).normalized()*hand
	var dt:=(_root_point(p+t*EPS,kind)-_root_point(p-t*EPS,kind)).normalized()
	var db:=(_root_point(p+b*EPS,kind)-_root_point(p-b*EPS,kind)).normalized()
	var nn:=dt.cross(db).normalized()*hand
	if nn.length_squared()<.5:nn=n
	# The tangents must remain tangent to the transformed bark surface.
	dt=(dt-nn*dt.dot(nn)).normalized()
	if dt.length_squared()<.5:dt=t
	return [nn,dt]

static func tree(src:ArrayMesh,id:String)->ArrayMesh:
	if id=="water_oak":return src
	return tree_copies(src,id,1)[0]

## The eye and mirror each own their surface/material state. Deform the
## authored bark once and submit the same CPU arrays to both meshes; don't
## read the newly submitted surface back just to make the second pass.
## For the shadow opening, capture the first submitted arrays as well.
static func tree_copies(src:ArrayMesh,id:String,count:int,first_arrays:Variant=null)->Array[ArrayMesh]:
	assert(id!="water_oak" and count>0)
	var kind:=1 if id=="bald_fork" else 0
	var copies:Array[ArrayMesh]=[]
	for i in count: copies.append(ArrayMesh.new())
	for s in src.get_surface_count():
		var arrays:=src.surface_get_arrays(s)
		# First surface is the authored bark (or combined shadow caster).
		# Preserve foliage/moss arrays verbatim.
		if s==0:
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var tangents:Variant=arrays[Mesh.ARRAY_TANGENT]
			for i in vertices.size():
				var p:=vertices[i]
				if p.y>=BOUND:continue
				var q:=_root_point(p,kind)
				if p==q:continue
				vertices[i]=q
				var n:=normals[i]
				var hand:=1.0
				var t:=n.cross(Vector3.UP if absf(n.y)<.93 else Vector3.RIGHT).normalized()
				if tangents!=null and tangents.size()==vertices.size()*4:
					t=Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])
					hand=tangents[i*4+3]
				var basis:=_basis_normal(p,n,t,hand,kind)
				normals[i]=basis[0]
				if tangents!=null and tangents.size()==vertices.size()*4:
					var result:Vector3=basis[1]
					tangents[i*4]=result.x
					tangents[i*4+1]=result.y
					tangents[i*4+2]=result.z
			arrays[Mesh.ARRAY_VERTEX]=vertices
			arrays[Mesh.ARRAY_NORMAL]=normals
			arrays[Mesh.ARRAY_TANGENT]=tangents
		if s==0 and first_arrays is Array: first_arrays.append(arrays)
		var material:=src.surface_get_material(s)
		var surface_name:=src.surface_get_name(s)
		for out in copies:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			out.surface_set_material(s,material)
			out.surface_set_name(s,surface_name)
	return copies

static func variant(pose:Transform3D)->int:
	# Stable discretized placement, independent from traversal and RNG.
	return posmod(floori(pose.origin.x*31.7)+floori(pose.origin.z*47.9),VARIANTS)

static func knee(kind:int,near:bool)->ArrayMesh:
	var n:=16 if near else 9
	var h:float=KNEE_HEIGHTS[kind]
	var phase:=float(kind)*1.81
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Continuous swollen shoulder, short pinched waist, rounded top. Two
	# asymmetrically grown lobes in cross-section, no point/cap cone geometry.
	var profiles:Array=[[-.19,.255],[-.025,.274],[.18,.238],[.42,.215],[.65,.181],[.81,.141],[.94,.084]]
	if not near:profiles=[profiles[0],profiles[1],profiles[3],profiles[4],profiles[6]]
	var rows:Array=[]
	for pair in profiles:
		var t:float=pair[0]
		var r:float=pair[1]
		var cy:=t*h if t>=0.0 else t
		var row:=PackedVector3Array()
		for i in n+1:
			var a:=TAU*(i%n)/n
			var lobes:=1.0+.14*cos(2*a+phase)+.08*sin(3*a-phase*.7)+.06*cos(5*a+phase+t*.45)
			var reach:=r*lobes
			var drift:=Vector2(cos(phase),sin(phase))*(.027*t*t)
			var uneven:=.035*sin(a+phase)*sin(maxf(0,t)*PI)*h
			row.append(Vector3(cos(a)*reach+drift.x,cy+uneven,sin(a)*reach*.88+drift.y))
		rows.append(row)
	for j in rows.size():
		for i in n+1:
			st.set_uv(Vector2(float(i)/n,1.0-rows[j][i].y/1.9))
			st.set_color(Color(.90,.89,.86))
			st.add_vertex(rows[j][i])
	var stride:=n+1
	for j in rows.size()-1:
		for i in n:
			var a:=j*stride+i
			var b:=a+1
			var c:=a+stride
			var d:=c+1
			for index in [a,d,c,a,b,d]:st.add_index(index)
	var bottom:=rows.size()*stride
	st.set_uv(Vector2(.5,.5))
	st.set_color(Color(.78,.77,.75))
	st.add_vertex(Vector3(0,-.19,0))
	var top:=bottom+1
	st.set_uv(Vector2(.5,1.0-h/1.9))
	st.set_color(Color(.90,.89,.86))
	st.add_vertex(Vector3(cos(phase)*.027,h,sin(phase)*.027))
	for i in n:
		for index in [bottom,i+1,i,top,(rows.size()-1)*stride+i,(rows.size()-1)*stride+i+1]:st.add_index(index)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()
