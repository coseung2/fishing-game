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
	var theta:=TAU*j/RING_COUNT
	var levels:=[0.0,.12,.23,.42,.49,.64,.79,.91,1.0]
	var width:=[0.0,.038,-.074,.037,-.105,.045,-.082,.025,-.048]
	var depth:float=levels[layer]
	var half:=Vector2(size.x,size.z)*.5
	var away:=(p/half).normalized()
	# Continuity around corners, discontinuous beds in vertical cross-section.
	# Joints are individual to each rock, not stacked rectangular bevel rings.
	var joint:=sin(theta*7.0+float(id)*2.17)+.44*sin(theta*13.0+id+layer*.59)
	var weather:=sin(theta*3.0+id*.91-layer*.36)
	var chip:float=-.105*pow(maxf(0.0,sin(theta*5.0+id+layer*.8)),8.0)
	var shift:float=clampf(width[layer]+.026*joint+.036*weather+chip,-.155,.055)
	# Perimeter deformation changes in both horizontal directions as the
	# fracture descends; the narrow top contact edge is untouched.
	var q:=p+away*shift
	var y:=size.y*.5-size.y*depth
	y+=.018*sin(theta*3.0+float(id)+layer*.8)*sin(PI*depth)
	if layer==levels.size()-1: y-=.025
	return Vector3(q.x,y,q.y)

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _band(st:SurfaceTool,a:Array,b:Array)->void:
	for j in RING_COUNT:
		var k:=(j+1)%RING_COUNT
		# Clockwise seen from the visible outer face.
		_tri(st,a[j],b[j],b[k])
		_tri(st,a[j],b[k],a[k])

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
	# Fractured side beds with alternating ledges, erosion slots and varied
	# chipped corners under the edge. Smooth only within each band.
	for layer in range(1,9):
		var ring:Array=[]
		for j in RING_COUNT: ring.append(_layer_point(boundary[j],size,id,j,layer))
		st.set_smooth_group(layer)
		_band(st,last,ring)
		last=ring
	st.set_smooth_group(9)
	var bottom:=Vector3(0,-size.y*.5-.025,0)
	for j in RING_COUNT: _tri(st,bottom,last[(j+1)%RING_COUNT],last[j])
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
