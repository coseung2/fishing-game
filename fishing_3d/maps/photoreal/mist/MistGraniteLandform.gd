extends RefCounted
## Continuous, buried granite batholith on the opposing pool bank and on
## the old waterfall's flanks. Its irregular geological cells are separate
## closed rock masses, not a stack of rectangular platforms or picture
## planes. Only exposed bedrock follows the existing terrain. No colliders,
## construction randomness, terrain, shared shader or water edits.
const Fidelity=preload("res://maps/Fidelity.gd")
const SAMPLE:=.24
const FLOOR_NORMAL:=.70710678
const FLOOR_RISE:=.030
const WATER_CAP:=-.125
const CENTRAL_CLEAR:=4.2
const SEED:=70421917
const POOL_POLY:=[Vector2(-.8,-26.5),Vector2(3.2,-28.0),Vector2(10.8,-26.4),Vector2(10.3,-19.0),Vector2(10.7,-10.5),Vector2(8.6,-2.7),Vector2(5.4,3.0),Vector2(.8,4.0),Vector2(-.8,1.0)]
const POOL_SEEDS:=[Vector2(.7,-24.0),Vector2(4.8,-25.4),Vector2(7.5,-21.4),Vector2(1.1,-18.1),Vector2(5.1,-16.5),Vector2(8.2,-13.1),Vector2(.9,-11.7),Vector2(4.9,-8.8),Vector2(7.7,-6.1),Vector2(.8,-4.3),Vector2(4.1,-1.7),Vector2(1.0,.9)]
const FLANK_POLY:=[Vector2(1.6,-39.0),Vector2(7.5,-40.2),Vector2(13.8,-37.5),Vector2(15.0,-32.5),Vector2(11.8,-26.7),Vector2(10.5,-24.7),Vector2(1.6,-26.4)]
const FLANK_SEEDS:=[Vector2(3.2,-37.9),Vector2(7.4,-37.5),Vector2(11.9,-35.8),Vector2(2.9,-33.7),Vector2(7.1,-33.2),Vector2(11.8,-30.9),Vector2(3.4,-28.8),Vector2(7.2,-27.4)]

static func _clip(poly:Array[Vector2],normal:Vector2,limit:float)->Array[Vector2]:
	var out:Array[Vector2]=[]
	if poly.is_empty():return out
	var prev:=poly[-1]
	var dp:=normal.dot(prev)-limit
	for p in poly:
		var d:=normal.dot(p)-limit
		if (d<=0.)!=(dp<=0.):
			out.append(prev.lerp(p,dp/(dp-d)))
		if d<=0.:out.append(p)
		prev=p;dp=d
	return out

static func _cell(poly:Array,seeds:Array,index:int)->Array[Vector2]:
	var out:Array[Vector2]=[]
	for p:Vector2 in poly:out.append(p)
	var own:Vector2=seeds[index]
	for i in seeds.size():
		if i==index:continue
		var other:Vector2=seeds[i]
		var n:=other-own
		out=_clip(out,n,(other.length_squared()-own.length_squared())*.5)
	# Remove numerical duplicate corners from half-plane intersections.
	var clean:Array[Vector2]=[]
	for p in out:
		if clean.is_empty() or p.distance_to(clean[-1])>.01:clean.append(p)
	if clean.size()>2 and clean[0].distance_to(clean[-1])<.01:clean.pop_back()
	return clean

## Solve the actual ragged shoreline, not nominal cx +/- hw. The bank
## coordinate u remains outward from the water, v is longitudinal metres.
static func _shore_x(world,q:Vector2,side:float)->float:
	var c:float=world.cx(q.y)
	var reach:float=world.hw(q.y)
	var lo:=maxf(.01,reach+q.x-2.2)
	var hi:=reach+q.x+2.2
	var guess:=clampf(reach+q.x,lo,hi)
	# Most of the ragged shoreline is a near-unit slope. A bounded
	# correction converges quickly; retain bisection for any sharp bay.
	for i in 3:
		var error:=float(world.shore(c+side*guess,q.y))-q.x
		if absf(error)<.008:return c+side*guess
		if error<0.:lo=guess
		else:hi=guess
		guess=clampf(guess-error,lo+.0001,hi-.0001)
	for i in 10:
		var mid:float=(lo+hi)*.5
		if float(world.shore(c+side*mid,q.y))<q.x:lo=mid
		else:hi=mid
	return c+side*(lo+hi)*.5

static func _slope(world,x:float,z:float)->float:
	var dx:float=(world.drawn_height(x+.035,z)-world.drawn_height(x-.035,z))/.07
	var dz:float=(world.drawn_height(x,z+.035)-world.drawn_height(x,z-.035))/.07
	return Vector2(dx,dz).length()

static func _cap(world,p:Vector3)->float:
	var ground:float=world.drawn_height(p.x,p.z)
	# Never create an apparent dry platform in castable water. A lip may
	# show through clear water but it stops below the water surface.
	if ground<0.0 and not world.cast_blocked(Vector3(p.x,0.,p.z)):
		return maxf(ground,minf(ground+.13,WATER_CAP))
	# Any potential walkable triangle, even on the far bank, has priority
	# over added sculpture. This is geometry, not a claim of inaccessible
	# opposite shore. Low dry bank shows nearly flush exposed bedrock.
	var slope:=_slope(world,p.x,p.z)
	if ground>=0.0:
		if slope<=1.0:return ground+FLOOR_RISE
		# Conservatively keep the capsule's shoulder margin clear where
		# an old walkable triangle meets the steep cut.
		for off:Vector2 in [Vector2(.24,0),Vector2(-.24,0),Vector2(0,.24),Vector2(0,-.24),Vector2(.17,.17),Vector2(-.17,.17),Vector2(.17,-.17),Vector2(-.17,-.17)]:
			if _ground(world,p.x+off.x,p.z+off.y)>=0. and _slope(world,p.x+off.x,p.z+off.y)<=1.0:return ground+FLOOR_RISE
	# Bigger exposures on actual non-floor slopes, especially the 7m
	# waterfall cut. Eased across the slope threshold to avoid a step.
	return ground+lerpf(FLOOR_RISE,.78,smoothstep(1.02,1.75,slope))

static func _ground(world,x:float,z:float)->float:
	return float(world.drawn_height(x,z))

static func _top_point(world,q:Vector2,side:float,own:Vector2,origin_h:float,dip:float,salt:float,flank:bool,angular:=false)->Vector3:
	var x:=_shore_x(world,q,side)
	var base:=_ground(world,x,q.y)
	var slope:=_slope(world,x,q.y)
	var plane:=origin_h+tan(dip)*(q.x-own.x)+.05*sin(salt*.7)*(q.y-own.y)
	# Wide fractured planes on steep bedrock; rounded variations are at
	# metre scale. On ordinary walkable soil the rock is almost flush.
	var rough:=.017*sin(q.x*1.7+q.y*.69+salt)+.007*sin(q.x*3.4-q.y*2.2+salt*.9)
	var above:=.029+rough
	if flank or slope>1.02:
		above+=smoothstep(1.02,1.75,slope)*(.26+.23*sin(q.x*.37+q.y*.51+salt)*sin(q.x*.37+q.y*.51+salt))
	var p:=Vector3(x,maxf(base+above,minf(plane,base+above+.11)),q.y)
	if angular:
		# Coherent angular sheet edges rather than the previous sinusoidal
		# swelling. Each geological cell gets a different shifted strike;
		# only sufficiently steep old slope may show 3D relief.
		var phase:=q.x*.77+q.y*.24+.45*sin(salt*.71)
		var u:=fposmod(phase,1.0)
		var lip:=minf(u,1.-u)
		var relief:=clampf((.22-lip)*3.5,0.,.62)
		var steep:=smoothstep(1.03,1.65,slope)
		var tier:=clampf((plane-base)*.35+.22,-.12,.24)
		above=.022+rough+steep*(.14+tier+relief)
		p.y=base+maxf(.005,above)
	p.y=minf(p.y,_cap(world,p))
	# Leave the main/secondary waterfall streams and their foam untouched.
	if flank and absf(p.x-world.cx(-35.0))<CENTRAL_CLEAR and p.z<-26.0:
		p.y=minf(p.y,base-.02)
	return p

static func _push_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,reverse:=false)->void:
	var ps:=[a,c,b] if reverse else [a,b,c]
	for p:Vector3 in ps:
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)

static func _poly_area(poly:Array[Vector2])->float:
	var a:=0.0
	for i in poly.size():a+=poly[i].cross(poly[(i+1)%poly.size()])
	return .5*a

## Dense top triangulation, shared positions, followed by conservative cap
## correction at the same triangles' midpoints and centroids. This guards
## a cell spanning a coarse ground-triangle corner, not just its vertices.
static func _safe_top(world,verts:Array[Vector3],faces:Array)->void:
	var lower:=PackedFloat32Array()
	lower.resize(verts.size())
	for face:Array in faces:
		var a:Vector3=verts[face[0]]
		var b:Vector3=verts[face[1]]
		var c:Vector3=verts[face[2]]
		var excess:=0.0
		for p:Vector3 in [(a+b)*.5,(b+c)*.5,(c+a)*.5,(a+b+c)/3.]:
			excess=maxf(excess,p.y-_cap(world,p))
		# Check a real 12.5cm world raster against this same triangle.
		# The original support probe's 25cm centers are a subset, not
		# merely a check at the authored vertices.
		var ab:=Vector2(b.x-a.x,b.z-a.z)
		var ac:=Vector2(c.x-a.x,c.z-a.z)
		var determinant:=ab.cross(ac)
		if absf(determinant)>1e-8:
			for ix in range(ceili(minf(a.x,minf(b.x,c.x))/.125),floori(maxf(a.x,maxf(b.x,c.x))/.125)+1):
				for iz in range(ceili(minf(a.z,minf(b.z,c.z))/.125),floori(maxf(a.z,maxf(b.z,c.z))/.125)+1):
					var q:=Vector2(ix*.125,iz*.125)-Vector2(a.x,a.z)
					var u:=q.cross(ac)/determinant
					var v:=ab.cross(q)/determinant
					if u<0. or v<0. or u+v>1.:continue
					var p:=a+(b-a)*u+(c-a)*v
					excess=maxf(excess,p.y-_cap(world,p))
		if excess>.0001:
			for k:int in face:lower[k]=maxf(lower[k],excess+.002)
	# Lowering the shared vertices cannot introduce a new over-high
	# sample, so a second global pass is unnecessary.
	for i in verts.size():verts[i].y-=lower[i]

# Preserve the smooth, scan-lit surfaces, while repairing only rare tiny
# concave bevel triangles whose averaged normals point across their plane.
static func _outward_normals(mesh:ArrayMesh)->ArrayMesh:
	var arr:=mesh.surface_get_arrays(0)
	var points:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var uvs:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
	var ids:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var repaired:=0
	for i in range(0,ids.size(),3):
		var a:=ids[i];var b:=ids[i+1];var c:=ids[i+2]
		var n:Vector3=(points[c]-points[a]).cross(points[b]-points[a]).normalized()
		if n.dot(normals[a]+normals[b]+normals[c])>0.:continue
		for j in 3:
			var k:=ids[i+j]
			ids[i+j]=points.size()
			points.append(points[k]);normals.append(n);uvs.append(uvs[k])
		repaired+=1
	if repaired==0:return mesh
	# SurfaceTool may emit a tangent array. The new vertex splits
	# intentionally use only the triplanar shader's needed channels.
	var clean:=[]
	clean.resize(Mesh.ARRAY_MAX)
	clean[Mesh.ARRAY_VERTEX]=points
	clean[Mesh.ARRAY_NORMAL]=normals
	clean[Mesh.ARRAY_TEX_UV]=uvs
	clean[Mesh.ARRAY_INDEX]=ids
	var fixed:=ArrayMesh.new()
	fixed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,clean)
	return fixed

## Each shell spans a genuine irregular fracture cell. The buried bottom
## is at least .3m thick; exposed high sides occur only where the original
## slope is not a valid floor. The shoulder meets adjacent cells under
## their recessed, varied joints rather than forming repeating shelves.
static func _mass(world,poly:Array[Vector2],own:Vector2,side:float,flank:bool,salt:int,angular:=false)->Dictionary:
	if poly.size()<3 or absf(_poly_area(poly))<2.5:return {}
	var rng:=RandomNumberGenerator.new()
	rng.seed=SEED+salt
	var dip:=deg_to_rad(rng.randf_range(8.7,19.5))
	var thickness:=rng.randf_range(.36,1.43)
	var perimeter:Array[Vector2]=[]
	for i in poly.size():
		var a:Vector2=poly[i]
		var b:Vector2=poly[(i+1)%poly.size()]
		var steps:=maxi(1,ceili(a.distance_to(b)/SAMPLE))
		for j in steps:
			var point:=a.lerp(b,float(j)/steps)
			# Narrow irregular real joints. The near shoulder below expands
			# to the original shared fracture boundary.
			var inset:=.035+.035*pow(.5+.5*sin(point.x*2.1+point.y*.83+salt),2.)
			perimeter.append(point+(own-point).normalized()*inset)
	var n:=perimeter.size()
	if n<8:return {}
	var radius:=0.0
	for p in perimeter:radius=maxf(radius,p.distance_to(own))
	var rings:=maxi(2,ceili(radius/SAMPLE))
	var center_x:=_shore_x(world,own,side)
	var center_h:=_ground(world,center_x,own.y)
	var verts:Array[Vector3]=[]
	verts.append(_top_point(world,own,side,own,center_h,dip,float(salt),flank,angular))
	for i in range(1,rings+1):
		for p in perimeter:
			verts.append(_top_point(world,own.lerp(p,float(i)/rings),side,own,center_h,dip,float(salt),flank,angular))
	# Domain orientation varies with bank side; choose top clockwise in
	# world X/Z. All side/bottom topology uses the same orientation.
	var faces:Array=[]
	for j in n:
		var k:=(j+1)%n
		faces.append([0,1+j,1+k])
		for i in rings-1:
			var a:=1+i*n+j
			var b:=1+i*n+k
			var c:=a+n
			var d:=b+n
			faces.append([a,c,d]);faces.append([a,d,b])
	_safe_top(world,verts,faces)
	var first:Vector3=verts[faces[0][0]]
	var second:Vector3=verts[faces[0][1]]
	var third:Vector3=verts[faces[0][2]]
	var reverse:bool=(third-first).cross(second-first).y<0.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for face:Array in faces:_push_face(st,verts[face[0]],verts[face[1]],verts[face[2]],reverse)
	var roof:Array[Vector3]=[]
	var shoulder:Array[Vector3]=[]
	var base:Array[Vector3]=[]
	for j in n:
		var top:Vector3=verts[1+(rings-1)*n+j]
		roof.append(top)
		var q:=perimeter[j]
		var outward:Vector2=(q-own).normalized()
		# Differing broken shoulders, not constant spherical or box sides.
		var spread:=.088+.027*sin(q.x*3.2+q.y*1.9+salt*.63)
		var r:=q+outward*spread
		var wx:=_shore_x(world,r,side)
		var h:=_ground(world,wx,r.y)
		var p:=Vector3(wx,minf(top.y-.075,h+.012),r.y)
		p.y=minf(p.y,_cap(world,p))
		shoulder.append(p)
		var floor_y:=minf(minf(p.y-.24,top.y-thickness),h-.20)
		base.append(Vector3(wx,floor_y,r.y))
	# Top outer edge orientation matches roof fan; side must oppose it.
	for j in n:
		var k:=(j+1)%n
		_push_face(st,roof[j],shoulder[j],shoulder[k],reverse)
		_push_face(st,roof[j],shoulder[k],roof[k],reverse)
		_push_face(st,shoulder[j],base[j],base[k],reverse)
		_push_face(st,shoulder[j],base[k],shoulder[k],reverse)
	# Complete lower surface matches the dense top topology. An enormous
	# fan across a concave bank could float in a hollow; every buried
	# bottom sample instead follows the actual terrain datum.
	var bottom:Array[Vector3]=[]
	for i in verts.size():
		if i>=1+(rings-1)*n:
			bottom.append(base[i-1-(rings-1)*n])
		else:
			var p:Vector3=verts[i]
			p.y=minf(p.y-thickness,_ground(world,p.x,p.z)-.20)
			bottom.append(p)
	for face:Array in faces:_push_face(st,bottom[face[0]],bottom[face[1]],bottom[face[2]],not reverse)
	st.generate_normals()
	st.index()
	var mesh:=_outward_normals(st.commit())
	return {"mesh":mesh,"top_vertices":verts,"faces":faces,"base":base,"bottom":bottom,"roof":roof,"center":Vector2(center_x,own.y),"dip":rad_to_deg(dip),"thickness":thickness,"flank":flank,"side":side,"poly":poly}

static func plan(world)->Array:
	var out:=[]
	for region in 3:
		var flank:=region>0
		var side:=1.0 if region==2 else -1.0
		var poly:Array[Vector2]=[]
		for q:Vector2 in (FLANK_POLY if flank else POOL_POLY):poly.append(q)
		# The west pool and west waterfall flank meet at one real joint.
		# No overlapping almost-coplanar top surfaces at their transition.
		if region==0:poly=_clip(poly,Vector2(0,-1),26.10)
		elif region==1:poly=_clip(poly,Vector2(0,1),-26.10)
		var seeds:Array=FLANK_SEEDS.duplicate() if flank else POOL_SEEDS.duplicate()
		var rng:=RandomNumberGenerator.new()
		rng.seed=SEED+region*39
		for i in seeds.size():seeds[i]+=Vector2(rng.randf_range(-.30,.30),rng.randf_range(-.40,.40))
		for i in seeds.size():
			var cell:=_cell(poly,seeds,i)
			if cell.size()<3:continue
			var min_q:=Vector2(INF,INF)
			var max_q:=Vector2(-INF,-INF)
			var min_w:=Vector2(INF,INF)
			var max_w:=Vector2(-INF,-INF)
			for q in cell:
				min_q=min_q.min(q);max_q=max_q.max(q)
				var p:=Vector2(_shore_x(world,q,side),q.y)
				min_w=min_w.min(p);max_w=max_w.max(p)
			var sizes:=max_w-min_w
			var domains:Array=[cell]
			if maxf(sizes.x,sizes.y)>8.65:
				var d:=max_q-min_q
				var axis:=Vector2.RIGHT if d.x>d.y else Vector2.DOWN
				var middle:=axis.dot((min_q+max_q)*.5)
				domains=[_clip(cell,axis,middle),_clip(cell,-axis,-middle)]
			for j in domains.size():
				var section:Array[Vector2]=domains[j]
				if section.size()<3:continue
				var own:Vector2=seeds[i]
				if domains.size()>1:
					own=Vector2.ZERO
					for q in section:own+=q/section.size()
				var mass:=_mass(world,section,own,side,flank,region*101+i+503*j,true)
				if not mass.is_empty():out.append(mass)
	return out

static func _material(world)->ShaderMaterial:
	if not world.scanned:return null
	var material:=Fidelity.wet_scan_material("seaside_rock",.46,Color.WHITE,0.,.18,.30,.08)
	if material==null:return null
	# Existing CC0 seaside_rock is very dark (median linear luma .051).
	# The private shader preserves that scan's detail, roughness, normal,
	# wet response and triplanar projection while remapping its dry rock
	# reflectance to the pale weathered granite of this landform.
	var scans:=Fidelity.scan("seaside_rock")
	material.shader=preload("res://maps/photoreal/mist/MistGraniteStone.gdshader")
	var uniforms:={"albedo_scan":scans.albedo,"normal_scan":scans.normal,"arm_scan":scans.arm,"scale":.46,"tint":Color.WHITE,"water_y":0.,"wet_height":.18,"porosity":.30,"algae":.08,"normal_depth":1.2,"canopy":.8,"lap":.03}
	for key in uniforms:material.set_shader_parameter(key,uniforms[key])
	return material

# Prepare only the private mesh payload before foliage batching. No nodes
# are attached early, no shared state, and original build order is preserved.
static func prepare(world)->void:
	var material:=_material(world)
	if material==null:return
	world.set_meta('mist_granite_prepared',{'parts':baked_parts(world),'material':material})

static func build(world)->Node3D:
	if world.has_meta('mist_granite_prepared'):
		var ready:Dictionary=world.get_meta('mist_granite_prepared')
		world.remove_meta('mist_granite_prepared')
		return attach(world,ready.parts,ready.material)
	var material:=_material(world)
	if material==null:return null
	return attach(world,baked_parts(world),material)

# Packed arrays are exactly the format supported by MapBase.keep/BakePlaces;
# no Object serialization and no new runtime dependency. Bump this part
# name whenever the geometry recipe changes, and rebake mist_valley.
const CACHE_PART:="mist_granite_landform_v2"
static func pack(parts:Array)->Array:
	var payload:=[]
	for part:Dictionary in parts:payload.append(part.mesh.surface_get_arrays(0))
	return payload

static func _bake_payload(world)->Array:
	return pack(plan(world))

static func unpack(payload:Array)->Array:
	var parts:=[]
	for arrays:Array in payload:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		parts.append({"mesh":mesh,"arrays":arrays})
	return parts

static func baked_parts(world)->Array:
	return unpack(world.keep(CACHE_PART,_bake_payload.bind(world)))

# The same production attachment path is used by the headless shape trial
# with an explicit dummy material (Fidelity intentionally disables scans
# on the dummy renderer).
static func attach(world,parts:Array,material:Material)->Node3D:
	var holder:=Node3D.new()
	holder.name="MistGraniteLandform"
	world.add_child(holder)
	var tris:=0
	for i in parts.size():
		var mesh:Mesh=parts[i].mesh
		var node:=MeshInstance3D.new()
		node.name="GraniteJointMass_%02d"%i
		node.mesh=mesh
		node.material_override=material
		node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
		node.visibility_range_end=115.
		holder.add_child(node)
		tris+=mesh.surface_get_array_index_len(0)/3
	holder.set_meta("mist_granite_report",{"masses":parts.size(),"triangles":tris,"seed":SEED})
	return holder
