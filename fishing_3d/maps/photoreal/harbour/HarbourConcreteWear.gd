extends RefCounted
## Map-local concrete geometry; casting blocks retain the original
## rectangular physical envelopes. Actual convex edge/corner chips are
## clipped inward, never added to the player's floor or cast barriers.
const Timber=preload('res://maps/photoreal/Timber.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
const Fidelity=preload('res://maps/Fidelity.gd')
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
	var half:=size*.5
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
			var tint:=Color(.88,.85,.82,1.)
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

static func _near_sea_roi(p:Vector3)->bool:
	var rel:Vector3=Basis.from_euler(Vector3(deg_to_rad(-16.),deg_to_rad(62.),0.)).inverse()*(p-Vector3(-.6,3.62,-16))
	if rel.z>=-.12 or -rel.z>38.:return false
	var f:=tan(deg_to_rad(70.)*.5);var px:=Vector2(960.+540.*rel.x/(-rel.z*f),540.-540.*rel.y/(-rel.z*f))
	return Rect2(-60,360,1920,780).has_point(px)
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
	for pidx in poses.size():
		if state.barn>=MAX_BARN and state.alg>=MAX_ALGAE:return
		var tf:Transform3D=poses[pidx]
		var bounds:AABB=tf*src.get_aabb()
		if bounds.end.y<-.16 or bounds.position.y>.65:continue
		for surf in src.get_surface_count():
			var ar:Array=src.surface_get_arrays(surf);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
			var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			var ct:=ix.size() if not ix.is_empty() else v.size()
			for i in range(0,ct,3):
				if state.barn>=MAX_BARN and state.alg>=MAX_ALGAE:return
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
					if at.y<-.12 or at.y>.58 or not _near_sea_roi(at):continue
					var colony:=sin(at.z*.83+at.x*.61)*.52+sin(at.z*3.2-at.x*2.1)*.30+sin(at.y*8.1+at.z*.77)*.18
					if colony<-.20:continue
					var edge:=INF
					for pair:Array in [[a,b],[b,c],[c,a]]:edge=minf(edge,at.distance_to(Geometry3D.get_closest_point_to_segment(at,pair[0],pair[1])))
					var algae:=at.y<.24 and Mesher.salt(s+8.)<.40
					var r:=minf(edge*.72,lerpf(.014,.036,Mesher.salt(s+5.))*(1.15 if algae else 1.))
					if r<.009:continue
					if not state.has('occupied'):state.occupied={}
					var cell:=Vector3i(floori(at.x/.045),floori(at.y/.045),floori(at.z/.045))
					var occupied:=false
					for dx in range(-1,2):
						for dy in range(-1,2):
							for dz in range(-1,2):
								for prior:Array in state.occupied.get(cell+Vector3i(dx,dy,dz),[]):
									if at.distance_to(prior[0])<(r+float(prior[1]))*.66:occupied=true;break
					if occupied:continue
					if not state.occupied.has(cell):state.occupied[cell]=[]
					state.occupied[cell].append([at,r])
					if algae and state.alg<MAX_ALGAE:
						_growth(alg,at,n,r,r*.36,s,true);state.alg+=1
						if state.has("samples"):state.samples.append([at,n,r,a,b,c,true])
					elif not algae and state.barn<MAX_BARN:
						_growth(barn,at,n,r,r*.61,s,false);state.barn+=1
						if state.has("samples"):state.samples.append([at,n,r,a,b,c,false])
static func encrust(world,sources:Array)->Dictionary:
	var m:=Fidelity.scan_material('concrete_wall_007',1.8,Color('e9e7d7'))
	var a:=Fidelity.scan_material('concrete_wall_007',2.1,Color('4b5940'))
	var state:={'barn':0,'alg':0}
	if m==null or a==null:return state
	var barn:=Mesher.surface();var alg:=Mesher.surface()
	for i in sources.size():
		var src:Array=sources[i];_crust_source(src[0],src[1],barn,alg,state,613+i*31)
	for row:Array in [[barn,m,state.barn,'SolbaramBarnacles'],[alg,a,state.alg,'SolbaramAlgaeCrust']]:
		if row[2]<=0:continue
		var node:=Timber.put(world,row[0],row[1],Transform3D.IDENTITY,52.)
		node.name=row[3];node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		row[1].vertex_color_use_as_albedo=true;row[1].roughness=.88
		state[row[3]+'_tris']=node.mesh.surface_get_array_index_len(0)/3
	state.erase('occupied')
	world.set_meta('solbaram_crust_report',state)
	return state
