extends RefCounted
## Procedural Mytilus clump. No external asset. Hook origin, body along -X.
const N := 36
const OUT := [.075,.15,.225,.25,.325,.42,.445,.52,.615,.64,.715,.805,.83,.90,.95,1.0]
const INS := [.15,.34,.57,.80,1.0]
const PAL := [Color('17232d'),Color('1b252c'),Color('222523'),Color('20262f'),Color('24292d')]

static func _bezier(a:Vector2,b:Vector2,c:Vector2,d:Vector2,t:float)->Vector2:
	var s:=1.-t
	return a*s*s*s+b*3.*s*s*t+c*3.*s*t*t+d*t*t*t

static func _outline(a:float,wide:float)->Vector2:
	var q:=fposmod(a,TAU)/TAU*4.
	var t:=q-floorf(q)
	var p:=Vector2.ZERO
	match mini(floori(q),3):
		0:p=_bezier(Vector2.ZERO,Vector2(.08,.085),Vector2(.34,.33),Vector2(.62,.34),t)
		1:p=_bezier(Vector2(.62,.34),Vector2(.82,.35),Vector2(1.,.18),Vector2(1.,.025),t)
		2:p=_bezier(Vector2(1.,.025),Vector2(1.,-.14),Vector2(.84,-.27),Vector2(.61,-.27),t)
		3:p=_bezier(Vector2(.61,-.27),Vector2(.36,-.24),Vector2(.10,-.045),Vector2.ZERO,t)
	p.y*=wide
	return p

static func _ridge(u:float,a:float,salt:float)->float:
	var r:=0.
	for c:float in [.25,.445,.64,.83]:
		var w:=.016+.002*sin(a*3.+salt)
		r+=maxf(0.,1.-absf(u-c)/w)*(.0042+.0014*sin(a*2.+salt+c*4.))
	return r

static func _point(tf:Transform3D,length:float,wide:float,side:float,a:float,u:float,inside:bool,salt:float)->Vector3:
	var outline:=_outline(a,wide)
	var g:=Vector2(.135,.035*wide)
	var p:=g.lerp(outline,u)
	var bulge:=.17*pow(maxf(0.,1.-u),.62)*(.60+.85*pow(maxf(0.,sin(PI*p.x)),.6))
	var rim:=.011
	var y:=rim+bulge
	if inside:y-=.009
	else:y+=_ridge(u,a,salt)
	return tf*Vector3(p.x*length,side*y*length,p.y*length)

static func _color(base:Color,u:float,a:float,inside:bool,salt:float)->Color:
	if inside:return Color('9babb4').lerp(Color('454a60'),smoothstep(.72,1.,u))
	var c:=base*lerpf(.74,1.23,.5+.5*sin(u*19.+sin(a*3.+salt)*.46))
	c=c.lerp(Color('665444'),.42*(1.-smoothstep(.025,.20,u)))
	c=c.lerp(Color('4b5054'),clampf(_ridge(u,a,salt)*48.,0.,.26))
	c=c.lerp(Color('66564b'),.10*smoothstep(.78,1.,u))
	c.a=1.
	return c

static func _surf()->SurfaceTool:
	var t:=SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	return t

static func _tri(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color,expected:Vector3,group:int)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1e-20:return
	if n.dot(expected)<0.:
		var pp:=b
		b=c
		c=pp
		var tint:=cb
		cb=cc
		cc=tint
	t.set_smooth_group(group)
	t.set_color(ca)
	t.add_vertex(a)
	t.set_color(cb)
	t.add_vertex(b)
	t.set_color(cc)
	t.add_vertex(c)

static func _shell_surface(t:SurfaceTool,tf:Transform3D,length:float,wide:float,side:float,inside:bool,base:Color,salt:float,group:int)->void:
	var rings:Array = INS if inside else OUT
	var expect:=tf.basis.y*side*(-1. if inside else 1.)
	var center:=_point(tf,length,wide,side,0.,0.,inside,salt)
	var cc:=_color(base,0.,0.,inside,salt)
	for j in rings.size():
		var u:float=rings[j]
		for i in N:
			var a:=TAU*i/N
			var b:=TAU*((i+1)%N)/N
			var p:=_point(tf,length,wide,side,a,u,inside,salt)
			var q:=_point(tf,length,wide,side,b,u,inside,salt)
			var cp:=_color(base,u,a,inside,salt)
			var cq:=_color(base,u,b,inside,salt)
			if j==0:_tri(t,center,p,q,cc,cp,cq,expect,group)
			else:
				var v:float=rings[j-1]
				var r:=_point(tf,length,wide,side,a,v,inside,salt)
				var s:=_point(tf,length,wide,side,b,v,inside,salt)
				var cr:=_color(base,v,a,inside,salt)
				var cs:=_color(base,v,b,inside,salt)
				_tri(t,r,p,q,cr,cp,cq,expect,group)
				_tri(t,r,q,s,cr,cq,cs,expect,group)

static func _valve(t:SurfaceTool,tf:Transform3D,length:float,wide:float,side:float,base:Color,salt:float,group:int)->void:
	_shell_surface(t,tf,length,wide,side,false,base,salt,group)
	_shell_surface(t,tf,length,wide,side,true,base,salt,group+1)
	for i in N:
		var a:=TAU*i/N
		var b:=TAU*((i+1)%N)/N
		var p:=_point(tf,length,wide,side,a,1.,false,salt)
		var q:=_point(tf,length,wide,side,b,1.,false,salt)
		var r:=_point(tf,length,wide,side,a,1.,true,salt)
		var s:=_point(tf,length,wide,side,b,1.,true,salt)
		var mid:=TAU*(i+.5)/N
		var d:=_outline(mid,wide)-Vector2(.135,.035*wide)
		var expect:=tf.basis*Vector3(d.x,0.,d.y)
		var c:=Color('504a49').lerp(base,.62)
		_tri(t,p,r,s,c,c,c,expect,group+2)
		_tri(t,p,s,q,c,c,c,expect,group+2)

static func _tube(t:SurfaceTool,path:PackedVector3Array,r:float,tint:Color,group:int)->void:
	const SIDES:=5
	var rows:Array=[]
	var axes:Array[Vector3]=[]
	var last_u:=Vector3.ZERO
	for j in path.size():
		var tangent:=(path[mini(j+1,path.size()-1)]-path[maxi(j-1,0)]).normalized()
		if tangent.length_squared()<.5:tangent=Vector3.RIGHT
		axes.append(tangent)
		var u:=last_u-tangent*last_u.dot(tangent)
		if u.length_squared()<.01:u=tangent.cross(Vector3.UP if absf(tangent.y)<.9 else Vector3.BACK)
		u=u.normalized()
		last_u=u
		var v:=tangent.cross(u).normalized()
		var rad:=r*lerpf(1.,.62,float(j)/(path.size()-1))
		var row:=PackedVector3Array()
		for i in SIDES:
			var a:=TAU*i/SIDES
			row.append(path[j]+rad*(u*cos(a)+v*sin(a)))
		rows.append(row)
	for j in rows.size()-1:
		for i in SIDES:
			var k:=(i+1)%SIDES
			var a:Vector3=rows[j][i]
			var b:Vector3=rows[j+1][i]
			var c:Vector3=rows[j+1][k]
			var d:Vector3=rows[j][k]
			var expected:=(a+b+c+d)*.25-(path[j]+path[j+1])*.5
			_tri(t,a,b,c,tint,tint,tint,expected,group)
			_tri(t,a,c,d,tint,tint,tint,expected,group)
	for j:int in [0,rows.size()-1]:
		for i in SIDES:
			_tri(t,path[j],rows[j][i],rows[j][(i+1)%SIDES],tint,tint,tint,axes[j]*(-1. if j==0 else 1.),group+1)

static func _barnacle(t:SurfaceTool,at:Vector3,n:Vector3,r:float,high:float,salt:float,group:int)->void:
	const SIDE:=8
	var u:=n.cross(Vector3.RIGHT if absf(n.x)<.85 else Vector3.UP).normalized()
	var v:=n.cross(u).normalized()
	var rows:Array=[]
	for profile:Vector2 in [Vector2(.67,-.20),Vector2(1.,.04),Vector2(.67,1.),Vector2(.34,.88),Vector2(.20,.42)]:
		var ring:=PackedVector3Array()
		for i in SIDE:
			var a:=TAU*i/SIDE
			var rr:=r*profile.x*(1.+.08*sin(a*3.+salt))
			ring.append(at+(u*cos(a)+v*sin(a))*rr+n*high*profile.y)
		rows.append(ring)
	for j in rows.size()-1:
		for i in SIDE:
			var k:=(i+1)%SIDE
			var a:Vector3=rows[j][i]
			var b:Vector3=rows[j+1][i]
			var c:Vector3=rows[j+1][k]
			var d:Vector3=rows[j][k]
			var radial:=(u*cos(TAU*(i+.5)/SIDE)+v*sin(TAU*(i+.5)/SIDE))
			var expected:=radial if j<2 else (n if j==2 else -radial+n*.2)
			var tint:=Color('a79d8a').lerp(Color('d5ccc0'),.5+.5*sin(i*2.1+salt)) if j<3 else Color('6a6056')
			_tri(t,a,b,c,tint,tint,tint,expected,group+j)
			_tri(t,a,c,d,tint,tint,tint,expected,group+j)
	for i in SIDE:
		var bottom:=at-n*high*.20
		var inside:=at+n*high*.42
		_tri(t,bottom,rows[0][i],rows[0][(i+1)%SIDE],Color('837769'),Color('837769'),Color('837769'),-n,group+4)
		_tri(t,inside,rows[-1][i],rows[-1][(i+1)%SIDE],Color('62594c'),Color('62594c'),Color('62594c'),n,group+5)

static func _put(parent:Node3D,t:SurfaceTool,title:String,rough:float,spec:float)->MeshInstance3D:
	t.generate_normals()
	t.index()
	var mesh:=t.commit()
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.albedo_color=Color.WHITE
	m.roughness=rough
	m.metallic=0.
	m.metallic_specular=spec
	var o:=MeshInstance3D.new()
	o.name=title
	o.mesh=mesh
	o.material_override=m
	parent.add_child(o)
	return o

class Rig extends Node3D:
	func pose(_t:float,_vigor:float)->void:
		# This snag is carried by the hook, not a swimming creature.
		pass

static func build(seed:int,size:float)->Node3D:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed
	var variant:=posmod(seed,3)
	if not is_finite(size) or size<.12 or size>.20:
		push_error('MusselClump.build requires .12–.20m cluster span')
		return null
	var target:=size
	var root:=Rig.new()
	root.name='MusselClump'
	var hook:=Marker3D.new()
	hook.name='Hook'
	root.add_child(hook)
	var body:=Node3D.new()
	body.name='ClusterGeometry'
	root.add_child(body)
	var shells:=_surf()
	var threads:=_surf()
	var barn:=_surf()
	var count:=5 if variant==0 else 6
	for j in count:
		var angle:=TAU*j/count+rng.randf_range(-.11,.11)
		var radial:=Vector3(0.,cos(angle),sin(angle))
		var spread:float=[.48,.32,.58][variant]
		if variant==2:spread=.86 if j==0 else spread*(.78+.19*sin(angle*2.))
		var d:=Vector3(-1.,radial.y*spread,radial.z*spread).normalized()
		var across:=(radial-d*radial.dot(d)).normalized()
		var basis:=Basis(d,across,d.cross(across).normalized())
		var offset:=rng.randf_range(.017,.024)+(.007 if variant==1 else 0.)
		var tf:=Transform3D(basis,Vector3(-.026-rng.randf_range(0.,.009),0.,0.)+radial*offset)
		var length:=rng.randf_range(.075,.105)*(1.05 if variant==1 else 1.)
		if variant==2 and j==0:length*=1.12
		var wide:=rng.randf_range(.89,1.08)
		var salt:=rng.randf_range(0.,TAU)
		var base:Color=PAL[rng.randi_range(0,PAL.size()-1)]
		_valve(shells,tf,length,wide,1.,base,salt,10*j)
		_valve(shells,tf,length,wide,-1.,base,salt,10*j+4)
		for k in 4:
			var a:=TAU*rng.randf_range(.84,.96)
			var at:=_point(tf,length,wide,1. if k%2==0 else -1.,a,1.,false,salt)
			var bow:=Vector3(0.,rng.randf_range(-.008,.008),rng.randf_range(-.008,.008))
			var path:=PackedVector3Array()
			for q in 6:
				var t:=float(q)*.15
				path.append(at*(1.-t)+bow*sin(PI*t))
			path.append(Vector3(-.002,0.,0.))
			path.append(Vector3.ZERO)
			_tube(threads,path,rng.randf_range(.00030,.00050),Color('6d5743').lerp(Color('b28b60'),rng.randf_range(.15,.55)),j*10+k*2)
		for k in rng.randi_range(2,3):
			var u:float=OUT[rng.randi_range(4,12)]
			var a:=TAU*rng.randi_range(0,N-1)/N
			var at:=_point(tf,length,wide,1.,a,u,false,salt)
			var da:=_point(tf,length,wide,1.,a+.018,u,false,salt)-_point(tf,length,wide,1.,a-.018,u,false,salt)
			var du:=_point(tf,length,wide,1.,a,minf(1.,u+.015),false,salt)-_point(tf,length,wide,1.,a,maxf(0.,u-.015),false,salt)
			var n:=da.cross(du).normalized()
			if n.dot(tf.basis.y)<0.:n=-n
			if n.length_squared()<.5:n=tf.basis.y
			_barnacle(barn,at,n,rng.randf_range(.0017,.0030),rng.randf_range(.0012,.0021),salt+k,j*20+k*7)
	var meshes:Array[MeshInstance3D]=[
		_put(body,shells,'PairedGrowthShells',.25,.51),
		_put(body,threads,'AttachedByssus',.86,.17),
		_put(body,barn,'SurfaceBarnacles',.78,.27)]
	var bounds:=AABB(Vector3.ZERO,Vector3.ZERO)
	var triangles:=0
	for o:MeshInstance3D in meshes:
		bounds=bounds.merge(o.mesh.get_aabb())
		for i in o.mesh.get_surface_count():triangles+=int(o.mesh.surface_get_array_index_len(i)/3)
	var span:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
	body.scale=Vector3.ONE*target/maxf(.001,span)
	root.set_meta('variant',variant)
	root.set_meta('size',target)
	root.set_meta('span_m',span*body.scale.x)
	root.set_meta('seed',seed)
	root.set_meta('mussels',count)
	root.set_meta('triangles',triangles)
	return root
