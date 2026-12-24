extends RefCounted
## A single vertical-lift sluice: gate leaf, guided bearings and one screw.
## Original concrete, deck, safety rails and collision stay in TidalWorks.
const Mesher := preload('res://assets/AquariumMeshes.gd')
const Timber := preload('res://maps/photoreal/Timber.gd')
const COAT := preload('res://maps/photoreal/TidalSluiceCoat.gdshader')
const TOP := 1.1
const GATE_Z := 25.62
const SHAFT_Z := 25.60
const GATE_WIDTH := 5.5
const GATE_HEIGHT := 2.36
const AXIS := Vector3(0,TOP+3.23,SHAFT_Z)
const GUIDE_X := 2.50
const DECK_TOP := TOP+2.91

static func _coat(scan: String, tint: Color, settings: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = COAT
	for pair in [['scan','_diff'],['scan_normal','_nor'],['scan_arm','_arm']]:
		m.set_shader_parameter(pair[0],load('res://assets/photoreal/'+scan+pair[1]+'.webp'))
	m.set_shader_parameter('tint',tint)
	for k in settings: m.set_shader_parameter(k,settings[k])
	return m

## Replaces ONLY the original sluice walls material (not the dike).
static func concrete() -> ShaderMaterial:
	return _coat('concrete_wall_006',Color('90949a'),{'gate_concrete':true,'scale':.42,'painted':.72,'panels':1.8,'weed_top':.34,'silt':.55,'silt_top':.62,'rough':.95,'shine':.16,'relief':1.4})

static func _steel(colour: Color, rust: float, paint: float, scale: float = 1.5) -> ShaderMaterial:
	return _coat('rusty_metal_02',colour,{'scale':scale,'painted':paint,'metal':.82,'rust':rust,'rough':.62,'shine':.33,'relief':.60,'weed_top':0.0})

static func _piece(st: SurfaceTool, p: Vector3, s: Vector3, bevel: float = .003) -> void:
	Timber.piece(st,Transform3D(Basis.IDENTITY,p),s,bevel)

## Clockwise winding in Godot, checked against the outward normals.
static func _tri(st: SurfaceTool, p: Array, n: Array, uv: Array) -> void:
	var a: Vector3 = p[1]-p[0]
	var b: Vector3 = p[2]-p[0]
	var normal: Vector3 = n[0]+n[1]+n[2]
	if a.cross(b).dot(normal)>0.0:
		for j in [0,2,1]: Mesher._vert(st,p[j],n[j],uv[j])
	else:
		for j in [0,1,2]: Mesher._vert(st,p[j],n[j],uv[j])

## Closed, bevel-profile turned part; avoids zero-radius/repeated ring
## poles, and caps every bolt, pin, wheel axle and drive casing.
static func _turn(st: SurfaceTool, p: Vector3, axis: Vector3, profile: Array, sides: int = 16) -> void:
	var a := axis.normalized()
	var u := a.cross(Vector3.UP if absf(a.y)<.92 else Vector3.BACK).normalized()
	var v := a.cross(u)
	for row in range(profile.size()-1):
		var l: Vector2 = profile[row]
		var h: Vector2 = profile[row+1]
		var slope := Vector2(h.y-l.y,l.x-h.x).normalized()
		for i in sides:
			var r0 := u*cos(TAU*i/sides)+v*sin(TAU*i/sides)
			var r1 := u*cos(TAU*(i+1)/sides)+v*sin(TAU*(i+1)/sides)
			var q := [p+a*l.y+r0*l.x,p+a*l.y+r1*l.x,p+a*h.y+r1*h.x,p+a*h.y+r0*h.x]
			var n := [(r0*slope.x+a*slope.y).normalized(),(r1*slope.x+a*slope.y).normalized(),(r1*slope.x+a*slope.y).normalized(),(r0*slope.x+a*slope.y).normalized()]
			var uv := [Vector2(float(i)/sides,l.y),Vector2(float(i+1)/sides,l.y),Vector2(float(i+1)/sides,h.y),Vector2(float(i)/sides,h.y)]
			_tri(st,[q[0],q[1],q[2]],[n[0],n[1],n[2]],[uv[0],uv[1],uv[2]])
			_tri(st,[q[0],q[2],q[3]],[n[0],n[2],n[3]],[uv[0],uv[2],uv[3]])
	for end in [0,profile.size()-1]:
		var r: Vector2 = profile[end]
		var center := p+a*r.y
		var n := -a if end==0 else a
		for i in sides:
			var q0 := u*cos(TAU*i/sides)+v*sin(TAU*i/sides)
			var q1 := u*cos(TAU*(i+1)/sides)+v*sin(TAU*(i+1)/sides)
			_tri(st,[center,center+r.x*q0,center+r.x*q1],[n,n,n],[Vector2.ZERO,Vector2(cos(TAU*i/sides),sin(TAU*i/sides))*r.x,Vector2(cos(TAU*(i+1)/sides),sin(TAU*(i+1)/sides))*r.x])

static func _bolt(st: SurfaceTool,p: Vector3,axis: Vector3,rad: float=.018) -> void:
	_turn(st,p,axis,[Vector2(rad*1.35,0),Vector2(rad*1.35,.005),Vector2(rad*1.21,.007)],12)
	_turn(st,p+axis*.007,axis,[Vector2(rad,.0),Vector2(rad,.014),Vector2(rad*.84,.018)],6)

## Closed annular handwheel with true round section, axis X.
static func _ring(st: SurfaceTool,c: Vector3,r: float,wire: float) -> void:
	var nseg:=40
	var sides:=10
	for i in nseg:
		for j in sides:
			var p: Array=[]
			var n: Array=[]
			var uv: Array=[]
			for ij in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,j+1),Vector2i(i,j+1)]:
				var theta: float=TAU*ij.x/nseg
				var phi: float=TAU*ij.y/sides
				var outward:=Vector3(0,cos(theta),sin(theta))
				var normal:=outward*cos(phi)+Vector3.RIGHT*sin(phi)
				p.append(c+outward*r+normal*wire)
				n.append(normal)
				uv.append(Vector2(float(ij.x)/nseg,float(ij.y)/sides))
			_tri(st,[p[0],p[1],p[2]],[n[0],n[1],n[2]],[uv[0],uv[1],uv[2]])
			_tri(st,[p[0],p[2],p[3]],[n[0],n[2],n[3]],[uv[0],uv[2],uv[3]])

## Thread ridge in continuous helical mesh, capped at both ends.
static func _thread(st: SurfaceTool,p: Vector3,rad: float,length: float,pitch: float) -> void:
	var count:=ceili(length/pitch*12.0)
	var rows: Array=[]
	for i in count+1:
		var t:=float(i)/count
		var turn:=TAU*t*length/pitch
		var radial:=Vector3(cos(turn),0,sin(turn))
		var tangent: Vector3 = (Vector3(-sin(turn),0,cos(turn))*TAU*rad/pitch+Vector3.UP).normalized()
		var side:=tangent.cross(radial).normalized()
		var row: Array=[]
		for j in 6:
			var phi:=TAU*j/6.0
			var n:=radial*cos(phi)+side*sin(phi)
			row.append([p+radial*rad+Vector3.UP*length*t+n*.006,n,Vector2(t*length,float(j)/6.0)])
		rows.append(row)
	for i in count:
		for j in 6:
			var k: int=(j+1)%6
			var q: Array=[rows[i][j],rows[i][k],rows[i+1][k],rows[i+1][j]]
			for order in [[0,1,2],[0,2,3]]:
				_tri(st,[q[order[0]][0],q[order[1]][0],q[order[2]][0]],[q[order[0]][1],q[order[1]][1],q[order[2]][1]],[q[order[0]][2],q[order[1]][2],q[order[2]][2]])
	for end in [0,count]:
		var center:=Vector3.ZERO
		for q in rows[end]: center+=q[0]/6.0
		var mid: Vector3=Vector3.ZERO
		for q in rows[1 if end==0 else count-1]: mid+=q[0]/6.0
		var n: Vector3=(center-mid).normalized()
		for j in 6:
			_tri(st,[center,rows[end][j][0],rows[end][(j+1)%6][0]],[n,n,n],[Vector2.ZERO,Vector2(1,0),Vector2(0,1)])

static func build(w) -> Node3D:
	var root:=Node3D.new()
	root.name='TidalSluice'
	w.add_child(root)
	var leaf:=Mesher.surface()
	var hardware:=Mesher.surface()
	var seal:=Mesher.surface()
	var hoist:=Mesher.surface()
	# Original 5.5m leaf, vertical weld stiffeners, pressed steel skin.
	_piece(leaf,Vector3(0,TOP+GATE_HEIGHT*.5,GATE_Z),Vector3(GATE_WIDTH,GATE_HEIGHT,.036),.007)
	for y: float in [.10,.66,1.22,1.78,2.28]:
		# T-section welded into skin: web of rib then outward flange.
		_piece(leaf,Vector3(0,TOP+y,GATE_Z-.095),Vector3(5.12,.028,.16),.006)
		_piece(leaf,Vector3(0,TOP+y,GATE_Z-.173),Vector3(5.12,.104,.028),.005)
	for x: float in [-2.40,-1.60,-.80,0,.80,1.60,2.40]:
		for y: float in [.38,.94,1.50,2.03]:
			_piece(leaf,Vector3(x,TOP+y,GATE_Z-.070),Vector3(.052,.42,.11),.008)
	# The black resilient strip seals the bottom edge against the sill.
	_piece(seal,Vector3(0,TOP+.018,GATE_Z+.024),Vector3(5.24,.045,.034),.006)
	for sign_x: float in [-1.0,1.0]:
		var x:=GUIDE_X*sign_x
		# Slot rails with front and back flanges, plus a side wall. Existing
		# concrete has a physical groove in z; this lining sits inside it.
		_piece(hardware,Vector3(x+sign_x*.075,TOP+1.24,25.58),Vector3(.05,2.49,.34),.006)
		_piece(hardware,Vector3(x-sign_x*.015,TOP+1.24,25.43),Vector3(.17,2.49,.034),.006)
		_piece(hardware,Vector3(x-sign_x*.015,TOP+1.24,25.73),Vector3(.17,2.49,.034),.006)
		_piece(seal,Vector3(x-sign_x*.045,TOP+1.18,GATE_Z+.027),Vector3(.026,2.36,.043),.005)
		for y: float in [.18,.60,1.03,1.46,1.89,2.29]:
			_bolt(hardware,Vector3(x-sign_x*.015,TOP+y,25.411),Vector3.FORWARD,.018)
		# Wheels and axle hubs are partly tucked into the concrete guide.
		for y: float in [.34,2.04]:
			var c:=Vector3(sign_x*2.59,TOP+y,25.57)
			_turn(hardware,c-Vector3.RIGHT*.045,Vector3.RIGHT,[Vector2(.102,0),Vector2(.111,.012),Vector2(.111,.076),Vector2(.102,.09)],20)
			_turn(hardware,c-Vector3.RIGHT*.060,Vector3.RIGHT,[Vector2(.045,0),Vector2(.045,.12)],16)
		# Bolt-down bearing plate on the upper deck for the transverse shaft.
		_piece(hoist,Vector3(sign_x*1.90,DECK_TOP+.028,SHAFT_Z),Vector3(.32,.056,.35),.012)
		_turn(hoist,Vector3(sign_x*1.90-.07,DECK_TOP+.135,SHAFT_Z),Vector3.RIGHT,[Vector2(.075,0),Vector2(.083,.025),Vector2(.083,.115),Vector2(.075,.14)],16)
		for dx: float in [-.105,.105]:
			for dz: float in [-.11,.11]: _bolt(hardware,Vector3(sign_x*1.90+dx,DECK_TOP+.058,SHAFT_Z+dz),Vector3.UP,.015)
	# The real screw joins the top clevis, passes up through cover and deck,
	# through the gear reducer and ends at the threaded guide sleeve.
	_piece(leaf,Vector3(0,TOP+2.30,GATE_Z-.08),Vector3(.29,.18,.20),.015)
	for x: float in [-.084,.084]:
		_piece(hardware,Vector3(x,TOP+2.40,SHAFT_Z),Vector3(.06,.22,.15),.013)
	_turn(hardware,Vector3(-.13,TOP+2.43,SHAFT_Z),Vector3.RIGHT,[Vector2(.046,0),Vector2(.046,.26)],16)
	_turn(hardware,Vector3(0,TOP+2.43,SHAFT_Z),Vector3.UP,[Vector2(.041,0),Vector2(.042,.10),Vector2(.041,2.48)],20)
	_thread(hardware,Vector3(0,DECK_TOP+.65,SHAFT_Z),.043,1.15,.037)
	# Reducer: foot mounts, bulbous turned housing, bolted cover, separate
	# drive shaft, hubs and handwheel. Not a single cuboid.
	_piece(hoist,Vector3(0,DECK_TOP+.041,SHAFT_Z),Vector3(.69,.082,.57),.020)
	_turn(hoist,Vector3(-.30,AXIS.y+.02,SHAFT_Z),Vector3.RIGHT,[Vector2(.16,0),Vector2(.235,.045),Vector2(.26,.112),Vector2(.26,.45),Vector2(.235,.555),Vector2(.16,.60)],24)
	_turn(hoist,Vector3(.30,AXIS.y+.02,SHAFT_Z),Vector3.RIGHT,[Vector2(.15,0),Vector2(.15,.055),Vector2(.11,.080),Vector2(.10,.20)],20)
	for i in 8:
		var a:=TAU*i/8.0
		_bolt(hardware,Vector3(.303,AXIS.y+.02+.205*cos(a),SHAFT_Z+.205*sin(a)),Vector3.RIGHT,.018)
	for x: float in [-.27,.27]:
		for z: float in [-.21,.21]: _bolt(hardware,Vector3(x,DECK_TOP+.083,SHAFT_Z+z),Vector3.UP,.022)
	_turn(hoist,Vector3(0,AXIS.y+.20,SHAFT_Z),Vector3.UP,[Vector2(.18,0),Vector2(.18,.075),Vector2(.12,.11),Vector2(.10,.33),Vector2(.07,.39)],24)
	for i in 6:
		var a:=TAU*i/6.0
		_bolt(hardware,Vector3(.145*cos(a),AXIS.y+.278,SHAFT_Z+.145*sin(a)),Vector3.UP,.015)
	_turn(hardware,Vector3(-1.97,DECK_TOP+.135,SHAFT_Z),Vector3.RIGHT,[Vector2(.028,0),Vector2(.028,3.94)],16)
	_turn(hardware,Vector3(.46,AXIS.y+.02,SHAFT_Z),Vector3.RIGHT,[Vector2(.027,0),Vector2(.027,.29)],16)
	var wheel_c:=Vector3(.71,AXIS.y+.02,SHAFT_Z)
	_ring(hardware,wheel_c,.232,.017)
	_turn(hardware,wheel_c-Vector3.RIGHT*.045,Vector3.RIGHT,[Vector2(.064,0),Vector2(.064,.09)],16)
	for i in 3:
		var a:=TAU*i/3.0
		var v:=Vector3(0,cos(a),sin(a))
		_turn(hardware,wheel_c+v*.052,v,[Vector2(.015,0),Vector2(.015,.168)],12)
	_turn(hardware,wheel_c+Vector3(0,.222,0),Vector3.RIGHT,[Vector2(.022,0),Vector2(.023,.09),Vector2(.017,.11)],12)
	# Paint/rust and bare hardware have separate physically plausible PBR.
	Timber.put(root,leaf,_steel(Color('424f50'),.66,.70)).name='RibbedLeaf'
	Timber.put(root,hardware,_steel(Color('6c6d69'),.32,.24,2.1)).name='GuideBoltsAndShaft'
	Timber.put(root,hoist,_steel(Color('5a7365'),.30,.78)).name='Reducer'
	Timber.put(root,seal,_coat('rusty_metal_02',Color('181c19'),{'painted':.96,'rust':.0,'rough':.94,'shine':.12,'relief':.20})).name='Gasket'
	return root
