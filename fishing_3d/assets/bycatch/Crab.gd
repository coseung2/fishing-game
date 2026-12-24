extends RefCounted
## Independent bycatch visual: deterministic, no gameplay RNG or resources.
## seed even=칠게 Macrophthalmus japonicus; odd=민꽃게 Charybdis japonica.
## size is actual carapace width in metres (Z axis); anatomy faces +X.
class Rig extends Node3D:
	var body:Node3D
	var hook:Marker3D
	var joints:Array[Dictionary]=[]
	var width_m:float=0.
	func add_hinge(node:Node3D,axis:Vector3,phase:float,amp:float,rate:float,bias:=0.)->void:
		joints.append({'node':node,'rest':node.basis,'axis':axis.normalized(),'phase':phase,'amp':amp,'rate':rate,'bias':bias})
	func point_local(node:Node3D)->Vector3:
		var p:=Vector3.ZERO
		var cursor:=node
		while cursor!=self and cursor!=null:
			p=cursor.transform*p
			cursor=cursor.get_parent() as Node3D
		return p
	## Held claw keeps actual end-cap contact at root origin, even off-tree.
	func pose(t:float,vigor:float)->void:
		if not is_finite(t) or not is_finite(vigor) or hook==null:return
		var v:=clampf(vigor,0.,1.)
		for row:Dictionary in joints:
			var n:Node3D=row.node
			var rest:Basis=row.rest
			var axis:Vector3=row.axis
			var angle:float=(sin(t*float(row.rate)+float(row.phase))*float(row.amp)+float(row.bias))*v
			n.basis=rest*Basis(axis,angle)
		body.basis=Basis(Vector3.FORWARD,sin(t*4.2)*.045*v)*Basis(Vector3.UP,sin(t*2.8+.8)*.055*v)*Basis.from_scale(Vector3.ONE*width_m)
		body.position-=point_local(hook)

static func _material(rough:float,spec:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.albedo_color=Color(.66,.66,.66)
	m.roughness=rough
	m.metallic=0.
	m.metallic_specular=spec
	return m
static func _face(st:SurfaceTool,a:Dictionary,b:Dictionary,c:Dictionary)->void:
	var p:Vector3=a.p;var q:Vector3=b.p;var r:Vector3=c.p
	if (r-p).cross(q-p).length_squared()<1e-14:return
	for v:Dictionary in [a,b,c]:
		st.set_color(v.col)
		st.set_uv(v.uv)
		st.add_vertex(v.p)
static func _v(p:Vector3,col:Color,uv:=Vector2.ZERO)->Dictionary:
	return {'p':p,'col':col,'uv':uv}
static func _finish(st:SurfaceTool)->ArrayMesh:
	st.generate_normals()
	st.index()
	return st.commit()
static func _mesh(parent:Node3D,geo:Mesh,mat:Material,name_:String)->MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.name=name_;m.mesh=geo;m.material_override=mat
	parent.add_child(m)
	return m
static func _pivot(parent:Node3D,at:Vector3,basis:Basis,name_:String)->Node3D:
	var n:=Node3D.new();n.name=name_;n.position=at;n.basis=basis
	parent.add_child(n);return n
static func _axis(d:Vector3)->Basis:
	var x:=d.normalized()
	var z:=x.cross(Vector3.UP).normalized()
	if z.length_squared()<.01:z=x.cross(Vector3.FORWARD).normalized()
	var y:=z.cross(x).normalized()
	return Basis(x,y,z)
static func _pigment(p:Vector3,seed_value:int,swim:bool,under:float)->Color:
	var a:=sin(p.x*37.+p.z*23.+float(seed_value%997))*.5+.5
	var b:=sin(p.x*91.-p.z*61.+p.y*54.+float(seed_value%313))*.5+.5
	var base:=Color('65734c') if swim else Color('686756')
	var light:=Color('b19f69') if swim else Color('a3987b')
	var dark:=Color('344234') if swim else Color('514b3d')
	var c:=base.lerp(light,a*.30+b*.10).lerp(dark,(1.-a)*.27)
	return c.lerp(Color('c4bd92') if swim else Color('bdb09b'),under*.70)
## Dorsal plates, regional furrows, actual anterior lateral notches/teeth.
static func _shell(seed_value:int,swim:bool)->ArrayMesh:
	const ROUND:=96
	var border:=PackedVector2Array()
	var max_z:=0.
	for i in ROUND:
		var t:=TAU*i/float(ROUND)
		var x:=cos(t);var z:=sin(t)
		var theta:=absf(atan2(z,x))
		var tooth:=0.
		if swim and theta>.43 and theta<1.75:
			var f:float=(theta-.43)/1.32*6.
			tooth=.052*pow(1.-absf(2.*fposmod(f,1.)-1.),2.)
		elif not swim and theta>.54 and theta<1.45:
			tooth=.043*pow(maxf(0.,sin((theta-.54)/.91*PI*2.)),2.)
		var ex:=.80 if swim else .46
		var p:=Vector2(signf(x)*pow(absf(x),ex)*(.345 if swim else .275),signf(z)*pow(absf(z),ex)*.50)
		p*=1.+tooth
		p.x-=.032*exp(-pow((theta-.57)/.15,2.)) if x>0. else 0.
		border.append(p);max_z=maxf(max_z,absf(p.y))
	for i in border.size():
		var p:=border[i];p.y*=.5/maxf(max_z,.01);border[i]=p
	var radial:Array[float]=[.50,.69,.86,.97,1.,.987,.94,.88,.79,.69,.58,.47,.36,.25,.13]
	var ys:Array[float]=[-.102,-.097,-.077,-.054,-.025,.005,.030,.052,.072,.089,.103,.115,.125,.132,.136]
	var rings:Array=[]
	for j in radial.size():
		var row:Array[Dictionary]=[]
		for i in ROUND:
			var q:Vector2=border[i]*radial[j]
			var p:=Vector3(q.x,ys[j]*(.84 if not swim else 1.),q.y)
			var roof:=smoothstep(.01,.11,p.y)
			var groove:=exp(-pow((absf(p.z)-(.16+.045*sin(p.x*13.)))/.024,2.))*smoothstep(-.25,-.08,p.x)*(1.-smoothstep(.08,.24,p.x))
			var rough:=sin(p.x*73.+p.z*61.+float(seed_value%53))*.0035+cos(p.x*137.-p.z*109.)*.0018
			p.y+=roof*(rough-.014*groove+.008*sin(p.x*16.)*cos(p.z*10.))
			var col:=_pigment(p,seed_value,swim,1.-smoothstep(-.09,-.018,p.y)).darkened(groove*.18)
			row.append(_v(p,col,Vector2(float(i)/ROUND,float(j)/radial.size())))
		rings.append(row)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings.size()-1:
		for i in ROUND:
			var k:=(i+1)%ROUND
			_face(st,rings[j][i],rings[j][k],rings[j+1][k]);_face(st,rings[j][i],rings[j+1][k],rings[j+1][i])
	var bottom:=Vector3(0,ys[0]*(.84 if not swim else 1.),0)
	var top:=Vector3(0,ys[-1]*(.84 if not swim else 1.)+.001,0)
	for i in ROUND:
		var k:=(i+1)%ROUND
		_face(st,_v(bottom,_pigment(bottom,seed_value,swim,1.)),rings[0][k],rings[0][i])
		_face(st,_v(top,_pigment(top,seed_value,swim,0.)),rings[-1][i],rings[-1][k])
	return _finish(st)

## A closed tapered chitin article along its own +X, elliptical cross section;
## nonzero end caps and slight bend, not spheres pretending to be limbs.
static func _article(length:float,ry:Vector3,rz:Vector3,bend:Vector2,col:Color,tip:Color,sides:=12,segments:=7)->ArrayMesh:
	var rows:Array=[]
	for j in segments+1:
		var f:=float(j)/segments
		var c:=Vector3(length*f,bend.x*pow(f,1.6),bend.y*pow(f,1.6))
		var y_r:=lerpf(ry.x,ry.y,f/.42) if f<=.42 else lerpf(ry.y,ry.z,(f-.42)/.58)
		var z_r:=lerpf(rz.x,rz.y,f/.42) if f<=.42 else lerpf(rz.y,rz.z,(f-.42)/.58)
		var row:Array[Dictionary]=[]
		for i in sides:
			var a:=TAU*i/float(sides)
			var rib:float=1.+.035*cos(a*6.+f*9.)
			var p:=c+Vector3(0,cos(a)*maxf(y_r,.001)*rib,sin(a)*maxf(z_r,.001)*rib)
			var hue:=col.lerp(tip,smoothstep(.45,1.,f)).darkened(.11*(.5+.5*sin(a*3.+f*22.)))
			row.append(_v(p,hue,Vector2(f,float(i)/sides)))
		rows.append(row)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in segments:
		for i in sides:
			var k:=(i+1)%sides
			_face(st,rows[j][i],rows[j+1][k],rows[j][k]);_face(st,rows[j][i],rows[j+1][i],rows[j+1][k])
	for i in sides:
		var k:=(i+1)%sides
		_face(st,_v(Vector3.ZERO,col),rows[0][i],rows[0][k])
		_face(st,_v(Vector3(length,bend.x,bend.y),tip),rows[-1][k],rows[-1][i])
	return _finish(st)
# True welded pole fans; primitive SphereMesh submits degenerate pole quads.
static func _ball(parent:Node3D,at:Vector3,r:float,mat:Material,name_:String,stretch:=Vector3.ONE)->MeshInstance3D:
	var sides:=12;var layers:=6
	if name_ in ['EyeBulb','CompoundEye']:sides=16;layers=8
	var rows:Array=[]
	for j in range(1,layers):
		var lat:float=-PI*.5+PI*j/layers
		var row:Array=[]
		for i in sides:
			var a:=TAU*i/sides
			row.append(_v(Vector3(cos(a)*cos(lat),sin(lat),sin(a)*cos(lat))*r,Color.WHITE,Vector2(float(i)/sides,float(j)/layers)))
		rows.append(row)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows.size()-1:
		for i in sides:
			var k:=(i+1)%sides
			_face(st,rows[j][i],rows[j][k],rows[j+1][k])
			_face(st,rows[j][i],rows[j+1][k],rows[j+1][i])
	for i in sides:
		var k:=(i+1)%sides
		_face(st,_v(Vector3.DOWN*r,Color.WHITE),rows[0][k],rows[0][i])
		_face(st,_v(Vector3.UP*r,Color.WHITE),rows[-1][i],rows[-1][k])
	var n:=_mesh(parent,_finish(st),mat,name_);n.position=at;n.scale=stretch
	return n
static func _solid_mat(tint:Color,rough:float,spec:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=tint;m.roughness=rough;m.metallic_specular=spec
	return m
static func _joint_mesh(parent:Node3D,length:float,r:float,mat:Material,name_:String)->void:
	_ball(parent,Vector3(length,0,0),r,mat,name_,Vector3(.91,1.,.92))
static func _leg(rig:Rig,side:float,i:int,swim:bool,chitin:Material,jointmat:Material)->void:
	var paddle:=swim and i==3
	var c:=Color('756f49') if swim else Color('867963')
	var pale:=Color('b3a872') if swim else Color('b8a88c')
	var root_at:=Vector3([.155,.045,-.075,-.190][i]*(1.14 if swim else 1.),-.062,side*(.40-.025*absf(i-1.5)))
	var dx:float=[.16,.07,-.065,-.20][i]
	var v1:=Vector3(dx*.55,.085,side*(.195 if swim else .235))
	var v2:=Vector3(dx*.65,-.020,side*(.18 if swim else .21))
	var v3:=Vector3(dx*.40,-.105,side*(.11 if swim else .145))
	var v4:=Vector3(dx*.18,-.052,side*(.175 if paddle else .11))
	var b1:=_axis(v1);var b2:=_axis(v2);var b3:=_axis(v3);var b4:=_axis(v4)
	var lengths:Array[float]=[v1.length(),v2.length(),v3.length(),v4.length()]
	var r:float=(.034 if swim else .025)*(1.0-.09*i)
	var nm:='Leg_%s_%d'%['R' if side>0. else 'L',i+1]
	var hip:=_pivot(rig.body,root_at,b1,nm+'_Coxa')
	_ball(hip,Vector3.ZERO,r*1.04,jointmat,'CoxaJoint')
	_mesh(hip,_article(lengths[0],Vector3(r*.72,r,r*.58),Vector3(r*.75,r*.92,r*.60),Vector2(.006,0),c,pale,12,7),chitin,'Merus')
	_joint_mesh(hip,lengths[0],r*.73,jointmat,'MerusJoint')
	var knee:=_pivot(hip,Vector3(lengths[0],0,0),b1.inverse()*b2,nm+'_Carpus')
	_mesh(knee,_article(lengths[1],Vector3(r*.62,r*.77,r*.43),Vector3(r*.58,r*.65,r*.45),Vector2(.0,0),c,pale,12,6),chitin,'Carpus')
	_joint_mesh(knee,lengths[1],r*.52,jointmat,'CarpusJoint')
	var lower:=_pivot(knee,Vector3(lengths[1],0,0),b2.inverse()*b3,nm+'_Propodus')
	_mesh(lower,_article(lengths[2],Vector3(r*.49,r*.55,r*.30),Vector3(r*.54,r*.61,r*.29),Vector2(0,side*.004),c,pale,12,6),chitin,'Propodus')
	_joint_mesh(lower,lengths[2],r*.37,jointmat,'PropodusJoint')
	var foot:=_pivot(lower,Vector3(lengths[2],0,0),b3.inverse()*b4,nm+'_Dactyl')
	if paddle:
		_mesh(foot,_article(lengths[3],Vector3(.012,.015,.004),Vector3(.018,.066,.006),Vector2(-.006,side*.013),Color('777951'),Color('b2ac73'),16,12),chitin,'SwimmingPaddle')
	else:
		_mesh(foot,_article(lengths[3],Vector3(r*.34,r*.29,.003),Vector3(r*.38,r*.30,.002),Vector2(-.012,side*.009),pale,Color('635644'),10,6),chitin,'PointedDactyl')
	if i<3:
		var thorn:=_pivot(hip,Vector3(lengths[0]*.79,r*.72,0),_axis(Vector3(.06,.08,side*.04)),'MerusSpine')
		_mesh(thorn,_article(.033,Vector3(.008,.006,.001),Vector3(.007,.005,.001),Vector2.ZERO,c,pale,8,4),chitin,'Spine')
	var phase:=i*PI*.70+(0. if side>0. else PI)
	rig.add_hinge(hip,Vector3.UP,phase,.25,5.6 if not paddle else 8.5)
	rig.add_hinge(knee,Vector3.BACK,phase+.65,.32,5.6 if not paddle else 8.5)
	rig.add_hinge(lower,Vector3.BACK,phase+1.1,.29,5.6 if not paddle else 8.5)
	rig.add_hinge(foot,Vector3.UP if paddle else Vector3.BACK,phase+1.8,.51 if paddle else .21,8.5 if paddle else 5.6)

static func _claw(rig:Rig,side:float,swim:bool,chitin:Material,jointmat:Material)->void:
	var color:=Color('646d43') if swim else Color('9a8566')
	var ivory:=Color('babe7b') if swim else Color('c9b99a')
	var v1:=Vector3(.16,.055,side*.14)
	var v2:=Vector3(.145,-.012,-side*.040)
	var v3:=Vector3(.22,.025,-side*.10)
	var b1:=_axis(v1);var b2:=_axis(v2);var b3:=_axis(v3)
	var l1:=v1.length();var l2:=v2.length()
	var palm_l:=.24 if swim else .174
	var palm_y:=.073 if swim else .046
	var palm_z:=.092 if swim else .061
	var finger_l:=.225 if swim else .193
	var gap:=palm_z*.67
	var nm:='Claw_R' if side>0. else 'Claw_L'
	var shoulder:=_pivot(rig.body,Vector3(.197 if swim else .167,-.032,side*.285),b1,nm+'_Shoulder')
	_ball(shoulder,Vector3.ZERO,.043,jointmat,'ShoulderJoint')
	_mesh(shoulder,_article(l1,Vector3(.036,.051,.037),Vector3(.042,.049,.037),Vector2(.008,0),color,ivory,14,8),chitin,'ChelipedMerus')
	_joint_mesh(shoulder,l1,.039,jointmat,'ArmJoint')
	var elbow:=_pivot(shoulder,Vector3(l1,0,0),b1.inverse()*b2,nm+'_Elbow')
	_mesh(elbow,_article(l2,Vector3(.038,.059,.041),Vector3(.040,.057,.045),Vector2(.0,side*.008),color,ivory,14,8),chitin,'ChelipedCarpus')
	_joint_mesh(elbow,l2,.044,jointmat,'WristJoint')
	var palm:=_pivot(elbow,Vector3(l2,0,0),b2.inverse()*b3,nm+'_Wrist')
	_mesh(palm,_article(palm_l,Vector3(palm_y*.52,palm_y,palm_y*.51),Vector3(palm_z*.55,palm_z,palm_z*.78),Vector2(.007,0),color,ivory,18,10),chitin,'PropodusPalm')
	var fixed:=_pivot(palm,Vector3(palm_l*.91,0,side*gap),Basis.IDENTITY,nm+'_FixedFinger')
	var moving:=_pivot(palm,Vector3(palm_l*.91,0,-side*gap),Basis.IDENTITY,nm+'_MovingFinger')
	var fixed_bend:=Vector2(-.008,-side*gap*.96)
	var moving_bend:=Vector2(.007,side*gap*.89)
	var r:=.050 if swim else .030
	_mesh(fixed,_article(finger_l,Vector3(r,r*.84,.0025),Vector3(r*.79,r*.68,.0025),fixed_bend,ivory,Color('514c36'),14,10),chitin,'FixedFinger')
	_mesh(moving,_article(finger_l*.96,Vector3(r*.86,r*.73,.0025),Vector3(r*.71,r*.59,.0025),moving_bend,ivory,Color('5a5039'),14,10),chitin,'MovableDactyl')
	_ball(moving,Vector3.ZERO,r*.78,jointmat,'FingerJoint')
	for j in 5:
		var f:=.18+j*.135
		var radius:=lerpf(r*.78,r*.17,f)
		var q1:=Vector3(finger_l*f,-.008*pow(f,1.6),fixed_bend.y*pow(f,1.6)-side*radius*.68)
		var q2:=Vector3(finger_l*.96*f,.007*pow(f,1.6),moving_bend.y*pow(f,1.6)+side*radius*.68)
		for row:Array in [[fixed,q1,-side],[moving,q2,side]]:
			var tooth:=_pivot(row[0],row[1],_axis(Vector3(.12,.06,float(row[2]))),'Tooth_%d'%j)
			var tooth_l:float=(.026 if swim else .016)*(1.-f*.48)
			_mesh(tooth,_article(tooth_l,Vector3(.010,.008,.0015),Vector3(.010,.007,.0015),Vector2.ZERO,ivory,Color('887b55'),8,4),chitin,'ChitinTooth')
	if side>0.:
		var mark:=Marker3D.new();mark.name='Hook'
		mark.position=Vector3(finger_l,fixed_bend.x,fixed_bend.y)
		fixed.add_child(mark);rig.hook=mark
	var phase:float=.6 if side>0. else 2.1
	rig.add_hinge(shoulder,Vector3.UP,phase,.16,3.7)
	rig.add_hinge(elbow,Vector3.BACK,phase+.8,.20,4.2)
	rig.add_hinge(palm,Vector3.UP,phase+1.5,.15,3.7)
	rig.add_hinge(moving,Vector3.UP*side,phase+1.9,.24,6.2,.27)

static func _head(rig:Rig,swim:bool,chitin:Material)->void:
	var dark:=_solid_mat(Color('211f19'),.32,.38)
	var eyemat:=_solid_mat(Color('423e2c'),.48,.30)
	var c:=Color('776d47') if swim else Color('a29a7e')
	for side:float in [-1.,1.]:
		var a:=Vector3(.255 if swim else .222,.025,side*(.135 if swim else .175))
		var e:=Vector3(.075,.055,side*.047) if swim else Vector3(.047,.083,side*.176)
		var stalk:=_pivot(rig.body,a,_axis(e),'EyeStalk_%s'%['R' if side>0. else 'L'])
		_mesh(stalk,_article(e.length(),Vector3(.015,.014,.017),Vector3(.015,.013,.018),Vector2.ZERO,c,Color('8f8a62'),12,7),chitin,'EyePeduncle')
		_ball(stalk,Vector3(e.length(),0,0),.026 if swim else .022,eyemat,'EyeBulb',Vector3(.95,1.04,.88))
		_ball(stalk,Vector3(e.length()+.012,.005,0),.018 if swim else .015,dark,'CompoundEye',Vector3(.65,1.,1.))
		rig.add_hinge(stalk,Vector3.BACK,side,.12,2.8)
		var ant:=_pivot(rig.body,Vector3(.245 if swim else .21,-.028,side*.055),_axis(Vector3(.11,.025,side*.048)),'Antennule_%s'%['R' if side>0. else 'L'])
		_mesh(ant,_article(.103,Vector3(.009,.006,.001),Vector3(.009,.005,.001),Vector2(-.014,side*.015),c,Color('897f58'),8,6),chitin,'Antennule')
		rig.add_hinge(ant,Vector3.UP,side,.18,5.)
	var belly:=_solid_mat(Color('b4ab79') if swim else Color('a99f89'),.69,.22)
	for j in 5:
		var f:=float(j)/4.
		_ball(rig.body,Vector3(lerpf(-.155,.105,f),-.093 if swim else -.078,0),.082,belly,'AbdominalPlate_%d'%j,Vector3(.95,.22,lerpf(1.15,.64,f)))

static func build(seed:int,size:float)->Node3D:
	if not is_finite(size) or size<=0.:
		push_error('Crab.build requires positive finite carapace width in metres')
		return null
	var swim:=posmod(seed,2)==1
	var rig:=Rig.new();rig.name='SwimmingCrab' if swim else 'MudCrab'
	var body:=Node3D.new();body.name='CarapaceRig';rig.add_child(body);rig.body=body;rig.width_m=size
	var chitin:=_material(.58 if swim else .69,.39 if swim else .31)
	var joints:=_solid_mat(Color('544b35') if swim else Color('655746'),.67,.25)
	_mesh(body,_shell(seed,swim),chitin,'Carapace')
	for side:float in [-1.,1.]:
		for i in 4:_leg(rig,side,i,swim,chitin,joints)
		_claw(rig,side,swim,chitin,joints)
	_head(rig,swim,chitin)
	rig.set_meta('variant',1 if swim else 0)
	rig.set_meta('variant_name','민꽃게' if swim else '칠게')
	rig.set_meta('seed',seed)
	rig.set_meta('size_m',size)
	rig.set_meta('carapace_width_m',size)
	rig.pose(0.,0.)
	return rig
