extends RefCounted
## Original procedural bycatch. seed even=아무르불가사리, odd=별불가사리.
## size = widest resting tip-to-tip span in metres. Five arms, anatomical +X hook.
const RADIUS:=.5257311121
const ANGLES:=120
const RINGS:=18
const SECTOR:=TAU/5.

class Rig extends Node3D:
	var body:Node3D
	var hook:Marker3D
	var finish:ShaderMaterial
	var span_m:float=0.
	func pose(t:float,vigor:float)->void:
		if not is_finite(t) or not is_finite(vigor) or hook==null:return
		var v:=clampf(vigor,0.,1.)
		body.basis=Basis(Vector3.FORWARD,sin(t*3.2)*.055*v)*Basis(Vector3.UP,sin(t*2.9+.5)*.065*v)*Basis.from_scale(Vector3.ONE*span_m)
		body.position=-(body.basis*hook.position)
		finish.set_shader_parameter('pose_t',t)
		finish.set_shader_parameter('vigor',v)

const SHADER_CODE:="""shader_type spatial;
render_mode cull_back;
uniform float pose_t=0.0;
uniform float vigor=0.0;
uniform bool broad=false;
varying vec3 obj_p;
float flex_offset(vec3 p){
	if(length(p.xz)<.17)return 0.0;
	float theta=atan(p.z,p.x);
	float step_a=6.28318530718/5.0;
	float sector=floor((theta+step_a*0.5)/step_a);
	float local_a=theta-sector*step_a;
	float arm=mod(sector+5.0,5.0);
	// Hooked sector does not deform at all. Smooth at arm boundaries.
	float side=pow(max(cos(local_a*2.5),0.0),2.0);
	float reach=smoothstep(0.17,0.53,length(p.xz));
	float flex=(broad?0.012:0.040)*vigor*side*reach*reach;
	return arm>0.1?flex*(sin(pose_t*3.7+arm*1.4)*0.65-0.30):0.0;
}
void vertex(){
	obj_p=VERTEX;
	float e=.0005;
	float dx=(flex_offset(VERTEX+vec3(e,0,0))-flex_offset(VERTEX-vec3(e,0,0)))/(2.*e);
	float dz=(flex_offset(VERTEX+vec3(0,0,e))-flex_offset(VERTEX-vec3(0,0,e)))/(2.*e);
	VERTEX.y+=flex_offset(VERTEX);
	NORMAL=normalize(vec3(NORMAL.x-dx*NORMAL.y,NORMAL.y,NORMAL.z-dz*NORMAL.y));
}
void fragment(){
	vec3 c=pow(clamp(COLOR.rgb,vec3(0.001),vec3(1.0)),vec3(2.2));
	float grain=sin(obj_p.x*249.0+obj_p.z*171.0)*sin(obj_p.y*211.0-obj_p.z*197.0);
	ALBEDO=c*(0.94+0.06*grain);
	ROUGHNESS=0.56+0.07*grain;
	METALLIC=0.0;
	SPECULAR=0.37;
}
"""
static func _local_angle(a:float)->float:
	return fposmod(a+SECTOR*.5,SECTOR)-SECTOR*.5
static func _radius(a:float,broad:bool)->float:
	var q:=absf(_local_angle(a))
	if broad:
		var pent:=cos(PI/5.)/cos(PI/5.-q)
		return RADIUS*(pent-.035*sin(q/(PI/5.)*PI*.5))
	return RADIUS*(.285+.715*pow(maxf(0.,cos(q*2.5)),3.0))
static func _color(p:Vector3,broad:bool,oral:bool,seed_value:int)->Color:
	var n:=.5+.27*sin(p.x*21.+p.z*17.+seed_value*.037)+.23*cos(p.x*39.-p.z*33.+seed_value*.017)
	var fine:=.5+.5*sin(p.x*105.-p.z*93.+p.y*67.+seed_value*.021)
	if oral:
		var under:=Color('d59344') if broad else Color('d2bc78')
		var groove:=exp(-pow(sin(_local_angle(atan2(p.z,p.x)))*Vector2(p.x,p.z).length()/.019,2.))*smoothstep(.055,.15,Vector2(p.x,p.z).length())
		if Vector2(p.x,p.z).length()<.043:groove=maxf(groove,1.-smoothstep(.012,.043,Vector2(p.x,p.z).length()))
		return under.lerp(Color('73513d'),groove*.52).lightened(fine*.045)
	if broad:
		return Color('394b62').lerp(Color('b27a49'),smoothstep(.53,.76,n)*.88).lightened(fine*.08)
	var tip:=smoothstep(.29,RADIUS,Vector2(p.x,p.z).length())
	return Color('c8b27b').lerp(Color('81506e'),(.23+.49*smoothstep(.37,.73,n)+.18*tip)).darkened(fine*.11)
static func _surface(a:float,f:float,broad:bool,oral:bool,seed_value:int)->Vector3:
	var r:=_radius(a,broad)*f
	var x:=cos(a)*r;var z:=sin(a)*r
	var angle:=_local_angle(a)
	var r01:=r/RADIUS
	var peak:=pow(maxf(0.,cos(angle*2.5)),2.)
	var rise:float=(.015 if broad else .048)*smoothstep(.68,1.,r01)*peak
	var thickness:=sqrt(maxf(0.,1.-f*f))
	var thin:=.44+.56*(1.-smoothstep(.28,.96,r01)) if not broad else .88+.12*(1.-r01)
	var y:=rise+(.088 if broad else .066)*thickness*thin
	if oral:
		var groove:=exp(-pow(sin(angle)*r/(.020 if broad else .023),2.))*smoothstep(.058,.13,r)*thickness*.016
		var mouth:=exp(-pow(r/.026,2.))*.012*thickness
		y=rise-(.036 if broad else .030)*thickness*thin+groove+mouth
	else:
		y+=thickness*(.0022*sin(x*88.+z*71.+seed_value*.07)+.0015*cos(x*145.-z*99.)+.003*peak*sin(r*16.))
	return Vector3(x,y,z)
static func _vertex(st:SurfaceTool,p:Vector3,col:Color)->void:
	st.set_uv(Vector2(p.x,p.z))
	st.set_color(col)
	st.add_vertex(p)
static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color)->void:
	if (c-a).cross(b-a).length_squared()<1e-15:return
	_vertex(st,a,ca);_vertex(st,b,cb);_vertex(st,c,cc)
static func _skintri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,broad:bool,oral:bool,seed_value:int)->void:
	_tri(st,a,b,c,_color(a,broad,oral,seed_value),_color(b,broad,oral,seed_value),_color(c,broad,oral,seed_value))
static func _finish(st:SurfaceTool)->ArrayMesh:
	st.generate_normals()
	st.index()
	return st.commit()
static func _body(broad:bool,seed_value:int)->Dictionary:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dorsal:Array=[];var oral_rows:Array=[];var top_tris:Array=[]
	for layer in 2:
		var oral:=layer==1
		var rows:Array=[]
		for j in RINGS:
			var ring:=PackedVector3Array()
			for i in ANGLES:ring.append(_surface(TAU*i/float(ANGLES),float(j+1)/RINGS,broad,oral,seed_value))
			rows.append(ring)
		var center:=_surface(0.,0.,broad,oral,seed_value)
		for i in ANGLES:
			var k:=(i+1)%ANGLES
			var a:Vector3=rows[0][i];var b:Vector3=rows[0][k]
			if oral:_skintri(st,center,b,a,broad,true,seed_value)
			else:
				_skintri(st,center,a,b,broad,false,seed_value)
				top_tris.append([center,a,b])
		for j in RINGS-1:
			for i in ANGLES:
				var k:=(i+1)%ANGLES
				var a:Vector3=rows[j][i];var b:Vector3=rows[j][k]
				var d:Vector3=rows[j+1][i];var e:Vector3=rows[j+1][k]
				if oral:
					_skintri(st,a,e,d,broad,true,seed_value);_skintri(st,a,b,e,broad,true,seed_value)
				else:
					_skintri(st,a,d,e,broad,false,seed_value)
					_skintri(st,a,e,b,broad,false,seed_value)
					top_tris.append([a,d,e]);top_tris.append([a,e,b])
		if oral:oral_rows=rows
		else:dorsal=rows
	return {'mesh':_finish(st),'dorsal':dorsal,'oral':oral_rows,'top_tris':top_tris,'hook':dorsal[-1][0]}

## Exact barycentric point on triangulated oral/dorsal skin, not analytical
## approximate offsets.
static func _intersect_tri(q:Vector2,a:Vector3,b:Vector3,c:Vector3)->Dictionary:
	var av:=Vector2(a.x,a.z);var u:=Vector2(b.x,b.z)-av;var v:=Vector2(c.x,c.z)-av
	var d:=q-av;var det:=u.cross(v)
	if absf(det)<1e-12:return {}
	var s:=d.cross(v)/det;var t:=u.cross(d)/det
	if s<-.0001 or t<-.0001 or s+t>1.0001:return {}
	return {'p':a+s*(b-a)+t*(c-a),'n':(c-a).cross(b-a).normalized()}
static func _sample(rows:Array,q:Vector2,center:Vector3,oral:bool)->Dictionary:
	var theta:=fposmod(atan2(q.y,q.x),TAU)
	var i:=clampi(floori(theta/TAU*ANGLES),0,ANGLES-1)
	var k:=(i+1)%ANGLES
	var hit:=_intersect_tri(q,center,rows[0][i],rows[0][k])
	if not hit.is_empty():
		if oral:hit.n=-hit.n
		return hit
	for j in RINGS-1:
		var a:Vector3=rows[j][i];var b:Vector3=rows[j][k]
		var d:Vector3=rows[j+1][i];var e:Vector3=rows[j+1][k]
		hit=_intersect_tri(q,a,d,e)
		if hit.is_empty():hit=_intersect_tri(q,a,e,b)
		if not hit.is_empty():
			if oral:hit.n=-hit.n
			return hit
	return {}

## Closed coarse ossicle (6-sided plate body plus irregular dome/spine).
static func _ossicle(st:SurfaceTool,p:Vector3,n:Vector3,r:float,h:float,col:Color,broad:bool,phase:float)->void:
	var u:=n.cross(Vector3.FORWARD).normalized()
	if u.length_squared()<.01:u=n.cross(Vector3.RIGHT).normalized()
	u=u.rotated(n,phase)
	var v:=n.cross(u).normalized()
	var base:=p-n*.0024
	var lower:=PackedVector3Array();var upper:=PackedVector3Array()
	for i in 6:
		var a:=TAU*i/6.;var uneven:=1.+.12*sin(a*3.+phase)+.07*cos(a*2.-phase)
		var v2:=u*cos(a)*r*(1.24 if broad else 1.)+v*sin(a)*r*(.74 if broad else 1.)
		lower.append(base+v2*uneven)
		upper.append(base+n*(h*.55)+v2*(.86 if broad else .30)+u*(r*.12*sin(phase)))
	var lip:=col.darkened(.12);var top:=col.lightened(.09)
	for i in 6:
		var k:=(i+1)%6
		_tri(st,lower[i],upper[k],lower[k],lip,col,lip)
		_tri(st,lower[i],upper[i],upper[k],lip,col,col)
		_tri(st,base,lower[i],lower[k],lip,lip,lip)
		_tri(st,base+n*h+u*r*.13*sin(phase),upper[k],upper[i],top,col,col)

static func _top_details(st:SurfaceTool,data:Dictionary,broad:bool,seed_value:int)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value+908103
	var tris:Array=data.top_tris
	var cdf:=PackedFloat32Array();var total:=0.
	for tri:Array in tris:
		var a:Vector3=tri[0];var b:Vector3=tri[1];var c:Vector3=tri[2]
		total+=(c-a).cross(b-a).length()*.5
		cdf.append(total)
	var sites:Array[Vector3]=[]
	var selected:Array=[]
	var target:=360 if broad else 265
	for attempt in target*14:
		if sites.size()>=target:break
		var index:=clampi(cdf.bsearch(rng.randf()*total),0,tris.size()-1)
		var tri:Array=tris[index]
		var a:Vector3=tri[0];var b:Vector3=tri[1];var c:Vector3=tri[2]
		var s:=rng.randf();var t:=rng.randf()
		if s+t>1.:s=1.-s;t=1.-t
		var p:=a+s*(b-a)+t*(c-a)
		var radial:=Vector2(p.x,p.z).length()
		if radial>RADIUS-.035:continue
		var r:=rng.randf_range(.011,.017) if broad else rng.randf_range(.0055,.0100)
		if sites.any(func(q:Vector3):return q.distance_squared_to(p)<pow(r*(1.43 if broad else 1.9),2.)):continue
		var n:Vector3=(c-a).cross(b-a).normalized()
		if n.y<.16:continue
		var col:=_color(p,broad,false,seed_value)
		if broad:col=col.lightened(rng.randf_range(.035,.17))
		else:col=col.lerp(Color('e4d2a0'),rng.randf_range(.30,.66))
		var high:=rng.randf_range(.0055,.0095) if broad else rng.randf_range(.010,.022)
		_ossicle(st,p,n,r,high,col,broad,rng.randf()*TAU)
		sites.append(p);selected.append([p,n,r])
	var md:=Vector2(cos(PI/5.),sin(PI/5.))*.083
	var hit:=_sample(data.dorsal,md,_surface(0.,0.,broad,false,seed_value),false)
	if not hit.is_empty():
		_ossicle(st,hit.p,hit.n,.026,.009,Color('bda978'),true,.4)
		for j in 7:
			var a:=j*2.399963
			var n:Vector3=hit.n
			var u:=n.cross(Vector3.FORWARD).normalized()
			if u.length_squared()<.01:u=n.cross(Vector3.RIGHT).normalized()
			var v:=n.cross(u).normalized()
			var q:Vector3=hit.p+n*.005+(u*cos(a)+v*sin(a))*.010
			_ossicle(st,q,hit.n,.0035,.0035,Color('a38e65'),true,float(j))
	return {'count':sites.size(),'samples':selected}

static func _foot(st:SurfaceTool,p:Vector3,n:Vector3,reach:float,r:float,col:Color,heading:Vector3)->void:
	var u:Vector3=heading-n*heading.dot(n)
	if u.length_squared()<.00001:u=n.cross(Vector3.RIGHT)
	u=u.normalized();var v:=n.cross(u).normalized()
	var base:=p-n*.0025
	var mid:=base+n*(reach*.58)+u*reach*.06
	var tip:=base+n*reach+u*reach*.16
	var rings:Array=[]
	for j in 3:
		var c:Vector3=[base,mid,tip][j]
		var radius:float=r*[.73,.60,1.15][j]
		var row:=PackedVector3Array()
		for i in 6:
			var a:=TAU*i/6.
			row.append(c+radius*(u*cos(a)+v*sin(a)))
		rings.append(row)
	for j in 2:
		for i in 6:
			var k:=(i+1)%6
			_tri(st,rings[j][i],rings[j+1][k],rings[j][k],col,col,col.darkened(.06))
			_tri(st,rings[j][i],rings[j+1][i],rings[j+1][k],col,col,col)
	for i in 6:
		var k:=(i+1)%6
		_tri(st,base,rings[0][i],rings[0][k],col,col,col)
		_tri(st,tip-n*.0018,rings[-1][k],rings[-1][i],col.darkened(.19),col.lightened(.12),col.lightened(.12))

static func _oral_details(st:SurfaceTool,data:Dictionary,broad:bool,seed_value:int)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value+564019
	var center:=_surface(0.,0.,broad,true,seed_value)
	var samples:Array=[]
	var offsets:Array=[-.014,.014] if broad else [-.020,-.007,.007,.020]
	for arm in 5:
		var a:=TAU*arm/5.
		var dir:=Vector2(cos(a),sin(a));var side:=dir.orthogonal()
		for off:float in offsets:
			for j in 10:
				var f:=float(j)/9.
				var r:=lerpf(.074,RADIUS*.86,f)
				var q:=dir*r+side*off*lerpf(1.,.60,f)
				var hit:=_sample(data.oral,q,center,true)
				if hit.is_empty():continue
				var nn:Vector3=hit.n
				if nn.y>-.12:continue
				var len:=rng.randf_range(.012,.024)*lerpf(1.,.65,f)
				var col:=Color('e0b66e') if broad else Color('d6c597')
				col=col.darkened(rng.randf_range(0.,.13))
				_foot(st,hit.p,nn,len,.0052 if broad else .0045,col,Vector3(dir.x,0,dir.y))
				samples.append([hit.p,nn])
		for s:float in [-1.,1.]:
			for j in 5:
				var f:=float(j)/4.
				var q:=dir*lerpf(.12,RADIUS*.73,f)+side*s*lerpf(.039,.024,f)
				var hit:=_sample(data.oral,q,center,true)
				if not hit.is_empty():_ossicle(st,hit.p,hit.n,.010,.005,Color('cea46a'),true,float(j+arm))
	return {'count':samples.size(),'samples':samples,'rows_per_arm':offsets.size()}

static func _mesh(parent:Node3D,geo:Mesh,material_:Material,name_:String)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.name=name_;n.mesh=geo;n.material_override=material_
	parent.add_child(n)
	n.custom_aabb=geo.get_aabb().grow(.075)
	return n
static func _tri_count(geo:Mesh)->int:
	var count:=0
	for i in geo.get_surface_count():
		var n:int=geo.surface_get_array_index_len(i)
		count+=int((n if n>0 else geo.surface_get_array_len(i))/3)
	return count
static func build(seed:int,size:float)->Node3D:
	if not is_finite(size) or size<=0.:
		push_error('Starfish.build requires positive finite resting arm span in metres')
		return null
	var broad:=posmod(seed,2)==1
	var rig:=Rig.new();rig.name='CushionStar' if broad else 'NorthernPacificStar'
	var body:=Node3D.new();body.name='StarfishVisual';rig.add_child(body)
	rig.body=body;rig.span_m=size
	var shader:=Shader.new();shader.code=SHADER_CODE
	var material_:=ShaderMaterial.new();material_.shader=shader
	material_.set_shader_parameter('broad',broad)
	rig.finish=material_
	var data:=_body(broad,seed)
	var shape:MeshInstance3D=_mesh(body,data.mesh,material_,'ContinuousBody')
	var detail:=SurfaceTool.new();detail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top:=_top_details(detail,data,broad,seed)
	var oral:=_oral_details(detail,data,broad,seed)
	var surface:MeshInstance3D=_mesh(body,_finish(detail),material_,'OssiclesSpinesTubeFeet')
	var hook:=Marker3D.new();hook.name='Hook';hook.position=data.hook
	body.add_child(hook);rig.hook=hook
	rig.set_meta('variant',1 if broad else 0)
	rig.set_meta('variant_name','별불가사리' if broad else '아무르불가사리')
	rig.set_meta('seed',seed);rig.set_meta('size_m',size)
	rig.set_meta('rest_span_m',size)
	rig.set_meta('arm_count',5)
	rig.set_meta('dorsal_ossicle_count',top.count)
	rig.set_meta('tube_foot_count',oral.count)
	rig.set_meta('tube_foot_rows_per_arm',oral.rows_per_arm)
	rig.set_meta('model_triangles',_tri_count(shape.mesh)+_tri_count(surface.mesh))
	rig.set_meta('dorsal_support_samples',top.samples)
	rig.set_meta('oral_support_samples',oral.samples)
	rig.set_meta('hook_shader_displacement_zero',true)
	rig.pose(0.,0.)
	return rig
