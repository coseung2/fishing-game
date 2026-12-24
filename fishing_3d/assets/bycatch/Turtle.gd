extends RefCounted
## Three freshwater turtle models, metre units, independent of map/fishing logic.
## Variant: posmod(seed,3) = snapping, slider, tracaja; size = shell length.
## Returned TurtleRig origin is fixed upper-mouth hook, +X toward the hook.
## No source textures, audio, or external runtime dependencies.

class TurtleRig extends Node3D:
	var species: String
	var shell_length_m: float
	var head_joint: Node3D
	var neck_joint: Node3D
	var body_joint: Node3D
	var tail_joint: Node3D
	var legs: Array[Node3D] = []
	var feet: Array[Node3D] = []
	var lifted: bool = false
	var phase: float = 0.
	func set_lifted(value: bool) -> void:
		lifted=value
	## For swimming, broad alternating strokes; when suspended, smaller
	## asymmetric kicks and arched neck. The mouth root never translates.
	func pose(t: float, vigor: float) -> void:
		var v:=clampf(vigor,0.,1.)
		var a:=t*TAU*(.42+v*.65)+phase
		head_joint.rotation=Vector3(0.,sin(a*.42)*.07*v,0.04*sin(a*.6)*v)
		neck_joint.rotation=Vector3(0.,sin(a*.63)*.11*v,(.17 if lifted else .02)+.04*sin(a)*v)
		body_joint.rotation=Vector3(sin(a*.75)*(.06 if lifted else .09)*v, sin(a*.48)*.07*v,(.68 if lifted else .03)+.05*cos(a)*v)
		for i in legs.size():
			var side:=1. if i%2==0 else -1.
			var rear:=i>=2
			var cycle:=a+(PI if rear else 0.)+(PI if side<0. else 0.)
			legs[i].rotation=Vector3(side*(.18+.33*v*sin(cycle)),side*(.42 if lifted else .08)+side*(.18 if lifted else .42)*v*cos(cycle),(.20 if lifted else .03)*sin(cycle)*v)
			feet[i].rotation=Vector3(side*.19*v*sin(cycle-.60),side*.23*v*cos(cycle-.4),0.)
		tail_joint.rotation=Vector3(0.,.26*v*sin(a*.8-.4),(-.13 if lifted else 0.)+.08*v*cos(a))

const SPECIES:=["snapping_turtle","red_eared_slider","tracaja"]
const MIN_SIZE:=.20
const MAX_SIZE:=.40

static func _material(rough: float, gloss:=0.3)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.albedo_color=Color(.86,.86,.86)
	m.roughness=rough
	m.metallic=0.
	m.metallic_specular=gloss
	return m

static func _surface()->SurfaceTool:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s

static func _put(s:SurfaceTool,p:Vector3,n:Vector3,uv:Vector2,c:Color)->void:
	s.set_normal(n)
	s.set_uv(uv)
	s.set_color(c)
	s.add_vertex(p)

static func _mesh(s:SurfaceTool)->ArrayMesh:
	s.index()
	s.generate_tangents()
	return s.commit()

static func _node(parent:Node3D,nm:String,at:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new()
	n.name=nm
	n.position=at
	parent.add_child(n)
	return n

static func _add(parent:Node3D,nm:String,m:Mesh,mat:Material)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.name=nm
	n.mesh=m
	n.material_override=mat
	parent.add_child(n)
	return n

static func _skin(k:int,p:Vector3,u:float,a:float,phase:float,region:int)->Color:
	var olive:Color=[Color("665c43"),Color("304d37"),Color("484b38")][k]
	var fleck:=.80+.17*sin(u*31.+a*7.+phase)*sin(a*13.-u*16.)
	var c:=olive*fleck
	# Slider skin has narrow yellow longitudinal stripes, not red everywhere.
	if k==1:
		var stripe:=pow(.5+.5*cos(a*10.+.32*sin(u*7.)),12.)
		c=c.lerp(Color("d0b653"),stripe*.78)
	elif k==2:
		# Golden jaw and face markings (yellow-spotted Amazon river turtle).
		var spot:=pow(maxf(0.,sin(a*5.+phase)*sin(u*22.-phase)),8.)
		c=c.lerp(Color("c4ae55"),spot*.55 if region==0 else spot*.15)
	return c

## Generalized solid curved loft, both ends capped. Normals and winding
## follow actual tangent frames, without planes or alpha.
static func _loft(path:PackedVector3Array,ra:Array,rb:Array,sides:int,k:int,phase:float,region:int,flat_color:=Color(-1,-1,-1))->ArrayMesh:
	var s:=_surface()
	var rings:Array[PackedVector3Array]=[]
	var normals:Array[PackedVector3Array]=[]
	var old:=Vector3.UP
	for i in path.size():
		var axis:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var x:=old-axis*old.dot(axis)
		if x.length_squared()<1.e-8:
			x=axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.BACK)
		x=x.normalized();old=x
		var z:=axis.cross(x)
		var row:=PackedVector3Array();var ns:=PackedVector3Array()
		for j in sides:
			var a:=TAU*float(j)/sides
			var ruffle:=1.+(.022 if region<2 else .012)*sin(a*9.+phase+i*.9)
			row.append(path[i]+x*cos(a)*float(ra[i])*ruffle+z*sin(a)*float(rb[i])*ruffle)
			ns.append((x*cos(a)/float(ra[i])+z*sin(a)/float(rb[i])).normalized())
		rings.append(row);normals.append(ns)
	# Derive smooth normals from the actual curved/tapered loft, not
	# from an ideal tube axis. This keeps oblique jaw/limb caps sane.
	for i in rings.size():
		for j in sides:
			var around:=rings[i][(j+1)%sides]-rings[i][posmod(j-1,sides)]
			var along:=rings[mini(i+1,rings.size()-1)][j]-rings[maxi(i-1,0)][j]
			var n:=around.cross(along).normalized()
			if n.length_squared()>.5:normals[i][j]=n
	for i in path.size()-1:
		for j in sides:
			for q:int in [0,2,1,1,2,3]:
				var row:=i+(q>>1);var col:=j+(q&1)
				var u:=float(row)/float(path.size()-1)
				var a:=TAU*float(col)/sides
				var p:=rings[row][col%sides]
				var c:=flat_color if flat_color.r>=0. else _skin(k,p,u,a,phase,region)
				_put(s,p,normals[row][col%sides],Vector2(float(col)/sides,u),c)
	for e in [0,path.size()-1]:
		var axis:Vector3=(path[1]-path[0]).normalized() if e==0 else (path[e]-path[e-1]).normalized()
		var normal:Vector3=-axis if e==0 else axis
		var c:=flat_color if flat_color.r>=0. else _skin(k,path[e],float(e)/maxi(path.size()-1,1),0.,phase,region)
		for j in sides:
			_put(s,path[e],normal,Vector2(.5,.5),c)
			for col in ([j,(j+1)%sides] if e==0 else [(j+1)%sides,j]):
				_put(s,rings[e][col],normal,Vector2(.5+.5*cos(TAU*col/sides),.5+.5*sin(TAU*col/sides)),c)
	return _mesh(s)

## Subdivide anatomical ring stations, keeping distinct neck and leg
## bends but supplying true tessellation for rounded skin surfaces.
static func _smooth_loft(points:Array,ra:Array,rb:Array,steps:int,sides:int,k:int,phase:float,region:int,color:=Color(-1,-1,-1))->ArrayMesh:
	var path:=PackedVector3Array();var aa:=[];var bb:=[]
	for i in points.size()-1:
		for j in steps:
			var t:=float(j)/steps
			path.append(Vector3(points[i]).lerp(points[i+1],t))
			aa.append(lerpf(ra[i],ra[i+1],t));bb.append(lerpf(rb[i],rb[i+1],t))
	path.append(points.back());aa.append(ra.back());bb.append(rb.back())
	return _loft(path,aa,bb,sides,k,phase,region,color)

static func _scute(nx:float,nz:float,k:int,phase:float)->Vector2:
	var nearest:=INF;var second:=INF;var ident:=0.
	for idx in 13:
		var center:=Vector2.ZERO
		if idx<5:center=Vector2(-.78+idx*.39,0.)
		else:
			var j:=idx-5
			center=Vector2(-.59+(j%4)*.39,.58 if j>=4 else -.58)
		var d:=Vector2(nx,nz).distance_to(center)
		if d<nearest:
			second=nearest;nearest=d;ident=float(idx)
		elif d<second:second=d
	var r:=Vector2(nx,nz).length()
	var margin:=smoothstep(.78,.83,r)
	var edge:=1.-smoothstep(.012,.042,second-nearest)
	var ring:=1.-smoothstep(.012,.045,absf(r-.81))
	var radial:=pow(.5+.5*cos(atan2(nz,nx)*18.+.18*sin(nx*9.)),16.)*margin
	var growth:=pow(.5+.5*cos(nearest*TAU*12.+phase*.1),12.)
	var seam:=maxf(maxf(edge*(1.-margin),ring),radial)
	return Vector2(seam,growth*(1.-seam)+.10*sin(ident*2.8+phase))

static func _shell(l:float,k:int,phase:float)->ArrayMesh:
	var s:=_surface()
	var rows:Array[PackedVector3Array]=[]
	var normals:Array[PackedVector3Array]=[]
	var cols:Array[PackedColorArray]=[]
	var sides:=72
	var layers:=22
	var half_width:float=[.36,.335,.375][k]*l
	var height:float=[.265,.30,.36][k]*l
	var base:=.055*l
	var shell_col:Color=[Color("594d39"),Color("475438"),Color("514936")][k]
	for i in layers:
		var t:=float(i)/(layers-1)
		var y:=base+height*pow(t,.90)
		var radius:=maxf(.035,sqrt(maxf(0.,1.-pow(t,1.65))))
		var row:=PackedVector3Array();var ns:=PackedVector3Array();var cr:=PackedColorArray()
		for j in sides:
			var a:=TAU*float(j)/sides
			var nx:=cos(a)*radius;var nz:=sin(a)*radius
			var sc:=_scute(nx,nz,k,phase)
			var x:=-l*.5+nx*l*.5
			var z:=nz*half_width
			# Snapping turtle: serrated posterior marginal edge and three
			# distinctive longitudinal ridges; softer slider/tracaja dome.
			if k==0:
				var rear:=smoothstep(.25,.85,-nx)
				var serr:=pow(.5+.5*cos(a*24.),4.)*rear*(1.-t)
				x=clampf(x-l*.010*serr,-l,0.)
				z+=signf(z)*l*.018*serr
			var ridge:=0.
			if k==0:
				for r:float in [-.52,0.,.52]:
					ridge+=exp(-pow((nz-r)/.075,2.))*sin(t*PI)*(.45+.55*pow(.5+.5*cos(nx*PI*7.),2.))
			var yy:=y+l*(.018*ridge-.005*sc.x+.0018*sc.y)*sin(t*PI)
			row.append(Vector3(x,yy,z))
			ns.append(Vector3(cos(a)*(1.-t),.15+t*1.4,sin(a)*(1.-t)*1.2).normalized())
			var c:=shell_col*(.88+.13*sin(a*8.+phase)+.10*sc.y)
			c=c.lerp(Color("26291d"),sc.x*.6)
			# Name-species-characteristic lighter marginal bands and
			# slider's subdued yellow striping along scute growth markings.
			if k==1:c=c.lerp(Color("b3a65c"),sc.y*.22)
			if t<.10:c=c.lerp([Color("706047"),Color("b6a150"),Color("a08b55")][k],.62)
			cr.append(c)
		rows.append(row);normals.append(ns);cols.append(cr)
	for i in layers-1:
		for j in sides:
			for q:int in [0,1,2,1,3,2]:
				var r:=i+(q>>1);var c:=j+(q&1)
				_put(s,rows[r][c%sides],normals[r][c%sides],Vector2(float(c)/sides,float(r)/(layers-1)),cols[r][c%sides])
	for e in [0,layers-1]:
		var normal:=Vector3.DOWN if e==0 else Vector3.UP
		var center:=Vector3(-l*.5,base+height*pow(float(e)/(layers-1),.90),0.)
		for j in sides:
			_put(s,center,normal,Vector2(.5,.5),shell_col)
			for c in ([(j+1)%sides,j] if e==0 else [j,(j+1)%sides]):
				_put(s,rows[e][c],normal,Vector2(.5+.5*cos(c*TAU/sides),.5+.5*sin(c*TAU/sides)),cols[e][c])
	return _mesh(s)

static func _scaled(l:float,points:Array)->Array:
	var a:=[]
	for p:Vector3 in points:a.append(p*l)
	return a
static func _radii(l:float,r:Array)->Array:
	var a:=[]
	for q:float in r:a.append(q*l)
	return a

static func _tube(l:float,p:Array,ra:Array,rb:Array,steps:int,sides:int,k:int,phase:float,region:int,color:=Color(-1,-1,-1))->ArrayMesh:
	return _smooth_loft(_scaled(l,p),_radii(l,ra),_radii(l,rb),steps,sides,k,phase,region,color)

static func build(seed:int,size:float)->Node3D:
	if not is_finite(size) or size<MIN_SIZE or size>MAX_SIZE:
		push_error("Turtle.build: shell length must be 0.20–0.40 m")
		return null
	var k:=posmod(seed,3)
	var rng:=RandomNumberGenerator.new();rng.seed=seed
	var phase:=rng.randf_range(0.,TAU)
	var l:=size
	var rig:=TurtleRig.new()
	rig.name="BycatchTurtle_"+SPECIES[k]
	rig.species=SPECIES[k];rig.shell_length_m=l;rig.phase=phase
	rig.set_meta("species",SPECIES[k]);rig.set_meta("shell_length_m",l)
	rig.set_meta("variant",k);rig.set_meta("size",l)
	rig.set_meta("hook_axis",Vector3.RIGHT)
	var shell_m:=_material(.64 if k==0 else .58,.32)
	var skin_m:=_material(.84,.18)
	var belly_m:=_material(.71,.24)
	var eye_m:=_material(.21,.6)
	var head_len:float=[.235,.17,.185][k]
	var hw:float=[.103,.069,.075][k]
	var hh:float=[.086,.058,.064][k]
	rig.head_joint=_node(rig,"HeadJoint")
	var hook:=Marker3D.new();hook.name="Hook";rig.add_child(hook)
	# Broad biting beak of snapping turtle; rounded smaller slider
	# and yellow-spotted tracaja heads. Tip cap exactly at hook origin.
	var head:=_tube(l,[Vector3.ZERO,Vector3(-head_len*.20,0.,0.),Vector3(-head_len*.55,0.,0.),Vector3(-head_len*.86,0.,0.),Vector3(-head_len,0.,0.)],[.014,hh*.62,hh,hh*.76,.040],[.018,hw*.72,hw,hw*.84,.045],4,32,k,phase,0)
	_add(rig.head_joint,"Head",head,skin_m)
	# Actual upper/lower jaw shapes with mouth seam; both start behind
	# the stationary hook point, so the hook does not drift with pose.
	var jaw:=_tube(l,[Vector3(-.007,-.016,0.),Vector3(-head_len*.31,-hh*.57,0.),Vector3(-head_len*.65,-hh*.65,0.),Vector3(-head_len*.86,-hh*.46,0.)],[.006,.014,.016,.009],[.018,hw*.75,hw*.70,hw*.42],3,24,k,phase,0,Color("675f36") if k==0 else Color("b7a65f"))
	_add(rig.head_joint,"LowerJaw",jaw,skin_m)
	for side in [-1.,1.]:
		var sign_value:float=side
		var eye_at:=Vector3(-head_len*.48,hh*.44,sign_value*hw*.83)
		var eye:=_tube(l,[eye_at+Vector3(0.,0.,-sign_value*.005),eye_at,eye_at+Vector3(0.,0.,sign_value*.013),eye_at+Vector3(0.,0.,sign_value*.016)],[.011,.021,.017,.004],[.012,.022,.017,.004],3,20,k,phase,0,Color("15160f"))
		_add(rig.head_joint,"Eye"+str(sign_value),eye,eye_m)
		if k!=0:
			# Red-eared slider's actual postocular red oval skin scale;
			# tracaja's smaller paired yellow spots.
			var mark_len:float=.057 if k==1 else .031
			var mark_x:float=-head_len*.67
			var mark_y:float=hh*.38 if k==1 else hh*.55
			var mark_z:float=sign_value*hw*.87
			var mark_color:=Color("b13e2c") if k==1 else Color("deb64f")
			var mark:=_tube(l,[Vector3(mark_x+mark_len*.5,mark_y,mark_z*.97),Vector3(mark_x,mark_y,mark_z+sign_value*.007),Vector3(mark_x-mark_len*.5,mark_y*.75,mark_z*.95)],[.007,.015 if k==1 else .012,.005],[.003,.006,.003],3,16,k,phase,3,mark_color)
			_add(rig.head_joint,"PostocularMark"+str(sign_value),mark,skin_m)
	rig.neck_joint=_node(rig.head_joint,"NeckJoint",Vector3(-head_len*.88*l,0.,0.))
	var nl:float=[.20,.24,.19][k]
	var neck:=_tube(l,[Vector3(.015,0.,0.),Vector3(-nl*.30,-.012,0.),Vector3(-nl*.72,-.035,0.),Vector3(-nl,-.04,0.)],[.046,.052,.062,.072],[.047,.049,.058,.078],4,28,k,phase,0)
	_add(rig.neck_joint,"Neck",neck,skin_m)
	rig.body_joint=_node(rig.neck_joint,"BodyJoint",Vector3(-nl*l,-.04*l,0.))
	_add(rig.body_joint,"Carapace",_shell(l,k,phase),shell_m)
	var bw:float=[.16,.30,.33][k]
	var plastron:=_tube(l,[Vector3(-.016,.03,0.),Vector3(-.18,.028,0.),Vector3(-.50,.025,0.),Vector3(-.82,.028,0.),Vector3(-.985,.035,0.)],[.015,.034,.041,.032,.012],[.025,bw*.85,bw,bw*.85,.025],4,40,k,phase,3,[Color("8b7854"),Color("beaa65"),Color("c2ab6d")][k])
	_add(rig.body_joint,"Plastron",plastron,belly_m)
	for i in 4:
		var rear:=i>=2
		var side:=1. if i%2==0 else -1.
		var x:=-.78 if rear else -.19
		var width:float=[.36,.335,.375][k]
		var base:=Vector3(x,.02,side*width*.60)
		var leg:=_node(rig.body_joint,"LegJoint%d"%i,base*l)
		rig.legs.append(leg)
		var dz:=side*(.23 if rear else .25)
		var dx:=-.07 if rear else .045
		var upper:=_tube(l,[Vector3.ZERO,Vector3(dx*.4,-.019,dz*.35),Vector3(dx,-.048,dz*.76),Vector3(dx*1.15,-.055,dz)],[.062,.058,.045,.030],[.067,.060,.045,.034],4,24,k,phase+i,1)
		_add(leg,"Limb",upper,skin_m)
		var foot:=_node(leg,"FootJoint",Vector3(dx*1.15,-.055,dz)*l);rig.feet.append(foot)
		var reach:float=.15 if k==0 else .19
		var web:=_tube(l,[Vector3.ZERO,Vector3(dx*.15,-.002,side*.042),Vector3(dx*.3,-.012,side*.095),Vector3(dx*.5,-.018,side*reach)],[.027,.028,.018,.006],[.034,.074,.085,.018],4,24,k,phase+i,2)
		_add(foot,"WebbedFoot",web,skin_m)
		for toe in 5:
			var t:float=(toe-2.)*.025
			var start:=Vector3(t,-.009,side*(reach*.67))
			var tip:=Vector3(t*1.32+dx*.2,-.021,side*(reach+.037-absf(t)*.21))
			var digit:=_tube(l,[start,start.lerp(tip,.35)+Vector3(0,.004,0),start.lerp(tip,.72),tip],[.010,.011,.008,.003],[.011,.010,.007,.003],3,14,k,phase+toe,2)
			_add(foot,"Digit%d"%toe,digit,skin_m)
			var claw:=_tube(l,[tip.lerp(start,.10),tip+Vector3(0.,-.002,side*.014),tip+Vector3(0.,-.006,side*.025)],[.0045,.004,.0018],[.005,.0035,.0018],2,12,k,phase,3,Color("a79a75"))
			_add(foot,"Claw%d"%toe,claw,belly_m)
	rig.tail_joint=_node(rig.body_joint,"TailJoint",Vector3(-.94*l,.024*l,0.))
	var tl:float=[.92,.30,.24][k]
	var tail:=_tube(l,[Vector3.ZERO,Vector3(-tl*.24,.018,.0),Vector3(-tl*.50,.013,.018),Vector3(-tl*.77,.002,.018),Vector3(-tl,-.012,.008)],[.047,.037,.026,.014,.003],[.059,.041,.026,.014,.003],4,24,k,phase,2)
	_add(rig.tail_joint,"Tail",tail,skin_m)
	if k==0:
		# Raised saw-tooth keels on the snapper's long tail. Closed
		# tapered solid ridges, intentionally absent on other species.
		for j in 9:
			var u:=.10+float(j)*.075
			var x:=-tl*u
			var y:=lerpf(.045,.016,u)
			var z:=lerpf(0.,.014,u)
			var keel:=_tube(l,[Vector3(x+.019,y-.008,z),Vector3(x+.005,y+.008,z),Vector3(x-.012,y+.020*(1.-u),z),Vector3(x-.022,y-.003,z)],[.012,.011,.006,.004],[.014,.011,.006,.004],2,12,k,phase+j,3,Color("5b503c"))
			_add(rig.tail_joint,"TailKeel%d"%j,keel,shell_m)
	rig.pose(0.,.0)
	return rig
