extends RefCounted
const Mesher:=preload('res://assets/AquariumMeshes.gd')
const SHADE:=preload('res://maps/photoreal/CasimbuLeafBlades.gdshader')
static func ownership(seed_value:int,socket_index:int,bucket:int)->float:
	return .002+.992*float(posmod(seed_value*928371+socket_index*19349663+bucket*83492791+17,1009))/1008.
static func _leaf_face(st:SurfaceTool,p:Array[Vector3],uv:Array[Vector2],a:int,b:int,c:int,want:Vector3,radial:Vector3,open:float,own:float)->void:
	var normal:Vector3=(p[c]-p[a]).cross(p[b]-p[a]).normalized()
	var order:Array[int]=[a,b,c]
	if normal.dot(want)<0.:
		order=[a,c,b];normal=-normal
	var n:Vector3=(normal*.82+radial*.18).normalized()
	for i:int in order:Mesher._vert(st,p[i],n,uv[i],Color(open,.35+.65*uv[i].y,own,1.))
static func _blade(st:SurfaceTool,base:Vector3,d:Vector3,up:Vector3,span:float,width:float,phase:float,own:float,open:float,radial:Vector3,detail:bool)->void:
	d=d.normalized()
	var side:Vector3=d.cross(up)
	if side.length_squared()<.00001:side=d.cross(Vector3.RIGHT if absf(d.x)<.9 else Vector3.BACK)
	side=side.normalized();up=side.cross(d).normalized()
	var middle:Vector3=base+d*span*(.48+.06*sin(phase))
	var tip:Vector3=base+d*span+side*span*.075*sin(phase*1.2)-up*span*(.10+.08*cos(phase))
	var left:Vector3=middle-side*width*.5-up*width*(.14+.035*sin(phase))
	var right:Vector3=middle+side*width*(.45+.05*cos(phase*.7))-up*width*.16
	var ridge:Vector3=middle+up*span*.033
	var points:Array[Vector3]=[base,left,ridge,right,tip]
	var uv:Array[Vector2]=[Vector2(.5,0.),Vector2(0.,.48),Vector2(.5,.50),Vector2(1.,.53),Vector2(.5,1.)]
	if detail:
		_leaf_face(st,points,uv,0,1,2,up,radial,open,own);_leaf_face(st,points,uv,1,4,2,up,radial,open,own)
		_leaf_face(st,points,uv,4,3,2,up,radial,open,own);_leaf_face(st,points,uv,3,0,2,up,radial,open,own)
	else:
		_leaf_face(st,points,uv,0,1,4,up,radial,open,own);_leaf_face(st,points,uv,0,4,3,up,radial,open,own)
static func _twig_face(st:SurfaceTool,p:Array[Vector3],a:int,b:int,c:int,inside:Vector3,own:float,open:float)->void:
	var n:Vector3=(p[c]-p[a]).cross(p[b]-p[a]).normalized()
	var order:Array[int]=[a,b,c]
	if n.dot((p[a]+p[b]+p[c])/3.-inside)<0.:
		order=[a,c,b];n=-n
	for i:int in order:Mesher._vert(st,p[i],n,Vector2(float(i%2),1. if i==3 else 0.),Color(open,.30 if i!=3 else .65,own,0.))
static func _twig(st:SurfaceTool,base:Vector3,tip:Vector3,r:float,own:float,open:float)->void:
	var way:Vector3=(tip-base).normalized()
	var u:Vector3=way.cross(Vector3.UP if absf(way.y)<.92 else Vector3.RIGHT).normalized()
	var v:Vector3=way.cross(u).normalized()
	var p:Array[Vector3]=[]
	for i in 3:
		var a:float=TAU*i/3.
		p.append(base+r*(u*cos(a)+v*sin(a)))
	p.append(tip)
	var center:Vector3=(p[0]+p[1]+p[2]+p[3])*.25
	_twig_face(st,p,0,1,2,center,own,open)
	for i in 3:_twig_face(st,p,i,(i+1)%3,3,center,own,open)
static func mesh(sockets:Array,plant:String,metre:float,seed_value:int)->ArrayMesh:
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays(sockets,plant,metre,seed_value))
	return m
static func arrays(sockets:Array,plant:String,metre:float,seed_value:int)->Array:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value*3571+93911
	var lo:=Vector3.ONE*INF;var hi:Vector3=-lo
	for s:Dictionary in sockets:
		var pos:Vector3=s.position;lo=lo.min(pos);hi=hi.max(pos)
	var center:Vector3=(lo+hi)*.5;var radii:Vector3=((hi-lo)*.5+Vector3.ONE*metre*.6).max(Vector3.ONE*.001)
	var st:=Mesher.surface()
	for si in sockets.size():
		var s:Dictionary=sockets[si]
		var base:Vector3=s.position;var way:Vector3=s.direction.normalized()
		var axis:Vector3=way.cross(Vector3.UP if absf(way.y)<.92 else Vector3.RIGHT).normalized()
		var top:Vector3=axis.cross(way).normalized()
		var radial:Vector3=((base-center)/(radii*radii)).normalized()
		var open:float=clampf(.16+.84*smoothstep(.25,1.1,((base-center)/radii).length()),.16,1.)
		var mains:Array[Dictionary]=[]
		var first:float=rng.randf()*TAU
		for b in 4:
			var a:float=first+b*TAU/4.+rng.randf_range(-.32,.32)
			var d:Vector3=(way*rng.randf_range(.45,.85)+axis*cos(a)*.75+top*sin(a)*.75).normalized()
			var end:Vector3=base+d*metre*rng.randf_range(.24,.41)
			var own:float=ownership(seed_value,si,b*2)
			_twig(st,base,end,metre*.0095,own,open)
			mains.append({'tip':end,'way':d,'phase':a})
		var branch_count:int=20 if plant=='pinnate' else (16 if plant=='palmate' else 14)
		for b in branch_count:
			var m:Dictionary=mains[b%4]
			var main_way:Vector3=m.way
			var main_tip:Vector3=m.tip
			var u:Vector3=main_way.cross(Vector3.UP if absf(main_way.y)<.90 else Vector3.RIGHT).normalized()
			var v:Vector3=u.cross(main_way).normalized()
			var a:float=b*2.399963+float(m.phase)+rng.randf_range(-.25,.25)
			var d:Vector3=(main_way*rng.randf_range(.30,.73)+u*cos(a)*.79+v*sin(a)*.79).normalized()
			var tmain:float=clampf(.30+floori(b/4.)*.15+rng.randf_range(-.045,.065),.25,.92)
			var start:Vector3=base.lerp(main_tip,tmain)
			var length:float=metre*rng.randf_range(.34,.52) if plant=='pinnate' else (metre*rng.randf_range(.33,.52) if plant=='palmate' else metre*rng.randf_range(.29,.48))
			var end:Vector3=start+d*length
			var own:float=ownership(seed_value,si,b%8)
			_twig(st,start,end,metre*.0057,own,open)
			var across:Vector3=d.cross(Vector3.UP if absf(d.y)<.90 else Vector3.RIGHT).normalized()
			var normal:Vector3=across.cross(d).normalized()
			if plant=='pinnate':
				for j in 14:
					var t:float=.12+.80*(floori(j/2.)+.44)/7.
					var side:float=-1. if j%2 else 1.
					var direction:Vector3=(across*side*.86+d*(.35+.40*t)-normal*rng.randf_range(.04,.28)).normalized()
					var span:float=metre*rng.randf_range(.10,.16)*minf(1.,minf(.72+t*1.5,.64+(1.-t)*1.8))
					var leaf_up:Vector3=(normal+across*rng.randf_range(-.37,.37)).normalized()
					_blade(st,start.lerp(end,t),direction,leaf_up,span,span*rng.randf_range(.44,.58),rng.randf()*TAU,own,open,radial,false)
			elif plant=='palmate':
				for j in 13:
					var hub:Vector3=start.lerp(end,.56 if j<6 else .98)
					var count:int=6 if j<6 else 7
					var jj:int=j if j<6 else j-6
					var angle:float=(jj-(count-1)*.5)*(.48 if count==6 else .40)+rng.randf_range(-.11,.11)
					var direction:Vector3=(d*cos(angle)+across*sin(angle)-normal*rng.randf_range(.02,.25)).normalized()
					var span:float=metre*rng.randf_range(.17,.26)*(1.-.035*absf(jj-(count-1)*.5))
					var leaf_up:Vector3=(normal+across*rng.randf_range(-.48,.48)).normalized()
					_blade(st,hub,direction,leaf_up,span,span*rng.randf_range(.35,.43),rng.randf()*TAU,own,open,radial,b<8 and j==3)
			else:
				for j in 11:
					var t:float=clampf(.08+.86*j/10.+rng.randf_range(-.03,.03),.05,.99)
					var direction:Vector3=(d*rng.randf_range(.38,.78)+across*(-1. if j%2 else 1.)*rng.randf_range(.66,.96)+normal*rng.randf_range(-.42,.34)).normalized()
					var span:float=metre*rng.randf_range(.145,.240)
					var leaf_up:Vector3=(normal+across*rng.randf_range(-.66,.66)+d*rng.randf_range(-.31,.31)).normalized()
					_blade(st,start.lerp(end,t),direction,leaf_up,span,span*rng.randf_range(.49,.63),rng.randf()*TAU,own,open,radial,j in [5,10] or (b<6 and j==2))
	st.index();return st.commit_to_arrays()
static func skin(world,plant:String,reach:Vector4,tints:Array)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=SHADE
	m.set_shader_parameter('ranges',reach)
	var colors:Array=['39582c','728849'] if plant=='broad' else (['43632e','839650'] if plant=='pinnate' else ['405e30','758a42'])
	m.set_shader_parameter('dark_leaf',Color(colors[0]));m.set_shader_parameter('light_leaf',Color(colors[1]))
	m.set_shader_parameter('tint_a',Color(tints[0]));m.set_shader_parameter('tint_b',Color(tints[1]))
	return world.windy(m)

## Maximum actual map wind .35*0.72/0.40=.63 (rain); worst-case
## shader displacement <.54 m. Leave a full metre for conservative culling.
const WIND_PADDING:=1.0
