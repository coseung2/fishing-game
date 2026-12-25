extends RefCounted
const Granite=preload('res://maps/photoreal/mist/MistGraniteLandform.gd')
const CACHE_PART:='mist_ledge_roots_v3'
# Bank distance and z. Beyond existing granite polygon domains.
const AREAS:=[[-1.0,-24.0,1.0,6],[-1.0,-39.0,-27.0,3],[1.0,-39.0,-27.0,3]]
static func _area(world,p:Vector3)->int:
	var d:float=world.shore(p.x,p.z)
	if d<16.3 or d>23.5:return -1
	var side:float=signf(p.x-world.cx(p.z))
	for i in AREAS.size():
		var a:Array=AREAS[i]
		if side==a[0] and p.z>=a[1] and p.z<=a[2]:return i
	return -1
static func _ledges(world)->Array:
	var out:Array=[]
	for i in AREAS.size():
		var a:Array=AREAS[i]
		var n:int=a[3]
		var step:float=(a[2]-a[1])/n
		for j in n:
			var cz:float=a[1]+(j+.5)*step
			var cd:float=19.1+sin(j*1.91+i*2.2)*.75
			var rx:float=2.3+.5*sin(j*2.2+i)
			var rz:float=step*.40
			var poly:Array[Vector2]=[]
			for k in 7:
				var ang:float=TAU*k/7.
				var rr:float=.84+.13*sin(k*4.3+j*1.7+i)
				poly.append(Vector2(cd+cos(ang)*rx*rr,cz+sin(ang)*rz*rr))
			var mass:Dictionary=Granite._mass(world,poly,Vector2(cd,cz),float(a[0]),true,617+i*107+j*19)
			if not mass.is_empty():
				var safe:=_seat(world,mass.mesh)
				if not safe.is_empty():out.append(safe)
	return out
static func _root_path(world,start:Vector3,dir:Vector2,long:float,r:float,salt:int)->PackedVector3Array:
	var pts:=PackedVector3Array()
	for i in 11:
		var t:float=i/10.
		var q:=Vector2(start.x,start.z)+dir*long*t+dir.orthogonal()*(.13*sin(t*PI*1.8+salt)-.13*sin(salt))*sin(PI*t)
		var p:=Vector3(q.x,world.drawn_height(q.x,q.y),q.y)
		if _area(world,p)<0 or world.trail(p.x,p.z,0.)<2.5 or world.on_boulder(p.x,p.z) or p.y<.4:return PackedVector3Array()
		var rad:float=lerpf(r,.018,t)
		p.y+=rad*(.10-.68*pow(absf(t*2.-1.),5.))
		if i==0:p.y=start.y
		if i==10:p.y-=.07
		if Granite._cap(world,p)-p.y<rad*1.4 and i>0 and i<10:return PackedVector3Array()
		pts.append(p)
	return pts
# Correct the whole closed solid, preserving connectivity/normals, against
# both the original ground-grid and cell-centre raster used by the trial.
static func _limit(world,p:Vector3)->float:
	var h:float=world.drawn_height(p.x,p.z)
	var cap:float=Granite._cap(world,p)
	# Near any potentially walkable triangle, stay below 3cm relief.
	for off:Vector2 in [Vector2.ZERO,Vector2(.12,0),Vector2(-.12,0),Vector2(0,.12),Vector2(0,-.12)]:
		if Granite._slope(world,p.x+off.x,p.z+off.y)<1.18:
			return minf(cap,h+.025)
	return cap
static func _seat(world,m:Mesh)->Array:
	var ar:Array=m.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
	var excess:=0.
	for j in range(0,ix.size(),3):
		var a:=v[ix[j]];var b:=v[ix[j+1]];var c:=v[ix[j+2]]
		for q:Vector3 in [a,b,c,(a+b)*.5,(a+c)*.5,(b+c)*.5,(a+b+c)/3.]:
			excess=maxf(excess,q.y-_limit(world,q))
		var ab:=Vector2(b.x-a.x,b.z-a.z);var ac:=Vector2(c.x-a.x,c.z-a.z)
		var det:=ab.cross(ac)
		if absf(det)<1e-9:continue
		for shift:float in [0.,.0625]:
			for x in range(ceili((minf(a.x,minf(b.x,c.x))-shift)/.125),floori((maxf(a.x,maxf(b.x,c.x))-shift)/.125)+1):
				for z in range(ceili((minf(a.z,minf(b.z,c.z))-shift)/.125),floori((maxf(a.z,maxf(b.z,c.z))-shift)/.125)+1):
					var q:=Vector2(x*.125+shift-a.x,z*.125+shift-a.z)
					var u:=q.cross(ac)/det;var t:=ab.cross(q)/det
					if u<0. or t<0. or u+t>1.:continue
					var p:=a+(b-a)*u+(c-a)*t
					excess=maxf(excess,p.y-_limit(world,p))
	var lift:=excess+.009
	var buried:=0;var exposed:=0
	for k in v.size():
		v[k].y-=lift
		var h:float=world.drawn_height(v[k].x,v[k].z)
		if v[k].y<h-.015:buried+=1
		if v[k].y>h+.02:exposed+=1
	if buried==0 or exposed==0:return []
	ar[Mesh.ARRAY_VERTEX]=v
	return ar
# Closed tapered root tube: exact reused ring positions (no cosine seam),
# Godot clockwise surface winding. Opaque bark receives world-scale UV.
static func _root_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ua:Vector2,ub:Vector2,uc:Vector2)->void:
	var n:Vector3=(c-a).cross(b-a).normalized()
	for i in 3:
		st.set_normal(n)
		st.set_uv([ua,ub,uc][i])
		st.add_vertex([a,b,c][i])
static func _root_mesh(path:PackedVector3Array,r0:float,r1:float,salt:int,sides:int)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings:Array=[]
	var run:=0.
	var runs:=[]
	for i in path.size():
		if i>0:run+=path[i].distance_to(path[i-1])
		runs.append(run)
		var way:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u:=way.cross(Vector3.UP if absf(way.y)<.94 else Vector3.RIGHT).normalized()
		var v:=way.cross(u).normalized()
		var ring:PackedVector3Array=[]
		var t:=float(i)/(path.size()-1)
		for j in sides:
			var a:=TAU*j/sides
			var r:=lerpf(r0,r1,t)*(1.+.10*sin(a*3.+salt*.19+t*5.2)+.04*sin(a*5.-t*7.))
			ring.append(path[i]+(u*cos(a)+v*sin(a))*r)
		rings.append(ring)
	for i in path.size()-1:
		for j in sides:
			var k:=(j+1)%sides
			var a:Vector3=rings[i][j];var b:Vector3=rings[i][k]
			var c:Vector3=rings[i+1][j];var d:Vector3=rings[i+1][k]
			var u0:=TAU*r0*j/sides;var u1:=TAU*r0*(j+1)/sides
			var ua:=Vector2(u0,runs[i]);var ub:=Vector2(u1,runs[i]);var uc:=Vector2(u0,runs[i+1]);var ud:=Vector2(u1,runs[i+1])
			_root_face(st,a,c,b,ua,uc,ub)
			_root_face(st,b,c,d,ub,uc,ud)
	for end in [0,path.size()-1]:
		for j in sides:
			var k:=(j+1)%sides
			var a:Vector3=rings[end][j];var b:Vector3=rings[end][k]
			var ua:=Vector2(float(j)/sides,1.);var ub:=Vector2(float(j+1)/sides,1.)
			if end==0:_root_face(st,path[end],a,b,Vector2(.5,0),ua,ub)
			else:_root_face(st,path[end],b,a,Vector2(.5,0),ub,ua)
	st.index()
	st.generate_tangents()
	return st.commit()
static func _roots(world)->Array:
	var out:Array=[]
	var count:=[0,0,0]
	for child in world.get_children():
		if not child is StaticBody3D or child.get_child_count()!=1:continue
		var c=child.get_child(0)
		if not c is CollisionShape3D or not c.shape is BoxShape3D:continue
		if not c.shape.size.is_equal_approx(Vector3(.34,5,.34)):continue
		var at:Vector3=child.position-Vector3.UP*2.
		var region:=_area(world,at)
		if region<0 or count[region]>=10:continue
		var h:float=world.drawn_height(at.x,at.z)
		if absf(at.y-h)>.9 or Granite._slope(world,at.x,at.z)<1.35:continue
		at.y=h+.035
		var salt:=absi(roundi(at.x*73.+at.z*137.))
		var downhill:=Vector2(world.drawn_height(at.x-.20,at.z)-world.drawn_height(at.x+.20,at.z),world.drawn_height(at.x,at.z-.20)-world.drawn_height(at.x,at.z+.20)).normalized()
		if downhill.length_squared()<.1:continue
		var good:=0
		for i in 3:
			var dir:=downhill.rotated([-.48,.16,.62][i])
			var r:float=.09+.045*(.5+.5*sin(salt+i*7.2))
			var pts:=_root_path(world,at,dir,1.4+.9*(.5+.5*sin(salt+i*9.3)),r,salt+i)
			if pts.size()<2:continue
			var mesh:Mesh=_root_mesh(pts,r,.018,salt+i,10)
			var safe:=_seat(world,mesh)
			if safe.is_empty():continue
			out.append(safe);good+=1
			if i==0:
				var fork:=_root_path(world,pts[4],dir.rotated(.55),.95,r*.49,salt+97)
				if fork.size()>1:
					var fm:Mesh=_root_mesh(fork,r*.49,.012,salt+97,8)
					var fs:=_seat(world,fm)
					if not fs.is_empty():out.append(fs)
		if good>0:count[region]+=1
	return out
static func _payload(world)->Dictionary:
	return {'ledges':_ledges(world),'roots':_roots(world)}
static func build(world)->Node3D:
	var old:Node3D=world.get_node_or_null('MistGraniteLandform')
	if old==null or old.get_child_count()==0:return null
	var rock:Material=old.get_child(0).material_override
	var bark:=StandardMaterial3D.new()
	bark.albedo_texture=load('res://assets/photoreal/trees/bark_broad_b_color.webp')
	bark.normal_texture=load('res://assets/photoreal/trees/bark_broad_b_normal.webp')
	if bark.albedo_texture==null or bark.normal_texture==null:return null
	bark.normal_enabled=true
	bark.albedo_color=Color('b9b2a1')
	bark.roughness=.96
	bark.metallic_specular=.11
	bark.uv1_scale=Vector3(1.7,1.7,1.7)
	var rows:Dictionary=world.keep(CACHE_PART,_payload.bind(world))
	var holder:=Node3D.new();holder.name='MistLedgeRoots';world.add_child(holder)
	var tris:=0
	# The ledges are kept but not set up: on the far slope they read as thin
	# plates stuck to it (blind review, 24 December 2026).
	for key:String in ['roots']:
		for arr:Array in rows[key]:
			var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
			var inst:=MeshInstance3D.new();inst.mesh=mesh;inst.material_override=rock if key=='ledges' else bark
			inst.name='%s_%02d'%[key,holder.get_child_count()]
			inst.gi_mode=GeometryInstance3D.GI_MODE_STATIC
			inst.visibility_range_end=85. if key=='ledges' else 65.
			if key=='roots':inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(inst);tris+=mesh.surface_get_array_index_len(0)/3
	holder.set_meta('mist_ledge_roots_report',{'ledge_count':rows.ledges.size(),'root_count':rows.roots.size(),'triangles':tris})
	return holder
