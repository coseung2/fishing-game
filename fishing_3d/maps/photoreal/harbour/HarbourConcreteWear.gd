extends RefCounted
## Map-local concrete geometry; casting blocks retain the original
## rectangular physical envelopes. Actual convex edge/corner chips are
## clipped inward, never added to the player's floor or cast barriers.
const Timber=preload('res://maps/photoreal/Timber.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
const Fidelity=preload('res://maps/Fidelity.gd')
const Bake=preload('res://maps/photoreal/harbour/HarbourBake.gd')
const MAX_BARN:=850
const MAX_ALGAE:=500
static func _edge_value(h:float,i:int,ct:int)->float:
	return -h if i==0 else (h if i==ct else -h+2.*h*i/ct)
static func _round_loop(half:Vector3,n:int,side:float,counts:Vector3i,d:float)->Array[Vector3]:
	var a:=(n+1)%3
	var b:=(n+2)%3
	var ha:=half[a]-d
	var hb:=half[b]-d
	var uv:Array[Vector2]=[]
	for i in counts[a]:uv.append(Vector2(_edge_value(ha,i,counts[a]),-hb))
	for i in counts[b]:uv.append(Vector2(ha,_edge_value(hb,i,counts[b])))
	for i in range(counts[a],0,-1):uv.append(Vector2(_edge_value(ha,i,counts[a]),hb))
	for i in range(counts[b],0,-1):uv.append(Vector2(-ha,_edge_value(hb,i,counts[b])))
	var out:Array[Vector3]=[]
	for v:Vector2 in uv:
		var q:=Vector3.ZERO
		q[n]=side*half[n]
		q[a]=v.x
		q[b]=v.y
		out.append(q)
	return out
static func _round_point(q:Vector3,half:Vector3,bevel:float,seed_value:int)->Array:
	var least:=minf(half.x,minf(half.y,half.z))
	var mx:=minf(bevel*.85,least*.3)
	var base:=minf(bevel*.62,least*.24)
	var variation:=.5+.5*sin(q.dot(Vector3(7.1,10.2,8.3))+seed_value*.17)
	var chips:=pow(maxf(0.,sin(q.dot(Vector3(11.3,6.7,13.5))+seed_value*.27)),6.)*pow(maxf(0.,sin(q.dot(Vector3(3.7,9.1,5.9))+seed_value*.43)),2.)
	var radius:=minf(mx,base*(.42+.45*variation+.7*chips))
	var joint:=1.-smoothstep(0.,maxf(.004,2.*base),half.z-absf(q.z))
	radius=lerpf(radius,minf(radius,.0035+.0045*variation),joint)
	var core:=half-Vector3.ONE*radius
	var inner:=q.clamp(-core,core)
	var normal:=(q-inner).normalized()
	return [inner+normal*radius,normal]
static func _round_emit(tool:SurfaceTool,pose:Transform3D,A:Array,B:Array,C:Array,normal:Vector3,ax:int,bx:int,tint:=Color.WHITE)->void:
	var p:Vector3=A[0]
	var q:Vector3=B[0]
	var r:Vector3=C[0]
	if (r-p).cross(q-p).dot(normal)<0.:
		var hold:=B
		B=C
		C=hold
	for pair:Array in [A,B,C]:
		var v:Vector3=pair[0]
		var vn:Vector3=pair[1]
		Mesher._vert(tool,pose*v,pose.basis*vn,Vector2(v[ax],v[bx]),tint)
static func chip_block(tool:SurfaceTool,pose:Transform3D,size:Vector3,seed_value:int,bevel:float)->void:
	var half:=size*.5
	var mx:=minf(bevel*.85,minf(half.x,minf(half.y,half.z))*.3)
	var step:=.55 if size.y>3. else .32
	var counts:=Vector3i(maxi(2,ceili(size.x/step)),maxi(2,ceili(size.y/step)),maxi(2,ceili(size.z/step)))
	for n in 3:
		var ax:=(n+1)%3
		var bx:=(n+2)%3
		for side:float in [-1.,1.]:
			var normal:=Vector3.ZERO
			normal[n]=side
			var rows:Array=[]
			for d:float in [0.,mx*.18,mx*.45,mx*.75,mx*1.15]:
				var row:Array=[]
				for q:Vector3 in _round_loop(half,n,side,counts,d):row.append(_round_point(q,half,bevel,seed_value))
				rows.append(row)
			for j in rows.size()-1:
				for i in rows[j].size():
					var k:int=(i+1)%int(rows[j].size())
					_round_emit(tool,pose,rows[j][i],rows[j+1][i],rows[j+1][k],normal,ax,bx)
					_round_emit(tool,pose,rows[j][i],rows[j+1][k],rows[j][k],normal,ax,bx)
			var center:=_round_point(normal*half,half,bevel,seed_value)
			for i in rows[-1].size():_round_emit(tool,pose,center,rows[-1][i],rows[-1][(i+1)%rows[-1].size()],normal,ax,bx)

## Recessed grout/backer closes the void without changing the physical wall.
static func _fill_margin(center:Vector3,size:Vector3,across:float,height:float,prev:Transform3D,now:Transform3D)->Vector2:
	var margin:=Vector2(INF,INF)
	var box:=AABB(center-size*.5,size)
	for tf:Transform3D in [prev,now]:
		var inv:=tf.affine_inverse()
		for i in 8:
			var p:=inv*box.get_endpoint(i)
			margin.x=minf(margin.x,across*.5-absf(p.x))
			margin.y=minf(margin.y,height*.5-absf(p.y))
	return margin
static func _fill_box(tool:SurfaceTool,center:Vector3,size:Vector3)->void:
	var pose:=Transform3D(Basis(),center)
	# Inset the grout backer inside the rounded block arrises and keep it dark:
	# a lamp grazing the wall lights the stone, not a bright line down the joint.
	var half:=size*.5
	half.x=maxf(.002,half.x-.010)
	half.y=maxf(.002,half.y-.010)
	for n in 3:
		var ax:=(n+1)%3
		var bx:=(n+2)%3
		for side:float in [-1.,1.]:
			var normal:=Vector3.ZERO
			normal[n]=side
			var corners:Array=[]
			for uv:Vector2 in [Vector2(-1.,-1.),Vector2(1.,-1.),Vector2(1.,1.),Vector2(-1.,1.)]:
				var p:=normal*half
				p[ax]=half[ax]*uv.x
				p[bx]=half[bx]*uv.y
				corners.append([p,normal])
			var tint:=Color(.40,.38,.35,1.)
			_round_emit(tool,pose,corners[0],corners[1],corners[2],normal,ax,bx,tint)
			_round_emit(tool,pose,corners[0],corners[2],corners[3],normal,ax,bx,tint)
static func joint_fill(tool:SurfaceTool,center:Vector3,across:float,height:float,prev:Transform3D,now:Transform3D)->Dictionary:
	var size:=Vector3(across,height,.07)
	var margin:=_fill_margin(center,size,across,height,prev,now)
	size.x-=2.*maxf(.012,.012-margin.x)
	size.y-=2.*maxf(.012,.012-margin.y)
	for i in 8:
		margin=_fill_margin(center,size,across,height,prev,now)
		if margin.x>=.008 and margin.y>=.008:break
		size.x-=2.*maxf(0.,.011-margin.x)
		size.y-=2.*maxf(0.,.011-margin.y)
	if size.x<=.015 or size.y<=.015 or margin.x<.008 or margin.y<.008:
		return {'ok':false,'center':center,'size':size,'margin':margin}
	_fill_box(tool,center,size)
	return {'ok':true,'center':center,'size':size,'margin':margin}

## Weathering follows the structure, not a camera: cast joints at the block
## pitch, drainage outlets on the structural bay grid, the tide height, and a
## world-position hash so the growth is even along the whole wall.
const JOINT_START:=-58.0
const JOINT_STEP:=7.5
const DRAIN_Y:=.30

static func _frac(x:float)->float:
	return x-floor(x)
static func _site_hash(p:Vector3,salt:=0.0)->float:
	return Mesher.salt(p.x*37.13+p.y*91.70+p.z*57.31+salt)

static func _joint_weight(at:Vector3,edge:float)->float:
	var u:=(at.z-JOINT_START)/JOINT_STEP
	var jitter:=(_site_hash(Vector3(floorf(u),3.7,9.1))-.5)*.018
	var dj:=absf(_frac(u+jitter+.5)-.5)*JOINT_STEP
	var joint:=1.-smoothstep(.015,.14,dj)
	var arris:=1.-smoothstep(.012,.085,edge)
	return maxf(joint,arris)

static func _drain_weight(at:Vector3)->float:
	var bay:=(at.z-JOINT_START-.5*JOINT_STEP)/JOINT_STEP
	var i:=floorf(bay)
	var dz:=absf(_frac(bay+.5)-.5)*JOINT_STEP
	var outlet:=1.-smoothstep(.12,1.15,dz)
	var strength:=.48+.52*_site_hash(Vector3(i,2.3,7.9))
	var low:=1.-smoothstep(.10,.56,absf(at.y-DRAIN_Y))
	return outlet*strength*(.35+.65*low)

static func _tide_weight(at:Vector3)->float:
	return 1.-.58*smoothstep(.02,.58,at.y)

static func _wear_weight(at:Vector3,edge:float)->float:
	return .38*_joint_weight(at,edge)+.34*_drain_weight(at)+.24*_tide_weight(at)
static func _tri(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,tint:Color)->void:
	var n:Vector3=(b-a).cross(c-a).normalized()
	for p:Vector3 in [a,c,b]:Mesher._vert(tool,p,n,Vector2(p.x+p.z,p.y)*3.,tint)
static func _growth(tool:SurfaceTool,at:Vector3,n:Vector3,r:float,h:float,salt:int,algae:bool)->void:
	var u:=n.cross(Vector3.UP if absf(n.y)<.90 else Vector3.RIGHT).normalized();var v:=n.cross(u)
	var sides:=6 if algae else 8
	var rings:Array=[]
	for ring in 4:
		var rr:float=[1.,.82,.47,.24][ring] if not algae else [1.,.87,.54,.18][ring]
		var yy:float=[-.004,h*.47,h,h*.56][ring] if not algae else [-.004,h*.72,h,h*.95][ring]
		var ringv:=PackedVector3Array()
		for j in sides:
			var a:=TAU*j/sides;var w:=1.+.12*sin(j*2.7+salt*1.9)
			ringv.append(at+(u*cos(a)+v*sin(a))*r*rr*w+n*yy)
		rings.append(ringv)
	var tint:=Color(.75+.20*sin(salt),.79+.15*sin(salt*1.7),.72+.13*sin(salt*1.3)) if not algae else Color(.56+.21*sin(salt),.66+.20*sin(salt*1.3),.40+.18*sin(salt*2.))
	for k in 3:
		for j in sides:
			var jp:=(j+1)%sides
			_tri(tool,rings[k][j],rings[k][jp],rings[k+1][jp],tint)
			_tri(tool,rings[k][j],rings[k+1][jp],rings[k+1][j],tint)
	for j in sides:
		var jp:=(j+1)%sides
		_tri(tool,at-n*.004,rings[0][jp],rings[0][j],tint)
		_tri(tool,at+n*h*(.52 if not algae else .92),rings[3][j],rings[3][jp],tint)
static func _clip_y(poly:Array[Vector3],level:float,above:bool)->Array[Vector3]:
	var out:Array[Vector3]=[]
	if poly.is_empty():return out
	var a:=poly[-1];var keep_a:=a.y>=level if above else a.y<=level
	for b:Vector3 in poly:
		var keep_b:=b.y>=level if above else b.y<=level
		if keep_a!=keep_b:out.append(a.lerp(b,(level-a.y)/(b.y-a.y)))
		if keep_b:out.append(b)
		a=b;keep_a=keep_b
	return out
static func _crust_source(src:Mesh,poses:Array,barn:SurfaceTool,alg:SurfaceTool,state:Dictionary,seed_value:int)->void:
	var barn_c:Array=[]
	var alg_c:Array=[]
	for pidx in poses.size():
		var tf:Transform3D=poses[pidx]
		var bounds:AABB=tf*src.get_aabb()
		if bounds.end.y<-.16 or bounds.position.y>.65:continue
		for surf in src.get_surface_count():
			var ar:Array=src.surface_get_arrays(surf);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
			var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			var ct:=ix.size() if not ix.is_empty() else v.size()
			for i in range(0,ct,3):
				var a:=tf*v[ix[i] if not ix.is_empty() else i];var b:=tf*v[ix[i+1] if not ix.is_empty() else i+1];var c:=tf*v[ix[i+2] if not ix.is_empty() else i+2]
				var lo:=minf(a.y,minf(b.y,c.y));var hi:=maxf(a.y,maxf(b.y,c.y))
				if hi<-.16 or lo>.65:continue
				var cross:Vector3=(c-a).cross(b-a);var area:float=cross.length()*.5
				if area<.0001:continue
				var n:=cross.normalized()
				if n.y<-.46 or n.x>-.1:continue # ocean-facing cast walls only
				# Sample the exact clipped wet part, not the 9.7m high
				# original wall. Area-weighted pieces retain true contact.
				var poly:Array[Vector3]=[a,b,c]
				poly=_clip_y(_clip_y(poly,-.12,true),.58,false)
				if poly.size()<3:continue
				var cumulative:Array[float]=[];var wet_area:=0.
				for t in range(1,poly.size()-1):
					wet_area+=(poly[t]-poly[0]).cross(poly[t+1]-poly[0]).length()*.5
					cumulative.append(wet_area)
				if wet_area<=.0001:continue
				var tries:=clampi(ceili(wet_area*125.),1,700)
				for j in tries:
					var s:=seed_value*997+pidx*1559+i*17+j*101+surf*13
					if tries==1 and Mesher.salt(s+2.)>minf(wet_area*125.,.75):continue
					var choose:=Mesher.salt(s+2.)*wet_area
					var k:=0
					while k<cumulative.size()-1 and cumulative[k]<choose:k+=1
					var u:=sqrt(Mesher.salt(s+3.));var q:=Mesher.salt(s+4.)
					var at:=poly[0]*(1.-u)+poly[k+1]*(u*(1.-q))+poly[k+2]*(u*q)
					if at.y<-.12 or at.y>.58:continue
					var edge:=INF
					for pair:Array in [[a,b],[b,c],[c,a]]:edge=minf(edge,at.distance_to(Geometry3D.get_closest_point_to_segment(at,pair[0],pair[1])))
					var seam:=_joint_weight(at,edge)
					var drain:=_drain_weight(at)
					var tide:=_tide_weight(at)
					var site:=_site_hash(at,seed_value*.31)
					var weight:=.38*seam+.34*drain+.24*tide
					# Uniform hash rejection, biased toward seams, outlets and
					# the wet band; the same rule applies along the whole wall.
					if _site_hash(at,31.7+seed_value*.17)>0.34+0.46*weight+.24*site:continue
					var is_alg:=at.y<.32 and _site_hash(at,71.3+seed_value*.23)<.30+.34*drain+.22*tide
					var r:=minf(edge*.72,lerpf(.014,.036,Mesher.salt(s+5.))*(1.15 if is_alg else 1.))
					if r<.009:continue
					# Structural priority plus spatial hash: selection is spread
					# across the full wall instead of filling one stretch first.
					var priority:float=_site_hash(at,113.1+seed_value*.41)-.18*weight
					var row:Array=[priority,at,n,r,a,b,c,is_alg]
					if is_alg:alg_c.append(row)
					else:barn_c.append(row)
	var all:Array=barn_c+alg_c
	all.sort_custom(func(x,y):return x[0]<y[0])
	var occupied:={}
	var nb:=0;var na:=0
	for row:Array in all:
		if nb>=MAX_BARN and na>=MAX_ALGAE:break
		var is_alg:bool=row[7]
		if is_alg:
			if na>=MAX_ALGAE:continue
		elif nb>=MAX_BARN:continue
		var at:Vector3=row[1];var n:Vector3=row[2];var r:float=row[3]
		var cell:=Vector3i(floori(at.x/.045),floori(at.y/.045),floori(at.z/.045))
		var blocked:=false
		for dx in range(-1,2):
			for dy in range(-1,2):
				for dz in range(-1,2):
					for prior:Array in occupied.get(cell+Vector3i(dx,dy,dz),[]):
						if at.distance_to(prior[0])<(r+float(prior[1]))*.66:blocked=true;break
		if blocked:continue
		if not occupied.has(cell):occupied[cell]=[]
		occupied[cell].append([at,r])
		var salt:int=int(floorf(_site_hash(at,9.1)*99991.))
		if is_alg:
			_growth(alg,at,n,r,r*.36,salt,true);na+=1
		else:
			_growth(barn,at,n,r,r*.61,salt,false);nb+=1
		if state.has("samples"):state.samples.append([at,n,r,row[4],row[5],row[6],is_alg])
	state.barn=int(state.get('barn',0))+nb
	state.alg=int(state.get('alg',0))+na
static func _crust_arrays(sources:Array)->Dictionary:
	var barn:=Mesher.surface();var alg:=Mesher.surface()
	var counted:={'barn':0,'alg':0}
	for i in sources.size():
		var src:Array=sources[i];_crust_source(src[0],src[1],barn,alg,counted,613+i*31)
	var out:={'barn':counted.barn,'alg':counted.alg,'barn_arrays':[],'alg_arrays':[]}
	for row:Array in [[barn,'barn'],[alg,'alg']]:
		if out[row[1]]<=0:continue
		var tool:SurfaceTool=row[0]
		tool.index();tool.generate_tangents()
		out[row[1]+'_arrays']=tool.commit_to_arrays()
	return out
static func encrust(world,sources:Array)->Dictionary:
	var m:=Fidelity.scan_material('concrete_wall_007',1.8,Color('e9e7d7'))
	var a:=Fidelity.scan_material('concrete_wall_007',2.1,Color('4b5940'))
	var state:={'barn':0,'alg':0}
	if m==null or a==null:return state
	# Thousands of little shells, the same every time: kept in the baked file.
	var part:Dictionary
	if Bake.available(world):
		var of:=[]
		for src:Array in sources:of.append([(src[0] as Mesh).get_aabb(),src[1]])
		var make:=func()->Dictionary:
			var made:=_crust_arrays(sources)
			made.input=of
			return made
		part=world.keep('harbour_crust',make)
		if part.get('input')!=of:part=_crust_arrays(sources)
	else:part=_crust_arrays(sources)
	state.barn=part.barn;state.alg=part.alg
	for row:Array in [[part.barn_arrays,m,state.barn,'SolbaramBarnacles'],[part.alg_arrays,a,state.alg,'SolbaramAlgaeCrust']]:
		if row[2]<=0:continue
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,row[0])
		var node:=Bake.install(world,mesh,row[1],Transform3D.IDENTITY,52.)
		node.name=row[3];node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		row[1].vertex_color_use_as_albedo=true;row[1].roughness=.88
		state[row[3]+'_tris']=node.mesh.surface_get_array_index_len(0)/3
	state.erase('occupied')
	world.set_meta('solbaram_crust_report',state)
	return state
