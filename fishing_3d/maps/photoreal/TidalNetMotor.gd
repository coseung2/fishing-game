extends RefCounted
## Tidal-flat nets and motors. Only the supplied original pole attachments,
## boat-local frame and transom dimensions are used. No map RNG or collision.
const Shape=preload("res://maps/photoreal/TidalShape.gd")
const Mesher=preload("res://assets/AquariumMeshes.gd")
const Timber=preload("res://maps/photoreal/Timber.gd")

static func _coat(scan:String,tint:Color,params:Dictionary)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load("res://maps/photoreal/TidalCoat.gdshader")
	for pair in [["scan","_diff"],["scan_normal","_nor"],["scan_arm","_arm"]]:
		m.set_shader_parameter(pair[0],load("res://assets/photoreal/"+scan+pair[1]+".webp"))
	m.set_shader_parameter("tint",tint)
	for k in params: m.set_shader_parameter(k,params[k])
	return m

static func _cord(colour:Color)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=preload("res://maps/photoreal/TidalCord.gdshader")
	m.set_shader_parameter("base_color",colour)
	return m

# Closed tube, including finite-radius caps unless both ends lie in a knot. UV follows actual rope arc.
static func _tube(tool:SurfaceTool,path:Array,radii:Array,sides:int=6,tint:Color=Color.WHITE,capped:=true)->void:
	var rings:Array=[]
	var length:float=0.0
	var previous_u:=Vector3.ZERO
	for i in path.size():
		var p:Vector3=path[i]
		if i>0: length+=p.distance_to(path[i-1])
		var axis:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		if axis.length_squared()<.001: axis=Vector3.UP
		var u:Vector3=(previous_u-axis*axis.dot(previous_u)).normalized()
		if u.length_squared()<.01:u=axis.cross(Vector3.UP if absf(axis.y)<.91 else Vector3.BACK).normalized()
		previous_u=u
		var v:Vector3=axis.cross(u).normalized()
		var ring:Array=[]
		for s in sides:
			var a:float=TAU*s/sides
			var n:Vector3=u*cos(a)+v*sin(a)
			ring.append([p+n*float(radii[i]),n,Vector2(float(s)/sides,length)])
		rings.append(ring)
	for i in path.size()-1:
		for s in sides:
			var q:int=(s+1)%sides
			var quad:Array=[rings[i][s],rings[i][q],rings[i+1][q],rings[i+1][s]]
			for k in [0,2,1,0,3,2]:
				var vertex:Array=quad[k]
				var uv:Vector2=vertex[2]
				if q==0 and k in [1,2]: uv.x=1.0
				Mesher._vert(tool,vertex[0],vertex[1],uv,tint)
	if not capped: return
	var first:Vector3=(path[0]-path[1]).normalized()
	var last:Vector3=(path[-1]-path[-2]).normalized()
	for s in sides:
		var q:int=(s+1)%sides
		var a:float=TAU*s/sides
		var b:float=TAU*(s+1)/sides
		var ua:=Vector2(cos(a),sin(a))*.5+Vector2(.5,.5)
		var ub:=Vector2(cos(b),sin(b))*.5+Vector2(.5,.5)
		Mesher._vert(tool,path[0],first,Vector2(.5,.5),tint)
		Mesher._vert(tool,rings[0][s][0],first,ua,tint)
		Mesher._vert(tool,rings[0][q][0],first,ub,tint)
		Mesher._vert(tool,path[-1],last,Vector2(.5,.5),tint)
		Mesher._vert(tool,rings[-1][q][0],last,ub,tint)
		Mesher._vert(tool,rings[-1][s][0],last,ua,tint)

static func _line(tool:SurfaceTool,path:Array,r:float,sides:int=5,tint:Color=Color.WHITE)->void:
	var radii:Array=[]
	for _p in path: radii.append(r)
	_tube(tool,path,radii,sides,tint)


## Exact sampled crooked pole ring center, using Timber.pole's own path,
## steps and noise. Returns [world center, scaled ring radius] for a tie.
static func pole_attachment(lean:Vector3,pose:Transform3D,kind:int)->Array:
	var path:=PackedVector3Array([Vector3(0,-.45,0),Vector3(0,.5,0)+lean,Vector3(0,1.35,0)+lean*2.6+Vector3(lean.z,0,lean.x),Vector3(0,2.05,0)+lean*3.0])
	var noise:=FastNoiseLite.new()
	noise.seed=700+kind*11
	noise.frequency=.9
	var steps:int=maxi(4,int(Timber._long(path)/.12))
	var run:float=0.0
	var last:Vector3=path[0]
	var nearest:float=INF
	var point:Vector3=Vector3.ZERO
	var radius:float=.04
	for i in steps+1:
		var t:float=float(i)/steps
		var p:Vector3=Timber._along(path,t)
		var way:Vector3=(Timber._along(path,minf(t+.02,1.0))-Timber._along(path,maxf(t-.02,0.0))).normalized()
		var u:Vector3=way.cross(Vector3.UP if absf(way.y)<.92 else Vector3.BACK).normalized()
		var v:Vector3=way.cross(u).normalized()
		run+=p.distance_to(last)
		last=p
		var r:float=lerpf(.052,.030,t)*(1.0+noise.get_noise_1d(run*2.0)*.12)
		p+=(u*noise.get_noise_2d(run*.7,9.0)+v*noise.get_noise_2d(run*.7,40.0))*.052*.9
		if absf(p.y-1.06)<nearest:
			nearest=absf(p.y-1.06)
			point=pose*p
			radius=r*maxf(pose.basis.x.length(),pose.basis.z.length())+.004
	return [point,radius]

# Original attachments are top centers of the actual pole. Middle of the
# head-rope dips; the weighted foot follows actual mud, not a plane.
static func span_point(a:Vector3,b:Vector3,u:float,v:float,seed:int)->Vector3:
	var along:Vector3=b-a
	var across:Vector3=Vector3(along.z,0,-along.x).normalized()
	var sag:float=sin(PI*u)*(.14+.04*sin(seed*1.7))
	var top:Vector3=a.lerp(b,u)-Vector3.UP*sag
	var side:float=(.10*sin(u*TAU*2.1+seed)*sin(PI*u)+.035*sin(u*12.3+seed*2.0)*v)*v
	var foot:Vector3=top+across*side
	foot.y=Shape.height(foot.x,foot.z)+.006+.024*pow(maxf(0.0,sin(u*8.1+seed)),4.0)
	var p:Vector3=top.lerp(foot,v)
	p+=across*(.026*sin(u*19.0+v*4.2+seed)*sin(PI*v)*sin(PI*u))
	return p

static func _knotted(tool:SurfaceTool,p:Vector3,q:Vector3,r:float,tint:Color)->void:
	var delta:Vector3=q-p
	if delta.length_squared()<.0000001:return
	# A small knot thickens the junction without a visible bead.
	_tube(tool,[p,p+delta*.12,p+delta*.88,q],[r*1.55,r,r,r*1.55],4,tint,false)

static func _span(tool:SurfaceTool,entry:Array,near:bool)->void:
	var a:Vector3=entry[0];var b:Vector3=entry[1];var seed:int=entry[2]
	var nx:int=20 if near else 12
	var ny:int=10 if near else 6
	var top:Array=[];var foot:Array=[]
	var tint=Color(.88+.12*sin(seed*3.1),.96,.90)
	for i in nx+1:
		top.append(span_point(a,b,float(i)/nx,0.0,seed))
		foot.append(span_point(a,b,float(i)/nx,1.0,seed))
	_line(tool,top,.008,8,Color(.72,.79,.71))
	_line(tool,foot,.009,7,Color(.62,.64,.50))
	# Rhombic weave with an offset every second row. Junctions are explicit
	# thickened geometry at near LOD; the far mesh remains actual cords.
	for j in ny:
		var v:float=float(j)/ny
		var w:float=float(j+1)/ny
		for i in nx+1:
			var u:float=(float(i)+.5*float(j%2))/nx
			if u>1.0: continue
			var p:Vector3=span_point(a,b,u,v,seed)
			for s in [-1.0,1.0]:
				var t:float=u+s*.5/nx
				if t<0.0 or t>1.0:continue
				var q:Vector3=span_point(a,b,t,w,seed)
				if near: _knotted(tool,p,q,.0024,tint)
				else: _tube(tool,[p,q],[.0031,.0031],4,tint,false)
	# Ties around poles (actual world centers); loops encircle roughly 5cm
	# radius, both ends embedded into the head-rope itself.
	for end in 2:
		var anchor:Vector3=a if end==0 else b
		var radius:float=entry[3+end] if entry.size()>=5 else .051
		var level:float=.013 if end==0 else -.013
		var ring:Array=[]
		for k in 17:
			var t:float=TAU*k/16.0
			ring.append(anchor+Vector3(cos(t)*radius,level+(k/16.0-.5)*.014,sin(t)*radius))
		_line(tool,ring,.006,6,Color(.61,.66,.57))
		_line(tool,[anchor,anchor+Vector3(radius,level+.007,0)],.006,6)


## A swept, finite-thickness blade. Each cross section is a flattened
## rounded ellipse, not a single face; its normals follow blade curvature.
static func _ribbon(tool:SurfaceTool,path:Array,widths:Array,thickness:float,side:Vector3,tint:Color)->void:
	var rings:Array=[]
	for i in path.size():
		var p:Vector3=path[i]
		var axis:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u:Vector3=(side-axis*axis.dot(side)).normalized()
		if u.length_squared()<.01:u=axis.cross(Vector3.UP if absf(axis.y)<.91 else Vector3.BACK).normalized()
		var v:Vector3=axis.cross(u).normalized()
		var ring:Array=[]
		for k in 8:
			var a:float=TAU*k/8.0
			var n:Vector3=(u*cos(a)/maxf(float(widths[i]),.001)+v*sin(a)/thickness).normalized()
			ring.append([p+u*cos(a)*float(widths[i])+v*sin(a)*thickness,n,Vector2(float(k)/8.0,float(i)/maxi(1,path.size()-1))])
		rings.append(ring)
	for i in rings.size()-1:
		for k in 8:
			var q:int=(k+1)%8
			var quad:Array=[rings[i][k],rings[i][q],rings[i+1][q],rings[i+1][k]]
			for j in [0,2,1,0,3,2]:
				var a:Array=quad[j]
				Mesher._vert(tool,a[0],a[1],a[2],tint)
	for k in 8:
		var q:int=(k+1)%8
		var n0:Vector3=(path[0]-path[1]).normalized()
		var n1:Vector3=(path[-1]-path[-2]).normalized()
		for cap in [[0,k,q,n0],[-1,q,k,n1]]:
			Mesher._vert(tool,path[cap[0]],cap[3],Vector2(.5,.5),tint)
			Mesher._vert(tool,rings[cap[0]][cap[1]][0],cap[3],Vector2(cos(TAU*cap[1]/8.0),sin(TAU*cap[1]/8.0))*.5+Vector2(.5,.5),tint)
			Mesher._vert(tool,rings[cap[0]][cap[2]][0],cap[3],Vector2(cos(TAU*cap[2]/8.0),sin(TAU*cap[2]/8.0))*.5+Vector2(.5,.5),tint)

static func _algae(tool:SurfaceTool,entry:Array,near:bool)->void:
	var a:Vector3=entry[0];var b:Vector3=entry[1];var seed:int=entry[2]
	# Only occasional clusters; low tide exposes folded blades dragged under
	# the lead line and on mud. No vegetation placed in the open creek.
	for c in (3 if near else 1):
		var u:float=fposmod(sin(seed*43.1+c*13.7)*4375.13,1.0)*.86+.07
		var base:=span_point(a,b,u,1.0,seed)
		for k in (5 if near else 3):
			var a0:float=seed*2.1+c*.8+k*TAU/5.0
			var dir:=Vector3(cos(a0),0,sin(a0))
			var side:=dir.cross(Vector3.UP)
			var length:float=.12+.08*absf(sin(a0*4.0))
			var path:Array=[base,base+dir*length*.27+Vector3.UP*.045,base+dir*length*.68+Vector3.UP*.035,base+dir*length]
			for j in path.size():
				path[j].y=maxf(path[j].y,Shape.height(path[j].x,path[j].z)+.008)
			_ribbon(tool,path,[.006,.025,.017,.0015],.0022,side,Color(.71+.1*sin(k),.92,.48))

static func _centre(cell:Vector2i)->Vector3:
	return Vector3((cell.x+.5)*22.0,0,(cell.y+.5)*22.0)

## The mesh arrays of every cell, near then far.
static func _woven(cells:Dictionary)->Array:
	var out:Array=[]
	for cell in cells:
		var centre:=_centre(cell)
		for tier in 2:
			var tool:=Mesher.surface()
			for entry in cells[cell]:
				_span(tool,entry,tier==0)
			# Mesh coordinates are local to cell so visibility ranges evaluate
			# each cell rather than all at the world's origin.
			var arrays:=Mesher.finish(tool).surface_get_arrays(0)
			var pts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			for i in pts.size():pts[i]-=centre
			arrays[Mesh.ARRAY_VERTEX]=pts
			out.append(arrays)
	return out

## Each 22m cell is culled as a unit. Near-to-far geometry (not a card)
## shares exact anchors; distance fade disabled to avoid double depth.
static func spans(w,pairs:Array)->void:
	var cells:Dictionary={}
	for entry in pairs:
		var a:Vector3=entry[0]
		var cell:=Vector2i(floori(a.x/22.0),floori(a.z/22.0))
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(entry)
	var mat=_cord(Color("3b554b"))
	# Knotting every cord takes ten seconds, and always comes out the same.
	var woven:Array=w.keep("nets",_woven.bind(cells))
	var nth:=0
	for cell in cells:
		var centre:=_centre(cell)
		for tier in 2:
			var local_mesh:=ArrayMesh.new()
			local_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,woven[nth])
			nth+=1
			var n:=MeshInstance3D.new()
			n.name="TidalKnotNetNear" if tier==0 else "TidalKnotNetFar"
			n.mesh=local_mesh;n.material_override=mat;n.position=centre
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if tier==0:n.visibility_range_end=42.0
			else:n.visibility_range_begin=42.0
			w.add_child(n)

# Boat-local folded net bundle. Float lashing follows one head rope rather
# than random unsupported floats; layered woven meshes are openly visible.
static func _heap_point(u:float,v:float,layer:int)->Vector3:
	var x:float=(u-.5)*1.28
	var z:float=-2.0+(v-.5)*.93+.055*sin(u*9.4+layer)
	var dome:float=.065*sin(PI*u)*sin(PI*v)
	var fold:float=.025*(1.0+sin(v*TAU*4.0+u*5.5+layer))*sin(PI*u)
	return Vector3(x,.315+layer*.055+dome+fold,z)

static func gear(_w,root:Node3D)->void:
	var net:=Mesher.surface()
	var top:=Mesher.surface()
	var floats:=Mesher.surface()
	for layer in 3:
		var nx:int=18;var ny:int=14
		for j in ny:
			for i in nx+1:
				var u:float=(i+.5*(j%2))/nx
				if u>1.0:continue
				var p:=_heap_point(u,float(j)/ny,layer)
				for s in [-1.0,1.0]:
					var t:float=u+s*.5/nx
					if t<0.0 or t>1.0:continue
					var q:=_heap_point(t,float(j+1)/ny,layer)
					_knotted(net,p,q,.0027,Color(.76,.86,.72))
		var rope:Array=[]
		for i in 37:rope.append(_heap_point(float(i)/36,0.0 if layer%2==0 else 1.0,layer))
		_line(top,rope,.009,7)
		for i in 5:
			var p:Vector3=rope[2+i*8]
			var axis:=Vector3.RIGHT.rotated(Vector3.UP,.16*sin(i*2.1+layer))
			_tube(floats,[p-axis*.046,p-axis*.034+Vector3.UP*.035,p+Vector3.UP*.039,p+axis*.034+Vector3.UP*.035,p+axis*.046],[.009,.026,.031,.026,.009],12,Color(.8+.12*sin(i+layer),.82,.64))
	Timber.put(root,net,_cord(Color("48665a")))
	Timber.put(root,top,_cord(Color("6f7359")))
	Timber.put(root,floats,_coat("concrete_wall_007",Color("c8ba91"),{"painted":.93,"rough":.84,"shine":.16,"relief":.38}))

static func _piece(tool:SurfaceTool,tip:Transform3D,p:Vector3,size:Vector3,bevel:float)->void:
	Timber.piece(tool,tip*Transform3D(Basis.IDENTITY,p),size,bevel)

## Mount fixed to transom; all moving engine pieces follow same tip pose.
## Transom dimensions originate from the exact hull equations (stern frame).
static func outboard(_w,root:Node3D,at:Vector3,transom_top:float,transom_z:float)->void:
	var mount:=Mesher.surface()
	var metal:=_coat("rusty_metal_02",Color("727a7d"),{"painted":.82,"rough":.53,"shine":.37,"rust":.18,"relief":.72,"silt":.25,"silt_top":1.1})
	var black:=_coat("rusty_metal_02",Color("262b30"),{"painted":.97,"rough":.44,"shine":.38,"rust":.04,"relief":.25})
	var rubber:=_coat("rough_wood",Color("242725"),{"painted":1.0,"rough":.82,"shine":.10,"relief":.26})
	var pivot:=Vector3(at.x,transom_top-.095,transom_z+.145)
	for s in [-1.0,1.0]:
		var x:float=s*.085+at.x
		Timber.piece(mount,Transform3D(Basis(),Vector3(x,transom_top-.145,transom_z+.035)),Vector3(.065,.29,.065),.012)
		Timber.piece(mount,Transform3D(Basis(),Vector3(x,transom_top-.019,transom_z-.015)),Vector3(.065,.048,.155),.010)
		Timber.piece(mount,Transform3D(Basis(),Vector3(x,transom_top-.10,transom_z-.087)),Vector3(.065,.18,.04),.010)
		_tube(mount,[Vector3(x,transom_top-.13,transom_z-.16),Vector3(x,transom_top-.13,transom_z+.085)],[.012,.012],10)
		_tube(mount,[Vector3(x,transom_top-.13,transom_z-.125),Vector3(x,transom_top-.13,transom_z-.108)],[.035,.035],12)
		Timber.piece(mount,Transform3D(Basis(Vector3.RIGHT,-.20),pivot+Vector3(s*.092,-.075,-.025)),Vector3(.04,.24,.19),.013)
	_tube(mount,[pivot-Vector3.RIGHT*.15,pivot+Vector3.RIGHT*.15],[.024,.024],16)
	for s in [-1.0,1.0]:
		_tube(mount,[pivot+Vector3.RIGHT*s*.145,pivot+Vector3.RIGHT*s*.164],[.032,.030],12)
	Timber.put(root,mount,metal)
	var tip:=Transform3D(Basis(Vector3.RIGHT,-.78),pivot)
	var cowl:=Mesher.surface()
	_piece(cowl,tip,Vector3(0,.31,.12),Vector3(.31,.38,.47),.105)
	_piece(cowl,tip,Vector3(0,.105,.12),Vector3(.28,.06,.43),.022)
	_piece(cowl,tip,Vector3(0,.045,.12),Vector3(.24,.078,.36),.025)
	# Actual raised ventilation louvers, with a recessed seam.
	for i in 5:
		for s in [-1.0,1.0]:
			_piece(cowl,tip,Vector3(s*.151,.34+i*.023,-.035),Vector3(.013,.008,.125),.003)
	Timber.put(root,cowl,black)
	var leg:=Mesher.surface()
	_piece(leg,tip,Vector3(0,-.29,.125),Vector3(.115,.64,.23),.048)
	_piece(leg,tip,Vector3(0,-.57,.17),Vector3(.23,.029,.36),.011)
	# Forward-to-aft tapered gearcase: attached and rotated with the motor,
	# rather than emitting the old lathe at the world/boat origin.
	var pts:Array=[];var rad:Array=[.011,.034,.060,.061,.043,.029]
	for k in rad.size():pts.append(tip*Vector3(0,-.68,-.06+.076*k))
	_tube(leg,pts,rad,18)
	_piece(leg,tip,Vector3(0,-.765,.15),Vector3(.024,.19,.17),.010)
	var hub:=tip*Vector3(0,-.68,.365)
	var shaft_axis:=tip.basis*Vector3.BACK
	_tube(leg,[hub-shaft_axis*.055,hub+shaft_axis*.045,hub+shaft_axis*.065],[.028,.028,.018],16)
	# Three finite-thickness swept blades, fixed at the same hub axis.
	for i in 3:
		var turn:=tip.basis*Basis(Vector3.BACK,TAU*i/3.0)
		var p0:=hub+turn*Vector3(0,.023,-.015)
		var p1:=hub+turn*Vector3(.025,.075,.011)
		var p2:=hub+turn*Vector3(.04,.135,.023)
		_ribbon(leg,[p0,p1,p2],[.022,.037,.008],.004,turn*Vector3.RIGHT,Color.WHITE)
	Timber.put(root,leg,metal)
	var cable:=Mesher.surface()
	# A cable exits the cowl, arcs outside the clamp with generous bend
	# radius, clears the transom rim, then descends to the boat interior.
	# Avoid the previous tight reversal whose inside sweep self-crossed.
	_line(cable,motor_cable_path(at,transom_top,transom_z),.008,8)
	Timber.put(root,cable,rubber)

static func motor_cable_path(at:Vector3,transom_top:float,transom_z:float)->Array:
	var pivot:=Vector3(at.x,transom_top-.095,transom_z+.145)
	var tip:=Transform3D(Basis(Vector3.RIGHT,-.78),pivot)
	var start:=tip*Vector3(.095,.10,-.06)
	var high:=Vector3(.23,transom_top+.060,transom_z-.20)
	var first:=pivot+Vector3(.28,.05,.05)
	var second:=Vector3(.30,transom_top+.10,transom_z+.10)
	var end:=Vector3(.22,transom_top-.25,transom_z-.43)
	var after:=high+(high-second)*.36
	var before:=end+Vector3(-.015,.16,.07)
	var path:Array=[]
	for i in 17:
		path.append(start.bezier_interpolate(first,second,high,float(i)/16.0))
	for i in range(1,13):
		path.append(high.bezier_interpolate(after,before,end,float(i)/12.0))
	return path
