extends RefCounted
## One closed cast armour unit. The four circles on the central convex body
## are actual shared edges, not four mutually penetrating open cylinders.
const SIDES:=20
const DIRECTIONS:=[Vector3.UP,Vector3(.943,-.333,0),Vector3(-.471,-.333,.816),Vector3(-.471,-.333,-.816)]

# Validated convex hull of the four exact planar 20-edge root rings
# (axis .36, radius .395). Coplanar ring caps excluded; 84 side triangles.
const CORE:=[Vector3i(47,20,46),Vector3i(74,39,20),Vector3i(26,41,25),Vector3i(40,26,27),Vector3i(40,41,26),Vector3i(21,46,20),Vector3i(38,76,37),Vector3i(77,37,76),Vector3i(73,20,47),Vector3i(73,74,20),Vector3i(61,16,60),Vector3i(14,62,63),Vector3i(14,63,13),Vector3i(79,60,34),Vector3i(79,34,35),Vector3i(79,35,78),Vector3i(33,34,60),Vector3i(10,53,54),Vector3i(10,67,53),Vector3i(45,46,21),Vector3i(24,43,23),Vector3i(42,25,41),Vector3i(42,24,25),Vector3i(42,43,24),Vector3i(75,76,38),Vector3i(75,38,39),Vector3i(75,39,74),Vector3i(36,37,77),Vector3i(36,77,78),Vector3i(36,78,35),Vector3i(15,62,14),Vector3i(15,61,62),Vector3i(15,16,61),Vector3i(12,65,11),Vector3i(66,11,65),Vector3i(66,10,11),Vector3i(66,67,10),Vector3i(64,13,63),Vector3i(64,12,13),Vector3i(64,65,12),Vector3i(58,59,5),Vector3i(58,5,6),Vector3i(58,6,57),Vector3i(3,40,27),Vector3i(17,60,16),Vector3i(17,33,60),Vector3i(7,57,6),Vector3i(9,10,54),Vector3i(9,54,55),Vector3i(9,55,8),Vector3i(22,45,21),Vector3i(44,23,43),Vector3i(44,22,23),Vector3i(44,45,22),Vector3i(4,5,59),Vector3i(4,59,40),Vector3i(4,40,3),Vector3i(56,57,7),Vector3i(56,7,8),Vector3i(56,8,55),Vector3i(48,72,73),Vector3i(48,73,47),Vector3i(50,69,70),Vector3i(50,51,69),Vector3i(71,48,49),Vector3i(71,72,48),Vector3i(71,49,50),Vector3i(71,50,70),Vector3i(68,52,53),Vector3i(68,53,67),Vector3i(68,51,52),Vector3i(68,69,51),Vector3i(3,27,28),Vector3i(3,28,2),Vector3i(19,30,31),Vector3i(19,0,30),Vector3i(19,31,32),Vector3i(19,32,18),Vector3i(17,32,33),Vector3i(17,18,32),Vector3i(29,30,0),Vector3i(29,0,1),Vector3i(29,2,28),Vector3i(29,1,2)]

static func _tri(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,expect:Vector3,group:int)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1.e-12:return
	tool.set_smooth_group(group)
	tool.add_vertex(a)
	tool.add_vertex(c if n.dot(expect)<0. else b)
	tool.add_vertex(b if n.dot(expect)<0. else c)

static func mesh(seed_value:int)->ArrayMesh:
	var core:=PackedVector3Array()
	var legs:Array=[]
	var ends:=[]
	var radii:=[.395,.388,.346,.308,.270,.235]
	var axial:=[.36,.49,.74,.94,1.095,1.155]
	for l in DIRECTIONS.size():
		var axis:Vector3=DIRECTIONS[l].normalized()
		var basis:=Basis(Quaternion(Vector3.UP,axis))
		var shortness:=.91+.09*(.5+.5*sin(seed_value*1.7+l*.91))
		var rows:Array=[]
		for j in axial.size():
			var t:float=.36+(axial[j]-.36)*shortness
			var ring:=PackedVector3Array()
			for k in SIDES:
				var a:=TAU*k/SIDES
				# Cast-in variations follow the mould, not a noisy clay surface.
				var r:float=radii[j]
				if j>0:r+=.004*sin(a*3.+l+seed_value)+.003*cos(a*5.+seed_value*.8)+.006*sin(seed_value*2.1+l*1.5+j)
				if j==axial.size()-1:r-=.018*smoothstep(.78,.98,sin(k*1.6+seed_value+l))
				var p:=basis*Vector3(cos(a)*r,t,sin(a)*r)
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
		for j in rows.size()-1:
			for k in SIDES:
				var q:=(k+1)%SIDES
				var a:Vector3=rows[j][k];var b:Vector3=rows[j+1][q];var c:Vector3=rows[j+1][k];var d:Vector3=rows[j][q]
				var center:=(a+b+c+d)*.25
				var expect:=center-axis*center.dot(axis)+axis*.12
				_tri(tool,a,b,c,expect,0 if j<4 else 1)
				_tri(tool,a,d,b,expect,0 if j<4 else 1)
		var cap:PackedVector3Array=rows[-1]
		for k in SIDES:
			_tri(tool,cap[k],cap[(k+1)%SIDES],ends[l],axis,2)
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
