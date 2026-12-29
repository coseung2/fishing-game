extends RefCounted
## Visual flybridge kit. Coordinates are roof-local, bow is -Z, Y is up.
## Does not create physics, input, or boat movement; the vessel owns those.
const ROOT_DEFAULT := Vector3(0,3.365,2.62)
const MAIN_DECK_DEFAULT := 1.05
const STAND := Vector3(0.10,0.068,0.25)
const EYE_HEIGHT := 1.62
const LADDER_FOOT_XZ := Vector2(-0.94,2.73)
const LADDER_LANDING := Vector3(-0.94,0.068,1.72)
const WHEEL_PIVOT := Vector3(0.10,0.91,-0.60)
const THROTTLE_PIVOT := Vector3(0.72,1.08,-0.94)
const SPEED_PIVOT := Vector3(-0.27,1.23,-0.83)
const RPM_PIVOT := Vector3(0.03,1.23,-0.83)
const COMPASS_PIVOT := Vector3(0.43,1.23,-0.83)
const WHEEL_AXIS := Vector3(0,0.438,0.899)
const THROTTLE_AXIS := Vector3.RIGHT
const NEEDLE_AXIS := WHEEL_AXIS

static func _material(tint:Color, rough:float, metal:float, seed:int, frequency:float, grain:float, later:=Callable()) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=tint
	m.roughness=rough
	m.metallic=metal
	var noise:=FastNoiseLite.new()
	noise.seed=seed
	noise.frequency=frequency
	noise.fractal_octaves=3
	var color_ramp:=Gradient.new()
	color_ramp.set_color(0,Color(0.78,0.78,0.78))
	color_ramp.set_color(1,Color(1.0,1.0,1.0))
	# Auto-updating textures enqueue native work as they are constructed.
	# Keep the CPU noise/ramp inputs finished here, but create and attach the
	# textures on the scene thread (also immediate for standalone main use).
	var apply:=func()->void: _attach_material_textures(m,noise,color_ramp,grain)
	if later.is_valid(): later.call(apply)
	else: apply.call()
	return m

static func _attach_material_textures(m:StandardMaterial3D,noise:FastNoiseLite,color_ramp:Gradient,grain:float)->void:
	if OS.get_thread_caller_id()!=OS.get_main_thread_id():
		push_error("UpperHelm texture attachment requires the scene thread")
		return
	var color_tex:=NoiseTexture2D.new()
	color_tex.width=128
	color_tex.height=128
	color_tex.seamless=true
	color_tex.noise=noise
	color_tex.color_ramp=color_ramp
	var normal_tex:=NoiseTexture2D.new()
	normal_tex.width=128
	normal_tex.height=128
	normal_tex.seamless=true
	normal_tex.noise=noise
	normal_tex.as_normal_map=true
	normal_tex.bump_strength=grain
	var rough_tex:=NoiseTexture2D.new()
	rough_tex.width=128
	rough_tex.height=128
	rough_tex.seamless=true
	rough_tex.noise=noise
	m.albedo_texture=color_tex
	m.normal_enabled=true
	m.normal_texture=normal_tex
	m.normal_scale=0.32
	m.roughness_texture=rough_tex
	m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar=true
	m.uv1_scale=Vector3.ONE*5.0

static func _part(p:Node3D,n:String,mesh:Mesh,at:Vector3,mat:Material) -> MeshInstance3D:
	var o:=MeshInstance3D.new()
	o.name=n
	o.mesh=mesh
	o.position=at
	o.material_override=mat
	p.add_child(o)
	return o

static func _round(p:Node3D,n:String,at:Vector3,size:Vector3,r:float,m:Material) -> MeshInstance3D:
	var arr:=preload('res://maps/PlainShapes.gd').box(size,6)
	var vv:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var nn:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var half:=size*.5
	var ins:=Vector3(maxf(0,half.x-r),maxf(0,half.y-r),maxf(0,half.z-r))
	for i in vv.size():
		var core:=vv[i].clamp(-ins,ins)
		var delta:=vv[i]-core
		if delta.length_squared()>1e-10:
			nn[i]=delta.normalized()
			vv[i]=core+nn[i]*r
	arr[Mesh.ARRAY_VERTEX]=vv
	arr[Mesh.ARRAY_NORMAL]=nn
	var st:=SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_tangents()
	return _part(p,n,st.commit(),at,m)

## Smooth swept tube with closed ends, analytic normals; explicit outward winding.
static func _pipe(p:Node3D,n:String,points:Array,r:float,m:Material,sides:=12) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings:Array=[]
	var norms:Array=[]
	var previous_f:=Vector3.ZERO
	var u:=Vector3.ZERO
	for i in points.size():
		var f:Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		if i==0:
			u=f.cross(Vector3.UP)
			if u.length_squared()<.001: u=f.cross(Vector3.RIGHT)
		else:
			# Transport the previous ring's frame by the shortest tangent
			# rotation. Choosing a fresh world axis at each station flipped
			# the nearly vertical port canopy poles by 180 degrees at the bend.
			# In the exact antiparallel case the previous radial is already
			# perpendicular to both tangents and defines the turn axis.
			if previous_f.dot(f)>-.99999:
				u=Quaternion(previous_f,f)*u
			u-=f*u.dot(f)
		u=u.normalized()
		var v:=f.cross(u).normalized()
		previous_f=f
		var ring:Array=[]
		var normal:Array=[]
		for j in sides:
			var a:=TAU*j/sides
			var radial:=u*cos(a)+v*sin(a)
			ring.append(points[i]+r*radial)
			normal.append(radial)
		rings.append(ring)
		norms.append(normal)
	for i in points.size()-1:
		for j in sides:
			var k:=(j+1)%sides
			for q in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,k),Vector2i(i,j),Vector2i(i+1,k),Vector2i(i,k)]:
				st.set_normal(norms[q.x][q.y])
				st.add_vertex(rings[q.x][q.y])
	for end in [0,points.size()-1]:
		var norm:Vector3=(points[end]-points[1 if end==0 else end-1]).normalized()
		for j in sides:
			var k:=(j+1)%sides
			for q in [points[end],rings[end][j if end==0 else k],rings[end][k if end==0 else j]]:
				st.set_normal(norm)
				st.add_vertex(q)
	return _part(p,n,st.commit(),Vector3.ZERO,m)

static func _torus(p:Node3D,n:String,outer:float,inner:float,at:Vector3,mat:Material) -> MeshInstance3D:
	var g:=TorusMesh.new()
	g.outer_radius=outer
	g.inner_radius=inner
	g.rings=40
	g.ring_segments=10
	var o:=_part(p,n,g,at,mat)
	o.rotation.x=PI*.5
	return o

static func _pivot(p:Node3D,n:String,at:Vector3,axis:Vector3) -> Node3D:
	var o:=Node3D.new()
	o.name=n
	o.position=at
	o.set_meta("rotation_axis_parent",axis)
	p.add_child(o)
	return o

static func _label(p:Node3D,n:String,t:String,at:Vector3,sz:float,later:Callable) -> void:
	var anchor:=preload("res://assets/Props.gd").label_anchor(p)
	var put:=func():
		var l:=Label3D.new()
		l.name=n
		l.text=t
		l.position=at
		l.pixel_size=sz
		l.font_size=32
		l.outline_size=0
		l.modulate=Color("d7ddd3")
		l.double_sided=false
		preload("res://assets/Props.gd").attach_label(p,l,anchor)
	if later.is_valid():
		later.call(put)
	elif OS.get_thread_caller_id()==OS.get_main_thread_id():
		put.call()
	else:
		push_error("UpperHelm labels require a place on the builder thread")

static func _dial(p:Node3D,n:String,at:Vector3,caption:String,steel:Material,dark:Material,white:Material,red:Material,later:Callable) -> Node3D:
	var gauge:=_pivot(p,n,at,NEEDLE_AXIS)
	gauge.rotation.x=-0.453
	_round(gauge,"SealedGaugeCase",Vector3(0,0,-.025),Vector3(.234,.234,.09),.042,steel)
	var circle:Array=[]
	for i in 41:
		var a:=TAU*i/40
		circle.append(Vector3(cos(a)*.105,sin(a)*.105,.023))
	_pipe(gauge,"RubberBezel",circle,.012,dark)
	# Flat dial face is a physically recessed instrument plate, not decorative signage.
	var face:=CylinderMesh.new()
	face.top_radius=.098
	face.bottom_radius=.098
	face.height=.012
	face.radial_segments=48
	_part(gauge,"RecessedDial",face,Vector3(0,0,.021),dark).rotation.x=PI*.5
	for i in 13:
		var a:=deg_to_rad(220.0-260.0*i/12)
		var d:=Vector3(cos(a),sin(a),0)
		_pipe(gauge,"Tick%d"%i,[d*(.073 if i%3==0 else .083)+Vector3(0,0,.030),d*.093+Vector3(0,0,.030)],.0017,white,6)
	_label(gauge,"Units",caption,Vector3(0,-.053,.032),.00042,later)
	var needle:=_pivot(gauge,"Needle",Vector3(0,0,.039),Vector3.BACK)
	_pipe(needle,"Pointer",[Vector3(-.014,0,0),Vector3(.078,0,0)],.0028,red,8)
	needle.rotation.z=deg_to_rad(220.0)
	_round(needle,"Hub",Vector3.ZERO,Vector3(.018,.018,.015),.006,dark)
	return needle

## Real 3D sewn canopy: curved cross-section, thickness and reinforced rim.
static func _shade(p:Node3D,mat:Material,seam:Material) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid:Array=[]
	for z in 9:
		var row:Array=[]
		for x in 17:
			var u:float=float(x)/16.0
			var v:float=float(z)/8.0
			row.append(Vector3(lerpf(-1.34,1.34,u),2.06+0.13*sin(PI*u)-.025*sin(PI*v),lerpf(-1.67,1.15,v)))
		grid.append(row)
	for z in 8:
		for x in 16:
			var a:Vector3=grid[z][x]
			var b:Vector3=grid[z][x+1]
			var c:Vector3=grid[z+1][x+1]
			var d:Vector3=grid[z+1][x]
			for q in [a,b,c,a,c,d]: st.add_vertex(q)
			for q in [a-Vector3.UP*.006,c-Vector3.UP*.006,b-Vector3.UP*.006,a-Vector3.UP*.006,d-Vector3.UP*.006,c-Vector3.UP*.006]: st.add_vertex(q)
	var border:Array=[]
	for x in 17: border.append(grid[0][x])
	for z in range(1,9): border.append(grid[z][16])
	for x in range(15,-1,-1): border.append(grid[8][x])
	for z in range(7,0,-1): border.append(grid[z][0])
	for i in border.size():
		var a:Vector3=border[i]
		var b:Vector3=border[(i+1)%border.size()]
		for q in [a,b-Vector3.UP*.006,b,a,a-Vector3.UP*.006,b-Vector3.UP*.006]: st.add_vertex(q)
	st.generate_normals()
	_part(p,"FittedCanvas",st.commit(),Vector3.ZERO,mat)
	for z in [0,8]:
		_pipe(p,"SewnHem",grid[z],.009,seam)
	for x in [0,16]:
		var edge:Array=[]
		for z in 9: edge.append(grid[z][x])
		_pipe(p,"SewnHem",edge,.009,seam)

static func build(parent:Node3D,roof_origin:=ROOT_DEFAULT,main_deck_y:=MAIN_DECK_DEFAULT,later:=Callable()) -> Node3D:
	var root:=Node3D.new()
	root.name="UpperHelm"
	root.position=roof_origin
	parent.add_child(root)
	var gel:=_material(Color("d9e1df"),.55,.0,11,.065,.8,later)
	var steel:=_material(Color("9ba6ad"),.42,.83,12,.035,.10,later)
	var dark:=_material(Color("202a32"),.72,.05,13,.17,1.1,later)
	var blue:=_material(Color("1c4668"),.82,.0,14,.21,1.5,later)
	var cream:=_material(Color("deddd0"),.76,.0,15,.15,.9,later)
	var red:=_material(Color("d64231"),.55,.1,16,.12,.4,later)
	var deck_y:float=main_deck_y-roof_origin.y
	# Non-slip platform inset inside original cabin roof.
	_round(root,"MouldedNonSlipPlatform",Vector3(0,.034,-.03),Vector3(2.85,.068,3.97),.028,dark)
	# Ladder aft port: 7 evenly spaced broad treads on continuous kicked rails.
	for side in [-1.0,1.0]:
		var x:float=LADDER_FOOT_XZ.x+side*.23
		# A welded foot plate on the deck under each rail, so the ladder stands
		# on the deck and not just above it.
		_round(root,"LadderFoot",Vector3(x,deck_y+.012,2.73),Vector3(.095,.024,.10),.010,steel)
		_pipe(root,"LadderRail",[Vector3(x,deck_y+.022,2.73),Vector3(x,-.22,2.11),Vector3(x,.10,1.96),Vector3(x,.94,1.82),Vector3(x,.98,1.63)],.025,steel)
		# Mounts attach below the aft glazing and at the roof trim, never
		# through the aft window. Lower bracket ends at the aft wall face.
		var y:float=deck_y+.20
		var z:float=lerpf(2.73,2.11,.20/(-.22-deck_y))
		_pipe(root,"LowerMountStandoff",[Vector3(x,y,z),Vector3(x,y,1.98)],.019,steel)
		_round(root,"LowerMountPlate",Vector3(x,y,1.99),Vector3(.09,.11,.024),.010,steel)
		_pipe(root,"RoofTrimMount",[Vector3(x,-.080,2.045),Vector3(x,-.080,2.12)],.019,steel)
	for i in 8:
		var t:float=float(i+1)/9
		var y:float=lerpf(deck_y,-.12,t)
		var z:float=lerpf(2.73,2.08,t)
		_round(root,"NonSlipTread%d"%i,Vector3(-.94,y,z),Vector3(.47,.045,.14),.015,steel)
		_round(root,"TreadGrip%d"%i,Vector3(-.94,y+.025,z),Vector3(.37,.008,.10),.004,dark)
	# Waist rails; rear port opening 0.65 m for ladder exit.
	for side in [-1.0,1.0]:
		for z in [-1.87,-.55,.70,1.85]:
			var at:=Vector3(side*1.39,0,z)
			_round(root,"StanchionFoot",at+Vector3.UP*.06,Vector3(.12,.04,.14),.017,steel)
			_pipe(root,"Stanchion",[at+Vector3.UP*.07,at+Vector3.UP*1.03],.021,steel)
		for y in [.46,1.03]:
			_pipe(root,"SideRail",[Vector3(side*1.39,y,-1.87),Vector3(side*1.39,y,1.85)],.024,steel)
	for y in [.46,1.03]:
		_pipe(root,"BowRail",[Vector3(-1.39,y,-1.87),Vector3(-1.18,y,-1.99),Vector3(1.18,y,-1.99),Vector3(1.39,y,-1.87)],.024,steel)
		_pipe(root,"AftRail",[Vector3(-.58,y,1.85),Vector3(1.39,y,1.85)],.024,steel)
	# Sloped gelcoat control pod and dark flush cockpit panel. The stand faces bow.
	_round(root,"TaperedLowerPedestal",Vector3(.1,.35,-1.24),Vector3(1.13,.63,.48),.086,gel)
	_round(root,"HelmConsole",Vector3(.1,.84,-1.23),Vector3(1.42,.58,.63),.12,gel)
	# Keep the shared non-slip/rubber finishes unchanged: only the dashboard
	# uses finer three-times-density leather grain on all PBR channels.
	var panel:=_round(root,"InsetInstrumentPanel",Vector3(.1,1.13,-.90),Vector3(1.27,.39,.06),.026,dark)
	# The dark finish has its textures after the earlier FIFO entry. Duplicate
	# only then, so the dashboard shares those same texture objects and scale.
	var dashboard_apply:=func()->void:
		var dashboard:=dark.duplicate() as StandardMaterial3D
		dashboard.uv1_scale=dark.uv1_scale*3.0
		panel.material_override=dashboard
	if later.is_valid(): later.call(dashboard_apply)
	else: dashboard_apply.call()
	panel.rotation.x=-.453
	var wheel:=_pivot(root,"Wheel",WHEEL_PIVOT,WHEEL_AXIS)
	wheel.rotation.x=-.453
	_torus(wheel,"SteeringRim",.205,.177,Vector3.ZERO,dark)
	_torus(wheel,"RimSteelCore",.186,.174,Vector3(0,0,-.012),steel)
	for i in 3:
		var a:=TAU*i/3+PI*.5
		var dir:=Vector3(cos(a),sin(a),0)
		_pipe(wheel,"Spoke",[dir*.035,dir*.135+Vector3(0,0,-.020),dir*.177],.013,steel)
	_round(wheel,"WheelBoss",Vector3.ZERO,Vector3(.088,.088,.060),.023,dark)
	_dial(root,"SpeedGauge",SPEED_PIVOT,"kn",steel,dark,cream,red,later)
	# A colour band inside the ticks marks the 4 to 7 knot trolling window, no words.
	var band_mat:=_material(Color("2f9e6b"),.50,.0,17,.10,.3,later)
	var band_pts:Array=[]
	var a_low:float=220.0-260.0*4.0/14.0
	var a_high:float=220.0-260.0*7.0/14.0
	for i in 13:
		var a:=deg_to_rad(lerpf(a_low,a_high,float(i)/12.0))
		band_pts.append(Vector3(cos(a)*.065,sin(a)*.065,.031))
	_pipe(root.get_node("SpeedGauge"),"TrollSpeedBand",band_pts,.0042,band_mat,8)
	_dial(root,"RPMGauge",RPM_PIVOT,"RPM",steel,dark,cream,red,later)
	_dial(root,"Compass",COMPASS_PIVOT,"N",steel,dark,cream,red,later)
	_round(root,"ThrottleHousing",THROTTLE_PIVOT-Vector3.UP*.06,Vector3(.16,.15,.26),.04,dark)
	var lever:=_pivot(root,"ThrottleLever",THROTTLE_PIVOT,THROTTLE_AXIS)
	_pipe(lever,"Lever",[Vector3.ZERO,Vector3(0,.12,-.03),Vector3(0,.19,-.065)],.012,steel)
	_round(lever,"Grip",Vector3(0,.19,-.065),Vector3(.105,.049,.040),.017,dark)
	_round(root,"EmergencyStop",Vector3(-.49,.99,-.94),Vector3(.051,.047,.046),.014,red)
	_label(root,"StopLabel","STOP",Vector3(-.49,.95,-.905),.00035,later)
	# Starboard leaning bolster, no aft deck obstruction or fishing-plane projection.
	for x in [.48,1.05]:
		_pipe(root,"BolsterLeg",[Vector3(x,.08,.85),Vector3(x,.75,.85),Vector3(x,.88,.71)],.025,steel)
	_round(root,"BolsterPadding",Vector3(.76,.86,.73),Vector3(.76,.24,.27),.11,cream)
	_pipe(root,"BolsterSeam",[Vector3(.40,.86,.866),Vector3(.76,.86,.868),Vector3(1.12,.86,.866)],.004,blue)
	for x in [-1.30,1.30]:
		for z in [-1.60,1.10]:
			_pipe(root,"CanopySupport",[Vector3(x,.09,z),Vector3(x,1.81,z),Vector3(x*.98,2.04,z)],.028,steel)
		_pipe(root,"CanopyLongeron",[Vector3(x,2.04,-1.60),Vector3(x,2.04,1.10)],.023,steel)
	_shade(root,blue,dark)
	return root

static func get_anchors(roof_origin:=ROOT_DEFAULT,main_deck_y:=MAIN_DECK_DEFAULT) -> Dictionary:
	return {"ladder_foot":Vector3(roof_origin.x+LADDER_FOOT_XZ.x,main_deck_y,roof_origin.z+LADDER_FOOT_XZ.y),
		"ladder_landing":roof_origin+LADDER_LANDING,"stand":roof_origin+STAND,
		"eye":roof_origin+STAND+Vector3.UP*EYE_HEIGHT,
		"wheel_axis":WHEEL_AXIS,"throttle_axis":THROTTLE_AXIS,"needle_axis":NEEDLE_AXIS,
		"wheel_pivot":roof_origin+WHEEL_PIVOT,"throttle_pivot":roof_origin+THROTTLE_PIVOT,
		"speed_pivot":roof_origin+SPEED_PIVOT,"rpm_pivot":roof_origin+RPM_PIVOT}
