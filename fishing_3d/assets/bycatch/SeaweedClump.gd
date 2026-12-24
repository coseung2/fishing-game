extends RefCounted
## Detached marine or freshwater weed clump. Real closed geometry, no cards.
const LONG:=48
const CROSS:=12
const WET_SHADER:="""
shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
uniform float pose_time=0.;
uniform float vigor=0.35;
uniform float raw_span=1.;
varying vec3 leaf_color;
vec2 move_leaf(float x){
 float s=clamp(-x/max(raw_span,.001),0.,1.);
 float f=pow(s,1.65);
 return raw_span*f*vec2(-.08-.13*(1.-vigor)+.025*sin(pose_time*2.1+s*6.0)*vigor,
                         (.04+.06*vigor)*sin(pose_time*1.63+s*4.0));
}
void vertex(){
 float e=max(.0001,raw_span*.0005);
 vec2 deriv=(move_leaf(VERTEX.x+e)-move_leaf(VERTEX.x-e))/(2.*e);
 VERTEX.yz+=move_leaf(VERTEX.x);
 NORMAL=normalize(vec3(NORMAL.x-dot(deriv,NORMAL.yz),NORMAL.yz));
 leaf_color=COLOR.rgb;
}
void fragment(){
 ALBEDO=pow(max(leaf_color,vec3(.005)),vec3(2.2));
 ROUGHNESS=.36;
 SPECULAR=.48;
 METALLIC=0.;
}
"""
static func _surf()->SurfaceTool:
	var t:=SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	return t
static func _tri(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color,expected:Vector3,g:int)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1e-18:return
	if n.dot(expected)<0.:
		var p:=b
		b=c
		c=p
		var tint:=cb
		cb=cc
		cc=tint
	t.set_smooth_group(g)
	t.set_color(ca)
	t.add_vertex(a)
	t.set_color(cb)
	t.add_vertex(b)
	t.set_color(cc)
	t.add_vertex(c)
static func _tube(t:SurfaceTool,path:PackedVector3Array,r0:float,r1:float,tint:Color,g:int,sides:int=6,flatten:float=1.)->void:
	var rows:Array=[]
	var axes:Array[Vector3]=[]
	var last_u:=Vector3.ZERO
	for j in path.size():
		var axis:=(path[mini(j+1,path.size()-1)]-path[maxi(j-1,0)]).normalized()
		if axis.length_squared()<.5:axis=Vector3.LEFT
		axes.append(axis)
		var u:=last_u-axis*last_u.dot(axis)
		if u.length_squared()<.01:u=axis.cross(Vector3.UP if absf(axis.y)<.92 else Vector3.BACK)
		u=u.normalized()
		last_u=u
		var v:=axis.cross(u).normalized()
		var r:=lerpf(r0,r1,float(j)/(path.size()-1))
		var row:=PackedVector3Array()
		for i in sides:
			var a:=TAU*i/sides
			row.append(path[j]+r*(u*cos(a)+v*sin(a)*flatten))
		rows.append(row)
	for j in rows.size()-1:
		for i in sides:
			var k:=(i+1)%sides
			var a:Vector3=rows[j][i]
			var b:Vector3=rows[j+1][i]
			var c:Vector3=rows[j+1][k]
			var d:Vector3=rows[j][k]
			var expect:=(a+b+c+d)*.25-(path[j]+path[j+1])*.5
			var ca:=tint.lerp(Color('a6ad65'),.08*(.5+.5*sin(i*TAU/sides)))
			_tri(t,a,b,c,ca,ca,ca,expect,g)
			_tri(t,a,c,d,ca,ca,ca,expect,g)
	for j:int in [0,rows.size()-1]:
		for i in sides:_tri(t,path[j],rows[j][i],rows[j][(i+1)%sides],tint,tint,tint,axes[j]*(-1. if j==0 else 1.),g+1)

static func _axes(a:float)->Array[Vector3]:
	return [Vector3(0.,cos(a),sin(a)),Vector3(0.,-sin(a),cos(a))]
static func _center(s:Dictionary,u:float)->Vector3:
	var a:float=s.a
	var dirs:=_axes(a)
	var p:Vector3=s.from
	var l:float=s.len
	var bend:float=s.bend
	var phase:float=s.phase
	return p+Vector3(-l*u,0.,0.)+dirs[0]*(bend*u*u+.022*sin(PI*u)*sin(u*7.+phase))+dirs[1]*(.034*sin(PI*u)*sin(u*5.+phase)-.055*u*u)
static func _blade(s:Dictionary,u:float,v:float,side:float)->Vector3:
	var a:float=s.a
	var dirs:=_axes(a)
	var phase:float=s.phase
	var mode:int=s.mode
	var wide:float=s.wide
	var thick:float=s.thick
	var envelope:=.025+.975*pow(maxf(0.,sin(PI*u)),.72 if mode==0 else .53)
	var shape:=1.
	if mode==0:shape=.24+.76*pow(.5+.5*sin(TAU*(u*5.7+phase*.13+(.13 if v<0. else 0.))),.70)
	else:shape=.68+.32*(.5+.5*sin(u*13.+phase+v*.7))
	var cross:=v*wide*envelope*shape
	var fold:=pow(absf(v),1.3)*envelope*(.025*sin(u*24.+v*6.+phase)+.010*sin(u*48.-v*9.+phase*2.))
	if mode==1:fold=pow(absf(v),.7)*envelope*(.038*sin(u*18.+v*10.+phase)+.018*sin(u*41.-v*13.))
	var half:=thick*(1.+(2.2 if mode==0 else .22)*exp(-v*v*80.))*.5
	return _center(s,u)+dirs[0]*cross+dirs[1]*(fold+half*side)
static func _tint(s:Dictionary,u:float,v:float)->Color:
	var base:Color=s.color
	var phase:float=s.phase
	var wash:=.5+.5*sin(u*20.+v*5.+phase)
	var col:=base*lerpf(.75,1.20,wash)
	var rim:=smoothstep(.65,1.,absf(v))
	col=col.lerp(Color('98a05f') if int(s.mode)==1 else Color('8e7547'),rim*.20)
	if int(s.mode)==0:col=col.lerp(Color('93783e'),.27*exp(-v*v*65.))
	col.a=1.
	return col
static func _ribbon(t:SurfaceTool,s:Dictionary,g:int,nx:int=LONG,ny:int=CROSS)->void:
	var dirs:=_axes(float(s.a))
	for side:float in [-1.,1.]:
		for j in nx:
			var u:=float(j)/nx
			var w:=float(j+1)/nx
			for i in ny:
				var v:=-1.+2.*i/ny
				var z:=-1.+2.*(i+1)/ny
				var a:=_blade(s,u,v,side)
				var b:=_blade(s,w,v,side)
				var c:=_blade(s,w,z,side)
				var d:=_blade(s,u,z,side)
				var ca:=_tint(s,u,v)
				var cb:=_tint(s,w,v)
				var cc:=_tint(s,w,z)
				var cd:=_tint(s,u,z)
				_tri(t,a,b,c,ca,cb,cc,dirs[1]*side,g+(1 if side>0. else 0))
				_tri(t,a,c,d,ca,cc,cd,dirs[1]*side,g+(1 if side>0. else 0))
	for v:float in [-1.,1.]:
		for j in nx:
			var u:=float(j)/nx
			var w:=float(j+1)/nx
			var a:=_blade(s,u,v,1.)
			var b:=_blade(s,w,v,1.)
			var c:=_blade(s,w,v,-1.)
			var d:=_blade(s,u,v,-1.)
			var ca:=_tint(s,u,v)
			var cb:=_tint(s,w,v)
			_tri(t,a,b,c,ca,cb,cb,dirs[0]*v,g+2)
			_tri(t,a,c,d,ca,cb,ca,dirs[0]*v,g+2)
	for u:float in [0.,1.]:
		for i in ny:
			var v:=-1.+2.*i/ny
			var z:=-1.+2.*(i+1)/ny
			var a:=_blade(s,u,v,1.)
			var b:=_blade(s,u,z,1.)
			var c:=_blade(s,u,z,-1.)
			var d:=_blade(s,u,v,-1.)
			var ca:=_tint(s,u,v)
			var cb:=_tint(s,u,z)
			var expect:=Vector3.RIGHT if u==0. else Vector3.LEFT
			_tri(t,a,b,c,ca,cb,cb,expect,g+3)
			_tri(t,a,c,d,ca,cb,ca,expect,g+3)

static func _marine(t:SurfaceTool,rng:RandomNumberGenerator,variant:int,j:int,count:int)->Vector3:
	var a:=TAU*j/count+rng.randf_range(-.24,.24)
	var dirs:=_axes(a)
	var total:=rng.randf_range(.72,1.00)
	if j==0:total=1.
	var base:Color=Color('716037').lerp(Color('504b27'),rng.randf()) if variant==0 else Color('3d7438').lerp(Color('567a32'),rng.randf())
	var from:=Vector3(-.16*total,0.,0.)+dirs[0]*rng.randf_range(.018,.048)
	var s:Dictionary={'a':a,'from':from,'len':total*.84,'bend':rng.randf_range(.06,.18),'phase':rng.randf_range(0.,TAU),'mode':variant,'wide':rng.randf_range(.115,.155) if variant==0 else rng.randf_range(.145,.205),'thick':.0038 if variant==0 else .0013,'color':base}
	var stipe:=PackedVector3Array([Vector3.ZERO,Vector3(-.008,0.,0.),from*.36,from*.73,from])
	if variant==0:
		for i in range(1,26):stipe.append(_center(s,float(i)/25.))
	_tube(t,stipe,.009 if variant==0 else .006,.0025 if variant==0 else .002,Color('847044') if variant==0 else Color('697444'),10,8,.8)
	_ribbon(t,s,20)
	if variant==0 and j<2:
		var sub:Dictionary=s.duplicate()
		sub.from=from*.4
		sub.len=.17*total
		sub.wide=.023
		sub.bend=.02
		sub.thick=.0035
		sub.a=a+PI*.5
		sub.color=Color('8a6c3c')
		_ribbon(t,sub,30,20,6)
	return _blade(s,1.,0.,1.)

static func _stem_point(total:float,a:float,t:float,phase:float)->Vector3:
	var dirs:=_axes(a)
	var gate:=smoothstep(.05,.22,t)
	return Vector3(-total*t,0.,0.)+dirs[0]*(.17*t*t+.033*sin(t*9.+phase)*gate)+dirs[1]*(.035*sin(t*6.+phase)*gate)
static func _fresh(t:SurfaceTool,rng:RandomNumberGenerator,j:int,count:int)->Vector3:
	var total:=rng.randf_range(.76,.97) if j>0 else 1.
	var a:=TAU*j/count+rng.randf_range(-.16,.16)
	var phase:=rng.randf_range(0.,TAU)
	var base:=Color('43562d').lerp(Color('586731'),rng.randf())
	var stem:=PackedVector3Array()
	for k in 21:stem.append(_stem_point(total,a,float(k)/20.,phase))
	_tube(t,stem,.0052,.0018,base,10,7)
	for jn in 10:
		var u:=.14+.78*float(jn)/9.
		var at:=_stem_point(total,a,u,phase)
		var span:=lerpf(.100,.060,u)*rng.randf_range(.88,1.08)
		for k in 6:
			var angle:=TAU*k/6.+phase+jn*.65
			var d:=Vector3(-.45,cos(angle),sin(angle)).normalized()
			var fork:=at+d*span*.50
			var mid:=at.lerp(fork,.5)+Vector3(-.006,0.,0.)
			var color:=base.lerp(Color('7c8b42'),rng.randf_range(.12,.40))
			var group:=100+jn*80+k*10
			_tube(t,PackedVector3Array([at,mid,fork]),.0019,.0012,color,group,4,.62)
			for side:float in [-1.,1.]:
				var arm:=Vector3(-.55,cos(angle+side*.46),sin(angle+side*.46)).normalized()
				var tip:=fork+arm*span*.50
				_tube(t,PackedVector3Array([fork,tip]),.00125,.00035,color,group+2+(2 if side>0. else 0),4,.60)
				if (jn+k)%4==0:
					var bud:=fork.lerp(tip,.55)
					var tiny:=Vector3(-.48,cos(angle+side*.86),sin(angle+side*.86)).normalized()
					_tube(t,PackedVector3Array([bud,bud+tiny*span*.19]),.0008,.00025,color,group+6+(2 if side>0. else 0),4,.62)
	return stem[-1]

## At a very sharp frill, SurfaceTool's averaged normals can point away
## from a neighbouring narrow strip. Retain the smooth normals everywhere
## they face the local surface; split only those vertices at severe folds.
static func _fix_fold_normals(mesh:ArrayMesh)->ArrayMesh:
	var a:=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var c:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var t:=_surf()
	for j in range(0,ix.size(),3):
		var face:=(p[ix[j+2]]-p[ix[j]]).cross(p[ix[j+1]]-p[ix[j]]).normalized()
		for k in 3:
			var id:=ix[j+k]
			t.set_color(c[id])
			t.set_normal(face if n[id].dot(face)<0. else n[id])
			t.add_vertex(p[id])
	t.index()
	return t.commit()

class Rig extends Node3D:
	var mat:ShaderMaterial
	var branches:Array[Node3D]=[]
	var drips:Array[Marker3D]=[]
	var raw_span:=1.
	var phase:=0.
	func _displace(x:float,t:float,v:float)->Vector2:
		var s:=clampf(-x/maxf(raw_span,.001),0.,1.)
		var f:=pow(s,1.65)
		return raw_span*f*Vector2(-.08-.13*(1.-v)+.025*sin(t*2.1+s*6.)*v,(.04+.06*v)*sin(t*1.63+s*4.))
	func pose(t:float,vigor:float)->void:
		if not is_finite(t) or not is_finite(vigor):return
		var v:=clampf(vigor,0.,1.)
		if mat!=null:
			mat.set_shader_parameter('pose_time',t)
			mat.set_shader_parameter('vigor',v)
		for j in branches.size():
			var p:=phase+j*1.8
			branches[j].rotation=Vector3(.045*sin(t*.95+p)*v,.065*sin(t*1.35+p)*v,.06*sin(t*.82+p)*v)
		for m:Marker3D in drips:
			var at:Vector3=m.get_meta('rest_point')
			var shift:=_displace(at.x,t,v)
			m.position=at+Vector3(0.,shift.x,shift.y)

static func build(seed:int,size:float)->Node3D:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed
	var variant:=posmod(seed,3)
	if not is_finite(size) or size<.15 or size>.45:
		push_error('SeaweedClump.build requires .15–.45m clump span')
		return null
	var target:=size
	var root:=Rig.new()
	root.name='SeaweedClump'
	root.phase=rng.randf_range(0.,TAU)
	var hook:=Marker3D.new()
	hook.name='Hook'
	root.add_child(hook)
	var body:=Node3D.new()
	body.name='GatheredStems'
	root.add_child(body)
	var shader:=Shader.new()
	shader.code=WET_SHADER
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	root.mat=mat
	var count:=5 if variant==1 else 4
	var bounds:=AABB(Vector3.ZERO,Vector3.ZERO)
	var triangles:=0
	for j in count:
		var branch:=Node3D.new()
		branch.name='Frond%d'%j
		body.add_child(branch)
		root.branches.append(branch)
		var tool:=_surf()
		var end:=_fresh(tool,rng,j,count) if variant==2 else _marine(tool,rng,variant,j,count)
		tool.generate_normals()
		tool.index()
		var o:=MeshInstance3D.new()
		o.name='PairedClosedBlade' if variant!=2 else 'WhorledForkedLeaves'
		o.mesh=_fix_fold_normals(tool.commit())
		o.material_override=mat
		var b:=o.mesh.get_aabb()
		o.custom_aabb=b.grow(.30)
		branch.add_child(o)
		bounds=bounds.merge(b)
		for i in o.mesh.get_surface_count():triangles+=int(o.mesh.surface_get_array_index_len(i)/3)
		if j<3:
			var tip:=Marker3D.new()
			tip.name='DripTip_%d'%j
			tip.position=end
			tip.set_meta('rest_point',end)
			branch.add_child(tip)
			root.drips.append(tip)
	var span:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
	root.raw_span=maxf(bounds.size.x,.001)
	mat.set_shader_parameter('raw_span',root.raw_span)
	body.scale=Vector3.ONE*target/maxf(.001,span)
	root.set_meta('variant',variant)
	root.set_meta('seed',seed)
	root.set_meta('size',target)
	root.set_meta('span_m',span*body.scale.x)
	root.set_meta('triangles',triangles)
	root.set_meta('weed_type',['wakame','ulva','hornwort'][variant])
	return root
