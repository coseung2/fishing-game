extends RefCounted
## Casimbu low white-banded swallow only. Closed actual volumes and feather
## silhouettes, no crossed planes. Existing flock path, phase and RNG remain.
const CODE="""
shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
varying vec3 feather;
void vertex(){
 feather=COLOR.rgb;
 float fold=clamp(INSTANCE_CUSTOM.b,0.,1.);
 if(COLOR.a>.5){
   vec3 orig=VERTEX;
   float side=sign(VERTEX.x);
   float work=INSTANCE_CUSTOM.r*(1.-fold);
   float swing=sin(TIME*9.+float(INSTANCE_ID)*1.7)*.72*work+.08*(1.-work);
   float angle=side*swing*smoothstep(.025,.11,abs(VERTEX.x));
   mat2 R=mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)));
   vec2 hinge=vec2(side*.035,0.);
   VERTEX.xy=hinge+R*(VERTEX.xy-hinge);
   NORMAL.xy=R*NORMAL.xy;
   float x=abs(orig.x);
   float w=smoothstep(.034,.11,x)*fold;
   float z=-.035+min(x-.034,.15)*.85-clamp(x-.184,0.,.095)*.72+max(x-.279,0.)*.87;
   vec3 shut=vec3(side*(.044+.019*sin(x/.43*PI)+orig.z*.12),.015+orig.y*.65+orig.z*.16,z);
   VERTEX=mix(VERTEX,shut,w);
   NORMAL=normalize(mix(NORMAL,vec3(side*.7,.7,0.),w*.9));
 } else {
   float h=1.-smoothstep(-.118,-.060,VERTEX.z);
   float a=(INSTANCE_CUSTOM.g-.5)*4.*h*fold;
   mat2 R=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
   vec2 pivot=vec2(0.,-.076);
   VERTEX.xz=pivot+R*(VERTEX.xz-pivot);
   NORMAL.xz=R*NORMAL.xz;
 }
}
void fragment(){ALBEDO=pow(max(feather,vec3(.003)),vec3(2.2));ROUGHNESS=.60;SPECULAR=.32;METALLIC=0.;}
"""
static func _tri(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,expect:Vector3,tint:Callable,g:int)->void:
	if (c-a).cross(b-a).dot(expect)<0.:
		var q:=b
		b=c
		c=q
	t.set_smooth_group(g)
	for p:Vector3 in [a,b,c]:
		t.set_color(tint.call(p))
		t.add_vertex(p)
static func _loft(t:SurfaceTool,centers:Array[Vector3],widths:Array,thick:Array,u:Vector3,v:Vector3,along:Vector3,tint:Callable,g:int,sides:int=10)->void:
	var rows:Array=[]
	for j in centers.size():
		var ring:=PackedVector3Array()
		for i in sides:
			var a:=TAU*i/sides
			ring.append(centers[j]+u*(float(widths[j])*cos(a))+v*(float(thick[j])*sin(a)))
		rows.append(ring)
	for j in rows.size()-1:
		for i in sides:
			var k:=(i+1)%sides
			var a:Vector3=rows[j][i]
			var b:Vector3=rows[j+1][i]
			var c:Vector3=rows[j+1][k]
			var d:Vector3=rows[j][k]
			var n:=(a+b+c+d)*.25-(centers[j]+centers[j+1])*.5
			_tri(t,a,b,c,n,tint,g)
			_tri(t,a,c,d,n,tint,g)
	for j:int in [0,rows.size()-1]:
		for i in sides:_tri(t,centers[j],rows[j][i],rows[j][(i+1)%sides],along*(-1. if j==0 else 1.),tint,g+1)
static func _plain(col:Color,wing:bool)->Callable:
	return func(_p:Vector3)->Color:return Color(col.r,col.g,col.b,1. if wing else 0.)
static func _body_color(p:Vector3)->Color:
	var base:=Color('1b2530').lerp(Color('344655'),smoothstep(-.02,.06,p.y)*.60)
	var band:=smoothstep(-.085,-.060,p.z)*(1.-smoothstep(.013,.036,p.z))*(1.-smoothstep(-.024,-.007,p.y))
	var c:=base.lerp(Color('e3e1d8'),band)
	c.a=0.
	return c
static func _wing_color(p:Vector3)->Color:
	var c:=Color('1e2b38').lerp(Color('111c29'),smoothstep(.14,.43,absf(p.x)))
	var edge:=smoothstep(.105,.16,p.z)*(1.-smoothstep(.25,.34,absf(p.x)))
	c=c.lerp(Color('caced1'),edge*.20)
	c.a=1.
	return c
static func _feather(t:SurfaceTool,at:Vector3,tip:Vector3,width:float,thickness:float,tint:Callable,g:int)->void:
	var d:=(tip-at).normalized()
	var u:=d.cross(Vector3.UP).normalized()
	if u.length_squared()<.1:u=d.cross(Vector3.RIGHT).normalized()
	var v:=d.cross(u).normalized()
	var cs:Array[Vector3]=[at,at.lerp(tip,.34),at.lerp(tip,.80),tip]
	_loft(t,cs,[width*.45,width,width*.5,width*.06],[thickness*.7,thickness,thickness*.6,thickness*.2],u,v,d,tint,g,6)
static func mesh()->ArrayMesh:
	var t:=SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body:Array[Vector3]=[Vector3(0.,.005,-.149),Vector3(0.,.008,-.125),Vector3(0.,.003,-.082),Vector3.ZERO,Vector3(0.,-.006,.074),Vector3(0.,-.006,.126)]
	_loft(t,body,[.010,.039,.044,.051,.034,.012],[.012,.044,.052,.054,.032,.010],Vector3.RIGHT,Vector3.UP,Vector3.BACK,_body_color,0,16)
	var bill:Array[Vector3]=[Vector3(0.,-.004,-.185),Vector3(0.,-.002,-.166),Vector3(0.,.002,-.143)]
	_loft(t,bill,[.002,.009,.015],[.0015,.004,.007],Vector3.RIGHT,Vector3.UP,Vector3.BACK,_plain(Color('242426'),false),2,8)
	for side:float in [-1.,1.]:
		var eye:Array[Vector3]=[Vector3(side*.031,.019,-.126),Vector3(side*.039,.019,-.126),Vector3(side*.044,.019,-.126)]
		_loft(t,eye,[.004,.008,.003],[.004,.008,.003],Vector3.UP,Vector3.BACK,Vector3.RIGHT*side,_plain(Color('100e12'),false),4 if side<0. else 6,8)
		var wing:Array[Vector3]=[Vector3(.034*side,.003,-.003),Vector3(.104*side,.006,.012),Vector3(.196*side,.008,.036),Vector3(.300*side,.002,.070),Vector3(.388*side,-.005,.117),Vector3(.430*side,-.008,.135)]
		_loft(t,wing,[.071,.079,.070,.054,.027,.004],[.019,.016,.012,.008,.004,.0015],Vector3.BACK,Vector3.UP,Vector3.RIGHT*side,_wing_color,10 if side<0. else 30,12)
		for k in 6:
			var f:=float(k)/5.
			var at:=Vector3(side*lerpf(.092,.35,f),-.002,lerpf(.040,.105,f))
			var tip:=Vector3(side*lerpf(.125,.424,f),-.008,lerpf(.119,.142,f)+.018*sin(f*PI))
			_feather(t,at,tip,lerpf(.019,.006,f),lerpf(.0042,.0023,f),_wing_color,50+k*2+(20 if side>0. else 0))
		for k in 3:
			var f:=float(k)/2.
			_feather(t,Vector3(side*(.006+.004*k),-.007,.103),Vector3(side*lerpf(.016,.064,f),-.009,lerpf(.176,.224,f)),.013,.003,_plain(Color('202b38'),false),100+k*2+(10 if side>0. else 0))
	t.generate_normals()
	t.index()
	return t.commit()
static func replace(node:MultiMeshInstance3D)->void:
	var mm:=node.multimesh
	var old:=mm.buffer.duplicate()
	mm.mesh=mesh()
	# Preserve actual existing data if the rendering server reports it.
	# Dummy headless reports empty, so do not assign an empty replacement.
	if not old.is_empty() and mm.buffer!=old:mm.buffer=old
	var shader:=Shader.new()
	shader.code=CODE
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	mat.resource_name='CasimbuWhiteBandedSwallow'
	node.material_override=mat
	node.name='CasimbuWhiteBandedSwallows'
