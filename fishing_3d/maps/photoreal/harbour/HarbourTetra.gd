extends RefCounted
## One closed cast armour unit. The four circles on the central convex body
## are actual shared edges, not four mutually penetrating open cylinders.
const SIDES:=20
const DIRECTIONS:=[Vector3.UP,Vector3(.943,-.333,0),Vector3(-.471,-.333,.816),Vector3(-.471,-.333,-.816)]

# Validated convex hull of the four exact planar 20-edge root rings
# (axis .36, radius .395). Coplanar ring caps excluded; 84 side triangles.
const CORE:=[Vector3i(47,20,46),Vector3i(74,39,20),Vector3i(26,41,25),Vector3i(40,26,27),Vector3i(40,41,26),Vector3i(21,46,20),Vector3i(38,76,37),Vector3i(77,37,76),Vector3i(73,20,47),Vector3i(73,74,20),Vector3i(61,16,60),Vector3i(14,62,63),Vector3i(14,63,13),Vector3i(79,60,34),Vector3i(79,34,35),Vector3i(79,35,78),Vector3i(33,34,60),Vector3i(10,53,54),Vector3i(10,67,53),Vector3i(45,46,21),Vector3i(24,43,23),Vector3i(42,25,41),Vector3i(42,24,25),Vector3i(42,43,24),Vector3i(75,76,38),Vector3i(75,38,39),Vector3i(75,39,74),Vector3i(36,37,77),Vector3i(36,77,78),Vector3i(36,78,35),Vector3i(15,62,14),Vector3i(15,61,62),Vector3i(15,16,61),Vector3i(12,65,11),Vector3i(66,11,65),Vector3i(66,10,11),Vector3i(66,67,10),Vector3i(64,13,63),Vector3i(64,12,13),Vector3i(64,65,12),Vector3i(58,59,5),Vector3i(58,5,6),Vector3i(58,6,57),Vector3i(3,40,27),Vector3i(17,60,16),Vector3i(17,33,60),Vector3i(7,57,6),Vector3i(9,10,54),Vector3i(9,54,55),Vector3i(9,55,8),Vector3i(22,45,21),Vector3i(44,23,43),Vector3i(44,22,23),Vector3i(44,45,22),Vector3i(4,5,59),Vector3i(4,59,40),Vector3i(4,40,3),Vector3i(56,57,7),Vector3i(56,7,8),Vector3i(56,8,55),Vector3i(48,72,73),Vector3i(48,73,47),Vector3i(50,69,70),Vector3i(50,51,69),Vector3i(71,48,49),Vector3i(71,72,48),Vector3i(71,49,50),Vector3i(71,50,70),Vector3i(68,52,53),Vector3i(68,53,67),Vector3i(68,51,52),Vector3i(68,69,51),Vector3i(3,27,28),Vector3i(3,28,2),Vector3i(19,30,31),Vector3i(19,0,30),Vector3i(19,31,32),Vector3i(19,32,18),Vector3i(17,32,33),Vector3i(17,18,32),Vector3i(29,30,0),Vector3i(29,0,1),Vector3i(29,2,28),Vector3i(29,1,2)]

static func _tri(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,expect:Vector3,group:int,shade:=1.)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1.e-12:return
	tool.set_smooth_group(group)
	tool.set_color(Color(shade,1. if shade>=.95 else .45,1.,1.))
	tool.add_vertex(a)
	tool.add_vertex(c if n.dot(expect)<0. else b)
	tool.add_vertex(b if n.dot(expect)<0. else c)

# Four interchangeable steel form shells meet along three longitudinal
# seams on each leg. A narrow casting flash is actual raised geometry, not
# painted stripes. Local blowholes and chipped sections recess into the cast.
static func _surface_slice(ring:PackedVector3Array,j:int,k:int,axis:Vector3,kind:int,phase:float)->Array[Vector3]:
	var a:Vector3=ring[k];var b:Vector3=ring[(k+1)%SIDES]
	var row:Array[Vector3]=[a]
	var active:bool=(kind==1 and j in [1,2,3,4]) or (kind==2 and j in [2,3,4])
	if active:
		var u:float=.50 if kind==1 else .49+.15*sin(phase+j*1.23)
		# A physical mould flash width in model metres, not fraction of a
		# tapering chord. Existing instance scale 1.455–1.669 makes 18–27 mm.
		var width:float=.0125+.0035*(.5+.5*sin(phase+k*.73+j*1.07))
		var half:float=width*.5/a.distance_to(b) if kind==1 else .047
		# Worn segments retain the same triangulation but return to the
		# actual casting plane: each longitudinal mould seam has a lost ridge.
		var worn_ring:=1+posmod(roundi(phase*113.)+k*7,4)
		var wear:float=0. if j==worn_ring else .55+.45*absf(sin(phase+j*1.37+k*.21))
		var rise:float=(.0009+.00045*absf(cos(phase+k*.89+j*.61)))*wear
		var depth:float=-rise if kind==1 else (.006+.004*absf(sin(phase+j*.9)))*(1. if j==3 else .65)
		for c in 3:
			var f:float=u+(c-1)*half
			var p:Vector3=a.lerp(b,f)
			var out:Vector3=(p-axis*p.dot(axis)).normalized()
			if c==1:p-=out*depth
			row.append(p)
	row.append(b);return row
static func _fracture_patch(tool:SurfaceTool,lo:Array[Vector3],hi:Array[Vector3],expect:Vector3,group:int,kind:int)->void:
	if lo.size()==hi.size():
		for i in lo.size()-1:
			var inside:bool=lo.size()==5 and i in [1,2]
			# Shallow flash has the surrounding panel's smoothing group and
			# exact same vertex colour / scanned material. Recessed cracks retain
			# their original independent fracture shading.
			var g:int=group+100 if inside and kind!=1 else group
			var shade:float=(.58 if kind==2 else .72) if inside and kind!=1 else 1.
			_tri(tool,lo[i],hi[i+1],hi[i],expect,g,shade)
			_tri(tool,lo[i],lo[i+1],hi[i+1],expect,g,shade)
	elif lo.size()==2:
		_tri(tool,lo[0],lo[1],hi[-1],expect,group)
		for i in hi.size()-1:_tri(tool,lo[0],hi[i+1],hi[i],expect,group+100 if i in [1,2] and kind!=1 else group,.70 if i in [1,2] and kind!=1 else 1.)
	else:
		_tri(tool,lo[0],hi[1],hi[0],expect,group)
		for i in lo.size()-1:_tri(tool,lo[i],lo[i+1],hi[1],expect,group+100 if i in [1,2] and kind!=1 else group,.70 if i in [1,2] and kind!=1 else 1.)

# Local air void in a mould panel: a small recessed pocket, not a
# stretched crack. External edges coincide with the ordinary quad.
static func _pore(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,expect:Vector3,group:int,phase:float)->void:
	var outer:Array[Vector3]=[a,b,c,d]
	var u:=.50+.11*sin(phase);var v:=.50+.12*cos(phase)
	var h:=.11+.025*absf(sin(phase*1.3))
	var ring:Array[Vector3]=[]
	for q:Vector2 in [Vector2(u-h,v-h*.60),Vector2(u+h,v-h*.60),Vector2(u+h,v+h*.60),Vector2(u-h,v+h*.60)]:
		ring.append(a.lerp(b,q.x).lerp(d.lerp(c,q.x),q.y))
	var center:=a.lerp(b,u).lerp(d.lerp(c,u),v)-expect.normalized()*.006
	for j in 4:
		var k:=(j+1)%4
		_tri(tool,outer[j],outer[k],ring[k],expect,group)
		_tri(tool,outer[j],ring[k],ring[j],expect,group)
		_tri(tool,ring[j],ring[k],center,expect,group+100,.72)

# Cap mask: continuous per-point rim damage, no triangle-wide R/AO shade.
# B=0 identifies cap for the spatial radial/noise mask; B=1 is existing body.
static func _cap_color(k:int,l:int,seed_value:int,variant:int)->Color:
	var chip_leg:int=posmod(seed_value+variant*3,4)
	var chipped:bool=variant>=1 and (l==chip_leg or (variant>=2 and l==(chip_leg+2)%4))
	var chip_col:int=posmod(seed_value*13+variant*7+l*11,SIDES)
	var damage:float=absf(float(posmod(k-chip_col+(SIDES>>1),SIDES))-SIDES*.5)
	var w:float=(1.-smoothstep(.25,2.2,damage)) if chipped else 0.
	return Color(1.,lerpf(1.,.46,w),0.,1.)

static func _cap_tri(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,expect:Vector3,ca:Color,cb:Color)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1.e-12:return
	tool.set_smooth_group(2)
	tool.set_color(ca);tool.add_vertex(a)
	if n.dot(expect)<0.:
		tool.set_color(Color(1.,1.,0.,1.));tool.add_vertex(c)
		tool.set_color(cb);tool.add_vertex(b)
	else:
		tool.set_color(cb);tool.add_vertex(b)
		tool.set_color(Color(1.,1.,0.,1.));tool.add_vertex(c)

static func mesh(seed_value:int,variant:int=0)->ArrayMesh:
	var core:=PackedVector3Array()
	var legs:Array=[]
	var ends:=[]
	# Fudo Tetra one-piece armour drawing, fig03, 2t: 2r=312 mm,
	# 2r'=426 mm, labelled l=1178 mm; cap/outer ratios .265/.362.
	# Center to end of axis is about 908 mm; at 1.155 nominal this
	# yields flat radius .198 and outer bevel radius .271.
	var radii:=[.395,.386,.348,.310,.271,.198]
	var axial:=[.36,.49,.74,.94,1.105,1.155]
	for l in DIRECTIONS.size():
		var axis:Vector3=DIRECTIONS[l].normalized()
		var basis:=Basis(Quaternion(Vector3.UP,axis))
		var shortness:=.91+.09*(.5+.5*sin(seed_value*1.7+l*.91))
		var rows:Array=[]
		var chip_leg:int=posmod(seed_value+variant*3,4)
		var chipped:bool=variant>=1 and (l==chip_leg or (variant>=2 and l==(chip_leg+2)%4))
		var chip_col:int=posmod(seed_value*13+variant*7+l*11,SIDES)
		for j in axial.size():
			var t:float=.36+(axial[j]-.36)*shortness
			var ring:=PackedVector3Array()
			for k in SIDES:
				var a:=TAU*k/SIDES
				# Cast-in variations follow the mould, not a noisy clay surface.
				var r:float=radii[j]
				if j>0:r+=.004*sin(a*3.+l+seed_value)+.003*cos(a*5.+seed_value*.8)+.006*sin(seed_value*2.1+l*1.5+j)
				if j>=axial.size()-2:
					# Broken arrises: outer bevel and cap contract on different
					# sectors. No whole-leg truncation or cylinder cap.
					var weather:float=smoothstep(.75,.98,sin(k*1.6+seed_value+l))
					r-=(.008 if j==4 else .012)*weather
				var depth:float=0.
				if chipped and j>=4:
					var delta:float=absf(float(posmod(k-chip_col+(SIDES>>1),SIDES))-SIDES*.5)
					var weight:float=1.-smoothstep(.25,2.2,delta)
					depth=(.026+.016*variant)*weight
					r-=depth*(.38 if j==4 else 1.)
				var at:float=t-depth*(.20 if j==4 else .60)
				var p:=basis*Vector3(cos(a)*r,at,sin(a)*r)
				ring.append(p)
				if j==0:core.append(p)
			rows.append(ring)
		legs.append(rows)
		ends.append(axis*(.36+(axial[-1]-.36)*shortness))
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f:Vector3i in CORE:
		var a:=core[f.x];var b:=core[f.y];var c:=core[f.z]
		_tri(tool,a,b,c,(a+b+c)/3.,0)
	for l in legs.size():
		var axis:Vector3=DIRECTIONS[l].normalized()
		var rows:Array=legs[l]
		var crack_leg:int=posmod(seed_value+variant*3,4)
		var fractured:bool=(variant>=1 and l==crack_leg) or (variant>=3 and l==(crack_leg+2)%4)
		var crack_col:int=posmod(seed_value*17+variant*9+l*5,SIDES)
		var phase:float=seed_value*1.37+variant*2.17+l*.73
		for j in rows.size()-1:
			for k in SIDES:
				var q:=(k+1)%SIDES
				var a:Vector3=rows[j][k];var b:Vector3=rows[j+1][q];var c:Vector3=rows[j+1][k];var d:Vector3=rows[j][q]
				var center:=(a+b+c+d)*.25
				var expect:=center-axis*center.dot(axis)+axis*.12
				var group:int=0 if j<4 else 1
				var mold_col:int=posmod(l*2+seed_value,7)
				var seam:bool=k in [mold_col,posmod(mold_col+7,SIDES),posmod(mold_col+13,SIDES)]
				var pore_col:int=posmod(seed_value*5+l*7+variant*3+4,SIDES)
				var crack:bool=fractured and k==crack_col
				var kind:int=2 if crack else 1 if seam else 0
				if kind>0 and j in [0,1,2,3,4]:
					var lo:Array[Vector3]=_surface_slice(rows[j],j,k,axis,kind,phase)
					var hi:Array[Vector3]=_surface_slice(rows[j+1],j+1,k,axis,kind,phase)
					_fracture_patch(tool,lo,hi,expect,group,kind)
				elif (k==pore_col and j==2) or (k==posmod(pore_col+9,SIDES) and j==3):
					_pore(tool,a,d,b,c,expect,group,phase+j+k)
				else:
					_tri(tool,a,b,c,expect,group);_tri(tool,a,d,b,expect,group)

		var cap:PackedVector3Array=rows[-1]
		for k in SIDES:
			var nxt:=(k+1)%SIDES
			_cap_tri(tool,cap[k],cap[nxt],ends[l],axis,_cap_color(k,l,seed_value,variant),_cap_color(nxt,l,seed_value,variant))
	tool.generate_normals()
	tool.index()
	return tool.commit()

static func material(tint:Color,seed_value:int)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourTetra.gdshader')
	m.set_shader_parameter('base_color',tint)
	m.set_shader_parameter('seed_value',float(seed_value))
	var scan:=preload('res://maps/Fidelity.gd').scan('concrete_wall_007')
	if not scan.is_empty():
		m.set_shader_parameter('detail_albedo',scan.albedo)
		m.set_shader_parameter('detail_normal',scan.normal)
		m.set_shader_parameter('detail_arm',scan.arm)
		m.set_shader_parameter('detail_mix',.85)
	return m

## The same unit modelled whole in Blender (tools/blender/tetrapod.py), struck and
## chipped: four of them, each near and far.
const MODEL:='res://assets/photoreal/boulders/harbour_tetrapod.glb'
const NEAR:=30.0
const CHUNK:=17.0
static var _worn:={}
static func worn(variant:int,near:bool)->Mesh:
	if _worn.is_empty() and ResourceLoader.exists(MODEL):
		var scene:Node=load(MODEL).instantiate()
		for m:MeshInstance3D in scene.find_children('*','MeshInstance3D',true,false):_worn[String(m.name)]=m.mesh
		scene.free()
	return _worn.get('tetrapod_%d_%s'%[variant,'near' if near else 'far'])

## Each stretch of the breakwater in its own batch, so that only the units
## somebody stands beside are drawn whole.
static func _stretches(world,poses:Array,styles:Array,variant:int,mat:Material,label:String)->void:
	var by:={}
	for i in poses.size():
		var c:=Vector2i(floori(poses[i].origin.x/CHUNK),floori(poses[i].origin.z/CHUNK))
		if not by.has(c):by[c]=[]
		by[c].append(i)
	for c:Vector2i in by:
		for near:bool in [true,false]:
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
			mm.mesh=worn(variant,near);mm.instance_count=by[c].size()
			var laid_poses: Array[Transform3D] = []
			for k in by[c].size():
				var pose: Transform3D = poses[by[c][k]]
				mm.set_instance_transform(k,pose);mm.set_instance_custom_data(k,styles[by[c][k]])
				if near: laid_poses.append(pose)
			var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.material_override=mat
			if near: preload("res://maps/WaterBlocks.gd").laid(node, laid_poses)
			node.name='%s_w%d_%d_%d_%s'%[label,variant,c.x,c.y,'near' if near else 'far']
			if near:node.visibility_range_end=NEAR
			else:node.visibility_range_begin=NEAR
			world.add_child(node)

## Deterministic local variation, same source world transforms and seed.
static func batch_variants(world,poses:Array,tint:Color,seed_value:int,label:String)->void:
	if preload("res://maps/photoreal/harbour/HarbourTetraWeathered.gd").batch_if_available(world, poses, material(tint, seed_value), seed_value, label):
		return
	var rng:=RandomNumberGenerator.new();rng.seed=919372+seed_value*2317
	var groups:Array=[[],[],[],[]];var styles:Array=[[],[],[],[]];var indices:Array=[[],[],[],[]]
	for i in poses.size():
		var shape:int=rng.randi_range(0,3)
		groups[shape].append(poses[i]);indices[shape].append(i)
		styles[shape].append(Color(rng.randf(),rng.randf(),rng.randf(),1.))
	var mat:=material(tint,seed_value)
	for k in 4:
		if groups[k].is_empty():continue
		if worn(k,true)!=null:
			_stretches(world,groups[k],styles[k],k,mat,label)
			continue
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
		mm.mesh=mesh(seed_value,k);mm.instance_count=groups[k].size()
		for i in groups[k].size():
			mm.set_instance_transform(i,groups[k][i]);mm.set_instance_custom_data(i,styles[k][i])
		var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.material_override=mat
		node.name=label if k==0 else label+'_v'+str(k)
		node.set_meta('source_poses',groups[k].duplicate());node.set_meta('source_indices',indices[k].duplicate());node.set_meta('source_custom',styles[k].duplicate());node.set_meta('source_base',label);node.set_meta('source_seed',seed_value);node.set_meta('tetra_variant',k)
		preload('res://maps/WaterBlocks.gd').laid(node, node.get_meta('source_poses'))
		world.add_child(node)
