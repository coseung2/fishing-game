extends RefCounted
## Local Casimbu tracajá, actual 0.36m closed shell/body. No behaviour,
## motion RNG, collision, cast or root placement ownership in this module.
const WornStone := preload('res://maps/photoreal/WornStone.gd')
const RockKit=preload("res://maps/RockKit.gd")
const SHELL_LENGTH:=.36
const SHELL_HEIGHT:=.126
const SHELL_BASE:=.015
const TurtleFinish=preload("res://maps/photoreal/CasimbuTurtleFinish.gdshader")

static func _surface()->SurfaceTool:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);return st

static func _v(st:SurfaceTool,p:Vector3,n:Vector3,uv:Vector2,c:Color)->void:
	st.set_normal(n);st.set_uv(uv);st.set_color(c);st.add_vertex(p)

static func _finish(st:SurfaceTool)->ArrayMesh:
	st.index();st.generate_tangents();return st.commit()

## Closed ring loft with positive Godot clockwise winding. Radii are actual
## metres in two local axes. Every limb has a solid base/tip, no plate.
static func _loft(st:SurfaceTool,path:PackedVector3Array,rad_a:Array,rad_b:Array,sides:int,color:Color)->void:
	var rings:Array[PackedVector3Array]=[]
	var norms:Array[PackedVector3Array]=[]
	var old_x:=Vector3.RIGHT
	for i in path.size():
		var axis:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var x:=old_x-axis*old_x.dot(axis)
		if x.length_squared()<1.e-8:x=axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.UP)
		x=x.normalized();old_x=x
		var z:=axis.cross(x)
		var row:=PackedVector3Array();var ns:=PackedVector3Array()
		for k in sides:
			var a:=TAU*float(k)/sides
			row.append(path[i]+x*cos(a)*float(rad_a[i])+z*sin(a)*float(rad_b[i]))
			ns.append((x*cos(a)/float(rad_a[i])+z*sin(a)/float(rad_b[i])).normalized())
		rings.append(row);norms.append(ns)
	for i in path.size()-1:
		for k in sides:
			for c:int in [0,2,1,1,2,3]:
				var row:=i+(c>>1);var col:=k+(c&1)
				_v(st,rings[row][col%sides],norms[row][col%sides],Vector2(float(col)/sides,float(row)/maxi(1,path.size()-1)),color)
	for end in [0,path.size()-1]:
		var axis:Vector3=(path[1]-path[0]).normalized() if end==0 else (path[end]-path[end-1]).normalized()
		var normal:Vector3=-axis if end==0 else axis
		for k in sides:
			_v(st,path[end],normal,Vector2(.5,.5),color)
			for col in ([k,(k+1)%sides] if end==0 else [(k+1)%sides,k]):
				_v(st,rings[end][col],normal,Vector2(.5+.5*cos(TAU*col/sides),.5+.5*sin(TAU*col/sides)),color)

static func _shell()->ArrayMesh:
	var st:=_surface()
	var rings: Array[PackedVector3Array]=[]
	var normals: Array[PackedVector3Array]=[]
	var heights: Array[float]=[.015,.025,.043,.070,.099,.120,.136,.141]
	var widths: Array[float]=[.112,.124,.121,.111,.087,.055,.022,.006]
	var lengths: Array[float]=[.166,.180,.177,.162,.128,.081,.032,.009]
	var sides:=32
	# Marginal scutes are actual shallow relief rings and scallops; no smooth
	# flattened sphere. Colors follow scute anatomy and darker seams.
	for i in heights.size():
		var row:=PackedVector3Array();var ns:=PackedVector3Array()
		for k in sides:
			var a:=TAU*float(k)/sides
			var scallop:float=.002*sin(a*12.0)*exp(-float(i)*.65)
			var x:=cos(a)*widths[i]+cos(a)*scallop
			var z:=sin(a)*lengths[i]+sin(a)*scallop
			# preserve exact shell bounds: highest ring plane and max rim
			# cardinal points define .36m length, .126m carapace height.
			x=clampf(x,-.124,.124);z=clampf(z,-.180,.180)
			var y:float=heights[i]+(.0015*sin(a*6.0+float(i)*.6) if i>0 and i<heights.size()-1 else 0.)
			row.append(Vector3(x,y,z))
			var smooth:=float(i)/float(heights.size()-1)
			ns.append(Vector3(cos(a)*(1.-smooth)+cos(a)*.08,smooth*.9+.12,sin(a)*(1.-smooth)*.8).normalized())
		rings.append(row);normals.append(ns)
	for i in heights.size()-1:
		for k in sides:
			var seam:=i in [0,2,5] or k%8==0
			var color:=Color('4e5034') if seam else Color('72704b').lerp(Color('363d2b'),.30+.25*sin(float(k)*.7+float(i)))
			for c:int in [0,1,2,1,3,2]:
				# Ring orientation in x/z plane is -Y; opposite to generic
				# loft's X × Z=axis, hence reversed side ordering.
				var row:=i+(c>>1);var col:=k+(c&1)
				_v(st,rings[row][col%sides],normals[row][col%sides],Vector2(float(col)/sides,float(row)/7.),color)
	for end in [0,heights.size()-1]:
		var normal:=Vector3.DOWN if end==0 else Vector3.UP
		for k in sides:
			_v(st,Vector3(0,heights[end],0),normal,Vector2(.5,.5),Color('626344'))
			for col in ([(k+1)%sides,k] if end==0 else [k,(k+1)%sides]):
				_v(st,rings[end][col],normal,Vector2(.5+.5*cos(TAU*col/sides),.5+.5*sin(TAU*col/sides)),Color('5b5f3e'))
	return _finish(st)

static func geometry()->Dictionary:
	var result:={"carapace":_shell()}
	var pl:=_surface()
	_loft(pl,PackedVector3Array([Vector3(0,.010,.145),Vector3(0,.010,.08),Vector3(0,.010,-.08),Vector3(0,.010,-.145)]),[.007,.108,.108,.007],[.007,.010,.010,.007],16,Color('716b43'))
	result["plastron"]=_finish(pl)
	var head:=_surface()
	# Neck overlaps shell front; head and neck form one closed solid.
	_loft(head,PackedVector3Array([Vector3(0,.042,-.126),Vector3(0,.054,-.164),Vector3(0,.067,-.185),Vector3(0,.076,-.207),Vector3(0,.069,-.226)]),[.020,.023,.027,.028,.010],[.017,.019,.020,.021,.009],12,Color('596047'))
	result["head_neck"]=_finish(head)
	for rear:bool in [false,true]:
		for sign_value:float in [-1.,1.]:
			result[('hind' if rear else 'fore')+('_left' if sign_value<0 else '_right')]=_leg(rear,sign_value,0.)
	var tail:=_surface()
	_loft(tail,PackedVector3Array([Vector3(0,.024,.122),Vector3(.005,.030,.163),Vector3(.012,.030,.187),Vector3(.018,.025,.207)]),[.018,.013,.007,.0025],[.013,.010,.005,.002],10,Color('555b40'))
	result["tail"]=_finish(tail)
	# Small real yellow scales on the head, not floating spheres.
	for sign_value:float in [-1.,1.]:
		var dot:=_surface()
		_loft(dot,PackedVector3Array([Vector3(sign_value*.023,.073,-.196),Vector3(sign_value*.027,.077,-.202),Vector3(sign_value*.025,.074,-.209)]),[.004,.007,.003],[.003,.005,.002],8,Color('c9b24b'))
		result["head_mark_left" if sign_value<0 else "head_mark_right"]=_finish(dot)
	return result

## A bent limb remains a closed loft. The hip socket does not move; only
## knee, ankle and outer foot flex to the measured supporting rock.
static func _leg(rear:bool,sign_value:float,delta:float,tuck:=0.)->ArrayMesh:
	var limb:=_surface()
	var z:=.105 if rear else -.10
	var dz:=.020 if rear else -.039
	var reach:=0.0 if rear else .006
	_loft(limb,PackedVector3Array([Vector3(sign_value*.072,.030,z),Vector3(sign_value*(.105+reach*.25-tuck*.20),.018+delta*.35,z+dz*.35),Vector3(sign_value*(.136+reach*.75-tuck*.72),.010+delta*.83,z+dz),Vector3(sign_value*(.150+reach-tuck),.007+delta,z+dz*1.25)]),[.018,.021,.023,.012],[.014,.013,.009,.006],10,Color('535940'))
	return _finish(limb)

# Exact render geometry of the map's existing two basking boulders.
# Reuse same RockKit seed, variety transform and seated() branch; no RNG.
static func support_triangles(world,poses:Array)->PackedVector3Array:
	# Kept: reading the rocks' meshes waits for the renderer.
	return world.keep('turtle_support',_support_triangles.bind(world,poses))

static func _support_triangles(world,poses:Array)->PackedVector3Array:
	var out:=PackedVector3Array()
	if world.scanned and world.stone_scan!="":
		# The rock CasimbuRiffle.boulders draws for them.
		for i in poses.size():
			_append_triangles(out,WornStone.of(i%6),world.seated([WornStone.lie(poses[i])])[0])
	else:
		var rock:=SphereMesh.new();rock.radial_segments=8;rock.rings=4
		for xf:Transform3D in poses:_append_triangles(out,rock,xf)
	return out

static func _append_triangles(out:PackedVector3Array,mesh:Mesh,xf:Transform3D)->void:
	for i in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(i)
		var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		for q in ix:out.append(xf*p[q])

static func height_at(tri:PackedVector3Array,x:float,z:float)->float:
	var best:=-INF
	for i in range(0,tri.size(),3):
		var a:=tri[i];var b:=tri[i+1];var c:=tri[i+2]
		var u:=Vector2(b.x-a.x,b.z-a.z);var v:=Vector2(c.x-a.x,c.z-a.z)
		var denom:=u.cross(v)
		if absf(denom)<1.e-9:continue
		var d:=Vector2(x-a.x,z-a.z);var s:=d.cross(v)/denom;var t:=u.cross(d)/denom
		if s>=-1.e-5 and t>=-1.e-5 and s+t<=1.00001:
			best=maxf(best,a.y+s*(b.y-a.y)+t*(c.y-a.y))
	return best

## Crop exact supporting triangles conservatively, then fit a local tangent
## to the actual convex belly footprint. Do not translate the original root.
static func _local_triangles(support:PackedVector3Array,home:Vector3)->PackedVector3Array:
	var out:=PackedVector3Array()
	for i in range(0,support.size(),3):
		var a:=support[i];var b:=support[i+1];var c:=support[i+2]
		if minf(a.x,minf(b.x,c.x))>home.x+.6 or maxf(a.x,maxf(b.x,c.x))<home.x-.6:continue
		if minf(a.z,minf(b.z,c.z))>home.z+.6 or maxf(a.z,maxf(b.z,c.z))<home.z-.6:continue
		out.append(a);out.append(b);out.append(c)
	return out

# Exact triangle-bin index; every crossing triangle is entered into every
# intersecting XZ-cell AABB, so this is a pure acceleration, no approximation.
const FIT_CELL:=.06
static func _index(tri:PackedVector3Array)->Dictionary:
	var grid:={}
	for i in range(0,tri.size(),3):
		var a:=tri[i];var b:=tri[i+1];var c:=tri[i+2]
		var x0:=floori(minf(a.x,minf(b.x,c.x))/FIT_CELL);var x1:=floori(maxf(a.x,maxf(b.x,c.x))/FIT_CELL)
		var z0:=floori(minf(a.z,minf(b.z,c.z))/FIT_CELL);var z1:=floori(maxf(a.z,maxf(b.z,c.z))/FIT_CELL)
		for x in range(x0,x1+1):
			for z in range(z0,z1+1):
				var key:=Vector2i(x,z)
				var list:PackedVector3Array=grid.get(key,PackedVector3Array())
				list.append(a);list.append(b);list.append(c);grid[key]=list
	return grid

static func _indexed_height(grid:Dictionary,x:float,z:float)->float:
	return height_at(grid.get(Vector2i(floori(x/FIT_CELL),floori(z/FIT_CELL)),PackedVector3Array()),x,z)

static func _offsets(points:PackedVector3Array,home:Vector3,basis:Basis,grid:Dictionary)->Array[float]:
	var offsets:Array[float]=[]
	for v in points:
		var p:=home+basis*v
		var h:=_indexed_height(grid,p.x,p.z)
		if is_finite(h):offsets.append(h-p.y)
	return offsets

static func _fit_score(belly:PackedVector3Array,home:Vector3,rot:Basis,grid:Dictionary,pitch:float,roll:float)->Dictionary:
	var local:=Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,roll)
	var offsets:=_offsets(belly,home,rot*local,grid)
	if offsets.is_empty():return {"score":INF}
	offsets.sort()
	var top:float=offsets.back()
	var median:=top-offsets[(offsets.size()-1)/2]
	var gap:=top-offsets[0]
	var lost:=1.-float(offsets.size())/belly.size()
	return {"score":gap+median*1.6+maxf(0.,gap-.05)*4.+lost*.3+(absf(pitch)+absf(roll))*.002,"local":local,"offset":top+.001,"pitch":pitch,"roll":roll,"median_gap":median+.001,"max_gap":gap+.001,"hits":offsets.size()}

static func _fit(belly:PackedVector3Array,home:Vector3,rot:Basis,grid:Dictionary)->Dictionary:
	var best:=_fit_score(belly,home,rot,grid,0.,0.)
	# Real local pad curvature can favor a tangent up to 40 degrees. Search
	# both axes, not any fixed camera or per-turtle exception.
	for pi in range(-4,5):
		for ri in range(-4,5):
			var candidate:=_fit_score(belly,home,rot,grid,deg_to_rad(pi*10.),deg_to_rad(ri*10.))
			if candidate.score<best.score:best=candidate
	for step in [3.,1.]:
		var p:float=best.get("pitch",0.);var r:float=best.get("roll",0.)
		for pi in range(-2,3):
			for ri in range(-2,3):
				var candidate:=_fit_score(belly,home,rot,grid,clampf(p+deg_to_rad(pi*step),-.8,.8),clampf(r+deg_to_rad(ri*step),-.8,.8))
				if candidate.score<best.score:best=candidate
	return best

static func _leg_fit(rear:bool,sign_value:float,home:Vector3,basis:Basis,grid:Dictionary,delta:float,tuck:float)->Dictionary:
	var mesh:=_leg(rear,sign_value,delta,tuck)
	var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var all:=_offsets(vertices,home,basis,grid)
	var sole:=PackedVector3Array()
	for v in vertices:
		if absf(v.x)>.127-tuck:sole.append(v)
	var foot:=_offsets(sole,home,basis,grid)
	if all.is_empty() or foot.is_empty():return {"score":INF}
	var penetration:=maxf(0.,all.max())
	var foot_gap:float=-foot.max()
	var score:=penetration*120.+absf(foot_gap-.001)+absf(delta)*.05+tuck*.2
	return {"score":score,"mesh":mesh,"delta":delta,"tuck":tuck,"foot_gap":foot_gap,"max_penetration":penetration}

static func _seat_leg(rear:bool,sign_value:float,home:Vector3,basis:Basis,grid:Dictionary)->Dictionary:
	var best:={"score":INF}
	# Anatomical loft hip is fixed. Downward extension <=5cm; raised
	# fold <=6.5cm. Only obstructed feet fold inwards up to 4cm.
	for i in range(-10,14):
		var candidate:=_leg_fit(rear,sign_value,home,basis,grid,float(i)*.005,0.)
		if candidate.score<best.score:best=candidate
	if best.get("max_penetration",0.)>.0001:
		for tuck in [.01,.02,.03,.04]:
			for i in range(-2,14):
				var candidate:=_leg_fit(rear,sign_value,home,basis,grid,float(i)*.005,tuck)
				if candidate.score<best.score:best=candidate
	return best

## How one turtle rests on the rock: found by trying many poses, the same
## every time, and drawn on no random stream.
static func _rest(home:Vector3,yaw:float,support:PackedVector3Array)->Dictionary:
	var tri:=_local_triangles(support,home)
	var surface:=height_at(tri,home.x,home.z)
	var belly:=PackedVector3Array()
	for v:Vector3 in geometry()["plastron"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.y<=.011:belly.append(v)
	# A resting tracaja is a side-on silhouette from the bank, not a
	# round rock. Choose the nearest anatomical 3/4 orientation to
	# the existing motion heading. Only the child visual rotates;
	# actual root/home/slide path and RNG remain unchanged.
	var bank:=Vector3(17.3,2.22,0.)-home
	var facing:=atan2(-bank.x,-bank.z)
	var a:=wrapf(facing+deg_to_rad(60.)-yaw,-PI,PI)
	var b:=wrapf(facing-deg_to_rad(60.)-yaw,-PI,PI)
	var yaw_delta:=a if absf(a)<absf(b) else b
	var visual_rot:=Basis(Vector3.UP,yaw_delta)
	var rot:=Basis(Vector3.UP,yaw)
	var grid:=_index(tri)
	var fit:=_fit(belly,home,rot*visual_rot,grid)
	# A rock saddle can hide one entire side. If the nearest pose
	# spans more than 25mm of belly relief, try the opposite 3/4
	# side and retain it only when actual contact fit improves.
	if float(fit.get("max_gap",INF))>.025:
		var alternate:=b if yaw_delta==a else a
		var alternate_rot:=Basis(Vector3.UP,alternate)
		var alternate_fit:=_fit(belly,home,rot*alternate_rot,grid)
		if alternate_fit.score<fit.score:
			yaw_delta=alternate
			visual_rot=alternate_rot
			fit=alternate_fit
	var fitted:=fit.has("local")
	var basis:=Basis.IDENTITY
	var lift:=0.
	if fitted:
		basis=visual_rot*fit.local
		lift=fit.offset
	elif is_finite(surface):lift=surface-home.y+.001
	var legs:={}
	if fitted:
		for rear:bool in [false,true]:
			for sign_value:float in [-1.,1.]:
				var name:=('hind' if rear else 'fore')+('_left' if sign_value<0 else '_right')
				var leg:=_seat_leg(rear,sign_value,home+Vector3(0,lift,0),rot*basis,grid)
				if leg.has("mesh"):
					legs[name]={"rear":rear,"sign":sign_value,"delta":leg.delta,"tuck":leg.tuck,"foot_gap":leg.foot_gap,"max_penetration":leg.max_penetration}
	return {"surface":surface,"yaw_delta":yaw_delta,"basis":basis,"lift":lift,"legs":legs,
		"fit":{"pitch":fit.get("pitch",0.),"roll":fit.get("roll",0.),"median_gap":fit.get("median_gap",-1.),"max_gap":fit.get("max_gap",-1.)}}

static func build(world,root:Node3D,home:Vector3,yaw:float,support:PackedVector3Array)->void:
	var visual:=Node3D.new();visual.name="CasimbuTracajaBody"
	root.add_child(visual)
	var rest:Dictionary=world.keep('turtle_rest',func()->Dictionary: return _rest(home,yaw,support))
	var surface:float=rest.surface
	var yaw_delta:float=rest.yaw_delta
	visual.basis=rest.basis
	visual.position.y=rest.lift
	var meshes:=geometry()
	var leg_report:={}
	for name:String in rest.legs:
		var leg:Dictionary=rest.legs[name]
		meshes[name]=_leg(leg.rear,leg.sign,leg.delta,leg.tuck)
		leg_report[name]={"delta":leg.delta,"tuck":leg.tuck,"foot_gap":leg.foot_gap,"max_penetration":leg.max_penetration}
	var finishes:Array[ShaderMaterial]=[]
	for role in 4:
		var mat:=ShaderMaterial.new()
		mat.shader=TurtleFinish
		mat.set_shader_parameter("surface_role",role)
		finishes.append(mat)
	for name in meshes:
		var role:int=0 if name=="carapace" else (1 if name=="plastron" else (3 if name.begins_with("head_mark_") else 2))
		var node:=MeshInstance3D.new();node.name=name;node.mesh=meshes[name];node.material_override=finishes[role]
		visual.add_child(node)
	visual.set_meta("basking_yaw_offset",yaw_delta)
	visual.set_meta("support_height",surface)
	visual.set_meta("belly_offset",visual.position.y)
	visual.set_meta("shell_length_m",SHELL_LENGTH)
	visual.set_meta("shell_height_m",SHELL_HEIGHT)
	var rock_fit:Dictionary=rest.fit.duplicate()
	rock_fit["legs"]=leg_report
	visual.set_meta("rock_fit",rock_fit)
