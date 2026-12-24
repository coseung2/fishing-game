extends RefCounted
## Casimbu-only rock shelf dress. Original boxes remain the sole colliders.
## In each original slab frame, every top point is ≤12mm below +size.y/2.
## The visible top perimeter is ≤15mm inside the walkable box's perimeter.
const FINISH=preload("res://maps/photoreal/CasimbuShelfRock.gdshader")
const SIDES:=12
const RING_COUNT:=SIDES*4
const TOP_DEPRESSION:=.012
const TOP_RECESS:=.010

static func _perimeter(size:Vector3)->Array[Vector2]:
	var p:Array[Vector2]=[]
	var x:=size.x*.5
	var z:=size.z*.5
	var corners:=[Vector2(-x,-z),Vector2(x,-z),Vector2(x,z),Vector2(-x,z)]
	for side in 4:
		for i in SIDES: p.append(corners[side].lerp(corners[(side+1)%4],float(i)/SIDES))
	return p

static func _top_noise(x:float,z:float,id:int)->float:
	return clampf(.005 + .003*sin(8.2*x+6.5*z+id*3.1) + .003*sin(15.4*z-10.1*x+id*4.2),0.0,TOP_DEPRESSION)

static func _top_point(p:Vector2,size:Vector3,id:int)->Vector3:
	var half:=Vector2(size.x,size.z)*.5
	var clipped:=p.clamp(-half+Vector2.ONE*TOP_RECESS,half-Vector2.ONE*TOP_RECESS)
	return Vector3(clipped.x,size.y*.5-_top_noise(clipped.x,clipped.y,id),clipped.y)

static func _layer_point(p:Vector2,size:Vector3,id:int,j:int,layer:int)->Vector3:
	var theta:=TAU*j/(RING_COUNT*2)
	var levels:=[0.0,.12,.23,.42,.49,.64,.79,.91,1.0]
	var depth:float=levels[layer]
	var half:=Vector2(size.x,size.z)*.5
	var away:=(p/half).normalized()
	var width:=[0.0,.038,-.074,.037,-.105,.045,-.082,.025,-.048]
	# Discontinuous short beds and weathered joints, not a continuous horizontal groove.
	var plane:=.42+.58*pow(.5+.5*sin(theta*5.0+id*1.9+layer*.72),1.5)
	var joint:=sin(theta*7.0+id*2.17+layer*.47)+.43*sin(theta*13.0+id+layer*.79)
	var erosion:=sin(theta*3.0+id*.91-layer*.36)
	var split:=pow(maxf(0.0,sin(theta*9.0+id*3.7+layer*.57)),15.0)
	var worn:=pow(maxf(0.0,sin(theta*17.0-id*1.8-layer*.93)),7.0)
	var shift:=clampf(float(width[layer])*plane+.032*joint+.032*erosion-.14*split-.032*worn,-.22,.048)
	var stagger:=size.y*(.024*sin(theta*3.0+id)+.018*sin(theta*11.0+layer*.5)+.012*sin(theta*17.0+layer*.8))*sin(PI*depth)
	# Recess the river-facing side, then occupy it with genuine rounded
	# overlapping masses, without extending beyond the collision footprint.
	var river_face:=smoothstep(.35,.94,-away.x)
	var tuck:=river_face*.18*sin(PI*depth)*(.80+.20*sin(theta*4.0+id))
	var q:=p+away*shift+Vector2(tuck,0)
	var y:=size.y*.5-size.y*depth+stagger
	if layer==levels.size()-1:y-=.025
	return Vector3(q.x,y,q.y)

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _band(st:SurfaceTool,a:Array,b:Array)->void:
	assert(a.size()==b.size())
	for j in a.size():
		var k:=(j+1)%a.size()
		_tri(st,a[j],b[j],b[k])
		_tri(st,a[j],b[k],a[k])

# Original contact rim is untouched, with a two-to-one closed transition.
static func _first_band(st:SurfaceTool,a:Array,b:Array)->void:
	assert(b.size()==a.size()*2)
	for j in a.size():
		var k:=(j+1)%a.size()
		var q:=j*2
		_tri(st,a[j],b[q],b[q+1])
		_tri(st,a[j],b[q+1],a[k])
		_tri(st,a[k],b[q+1],b[(q+2)%b.size()])

# Closed worn rock masses underneath the exact walkable support plane.
# Every mass remains inside the original box in XZ; radius is a real rounded
# corner arc, not texture stripes. Irregular overlap avoids a glued-on row.
static func _rounded_ring(c:Vector3,w:float,d:float,y:float,radius:float,scale:float,seed_value:int,band:int)->Array:
	var out:Array=[]
	for corner in 4:
		var a0:=float(corner)*PI*.5
		var sx:=signf(cos(a0+PI*.25))
		var sz:=signf(sin(a0+PI*.25))
		var cx:=sx*(w*.5-radius)
		var cz:=sz*(d*.5-radius)
		for k in 6:
			var a:=a0+float(k)*PI/10.0
			var noise:=1.0+.013*sin(a*7.0+seed_value*1.71+band*.31)
			out.append(c+Vector3((cx+cos(a)*radius)*scale*noise,y,(cz+sin(a)*radius)*scale*noise))
	return out

static func _cluster(st:SurfaceTool,size:Vector3,id:int)->void:
	var count:=clampi(roundi(size.z/0.90),3,6)
	var spacing:=size.z/float(count)
	for i in count:
		var w:=clampf(.67+.18*sin(i*1.91+id),.54,.85)
		var d:=minf(spacing*1.15,1.48)
		var z:=-size.z*.5+(float(i)+.5)*spacing+.035*sin(i*3.7+id)
		# Clamp overlaps at external bounds, not the internal joints.
		z=clampf(z,-size.z*.5+d*.54,size.z*.5-d*.54)
		var c:=Vector3(-size.x*.5+w*.55+.015,0.,z)
		var radius:=minf(minf(w,d)*.38,.11+.09*(.5+.5*sin(i*2.7+id*1.3)))
		var h:=size.y-.075-.022*(.5+.5*cos(i*3.0+id))
		var top:=size.y*.5-.035-.02*(.5+.5*sin(i*3.1+id))
		var cy:=top-h*.5
		var rings:Array=[]
		var scales:=[.64,.92,1.0,.97,.87,.51]
		var heights:=[1.0,.83,.43,0.0,-.54,-1.0]
		for band in scales.size():
			rings.append(_rounded_ring(c,w,d,cy+float(heights[band])*h*.5,radius,float(scales[band]),id*7+i,band))
		for band in range(rings.size()-1):
			st.set_smooth_group(20+i*8+band)
			_band(st,rings[band],rings[band+1])
		st.set_smooth_group(20+i*8+6)
		var upper:=c+Vector3.UP*(cy+h*.5)
		var lower:=c+Vector3.UP*(cy-h*.5)
		for j in rings[0].size():
			var k:int=(j+1)%rings[0].size()
			_tri(st,upper,rings[0][j],rings[0][k])
			_tri(st,lower,rings[-1][k],rings[-1][j])

static func mesh_for(size:Vector3,id:int)->ArrayMesh:
	var boundary:=_perimeter(size)
	var top:Array=[]
	for p in boundary: top.append(_top_point(p,size,id))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	# Top: 6 concentric rings tile the entire walkable shelf. Surface
	# micro-relief has real vertices without making the player stand inside rock.
	var last:Array=[]
	for r in range(1,7):
		var ring:Array=[]
		for p in boundary: ring.append(_top_point(p*(float(r)/6.0),size,id))
		if r==1:
			var center:=_top_point(Vector2.ZERO,size,id)
			for j in RING_COUNT: _tri(st,center,ring[j],ring[(j+1)%RING_COUNT])
		else:
			for j in RING_COUNT:
				var k:=(j+1)%RING_COUNT
				_tri(st,last[j],ring[j],ring[k])
				_tri(st,last[j],ring[k],last[k])
		last=ring
	assert(last==top)
	last=top
	var dense:Array[Vector2]=[]
	for j in RING_COUNT:
		dense.append(boundary[j])
		dense.append(boundary[j].lerp(boundary[(j+1)%RING_COUNT],.5))
	for layer in range(1,9):
		st.set_smooth_group(layer)
		var ring:Array=[]
		for j in dense.size():ring.append(_layer_point(dense[j],size,id,j,layer))
		if layer==1:_first_band(st,last,ring)
		else:_band(st,last,ring)
		last=ring
	st.set_smooth_group(9)
	var bottom:=Vector3(0,-size.y*.5-.025,0)
	for j in last.size():_tri(st,bottom,last[(j+1)%last.size()],last[j])
	_cluster(st,size,id)
	st.generate_normals()
	return st.commit()

static func _material(original:Material)->Material:
	if not original is ShaderMaterial: return original
	var src:=original as ShaderMaterial
	var albedo=src.get_shader_parameter("albedo_scan")
	var normal=src.get_shader_parameter("normal_scan")
	var arm=src.get_shader_parameter("arm_scan")
	if albedo==null or normal==null or arm==null: return original
	var m:=ShaderMaterial.new()
	m.shader=FINISH
	m.set_shader_parameter("albedo_scan",albedo)
	m.set_shader_parameter("normal_scan",normal)
	m.set_shader_parameter("arm_scan",arm)
	# Existing attributed CC0 weathered rock proxy; not a Xingu field scan.
	var secondary:=[['weather_albedo','diff',albedo],['weather_normal','nor',normal],['weather_arm','arm',arm]]
	for pair in secondary:
		var path:='res://assets/photoreal/seaside_rock_'+str(pair[1])+'.webp'
		var scan:Texture2D=load(path) if ResourceLoader.exists(path) else pair[2]
		m.set_shader_parameter(pair[0],scan)
	return m

static func replace_visual(world:Node3D,xf:Transform3D,size:Vector3,material:Material,id:int)->MeshInstance3D:
	var collision=world.solid_at(xf,size)
	# The original StaticBody3D transform/box shape are unchanged.
	collision.set_meta("footstep_surface","casimbu_rock")
	var m:=MeshInstance3D.new()
	m.name="CasimbuShelfRock%d"%id
	m.mesh=mesh_for(size,id)
	m.transform=xf
	m.material_override=_material(material)
	world.add_child(m)
	return m
