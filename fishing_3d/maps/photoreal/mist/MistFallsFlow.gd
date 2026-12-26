extends RefCounted
## Biryong-type ordinary flow: one narrow water body, a rock-wetting finger,
## a brief lateral jet when a shelf intercepts it and a small plunge boil.
## +Z points out from this cliff. All coordinates come from the map-built grid.
## Build may run off-tree. No global RNG, collision, viewport, or frame callback.
const CELL := 0.25
const STEPS := 66
const SIDES := 18
const FLOW := preload("res://maps/photoreal/mist/FallsBody.gdshader")
const FINGER := preload("res://maps/photoreal/mist/FallsRunnel.gdshader")
const IMPACT := preload("res://maps/photoreal/mist/FallsBoil.gdshader")
const GRANITE := preload("res://maps/photoreal/mist/FallsGranite.gdshader")
const DROPS := preload("res://maps/photoreal/mist/FallsDrops.gdshader")
const DROP_FINISH := preload("res://maps/photoreal/mist/FallsDropFinish.gdshader")
const FIELD := preload("res://maps/photoreal/mist/falls_field.png")

class Hull:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var aux := PackedVector2Array()
	var tint := PackedColorArray()
	var indices := PackedInt32Array()

	func put(at: Vector3, normal: Vector3, coord: Vector2, data: Vector2, color := Color.WHITE) -> void:
		p.append(at)
		n.append(normal.normalized())
		uv.append(coord)
		aux.append(data)
		tint.append(color)

	func tri(a: int,b: int,c: int) -> void:
		var cross := (p[b]-p[a]).cross(p[c]-p[a])
		if cross.length_squared() < 1.0e-15: return
		if cross.dot(n[a]+n[b]+n[c]) > 0.0:
			indices.append_array(PackedInt32Array([a,c,b]))
		else:
			indices.append_array(PackedInt32Array([a,b,c]))

	func make() -> ArrayMesh:
		var out := ArrayMesh.new()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=p
		a[Mesh.ARRAY_NORMAL]=n
		a[Mesh.ARRAY_TEX_UV]=uv
		a[Mesh.ARRAY_TEX_UV2]=aux
		a[Mesh.ARRAY_COLOR]=tint
		a[Mesh.ARRAY_INDEX]=indices
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		return out

static func _material(shader: Shader, field: bool=true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=shader
	if field: mat.set_shader_parameter("flow_field",FIELD)
	return mat

static func _node(where:Node3D,label:String,shape:Mesh,skin:Material)->MeshInstance3D:
	var o:=MeshInstance3D.new()
	o.name=label
	o.mesh=shape
	o.material_override=skin
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	where.add_child(o)
	return o

static func _top(g:Dictionary,px:float,head:float)->float:
	var ix:=floori(px/CELL)
	for iy in range(ceili((head+.85)/CELL),-3,-1):
		if g.has(Vector2i(ix,iy)):return (iy+1)*CELL
	return head-.35

static func _raw(g:Dictionary,px:float,py:float)->float:
	return float(g.get(Vector2i(floori(px/CELL),floori(py/CELL)),-INF))

static func _wall(g:Dictionary,px:float,py:float,fallback:float)->float:
	# Cell maxima bound the actual slab triangulation. Neighbours cover the
	# seam between cells without making the entire face one far-Z plane.
	var z:float=-INF
	for dx:float in [-.095,0.0,.095]:
		for dy:float in [-.077,0.0,.077]:
			z=maxf(z,_raw(g,px+dx,py+dy))
	return z if is_finite(z) else fallback

static func _span(g:Dictionary,px:float,py:float,rad:float,fallback:float)->float:
	var z:=fallback
	for k in 7:
		z=maxf(z,_wall(g,px+rad*(k/3.0-1.0),py,fallback))
	return z

static func _mouth(g:Dictionary,xc:float,head:float)->float:
	# Prefer a low notch of usable width. The bank height alone would send
	# water through the front of the granite plates.
	var chosen:=xc
	var best:=INF
	for j in range(-10,11):
		var at:=xc+j*.13
		var tops:=PackedFloat32Array()
		for w:float in [-.38,-.17,0.0,.17,.38]:tops.append(_top(g,at+w,head))
		var mean:=0.0
		for h in tops:mean+=h*.2
		var cost:=0.
		var shoulder:float=tops[0]
		for h in tops:shoulder=maxf(shoulder,h)
		cost=.64*mean+.36*shoulder+.11*absf(at-xc)
		if cost<best:best=cost;chosen=at
	return chosen

static func _route(g:Dictionary,xc:float,fz:float,head:float)->Dictionary:
	var throat:=_mouth(g,xc,head)
	var lip_y:=clampf(_top(g,throat,head)+.045,head-1.6,head-.22)
	var lip_z:=_span(g,throat,lip_y-.24,.4,fz-1.2)+.09
	var pts:=PackedVector3Array()
	var radii:=PackedVector2Array()
	var depth:=PackedFloat32Array()
	var travel:=PackedFloat32Array()
	var kick:=PackedFloat32Array()
	var clock:=0.0
	# Carries the existing upper stream to the low cleft. The broad end
	# starts a few cm beneath the near edge of the upstream reach.
	for j in 18:
		var v:=j/18.0
		var smooth:=smoothstep(0.,1.,v)
		var at:=Vector3(lerpf(xc,throat,smooth)+sin(v*PI)*.11, lerpf(head-.174,lip_y,smoothstep(.13,1.,v)),lerpf(fz-7.43,lip_z,v))
		if j>0:clock+=pts[-1].distance_to(at)/lerpf(.95,1.8,v)
		pts.append(at)
		radii.append(Vector2(lerpf(2.7,.46,smoothstep(.03,.96,v)),lerpf(.012,.073,smooth)))
		depth.append(0.)
		travel.append(clock)
		kick.append(0.)
	var begin:=pts.size()
	var last_z:=lip_z
	var velocity:=.60
	var impulse:=0.
	var old_time:=0.
	var clip_heights:=PackedFloat32Array()
	for j in STEPS+1:
		var q:=float(j)/STEPS
		var h:float=lerpf(lip_y,-.08,q)
		var drop:=lip_y-h
		var t:float=(sqrt(1.05*1.05+19.62*drop)-1.05)/9.81
		var radius:float=.45-.104*smoothstep(0.,.32,q)+.153*smoothstep(.34,1.,q)
		radius*=1.+.038*sin(q*17.6+.9)+.031*sin(q*35.-.4)
		var thick:float=.076+.055*smoothstep(.1,.8,q)
		var at_x:=throat+.13*q+.09*sin(q*4.6)*q
		var frontier:=_span(g,at_x,h,radius+.055,fz-1.25)
		var next_front:=_span(g,at_x,h-.095,radius+.055,fz-1.25)
		var proposed:=last_z+velocity*(t-old_time)
		var safe:=maxf(frontier,lerpf(frontier,next_front,.55))+thick+.065
		var force:=maxf(safe-proposed,0.)
		var at_z:=maxf(proposed,safe)
		if j>0:
			impulse=maxf(impulse*.86,clampf(force*4.5,0.,1.))
			velocity=lerpf(velocity,.44+impulse*.54,.08)
		var at:=Vector3(at_x,h,at_z)
		if j==0:clock+=pts[-1].distance_to(at)/1.8
		pts.append(at)
		radii.append(Vector2(radius,thick))
		depth.append(drop/head)
		travel.append(clock+t)
		kick.append(impulse)
		clip_heights.append(force)
		last_z=at_z
		old_time=t
	# Strongest actual intercept below the first clear metre, not a fixed
	# ornamental split. No lateral jet when the face has no such shelf.
	var tap:=-1
	var score:=.018
	for j in range(ceili(STEPS*1.02/lip_y),int(STEPS*.81)):
		var f:float=clip_heights[j]
		if f>score:score=f;tap=begin+j
	return {"points":pts,"radii":radii,"depth":depth,"time":travel,"kick":kick,"tap":tap,
		"begin":begin,"throat":throat,"lip_y":lip_y,"lip_z":lip_z,"force":maxf(score if tap>=0 else 0.,0.)}

static func _tube(pts:PackedVector3Array,radii:PackedVector2Array,share:PackedFloat32Array,
		clock:PackedFloat32Array,hit:PackedFloat32Array,sides:int,kind:float,walls:Array=[],map_front:float=0.)->ArrayMesh:
	var pack:=Hull.new()
	for j in pts.size():
		var tangent:Vector3=(pts[mini(j+1,pts.size()-1)]-pts[maxi(0,j-1)]).normalized()
		var u:Vector3=(Vector3.RIGHT-tangent*tangent.x).normalized()
		var v:=tangent.cross(u).normalized()
		var step:=share[j]
		var angle:=.20*sin(step*7.+kind)*smoothstep(.08,.35,step)
		var east:=u*cos(angle)+v*sin(angle)
		var front:=v*cos(angle)-u*sin(angle)
		for i in sides+1:
			var a:=TAU*(float(i%sides)/sides)
			var cs:=cos(a)
			var sn:=sin(a)
			var temper:=smoothstep(.075,.54,step)
			# Irregular, shallow folded/lobed cross-section; the edge is a
			# genuine closed contour, not mesh strips facing the viewer.
			var lobes:=.045*sin(a*3.+step*12.)+.030*sin(a*5.-step*8.4)+.023*cos(a*2.+step*22.)
			var rx:=radii[j].x*(1.+temper*lobes)
			var rz:=radii[j].y*(1.+temper*(.19*sin(a*3.+step*8.7)+.09*cos(a*5.-step*19.)))
			var p:Vector3=pts[j]+east*(cs*rx)+front*(sn*rz)
			if kind==1.:
				# Fit both sides of the thin ribbon to the actual visible triangle
				# at each vertex (the coarse 25 cm envelope alone may hover).
				var wz:=_exact(walls,p.x,p.y,map_front,pts[j].z-.017)
				p.z=wz+.004+.022*(sn*.5+.5)
			var normal:Vector3=(east*(cs/maxf(rx,.004))+front*(sn/maxf(rz,.004))).normalized()
			pack.put(p,normal,Vector2(cs*rx+.08*sn,clock[j]),Vector2(step,kind),Color((cs*.5+.5),hit[j],sn*.5+.5,1))
			if j>0 and i>0:
				var k:=j*(sides+1)+i
				pack.tri(k-sides-2,k-1,k)
				pack.tri(k-sides-2,k,k-sides-1)
	# End rings terminate in upper reach/under pool. Cap them as real
	# volumes for bends and oblique play-camera views.
	for end:int in [0,pts.size()-1]:
		var axis:= (pts[0]-pts[1]).normalized() if end==0 else (pts[-1]-pts[-2]).normalized()
		var k:=pack.p.size()
		pack.put(pts[end],axis,Vector2(0,clock[end]),Vector2(share[end],kind))
		for i in sides:
			var aa:=end*(sides+1)+i
			pack.tri(k,aa,aa+1)
	return pack.make()

static func _exact(walls:Array,px:float,py:float,fz:float,fallback:float)->float:
	var z:float=-INF
	for wall:TriangleMesh in walls:
		var result:Dictionary=wall.intersect_segment(Vector3(px,py,fz+10.),Vector3(px,py,fz-13.))
		if not result.is_empty():
			var point:Vector3=result.position
			z=maxf(z,point.z)
	return z if is_finite(z) else fallback

static func _stone_finger(g:Dictionary,r:Dictionary,fz:float,walls:Array)->Dictionary:
	var points:=PackedVector3Array()
	var radii:=PackedVector2Array()
	var depth:=PackedFloat32Array()
	var tim:=PackedFloat32Array()
	var impulse:=PackedFloat32Array()
	var run:=0.
	var px:float=r.throat
	var mouth_y:float=r.lip_y
	# Starts on the shoulder of the same mouth, draws apart as a single
	# thread against the rock and drains into the same plunge (not 3 falls).
	for j in 49:
		var q:=j/48.0
		var h:=lerpf(mouth_y-.07,.13,q)
		var offset:=lerpf(-.31,-.78,smoothstep(.01,.31,q))-.18*sin(q*5.5)
		var x:=px+offset
		var w:=.052+.045*pow(sin(q*PI),2)+.024*smoothstep(.6,.83,q)
		var backup:=_wall(g,x,minf(h,_top(g,x,mouth_y)-.20),r.lip_z)
		var z:=_exact(walls,x,h,fz,_span(g,x,h,w,backup))+.017
		var p:=Vector3(x,h,z)
		if j>0:run+=p.distance_to(points[-1])/lerpf(1.4,4.6,q)
		points.append(p)
		radii.append(Vector2(w,.011+q*.012))
		depth.append(q)
		tim.append(run)
		impulse.append(0.)
	return {"points":points,"radii":radii,"depth":depth,"time":tim,"kick":impulse}

static func _intercept(r:Dictionary,film:Dictionary,walls:Array,fz:float)->Dictionary:
	if int(r.tap)>=0:
		var j:int=r.tap
		# Within the deflected part of the sheet pick the most projecting
		# actual granite triangle; the shelf emitter starts at its surface.
		var centre:Vector3=r.points[j]
		var extent:float=r.radii[j].x
		var nearest:float=-INF
		var p:=centre
		for iy:float in [-.045,0.,.045]:
			for k in 19:
				var px:=centre.x+extent*(k/9.-1.)
				var rz:=_exact(walls,px,centre.y+iy,fz,-INF)
				if rz>nearest:
					nearest=rz;p=Vector3(px,centre.y+iy,rz+.014)
		if is_finite(nearest):
			return {"point":p,"step":j,"force":r.force,"source":"main"}
	# The crest may throw the main body clean past the face. In that case
	# look at the actual attached finger, not an invented spray point in air.
	var fp:PackedVector3Array=film.points
	var best:=.040
	var pick:=-1
	for j in range(9,fp.size()-8):
		var lip:=fp[j].z-fp[j-2].z
		var recess:=fp[j].z-fp[j+2].z
		var score:=lip+.30*maxf(0.,recess)
		if score>best and lip>.032:
			best=score;pick=j
	if pick<0:return {}
	var points:PackedVector3Array=r.points
	var near:int=r.begin
	for j in range(r.begin,points.size()):
		if absf(points[j].y-fp[pick].y)<absf(points[near].y-fp[pick].y):near=j
	return {"point":fp[pick],"step":near,"force":best,"source":"wall"}

static func _shed(g:Dictionary,r:Dictionary,intercept:Dictionary)->Dictionary:
	if intercept.is_empty():return {}
	var pts:PackedVector3Array=r.points
	var j:int=intercept.step
	var count:=mini(23,pts.size()-1-j)
	if count<6:return {}
	var start:Vector3=intercept.point
	var sign_x:float=1. if start.x>=pts[j].x else -1.
	var p:=PackedVector3Array()
	var rad:=PackedVector2Array()
	var d:=PackedFloat32Array()
	var tt:=PackedFloat32Array()
	var hit:=PackedFloat32Array()
	for i in count+1:
		var v:=float(i)/count
		var k:=j+i
		var bell:=sin(v*PI)
		var w:=.019+.052*pow(bell,.7)
		var x:float=lerpf(start.x,pts[k].x+sign_x*float(r.radii[k].x)*.73,smoothstep(0.,1.,v))+sign_x*.19*bell
		var z:float=lerpf(start.z,pts[k].z,sqrt(v))+.07*bell
		if i>0:z=maxf(z,_span(g,x,pts[k].y,w,z-.35)+.038)
		p.append(Vector3(x,lerpf(start.y,pts[k].y,smoothstep(0.,.22,v)),z))
		rad.append(Vector2(w,.018+.029*bell))
		d.append(v)
		tt.append(r.time[k])
		hit.append(r.kick[k])
	return {"points":p,"radii":rad,"depth":d,"time":tt,"kick":hit}

static func _boil()->ArrayMesh:
	# One patch only. Undrawn areas are genuinely absent via the opaque
	# shader's crest discard; the map's pre-existing break_map is the base.
	var geo:=Hull.new()
	const SPOKES:=72
	const RINGS:=30
	for j in RINGS+1:
		var f:=float(j)/RINGS
		for i in SPOKES+1:
			var a:=TAU*float(i%SPOKES)/SPOKES
			var radius:=1.+.055*sin(3.*a-.7)+.04*sin(5.*a+.45)
			var x:=cos(a)*1.77*radius*f
			var z:=sin(a)*(2.68 if sin(a)>0. else 1.20)*radius*f
			geo.put(Vector3(x,-.005,z),Vector3.UP,Vector2(x,z),Vector2(f,0.))
			if i>0 and j>0:
				var k:=j*(SPOKES+1)+i
				geo.tri(k-SPOKES-2,k-1,k)
				geo.tri(k-SPOKES-2,k,k-SPOKES-1)
	return geo.make()

static func _drop_mesh()->ArrayMesh:
	var g:=Hull.new()
	var rings:=[Vector2(-1.,.05),Vector2(-.42,.88),Vector2(.24,1.),Vector2(.77,.59),Vector2(1.,.07)]
	for j in rings.size():
		for i in 7:
			var a:=TAU*(i%6)/6.
			var p:=Vector3(cos(a)*rings[j].y,rings[j].x,sin(a)*rings[j].y)
			g.put(p,Vector3(p.x,p.y*.6,p.z).normalized(),Vector2(i/6.,j/4.),Vector2.ZERO)
			if i>0 and j>0:
				var k:=j*7+i
				g.tri(k-8,k-1,k);g.tri(k-8,k,k-7)
	for end:int in [0,rings.size()-1]:
		var k:=g.p.size()
		var sign_y:float=-1. if end==0 else 1.
		g.put(Vector3(0.,sign_y,0.),Vector3.UP*sign_y,Vector2(.5,float(end)/(rings.size()-1)),Vector2.ZERO)
		for i in 6:g.tri(k,end*7+i,end*7+i+1)
	return g.make()

static func _spray(root:Node3D,foot:Vector3,ledge_hit:Vector3,with_hit:bool)->void:
	var p:=GPUParticles3D.new()
	p.name="MistCascade_Drops"
	p.position=foot
	p.amount=74
	p.lifetime=.92
	p.preprocess=.92
	p.fixed_fps=36
	p.interpolate=true
	p.local_coords=true
	p.use_fixed_seed=true
	p.seed=7042163
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	p.visibility_aabb=AABB(Vector3(-2.5,-.25,-2.5),Vector3(5.,maxf(2.6,ledge_hit.y-foot.y+2.2),6.))
	var process:=_material(DROPS,false)
	process.set_shader_parameter("shelf_source",ledge_hit-foot)
	process.set_shader_parameter("shelf_spray",1. if with_hit else 0.)
	p.process_material=process
	p.draw_pass_1=_drop_mesh()
	p.material_override=_material(DROP_FINISH,false)
	root.add_child(p)

static func _wet(face:MeshInstance3D,plates:MeshInstance3D,throat:float,lip_y:float,front_z:float)->void:
	if not (face.material_override is ShaderMaterial):return
	var old:=face.material_override as ShaderMaterial
	var m:=_material(GRANITE,false)
	for u in old.shader.get_shader_uniform_list():
		var key:StringName=u.name
		var arg:Variant=old.get_shader_parameter(key)
		if arg!=null:m.set_shader_parameter(key,arg)
	m.set_shader_parameter("spill_origin",Vector3(throat,lip_y,front_z))
	face.material_override=m
	plates.material_override=m

static func add(world:Node3D,g:Dictionary,xc:float,fz:float,head:float,face:MeshInstance3D,plates:MeshInstance3D)->Dictionary:
	var r:=_route(g,xc,fz,head)
	var group:=Node3D.new()
	group.name="MistFalls_R1"
	world.add_child(group)
	var main:=_node(group,"MistCascade_Main",_tube(r.points,r.radii,r.depth,r.time,r.kick,SIDES,0.),_material(FLOW))
	var walls:Array=[face.mesh.generate_triangle_mesh(),plates.mesh.generate_triangle_mesh()]
	var film:=_stone_finger(g,r,fz,walls)
	var finger:=_node(group,"MistCascade_Film",_tube(film.points,film.radii,film.depth,film.time,film.kick,10,1.,walls,fz),_material(FINGER))
	var intercept:=_intercept(r,film,walls,fz)
	var flake:=_shed(g,r,intercept)
	if not flake.is_empty():_node(group,"MistCascade_ShelfFork",_tube(flake.points,flake.radii,flake.depth,flake.time,flake.kick,10,2.),finger.material_override)
	var foot:Vector3=r.points[-1]
	foot.y=0.
	var pool:=_node(group,"MistCascade_Plunge",_boil(),_material(IMPACT))
	pool.position=foot
	var strike:Vector3=intercept.get("point",foot)
	_spray(group,foot,strike,not flake.is_empty())
	_wet(face,plates,r.throat,r.lip_y,r.lip_z)
	return {"foot":foot,"runnel_foot":film.points[-1],"throat":r.throat,"ledge_hit":strike,"has_hit":not flake.is_empty(),"intercept":intercept,"nodes":group,"main":main}
